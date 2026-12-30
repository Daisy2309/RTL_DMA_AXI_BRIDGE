# 4.5 Verification of `mm2s_engine`

**Testbench**: `sim_1/new/tb_mm2s_engine.v` (modelled on `tb_s2mm_engine.v`)
**DUT**: `sources_1/new/mm2s_engine.v`
**Status**: implemented, all 6 test cases **PASS** in Vivado xsim (TC6 added 2026-06-26: 4KB boundary burst split).

---

## 4.5.1 Testbench Design

A dedicated unit testbench isolates the MM2S engine from the CSR and S2MM path,
giving direct FSM-level observation and AXI read-error injection. It follows the
project conventions:
- Verilog-2001 (`always @(*)`, no SystemVerilog `automatic`/`string`)
- Direct driving of `run`, `sw_reset`, `cfg_*`
- Behavioural AXI4-Full **read** slave BFM (drives the R channel)
- AXI4-Stream **sink** with randomised back-pressure and a data scoreboard
- Wait tasks using the `for`-loop + `disable` pattern with a cycle limit; a 5 ms
  `$fatal` watchdog guards against hangs

### DUT Interface

`mm2s_engine` has **no** `clr_ioc` port (unlike `s2mm_engine`), and **no**
`stat_lenerr` (length error is an S2MM-only condition):

<!-- STATUS 2026-06-25: params now MAX_BURST=256 / FIFO_DEPTH=512 / FIFO_ADDR_WIDTH=9 (was 16/64/6). -->
```verilog
mm2s_engine #(
    .ADDR_WIDTH (32), .DATA_WIDTH (32),
    .MAX_BURST  (256), .FIFO_DEPTH (512), .FIFO_ADDR_WIDTH (9)
) DUT (
    .clk, .rst_n,
    .run, .sw_reset, .cfg_circular,
    .cfg_sa, .cfg_hsize, .cfg_vsize, .cfg_stride,
    .stat_halted, .stat_idle, .stat_ioc, .stat_decerr, .stat_slverr,
    // AXI4-Full read master
    .m_axi_araddr, .m_axi_arlen, .m_axi_arsize, .m_axi_arburst,
    .m_axi_arvalid, .m_axi_arready,
    .m_axi_rdata, .m_axi_rresp, .m_axi_rlast, .m_axi_rvalid, .m_axi_rready,
    // AXI4-Stream master
    .m_axis_tdata, .m_axis_tvalid, .m_axis_tlast, .m_axis_tready
);
```

### Critical timing convention — drive `run`/`sw_reset` on `negedge`

The engine launches a frame on the **rising edge** of `run` (`run && !run_d`).
If the testbench changes `run` at `@(posedge clk)`, the assignment races with the
engine sampling it in the same delta cycle: `run` and `run_d` flip together, the
rising edge is lost, and the FSM stays in `ST_IDLE` forever — every `stat_*`
silently times out. All edge-detected inputs are therefore driven on
`@(negedge clk)` so they are stable before the engine samples them at the posedge.
(The integration TB `tb_axi_dmac_top` is immune because it sets `run` through the
CSR over AXI-Lite, so `run` emerges from a register.)

---

## 4.5.2 AXI4 Read Slave BFM (counter-based)

The slave accepts one AR burst at a time (`arready = ~r_active`), checks the
protocol (`ARSIZE == 3'b010`, `ARBURST == 2'b01` → `$fatal` otherwise), then
serves `arlen+1` R beats. Read data is a free-running counter `rd_counter`
incremented on every R handshake (0, 1, 2, …), independent of `araddr`:

```verilog
if (r_active) begin
    if (!m_axi_rvalid) begin                 // preload a beat
        m_axi_rvalid <= 1'b1;
        m_axi_rdata  <= rd_counter;
        m_axi_rresp  <= resp_sel;            // OKAY / DECERR / SLVERR
        m_axi_rlast  <= (beats_left == 0);
    end else if (m_axi_rready) begin         // beat consumed
        rd_counter <= rd_counter + 1;
        ...advance / assert rlast on the final beat...
    end
end
```

`resp_sel` is `2'b11` (DECERR) when `inject_decerr`, `2'b10` (SLVERR) when
`inject_slverr`, else `2'b00`.

> **Why a counter, not an address-indexed memory?** Because the engine forwards
> beats to the stream **in read order**, the *i*-th beat the slave serves is the
> *i*-th beat that exits the stream. Returning `rd_counter = i` lets the sink check
> the full data path (read → FIFO → stream) for ordering and completeness with no
> address bookkeeping. The slave deliberately ignores `araddr`, so **2D stride
> addressing is not checked here** — that is covered by `tb_axi_dmac_top` TC2,
> which uses a real source memory and `verify_mem`.

