# 4.4 Verification of `s2mm_engine`

**Source file**: `sim_1/new/tb_s2mm_engine.v` (478 lines)  
**DUT**: `sources_1/new/s2mm_engine.v`  
**Status (xsim 2025.1)**: **6/6 PASS**. Fix applied: drive `run`/`sw_reset` on `@(negedge clk)` (the
engine triggers on `run && !run_d`; posedge driving drops the edge → FSM stuck in `ST_IDLE`). Params
now `MAX_BURST=256` / `FIFO_DEPTH=512`. TC1 split into TC1a (always-ready W channel, deterministic
timing) and TC1b (random W back-pressure, stress test) — see §4.4.3. Relevant to §4.4: the engine's
`ST_WAIT_FIFO` waits for a full burst in the FIFO before issuing AW
(`fifo_occupancy >= burst_len+1`), which is why `FIFO_DEPTH` must exceed `MAX_BURST`.

---

## 4.4.1 Testbench Overview

`tb_s2mm_engine` tests the S2MM DMA engine directly, without the CSR or top-level wrapper. The testbench provides:
- Direct register inputs: `run`, `sw_reset`, `cfg_circular`, `cfg_sa`, `cfg_hsize`, `cfg_vsize`, `cfg_stride`
- An AXI4 write slave BFM (AW/W/B channels)
- A stream source driving `s_axis_tdata/tvalid/tlast`
- Status output monitoring: `stat_ioc`, `stat_lenerr`, `stat_decerr`, `stat_halted`, `stat_idle`

DUT instantiation:

<!-- STATUS 2026-06-26: MAX_BURST=256, FIFO_DEPTH=512, FIFO_ADDR_WIDTH=9 (was 16/64 — now corrected). -->
```verilog
s2mm_engine #(
    .ADDR_WIDTH      (32),
    .DATA_WIDTH      (32),
    .MAX_BURST       (256),
    .FIFO_DEPTH      (512),
    .FIFO_ADDR_WIDTH (9),
    .MAX_OUTSTANDING (4)
) DUT ( ... );
```

All status signals are one-cycle pulses from the DUT per design convention; the testbench wait tasks use `for`-loop + `disable` to detect them without blocking on a bare `while`.

---

## 4.4.2 AXI4 Write Slave BFM

The testbench models an AXI4 DDR slave with three independent behavioral blocks:

### AW Channel — 3-Cycle Delay

```verilog
always @(posedge clk or negedge rst_n) begin
    if (m_axi_awvalid && !m_axi_awready) begin
        if (aw_delay == 2'd2) begin
            m_axi_awready <= 1'b1;  // accept after 3-cycle delay
            aw_delay      <= 2'd0;
        end else
            aw_delay <= aw_delay + 2'd1;
    end else
        m_axi_awready <= 1'b0;
end
```

This models a DDR controller with a fixed 3-cycle AW acceptance latency.

### W Channel — Selectable Back-pressure Mode

```verilog
reg tb_wready_mode;  // 0 = always-ready (deterministic), 1 = random back-pressure
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) m_axi_wready <= 1'b0;
    else        m_axi_wready <= tb_wready_mode ? ($random & 1) : 1'b1;
end
```

`tb_wready_mode=0` (TC1a): `wready` is always 1 — deterministic timing, makes the IOC latency
predictable (≈ frame beats + AW overhead cycles). `tb_wready_mode=1` (TC1b): `$random & 1`
generates independent 0/1 values each clock edge, creating random stalls that stress-test the
engine's burst write pipeline and `outstanding_cnt` logic.

### B Channel — 4-Cycle Delay + DECERR Injection

```verilog
if (pending_b > 0 && !m_axi_bvalid) begin
    if (b_delay == 3'd3) begin
        m_axi_bvalid <= 1'b1;
        m_axi_bresp  <= inject_decerr ? 2'b11 : 2'b00;  // DECERR or OKAY
    end
end
```

