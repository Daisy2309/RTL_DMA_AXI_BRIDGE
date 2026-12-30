# Chapter 4 Plan: Verification and Implementation

## Overview

Chapter 4 covers two major activities:

1. **Verification** — functional simulation of all RTL modules using Vivado xsim testbenches already written in `sim_1/new/`
2. **Implementation** — synthesis, place & route on ZedBoard (Zynq-7020), constraint analysis, and IP packaging

The chapter structure mirrors Chapter 3's module decomposition, but from a testing and results perspective instead of a design perspective. Each section presents: test environment setup, test cases run, waveform observations, and pass/fail summary.

---

## ⚠️ PROJECT STATUS UPDATE (2026-06-25) — read before writing

This plan was drafted before several project changes. Current verified state:

**Verification (all PASS, xsim 2025.1):**
- `tb_axi_stream_fifo` — TC1/TC2 PASS (TC2/TC3 exact-full corner: pre-existing, harmless).
- `tb_dmac_csr` — PASS (fix: drive AR on `@(negedge clk)` for combinational `arready`).
- `tb_mm2s_engine` — **EXISTS now, 5/5 PASS** (the old note "no standalone tb_mm2s" is OBSOLETE).
- `tb_s2mm_engine` — 5/5 PASS (fix: drive `run`/`sw_reset` on `@(negedge clk)`).
- `tb_axi_dmac_top` — 4/4 PASS (definitive system test; drives `run` via CSR, race-immune).
- Root cause of every unit-TB fix: posedge-driving race on edge-detected inputs, NOT an RTL bug
  (sync-reset RTL validated). See §4.1 and each section's notes.

**Design parameters changed (repo current state):**
- `MAX_BURST` 16 → **256**, `FIFO_DEPTH` 64 → **512** (`FIFO_ADDR_WIDTH` 6 → 9). The TBs now
  instantiate these values. Hard constraint discovered: **`FIFO_DEPTH > MAX_BURST`** (S2MM waits a
  full burst in FIFO before AW; 256-burst with 64-FIFO deadlocks). This optimization belongs to the
  **evaluation chapter** (real-time benchmark) — see `.reports/maxburst_optimization.md`; in Ch.4 just
  state the current parameter values + the FIFO_DEPTH>MAX_BURST rule. `tb_axi_stream_fifo` stays at
  DEPTH=64 (it is a standalone FIFO unit test).
