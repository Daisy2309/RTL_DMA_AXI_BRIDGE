# 4.7 Synthesis

> **⚠️ STATUS 2026-06-25 — reconcile before filling.** The numbers below are stale RTL estimates.
> Real post-route data now exists, but for the **`design_bram` loopback harness** (PS7 + SmartConnect +
> 2 BRAM controllers), NOT an OOC synth of `axi_dmac_top` alone. Two options:
> 1. **Re-run OOC synth of `axi_dmac_top`** for a clean IP-only resource figure (matches this section's
>    OOC framing) — recommended for the IP characterisation table.
> 2. Use the `design_bram` numbers and state clearly they include the test harness.
>
> Real `design_bram` figures (xc7z020, 100 MHz, Vivado 2025.1):
> | Config | LUT | FF | BRAM | DSP | WNS | Fmax | Power | DRC | Method |
> |--------|-----|----|----|----|----|----|----|----|----|
> | MAX_BURST=16 | 7455 (14.0%) | 8001 (7.5%) | 10 | 0 | +1.158 ns | ~113 MHz | ~1.4 W | 0 | 0 |
> | MAX_BURST=256 | 7546 (14.2%) | 8050 (7.6%) | 10 | 0 | +0.156 ns | ~102 MHz | 1.407 W | 0 | 0 |
>
> Critical path (both): `addr_prep_4kb` burst-length calc (`u_mm2s/cur_addr → u_prep/o_burst_len`).
> The MAX_BURST=16→256 cost analysis lives in `.reports/maxburst_optimization.md` (Ch.5 material).

---

## 4.7.1 Target Device and Tool

| Item | Value |
|------|-------|
| Device | Xilinx Zynq-7020 (`xc7z020clg484-1`) |
| Board | ZedBoard (Digilent) |
| Speed Grade | -1 (commercial) |
| Tool | Vivado Design Suite 2025.1 |
| Flow | Out-of-context synthesis: `synth_design -mode out_of_context` |
| Verilog standard | Verilog-2001 (`-verilog_version v2001`) |

**Out-of-context (OOC) synthesis** treats the `axi_dmac_top` module as a standalone black box: IO buffers are not inserted, and top-level ports are treated as unconstrained. This is the standard approach for IP packaging and allows the module to be re-synthesized later in the context of a full Zynq design.

**Synthesis script** (via Vivado Tcl):
```tcl
synth_design -top axi_dmac_top -part xc7z020clg484-1 -mode out_of_context
```

---

## 4.7.2 Resource Utilization

The DMA controller is a lightweight control plane: it contains no DSP blocks and no multipliers. The primary resource consumers are:

| Module | Resource Contribution |
|--------|----------------------|
| `mm2s_engine` | FSM state registers, address counters, burst length comparators |
| `s2mm_engine` | FSM state registers, outstanding_cnt counter, WLAST combinatorial path |
| `dmac_csr` | 14 × 32-bit registers (~448 FFs), CDC sync chains (21 FFs: 7 × 3-stage) |
| `axi_stream_fifo` | BRAM18 × 2 (inferred from 64-deep × 38-bit memory); wr_ptr/rd_ptr counters |
| `addr_prep_4kb` | MIN comparator chain (3-input, 13-bit), pipeline register |

**Table 4.7 — Post-route resource utilisation (design\_bram validation system, MAX\_BURST=256)**

> **Note**: Numbers are from the fully-routed `design_bram_wrapper` system (PS7 + AXI SmartConnect +
> DMA IP + 2× AXI BRAM controllers + 2× Block Memory Generator), **not** an OOC synthesis of
> `axi_dmac_top` alone. The DMA IP (`dma` instance) accounts for approximately 1–2% of total LUT/FF;
> the remainder belongs to the PS7 subsystem and SmartConnect. See the STATUS banner above for
> per-config comparison.