`inject_decerr` is a testbench `reg` driven by the initial block. When set, every B response returns `2'b11` (DECERR), triggering `stat_decerr` in the engine.

---

## 4.4.3 Test Cases 1a and 1b — Normal 2D Frame Transfer

TC1 is split into two sub-cases to separately verify deterministic and stress behavior of the W channel.

### TC1a — Always-Ready W Channel (Deterministic)

**Objective**: Verify complete 2D DMA transfer with `wready=1` throughout; establishes the baseline IOC latency and FSM trace.

**Configuration**:
```
tb_wready_mode = 0    // W channel always accepts
cfg_sa    = 0x1000_0000
cfg_hsize = 64 bytes  (16 beats/line)
cfg_vsize = 4 lines
cfg_stride= 128 bytes
Total     = 64 × 4 = 256 bytes = 64 beats (4 lines × 1 burst of 16 beats each)
           With MAX_BURST=256, each 16-beat line fits in a single AW burst.
```

**Stimulus**:
```verilog
tb_wready_mode = 0;
run = 1'b1;
send_frame(16'd64, 16'd4);   // 64 beats total, TLAST on beat 63
wait_ioc(500);               // tight timeout — wready=1 so timing is deterministic
```

**Expected behavior**:
1. Engine: `ST_IDLE` → `ST_PREP_ADDR` (run rising edge detected)
2. `addr_prep_4kb` computes burst length (16 beats)
3. `ST_WAIT_FIFO`: waits until FIFO occupancy ≥ 16 beats
4. `ST_ISSUE_ADDR`: asserts `m_axi_awvalid`; slave accepts after 3-cycle delay
5. `ST_WRITE_DATA`: drains 16 beats; `m_axi_wlast` on beat 16; `wready=1` → no stall
6. `ST_CHECK_LINE` → `ST_UPDATE_LINE` → `ST_PREP_ADDR` (3 more lines)
7. After last line: `stat_ioc = 1` (one-cycle pulse), engine → `ST_IDLE`

### TC1b — Random W Back-pressure (Stress)

**Objective**: Verify correctness under random write stalls; exercises the `outstanding_cnt` logic and back-pressure path through the FIFO.

**Configuration**: Same geometry as TC1a. `tb_wready_mode = 1`.

**Stimulus**:
```verilog
do_sw_reset;
tb_wready_mode = 1;
run = 1'b1;
send_frame(16'd64, 16'd4);
wait_ioc(3000);   // wider timeout — random stalls make duration non-deterministic
```

**Error check** (both TC1a and TC1b):
```verilog
if (stat_decerr || stat_slverr || stat_lenerr)
    $fatal(1, "[%0t] TC1 FAIL: unexpected error bit", $time);
```

---

## 4.4.4 Test Case 2 — Early TLAST → `stat_lenerr`

**Objective**: Verify that TLAST arriving earlier than the expected total byte count triggers `stat_lenerr`.

**Configuration**:
```
cfg_hsize = 32 bytes (8 beats/line)
cfg_vsize = 4 lines
Total expected = 32 × 4 = 128 bytes = 32 beats
```

**Stimulus**: Send only 8 beats (1 line worth) with TLAST on beat 7:
```verilog
run = 1'b1;
send_early_tlast(8);    // 8 beats, TLAST on beat index 7
wait_lenerr(2000);
```

**Why 8 beats**: 8 beats = exactly 32 bytes = 1 burst worth of data. The engine proceeds from `ST_WAIT_FIFO` (waits for ≥8 beats) to `ST_ISSUE_ADDR` → `ST_WRITE_DATA`. During `ST_WRITE_DATA`, it detects `s_axis_tlast` while the frame is not complete → asserts `stat_lenerr`.

**Pass assertion**:
```verilog
$display("[%0t] [PASS] TC2: stat_lenerr nhan duoc (Early TLAST).", $time);
```