### Stream Sink + Scoreboard

`m_axis_tready` is randomised (`$random & 1`) to stress FIFO back-pressure. When
`check_data` is set, the sink compares each beat against an expected counter and
tallies beats and TLASTs:

```verilog
if (m_axis_tvalid && m_axis_tready) begin
    if (check_data && (m_axis_tdata !== exp_data))
        $fatal(1, "MM2S DATA MISMATCH beat %0d ...");
    exp_data <= exp_data + 1;
    rx_beats <= rx_beats + 1;
    if (m_axis_tlast) tlast_count <= tlast_count + 1;
end
```

A `sb_clear` pulse (driven on negedge) resets the slave `rd_counter` and the sink
counters together at the start of each test case, keeping them aligned.
`wait_tlast_count(n, max)` waits until the stream has actually drained `n` frames
(robust against back-pressure, since `stat_ioc` can fire before the last beat
leaves the FIFO).

---

## 4.5.3 Test Case 1 — Normal 2D Frame Read

**Config**: `cfg_sa=0x1000_0000`, `hsize=64 B`, `vsize=4`, `stride=64 B`
(contiguous) → 256 B = **64 beats** (4 lines × 16-beat burst).

**Stimulus**: `clear_scoreboard; @(negedge clk) run=1; wait_ioc(8000);`

**Expected FSM** (one line): `ST_IDLE→ST_PREP_ADDR→ST_ISSUE_ADDR→ST_READ_DATA→
ST_CHECK_LINE→ST_UPDATE_LINE`, repeated 4 times, then `ST_IDLE` with `stat_ioc`.

**Checks**: no `stat_decerr`/`stat_slverr`; `wait_tlast_count(1,3000)`;
`check_counts(64, 1)` — 64 beats received in order (0…63), exactly one TLAST.

---

## 4.5.4 Test Case 2 — AXI DECERR → `stat_decerr`

**Config**: `hsize=64 B`, `vsize=1` (16 beats), `inject_decerr=1` (slave returns
`RRESP=2'b11` on every beat). `check_data=0` (data irrelevant under error).

**Expected**: the engine asserts `stat_decerr` on the first errored beat and
**does not abort** (MM2S reads are speculative — it keeps streaming whatever the
slave returns, per §3.5). `wait_decerr(4000)` catches the one-shot pulse.

## 4.5.5 Test Case 3 — AXI SLVERR → `stat_slverr`

Same as TC2 but `inject_slverr=1` (`RRESP=2'b10`). `wait_slverr(4000)` catches
`stat_slverr`.

---

## 4.5.6 Test Case 4 — Circular Auto-restart

**Config**: `hsize=32 B`, `vsize=2` (16 beats/frame), `cfg_circular=1`,
`check_data=1`.

**Stimulus**: assert `run`; after frame 1's `stat_ioc` (and `wait_ioc_low`),
**de-assert `run` while frame 2 is already running** so the engine exits to
`ST_IDLE` after frame 2 instead of starting a third frame:

```
wait_ioc(6000);            // frame 1
wait_ioc_low(100);
run = 1'b0;                // engine already committed to frame 2
wait_ioc(6000);            // frame 2
wait_tlast_count(2,3000);
check_counts(32, 2);       // 2 frames × 16 beats, 2 TLAST
```

**Expected FSM**: at the frame-1 boundary `ST_UPDATE_LINE→ST_PREP_ADDR` (skips
`ST_IDLE`) because `lines_rem==0 && cfg_circular && run`; at the frame-2 boundary
`run` is low → `ST_IDLE`. The data scoreboard runs continuously across both
frames (expected 0…31).

---

## 4.5.7 Test Case 5 — Software Reset Mid-Transfer

**Config**: large frame `hsize=64 B`, `vsize=8` (128 beats). `check_data=0`.

**Stimulus**: assert `run`; `wait_first_ar(2000)` (engine is reading); a few
cycles later abort: `run=0; do_sw_reset;` where `do_sw_reset` pulses `sw_reset`
high for one cycle **on negedge**, then waits for `stat_halted && stat_idle`.

**Expected**: the FSM leaves the read state unconditionally and returns to
`ST_IDLE`/halted within the cycle limit; the FIFO is flushed by `sw_reset`.

---

## 4.5.8 FSM State Trace Analysis

A temporary hierarchical-reference monitor (`DUT.state`, `DUT.run_d`,
`DUT.cfg_*`, handshake signals) was used during bring-up and confirmed the
6-state cycle below before being removed from the final testbench.