| Resource | Used | Available (xc7z020) | Utilization |
|----------|------|---------------------|-------------|
| Slice LUT (total) | 7,546 | 53,200 | 14.18% |
| LUT as Logic | 6,478 | 53,200 | 12.18% |
| LUT as Memory (LUTRAM) | 1,068 | 17,400 | 6.14% |
| Slice Register (FF) | 8,050 | 106,400 | 7.57% |
| RAMB36E1 | 10 | 140 | 7.14% |
| DSP48E1 | 0 | 220 | 0% |

**BRAM inference**: With `FIFO_DEPTH=512`, Vivado infers `RAMB36E1` primitives (not BRAM18) from
the `axi_stream_fifo` `mem[0:DEPTH-1]` array. The slot width is 38 bits (tdata=32 + tkeep=4 +
tlast=1 + user/id/dest=1). The full system uses 10× RAMB36E1 across all IP blocks (FIFO, BRAM
controllers, SmartConnect internals). The DMA FIFO alone accounts for 1× RAMB36E1 (512×38 fits in
one RAMB36 with ECC width). DSP count is 0 — the design uses no multipliers.

---

## 4.7.3 Timing Analysis

**Clock constraint** (from `constrs_1/new/axi_dmac_top.xdc`):
```tcl
create_clock -period 10.000 -name sys_clk -waveform {0.000 5.000} [get_ports clk]
```

Target: 100 MHz (10.000 ns period). The design must achieve **Worst Negative Slack (WNS) ≥ 0 ns** after synthesis (and ≥ 0 ns after place and route for implementation closure).

**Expected critical path**: The `addr_prep_4kb` module performs three cascaded comparisons:
```
bytes_to_boundary = 4096 - addr[11:0]     (13-bit subtraction)
temp1 = MIN(bytes_rem, bytes_to_boundary)  (13-bit comparator + mux)
temp2 = MIN(temp1, MAX_BURST*4)            (13-bit comparator + mux)
burst_len = temp2 >> SHIFT_AMT             (right shift)
```

This chain is 1 pipeline stage deep (registered output). The subtraction and two comparators must fit within one 10 ns clock period, which is achievable on Zynq-7020 (-1) given the comparators operate on 13-bit values.

**Table 4.8 — Post-route timing closure summary (MAX\_BURST=256, 100 MHz)**

| Metric | Value | Target | Status |
|--------|-------|--------|--------|
| Clock period | 10.000 ns | — | — |
| WNS (worst negative slack) | **+0.156 ns** | ≥ 0 ns | PASS |
| WHS (worst hold slack) | **+0.018 ns** | ≥ 0 ns | PASS |
| WPWS (pulse width slack) | **+3.750 ns** | ≥ 0 ns | PASS |
| TNS (total negative slack) | 0.000 ns | 0 ns | PASS |
| Failing endpoints | 0 | 0 | PASS |
| Fmax estimate | ~102 MHz | ≥ 100 MHz | PASS |
| Critical path | `addr_prep_4kb` comparator chain | — | — |

**Fmax estimate**: `1 / (10 ns − 0.156 ns) ≈ 101.6 MHz`. For MAX\_BURST=16 the same critical path
gives WNS=+1.158 ns → Fmax ≈ 113 MHz; the wider comparators in MAX\_BURST=256 cost ~1 ns but
still close cleanly at 100 MHz.

---

## 4.7.4 Synthesis Warnings

Expected messages from Vivado synthesis (non-critical):

### BUG-5: `clr_ioc` Optimization

```
[Synth 8-3332] Sequential element ... is unconnected (clr_ioc = 1'b0 in s2mm_engine)
```

In `s2mm_engine`, the `clr_ioc` input is tied to `1'b0` (documented as BUG-5 in CLAUDE.md — low-priority cleanup). Vivado synthesizes this as a constant and optimizes away any associated logic. This is an `INFO`-level message, not an error.

### BRAM Inference

```
[Synth 8-4616] Attempting to implement RAM 'mem_reg' in BRAM
[Synth 8-7080] RAM 'mem_reg' mapped to Block RAM at location: RAMB18E1
```

This confirms the FIFO memory is correctly inferred as BRAM18 — the intended behavior for area-efficient implementation.

### Width Mismatch (if present)

```
[Synth 8-3917] Width mismatch ... truncated
```