**Design note** (from CLAUDE.md §S2MM): `stat_lenerr` detects: `fifo_rd_last & !(lines_rem == 0 && line_bytes_rem <= BYTES_PER_BEAT)` — i.e., TLAST arrived but the frame geometry says we're not done.

---

## 4.4.5 Test Case 3 — AXI Write Error → `stat_decerr`

**Objective**: Verify engine detects DECERR on the AXI B channel and sets `stat_decerr`.

**Configuration**:
```
cfg_sa    = 0x2000_0000
cfg_hsize = 64 bytes (16 beats = 1 burst)
cfg_vsize = 1 line
inject_decerr = 1'b1   // B slave returns 2'b11 on all B responses
```

**Stimulus**:
```verilog
run = 1'b1;
send_frame(16'd64, 16'd1);   // 16 beats
wait_decerr(2000);
```

After the single burst: `m_axi_bresp = 2'b11` → engine detects `bresp == DECERR` → `stat_decerr = 1` (one-cycle pulse).

**Cleanup**: `inject_decerr = 1'b0; do_sw_reset;` before next TC.

---

## 4.4.6 Test Case 4 — Circular Auto-restart (2 Frames)

**Objective**: Verify circular mode: engine reloads frame geometry automatically after each frame completion, without CPU intervention.

**Configuration**:
```
cfg_sa       = 0x1000_0000
cfg_hsize    = 32 bytes (8 beats/line)
cfg_vsize    = 2 lines
cfg_stride   = 64 bytes
cfg_circular = 1'b1
Total/frame  = 32 × 2 = 64 bytes = 16 beats (2 lines × 1 burst of 8 beats each)
              With MAX_BURST=256, each 8-beat line is a single AW burst.
```

**Stimulus**:
```verilog
run = 1'b1;
send_frame(16'd32, 16'd2);  // Frame 1
wait_ioc(2000);              // stat_ioc pulse #1
// engine immediately re-enters ST_PREP_ADDR (circular mode)
send_frame(16'd32, 16'd2);  // Frame 2
wait_ioc(2000);              // stat_ioc pulse #2
cfg_circular = 1'b0;
run = 1'b0;
do_sw_reset;
```

**Expected FSM trace** (Fig 4.7):
- Frame 1: `ST_IDLE` → `ST_PREP_ADDR` → `ST_WAIT_FIFO` → `ST_ISSUE_ADDR` → `ST_WRITE_DATA` → `ST_CHECK_LINE` → `ST_UPDATE_LINE` → `ST_PREP_ADDR` (no `ST_IDLE` — circular skip)
- `stat_ioc` pulses after frame 1
- Frame 2: identical FSM trace
- `stat_ioc` pulses again after frame 2

**Key waveform** (Fig 4.7): Two consecutive `stat_ioc` pulses; FSM state never reaches `ST_IDLE` between frames; `cfg_sa` reloaded at `ST_UPDATE_LINE` exit.

---

## 4.4.7 Test Case 5 — Software Reset Mid-Transfer

**Objective**: Verify that asserting `sw_reset` aborts a transfer cleanly: engine halts immediately, FIFO flushes, and `stat_halted` asserts.

**Configuration**:
```
cfg_sa    = 0x3000_0000
cfg_hsize = 64 bytes (16 beats/line)
cfg_vsize = 8 lines
cfg_stride= 128 bytes
```

**Stimulus**:
```verilog
run = 1'b1;
// Load only 10 beats (engine in ST_WAIT_FIFO, waiting for ≥16)
for (j = 0; j < 10; j = j + 1) begin
    s_axis_tvalid = 1'b1;
    s_axis_tdata  = j + 1;
    s_axis_tlast  = 1'b0;
    @(posedge clk);
    while (!s_axis_tready) @(posedge clk);
end
s_axis_tvalid = 1'b0;

run = 1'b0;       // de-assert run first
do_sw_reset;      // sw_reset=1 for 1 cycle → engine aborts immediately
```