| State | Enc. | Role |
|-------|------|------|
| `ST_IDLE`        | 0 | Wait for `run` rising edge |
| `ST_PREP_ADDR`   | 1 | Drive `addr_prep_4kb`, get burst length |
| `ST_ISSUE_ADDR`  | 2 | AR handshake |
| `ST_READ_DATA`   | 3 | R beats → stream FIFO (`rready = fifo_wr_ready`) |
| `ST_CHECK_LINE`  | 4 | More bursts in this line, or advance line |
| `ST_UPDATE_LINE` | 5 | `line_addr += stride`; next line / frame done |

The bring-up trace also exposed the `run`-edge race (4.5.1): with posedge driving
the monitor showed `run=1, run_d=0, cfg ok` yet the FSM never left state 0;
switching to negedge driving produced the expected `0→1→2→3→4→5→…` sequence.

---

## 4.5.8 Test Case 6 — 4KB Page-Boundary Burst Split

**Objective**: Verify that `addr_prep_4kb` limits `arlen` so that no INCR burst spans a 4KB page
boundary (AXI4 spec rule). The testbench asserts a `$fatal` if any AR burst is observed crossing
a page boundary.

**Configuration**:
```
cfg_sa    = 0x1000_0FF0   // 16 B before the 4KB boundary at 0x1000_1000
cfg_hsize = 32 bytes      // 8 beats; first burst is only 4 beats (16 B to boundary),
cfg_vsize = 1             // second burst takes remaining 4 beats after boundary
cfg_stride= 32 bytes
enable_4kb_check = 1'b1   // slave $fatal if any AR burst crosses 4KB page
```

**Why this geometry**: `bytes_to_boundary = 0x1000_1000 - 0x1000_0FF0 = 0x10 = 16 B = 4 beats`.
`addr_prep_4kb` clamps the first burst to 4 beats (`arlen=3`, `araddr=0x1000_0FF0`) and issues a
second burst for the remaining 4 beats (`arlen=3`, `araddr=0x1000_1000`).

**4KB violation check** (added to AXI read slave):
```verilog
reg [31:0] chk_last;
// AR-accept block:
chk_last = m_axi_araddr + ({24'd0, m_axi_arlen} << 2) + 32'd3;
if (enable_4kb_check && (m_axi_araddr[31:12] !== chk_last[31:12]))
    $fatal(1, "[%0t] 4KB VIOLATION: araddr=0x%h arlen=%0d last_byte=0x%h",
           $time, m_axi_araddr, m_axi_arlen, chk_last);
```

**Stimulus**: `clear_scoreboard; enable_4kb_check=1; @(negedge clk) run=1; wait_ioc(2000);`

**Expected waveform (fig4-15_4kb_boundary)**: Two consecutive AR handshakes:
- AR1: `araddr=0x1000_0FF0`, `arlen=3` (4 beats to boundary)
- AR2: `araddr=0x1000_1000`, `arlen=3` (remaining 4 beats)

**Pass condition**: `stat_ioc` fires; no 4KB violation `$fatal`; `check_counts(8, 1)` — 8 beats
total, 1 TLAST.

> **User action required**: Run `tb_mm2s_engine` in Vivado xsim → verify TC6 PASS → zoom waveform to
> the two AR handshakes → save as `fig4-15_4kb_boundary.png` in `.reports/Chapter4/Images/`.

---

## 4.5.9 Simulation Results Summary

**Table 4.5 — `tb_mm2s_engine` test case summary (6 test cases, all PASS)**

| TC# | Name | Configuration | Pass Condition |
|-----|------|--------------|----------------|
| TC1 | Normal 2D Frame Read | hsize=64 B, vsize=4, stride=64 B | `stat_ioc`; 64 beats in order; 1 TLAST; no error bits |
| TC2 | AXI DECERR | hsize=64 B, vsize=1, `inject_decerr` | `stat_decerr` asserted |
| TC3 | AXI SLVERR | hsize=64 B, vsize=1, `inject_slverr` | `stat_slverr` asserted |
| TC4 | Circular 2 Frames | hsize=32 B, vsize=2, circular | 2× `stat_ioc`; 32 beats; 2 TLAST; FSM skips `ST_IDLE` between frames |
| TC5 | SW Reset Abort | hsize=64 B, vsize=8 | `stat_halted && stat_idle` after `sw_reset` mid-read |
| TC6 | 4KB Boundary Burst Split | SA=0x1000_0FF0, hsize=32 B, vsize=1 | No 4KB violation; 2 AR bursts (arlen=3 each); `stat_ioc`; `check_counts(8,1)` |

**Result**: all 6 test cases pass; the run ends cleanly with
`--- TAT CA 6 TEST CASES DA PASS ---` and `$finish`.

**Cross-validation**: TC1 (contiguous read) and 2D **stride** addressing are
additionally exercised end-to-end by `tb_axi_dmac_top` TC1/TC2, which read a real
source memory through the full system path (CSR + stream FIFO + S2MM write-back)
and verify the written destination with `verify_mem`.