Any `[Synth 8-xxx]` width mismatch warnings should be investigated and resolved before tapeout. Common sources: partial register writes via byte-lane strobe, comparisons between different-width signals.

### CDC Paths

Vivado may flag CDC paths between `clk_dma` and `clk` domains in `dmac_csr`:

```
[Synth 8-6841] Potentially uninitialized register ...
```

These are addressed by the `(* ASYNC_REG *)` attributes on the synchronizer chain, which direct the placer to keep sync FFs in the same slice (minimizing routing skew). Confirm these attributes appear in the synthesis netlist.

### Recommended Post-Synthesis Check

After synthesis, run in Vivado Tcl console:
```tcl
report_utilization -hierarchical -file utilization.rpt
report_timing_summary -file timing.rpt
report_cdc -file cdc.rpt    ;# inspect CDC paths
check_syntax                ;# no Verilog errors
```

---

## 4.7.5 Achievable Data Bandwidth

> **Added 2026-06-26 (FB5 reviewer feedback).** Section added directly to `Chapter4.tex`
> (`\subsection{Achievable Data Bandwidth}`, label `subsec:bandwidth`) — synced here for reference.

At `DATA_WIDTH`=32 bits (4 B/beat) and f_clk=100 MHz, the theoretical peak per channel is 4×100 = 400 MB/s.  
With `MAX_BURST`=256 and an AW acceptance overhead of ~3 cycles per burst, the sustained practical rate is:

```
(256 × 4 B) / ((256 + 3) × 10 ns) ≈ 395 MB/s per channel
```

The design maps MM2S → HP0 and S2MM → HP1, giving two independent ~395 MB/s paths (790 MB/s total).

**Table 4.13 — Bandwidth vs. image-processing workloads**

| Workload | Required (MB/s) | Available (MB/s) | Status |
|---------|----------------|-----------------|--------|
| 1080p @ 30 fps, BGRA (4 B/px) | 249 | 395 (1 channel) | PASS |
| 1080p @ 60 fps, BGRA (4 B/px) | 498 (both channels) | 790 (HP0 + HP1) | PASS |
| 4K UHD @ 30 fps, BGRA (4 B/px) | 1997 | 790 (HP0 + HP1) | Out of scope |

**Calculation**: 1080p@30fps = 1920 × 1080 × 30 × 4 = 249 MB/s. Requires only one HP port with ample headroom.  
1080p@60fps = 498 MB/s — exceeds one port; both HP0 + HP1 used simultaneously → 790 MB/s covers it.  
4K@30fps = 1997 MB/s — beyond two 32-bit HP ports; would need wider AXI bus or multiple DMAs.

**Conclusion**: The 100 MHz DMA core with MAX_BURST=256 meets real-time Full HD requirements up to 1080p@60fps.

**Note (2026-07-07)**: the numbers above are **analytical estimates** from design
parameters + the simulation-verified burst timing; on-board measurement is future
work (per the simulation-only scope decision in `sec:scope` / Chapter 5).

---

## 4.7.6 Comparison with the Vendor DMA Cores

> **Added 2026-07-07 (benchmark descope).** New `\subsection{Comparison with the
> Vendor DMA Cores}` (label `subsec:vendor-compare`) inserted after
> `subsec:bandwidth` in `Chapter4.tex`.

- **Table 4.14 — feature comparison** vs Xilinx AXI DMA (`xilinx_pg021`) and AXI
  VDMA (`xilinx_pg020`): 2D addressing, channels, scatter-gather, circular mode,
  multi-frame buffers, interrupts, DSP usage, source availability.
- **Resource comparison is qualitative only** (vendor utilisation is
  configuration-dependent and generated per-instance by Vivado, not published as
  fixed figures): system-level totals from `utilization_report_burst256.txt`
  (7546 LUT / 8050 FF, whole design_bram system) as upper bound + `dma` instance
  ≈ 0.015 W dynamic from `power_power_1_256` hierarchy; no DSP.
- Like-for-like post-route utilisation + measured throughput vs vendor cores =
  future work (Chapter 5).