The `do_sw_reset` task:
```verilog
task do_sw_reset;
    sw_reset = 1'b1;
    @(posedge clk);
    sw_reset = 1'b0;
    wait_halted(20);   // verify both stat_halted AND stat_idle within 20 cycles
endtask
```

**Expected behavior**:
- Engine exits `ST_WAIT_FIFO` unconditionally when `sw_reset=1`
- FIFO flushes its 10 partial beats
- `stat_halted = 1`, `stat_idle = 1` within 20 cycles of `sw_reset` de-assertion

---

## 4.4.8 FSM State Trace Analysis

**Table: S2MM FSM states observed across all TCs**

| State | Encoding | Observed In |
|-------|----------|-------------|
| `ST_IDLE` | 0 | TC1 start/end, TC2 end (after sw_reset), TC3–TC5 |
| `ST_PREP_ADDR` | 1 | All TCs — burst setup with addr_prep_4kb |
| `ST_WAIT_FIFO` | 2 | All TCs — waits for FIFO ≥ required beats |
| `ST_ISSUE_ADDR` | 3 | All TCs — AW channel handshake |
| `ST_WRITE_DATA` | 4 | All TCs — W channel data drain |
| `ST_WAIT_B` | 5 | Not triggered in unit TB (MAX_OUTSTANDING=4 not reached) |
| `ST_CHECK_LINE` | 6 | All TCs with vsize>1 |
| `ST_UPDATE_LINE` | 7 | All TCs with vsize>1; circular re-enter vs idle exit |

**Key waveform** (Fig 4.6 — TC1 normal transfer): Shows FSM state register cycling through 0→1→2→3→4→6→7→1→... over 4 lines; `m_axi_awvalid` asserts in state 3; `m_axi_wlast` asserts in state 4 on beat 15; `stat_ioc` pulses at end of line 4.

---

## 4.4.9 Simulation Results Summary

The testbench ends with:

```
[<time>] --- TAT CA 6 TEST CASES DA PASS ---
```

**Table 4.4 — `tb_s2mm_engine` test case summary (6 test cases, all PASS)**

| TC# | Name | Configuration | Key Stimulus | Pass Condition |
|-----|------|--------------|-------------|---------------|
| TC1a | Normal 2D Frame (wready=1) | hsize=64B, vsize=4, stride=128B, `tb_wready_mode=0` | `send_frame(64,4)` | `stat_ioc` within 500 cycles; no error bits |
| TC1b | Normal 2D Frame (random wready) | Same geometry, `tb_wready_mode=1` | `send_frame(64,4)` | `stat_ioc` within 3000 cycles; no error bits |
| TC2 | Early TLAST → `stat_lenerr` | hsize=32B, vsize=4 | `send_early_tlast(8)` | `stat_lenerr` within 2000 cycles |
| TC3 | AXI DECERR → `stat_decerr` | hsize=64B, vsize=1, `inject_decerr=1` | `send_frame(64,1)` | `stat_decerr` within 2000 cycles |
| TC4 | Circular Auto-restart (2 frames) | hsize=32B, vsize=2, circular=1 | `send_frame` × 2 | Two `stat_ioc` pulses; FSM skips `ST_IDLE` |
| TC5 | SW Reset Mid-Transfer | hsize=64B, vsize=8 | 10 beats + `do_sw_reset` | `stat_halted=1` + `stat_idle=1` within 20 cycles |

All 6 test cases **PASS** (verified in xsim 2025.1, 2026-06-26).

**Pre-existing testbench fix.** `run` and `sw_reset` were originally driven on
`@(posedge clk)`. The engine starts on the rising edge `run && !run_d`; changing
`run` at the same posedge the engine samples it races in the delta cycle and
drops the edge, leaving the FSM stuck in `ST_IDLE` (every `stat_*` times out).
Fixed by driving `run`/`sw_reset` on `@(negedge clk)` so they are stable before
the posedge (same fix as `tb_mm2s_engine`; see §4.5.1). The S2MM engine RTL —
including its 2026-06-24 conversion to synchronous reset — is unchanged and
correct.