- Tool version is **Vivado/xsim 2025.1** (the plan's "2022.x" is wrong everywhere).

**Implementation numbers now exist (replace all placeholders):**
- Real post-route reports are for the **`design_bram` loopback harness** (PS7 + SmartConnect + 2 BRAM
  controllers), NOT an OOC synthesis of `axi_dmac_top` alone. Numbers: LUT 14.0%, FF 7.5%, BRAM 10,
  DSP 0, WNS +1.158 ns, Fmax ~113 MHz, power ~1.4 W (MAX_BURST=16 baseline); and the optimized
  `_256` variant: LUT 14.2%, FF 7.6%, BRAM 10, WNS +0.156 ns, Fmax ~102 MHz, power ~1.4 W. DRC 0,
  methodology 0 for both. **DECISION NEEDED:** report IP-only OOC numbers (re-run OOC synth of
  `axi_dmac_top`) for a clean IP resource figure, OR use the `design_bram` harness numbers and say so
  explicitly. §4.7/§4.8 are written assuming OOC — reconcile before filling.

**File numbering:** actual files are 05=`tb_mm2s_engine`, 06=`tb_top`, 07=`synthesis`,
08=`implementation`. The "Section-by-Section" headings below have been corrected to match.

---

## Directory Structure `.reports/Chapter4/`

```
.reports/Chapter4/
├── ch4_plan.md                   ← This file
├── ch4_00_outline.md             ← Chapter outline + figure/table list
├── ch4_01_sim_environment.md     ← Simulation environment: Vivado xsim, clock setup, DUT instantiation
├── ch4_02_tb_fifo.md             ← tb_axi_stream_fifo: 7 test cases
├── ch4_03_tb_dmac_csr.md         ← tb_dmac_csr: 5 test cases (IOC, W1C, SLVERR, LENERR, HW lock)
├── ch4_04_tb_s2mm_engine.md      ← tb_s2mm_engine: 5 TC (normal, early-TLAST, DECERR, circular, sw_reset) — 5/5 PASS
├── ch4_05_tb_mm2s_engine.md      ← tb_mm2s_engine: 5 TC (normal, DECERR, SLVERR, circular, sw_reset) — 5/5 PASS
├── ch4_06_tb_top.md              ← tb_axi_dmac_top: 4 integration TC (basic, stride, single-line, reset) — 4/4 PASS
├── ch4_07_synthesis.md           ← Synthesis results: resource utilization, timing, warnings
├── ch4_08_implementation.md      ← P&R results, IO constraints, DCP checkpoint, IP packaging
└── Images/
    ├── README.md
    └── (waveform screenshots, utilization tables, timing reports)
```

---

## Section-by-Section Content Plan

### `ch4_00_outline.md`

- Full chapter table of contents (4.1–4.7)
- Figure list: waveform captures per test case (1–2 per TB), utilization chart, timing summary
- Table list: test summary table per TB, resource utilization table, timing closure table

---

### `ch4_01_sim_environment.md` — Simulation Setup

| Item | Detail |
|------|--------|
| Simulator | Vivado xsim (bundled with Vivado 2022.x) |
| Invoke method | Vivado GUI → Simulation → Run Simulation; or `vivado -mode batch -source tcl/<script>.tcl` |
| Clock period | `CLK_PERIOD = 10 ns` (100 MHz) for all TBs; `tb_dmac_csr` adds `CLK_DMA_PERIOD = 7 ns` for CDC test |
| Reset | Active-low async `rst_n`, deasserted after 20 cycles |
| AXI-Lite tasks | `axi_lite_write` / `axi_lite_read` declared in each TB, drive AW+W simultaneously |
| IRQ wait | `wait_irq` task with cycle timeout → `$fatal` if not received |
| Memory model | Associative array (`mem[addr] = data`) in TB, indexed by 32-bit address |
| Slave model | Behavioral AXI4-Full slave that accepts INCR bursts, checks 4KB boundary compliance |
| Verification task | `verify_mem(base, expected_base, count)` — word-by-word comparison |

**Figures**: TB architecture diagram (DUT + BFM connections), clock/reset waveform

---

### `ch4_02_tb_fifo.md` — `axi_stream_fifo` Testbench

**Source**: `sim_1/new/tb_axi_stream_fifo.v` (414 lines)

| TC# | Name | Stimulus | Expected | Key Check |
|-----|------|----------|----------|-----------|
| TC1 | Basic Push/Pop | Push 1 beat, pop 1 beat | Data match | `m_axis_tdata == push_data` |
| TC2 | Fill to Capacity | Push 64 beats (DEPTH=64) | `fifo_full` asserted | occupancy == DEPTH |
| TC3 | Drain to Empty | Pop all after TC2 | `fifo_empty` asserted | occupancy == 0 |
| TC4 | TLAST Propagation | Push 3 packets with TLAST | `m_axis_tlast` on last beat of each | packet_count == 3 |
| TC5 | Back-pressure | Set `m_axis_tready=0` mid-stream | Data held, no loss | fifo does not drop beats |
| TC6 | Flush Test | Fill then flush pointer reset | FIFO empty | Empty after flush |
| TC7 | Overflow Detection | Push 65 beats (DEPTH+1) | `sticky_overflow` set | overflow flag latched |

**Pass criterion**: `$display("=== All testcases passed ===")` reached; `sticky_overflow/underflow` reported.

**Figures**: TC4 waveform (TLAST propagation), TC5 waveform (backpressure stall)

---

### `ch4_03_tb_dmac_csr.md` — `dmac_csr` Testbench

**Source**: `sim_1/new/tb_dmac_csr.v` (422 lines)

| TC# | Name | Stimulus | Expected |
|-----|------|----------|----------|
| TC1 | Config MM2S | Write SA/HSIZE/VSIZE/STRIDE via AXI-Lite | Read back matches |
| TC2 | MM2S IOC Interrupt | Assert `stat_ioc_mm2s` pulse via CDC path | `MM2S_DMASR[12]` set, `irq` asserted |
| TC3 | W1C Clear | CPU writes `0x1000` to `MM2S_DMASR` (bit 12 = 1) | `MM2S_DMASR[12]` = 0, `irq` deasserted |
| TC4 | S2MM Error Interrupts | Assert `stat_decerr` → W1C; assert `stat_lenerr` → W1C | DECERR and LENERR bits set/cleared correctly |
| TC5 | Hardware Security Lock | Write SA while engine halted=0 | BRESP = `2'b10` (SLVERR); register unchanged |

**Notes**:
- TB uses dual-clock: `clk` (100 MHz) for CSR, `clk_dma` (142 MHz) for CDC toggle FF
- CDC latency: 3 sync stages × 10 ns = ~30 ns minimum before pulse appears in clk domain
- `CLK_DMA_PERIOD = 7 ns` exercises non-integer ratio (actual silicon scenario)

**Figures**: TC2 waveform (toggle FF → sync chain → IOC bit), TC5 waveform (SLVERR on B channel)

---

### `ch4_04_tb_s2mm_engine.md` — `s2mm_engine` Testbench

**Source**: `sim_1/new/tb_s2mm_engine.v` (472 lines)

| TC# | Name | Stimulus | Expected |
|-----|------|----------|----------|
| TC1 | Normal 2D Frame Transfer | Send `HSIZE×VSIZE` beats via S_AXIS | `stat_ioc` asserted; no error bits; memory contents correct |
| TC2 | Early TLAST → LENERR | `send_early_tlast`: TLAST before expected beat count | `stat_lenerr` asserted within timeout |
| TC3 | AXI Write Error → DECERR | Slave model returns `bresp=2'b11` on B channel | `stat_decerr` asserted |
| TC4 | Circular Mode (2 frames) | `CIRCULAR_EN=1`; send 2 frames back-to-back | `stat_ioc` pulses twice; engine stays in `ST_PREP_ADDR` between frames |
| TC5 | Software Reset Mid-Transfer | Assert `DMACR[2]` mid-burst | Engine returns to `ST_IDLE`; HALTED bit set; clean abort |

**FSM states observed** (from waveform):
- `ST_IDLE(0)` → `ST_PREP_ADDR(1)` → `ST_WAIT_FIFO(2)` → `ST_ISSUE_ADDR(3)` → `ST_WRITE_DATA(4)` → `ST_CHECK_LINE(6)` → `ST_UPDATE_LINE(7)` → `ST_IDLE(0)` (normal)
- TC2 path adds early exit via `stat_lenerr`
- TC4 path: `ST_UPDATE_LINE` → `ST_PREP_ADDR` (circular skip of `ST_IDLE`)

**Figures**: TC1 FSM state trace waveform, TC4 circular mode waveform (two consecutive `stat_ioc` pulses)

---

### `ch4_05_tb_mm2s_engine.md` — `mm2s_engine` Testbench

**Source**: `sim_1/new/tb_mm2s_engine.v` (532 lines) — 5/5 PASS. Counter-based AXI read slave +
stream sink/scoreboard; drives `run`/`sw_reset` on `@(negedge clk)`. 5 TC: normal 2D read, AXI
DECERR, AXI SLVERR, circular 2-frame, sw_reset abort. (Section content already drafted in
`ch4_05_tb_mm2s_engine.md`.)

---

### `ch4_06_tb_top.md` — Integration Testbench `axi_dmac_top`

**Source**: `sim_1/new/tb_axi_dmac_top.v` (808 lines)

| TC# | Name | What is verified |
|-----|------|-----------------|
| TC1 | MM2S Basic Transfer | Full MM2S pipeline: CPU config → AR → R → FIFO → M_AXIS; 16-word verify |
| TC2 | MM2S Stride Access | 2D read with stride≠HSIZE; memory layout verified line-by-line |
| TC3 | S2MM Transfer | Full S2MM pipeline: S_AXIS → FIFO → AW → W → B; destination memory verified |
| TC4 | Reset & Restart | Halt mid-transfer via DMACR[2]; `sw_reset_dma`; clean restart; result correct |

**Integration checks**:
- `irq` signal at top level = `mm2s_irq_out | s2mm_irq_out`
- CSR `MM2S_DMASR[1]=IDLE` set after frame complete
- `wait_irq(5000)` timeout guard on all IRQ waits
- `verify_mem` task does word-by-word comparison of AXI slave memory model

**Figures**: TC1 end-to-end waveform (from `axi_lite_write DMACR` to `irq` assertion), TC2 stride access address trace

---

### `ch4_07_synthesis.md` — Synthesis Results

**Target**: Xilinx Zynq-7020 (ZedBoard), `xc7z020clg484-1`, speed grade -1

**Tool**: Vivado 2025.1.

> ⚠️ **The old RTL-estimate numbers below (LUT ~350, BRAM 2) are OBSOLETE.** Real numbers exist but
> are for the **`design_bram` loopback harness** (whole BD incl PS7 + SmartConnect + 2 BRAM ctrl),
> not an OOC synth of `axi_dmac_top` alone. Decide which to report (see STATUS UPDATE at top). Real
> `design_bram` figures: LUT 14.0% (16) / 14.2% (256), FF 7.5/7.6%, BRAM 10, DSP 0.

| Resource | OLD estimate (obsolete) | Real (design_bram, MAX_BURST=256) |
|----------|-------------------------|-----------------------------------|
| LUT | ~350 | 7546 (14.18%) |
| FF | ~280 | 8050 (7.57%) |
| BRAM 18K | 2 | 10 tiles (RAMB36) |
| DSP | 0 | 0 |

**Timing** (100 MHz target, period = 10.000 ns):
- Worst Negative Slack (WNS): target > 0 ns
- Critical path: expected through `addr_prep_4kb` MIN comparator chain
- Clock constraint: `create_clock -period 10.000 [get_ports clk]` (from `axi_dmac_top.xdc`)

**Synthesis warnings to document**:
- `BUG-5`: `clr_ioc` in `s2mm_engine` tied to `1'b0` — synthesis optimizes it out (INFO, not ERROR)
- BRAM inference messages for `axi_stream_fifo`
- Any `[Synth 8-xxx]` width mismatch warnings

**Figures**: Utilization chart (bar graph), Timing summary screenshot from Vivado

---

### `ch4_08_implementation.md` — Implementation and IP Packaging

#### 4.8.1 Implementation (Place & Route)

**Constraints file**: `constrs_1/new/axi_dmac_top.xdc`

| Constraint | Value | Purpose |
|------------|-------|---------|
| `clk` pin | `Y9` (LVCMOS33) | 100 MHz system clock input |
| `rst_n` pin | `T18` (LVCMOS33) | BTN0 push button, active-low reset |
| `irq` pin | `T22` (LVCMOS33) | LED0 — visual IRQ indicator |
| `create_clock` | 10.000 ns period | Timing constraint for all paths |

**P&R target**: ZedBoard (Digilent), `xc7z020clg484-1`

**Post-implementation checks**:
- Timing closure (no negative slack after route)
- Power estimate from Vivado (expected < 1W for IP core alone)
- DRC checks pass (no critical DRC violations)

#### 4.7.2 IP Packaging

**IP repo path**: `../ip_repo/axi_dmac_top_1.0/`

**Packaging steps** (via `tcl/package_axi_dmac_ip.tcl`):
1. `create_project` temporary packaging project
2. `ipx::package_project` with 5 AXI interfaces inferred:

| Interface Name | Type | Direction |
|----------------|------|-----------|
| `S_AXI_LITE` | AXI4-Lite | Slave |
| `M_AXI_MM2S` | AXI4-Full | Master |
| `M_AXI_S2MM` | AXI4-Full | Master |
| `M_AXIS_MM2S` | AXI4-Stream | Master |
| `S_AXIS_S2MM` | AXI4-Stream | Slave |

3. 4 exposed IP parameters: `ADDR_WIDTH`, `DATA_WIDTH`, `FIFO_DEPTH`, `MAX_BURST`
4. GUI TCL generated: `ip_repo/axi_dmac_top_1.0/xgui/axi_dmac_top_v1_0.tcl`
5. `ipx::save_core` → creates `component.xml`

**Known issue**: Current `.dcp` in `utils_1/imports/synth_1/axi_dmac_top.dcp` is stale (pre-circular-mode). After re-synthesis, replace it with the new checkpoint before IP packaging.

**Figures**: Vivado IP Integrator block diagram showing packaged IP connected to Zynq PS, IP parameter dialog screenshot

---

## Figure List (Chapter 4)

| Figure | Description | Source |
|--------|-------------|--------|
| Fig 4.1 | Simulation testbench architecture (DUT + BFMs) | draw.io |
| Fig 4.2 | TB FIFO — TC4 waveform (TLAST propagation) | xsim screenshot |
| Fig 4.3 | TB FIFO — TC5 waveform (backpressure) | xsim screenshot |
| Fig 4.4 | TB CSR — TC2 waveform (CDC toggle → IOC bit) | xsim screenshot |
| Fig 4.5 | TB CSR — TC5 waveform (SLVERR on B channel) | xsim screenshot |
| Fig 4.6 | TB S2MM — TC1 FSM state trace | xsim screenshot |
| Fig 4.7 | TB S2MM — TC4 circular mode (dual stat_ioc) | xsim screenshot |
| Fig 4.8 | TB Top — TC1 end-to-end (config→irq) | xsim screenshot |
| Fig 4.9 | TB Top — TC2 stride address pattern | xsim screenshot |
| Fig 4.10 | Resource utilization bar chart | Vivado / draw.io |
| Fig 4.11 | Timing summary (WNS/WHS) | Vivado screenshot |
| Fig 4.12 | IP Integrator block diagram (packaged IP + Zynq PS) | Vivado screenshot |

---

## Table List (Chapter 4)

| Table | Description |
|-------|-------------|
| Table 4.1 | Simulation environment parameters |
| Table 4.2 | `tb_axi_stream_fifo` test summary (TC1–TC7) |
| Table 4.3 | `tb_dmac_csr` test summary (TC1–TC5) |
| Table 4.4 | `tb_s2mm_engine` test summary (TC1–TC5) |
| Table 4.5 | `tb_axi_dmac_top` integration test summary (TC1–TC4) |
| Table 4.6 | Synthesis resource utilization |
| Table 4.7 | Timing closure summary |
| Table 4.8 | AXI interface list for IP packaging |

---

## Writing Order (Recommended)

1. `ch4_00_outline.md` — chapter skeleton, figure/table placeholders
2. `ch4_01_sim_environment.md` — common setup shared by all TBs
3. `ch4_02_tb_fifo.md` — simplest TB, establish the section template
4. `ch4_03_tb_dmac_csr.md` — includes CDC discussion (links back to Chapter 3 §3.4)
5. `ch4_04_tb_s2mm_engine.md` — most complex unit TB (5 TCs, FSM trace)
6. `ch4_05_tb_mm2s_engine.md` — MM2S unit TB (5 TCs, counter slave + scoreboard) — already drafted
7. `ch4_06_tb_top.md` — integration TB, references all modules
8. `ch4_07_synthesis.md` — fill from the real Vivado reports (reconcile OOC vs design_bram first)
9. `ch4_08_implementation.md` — fill from P&R + IP packaging (note re-package needed after RTL change)

---

## Cross-References to Chapter 3

| Chapter 4 Section | References |
|-------------------|-----------|
| 4.2 (CSR TB) | §3.4 register map, §3.4 CDC synchronizer |
| 4.3 (S2MM TB) | §3.6 S2MM FSM, §3.6 outstanding burst tracking |
| 4.4 (Top TB) | §3.3 system architecture, §3.9 IRQ flow |
| 4.5 (Synthesis) | §3.7 addr_prep_4kb critical path, §3.8 FIFO BRAM |
| 4.6 (Implementation) | §3.3 design parameters, §3.1 AXI4-Full spec |

---

## Notes

- All testbenches are in `sim_1/new/`; no Makefile — run via Vivado GUI or batch TCL
- TB display messages are in Vietnamese (preserve; do not translate in `.md` files — quote directly)
- `tb_dmac_csr.v` uses `CLK_DMA_PERIOD = 7 ns` dual-clock to test CDC path — note this in §4.3
- `tb_mm2s_engine.v` **now exists as a standalone unit TB (5/5 PASS)** with a counter-based AXI read
  slave + stream scoreboard; §4.5 documents it. MM2S is additionally covered end-to-end by
  `tb_axi_dmac_top` TC1/TC2 (real source memory + `verify_mem`).
- Waveform screenshots should be captured from Vivado xsim at the end of simulation (use "Zoom Fit" on the signal of interest before screenshotting)
