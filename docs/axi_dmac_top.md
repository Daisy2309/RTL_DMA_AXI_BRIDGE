# axi_dmac_top — Sub-Module Specification

**File**: `sources_1/new/axi_dmac_top.v`  
**Last updated**: 2026-06-21

---

## 1. Introduction

`axi_dmac_top` is the **top-level integration module** of the AXI DMA Bridge IP. It does not contain any data-processing logic of its own — its sole responsibilities are:

1. Exposing a unified port interface to the outside world (Vivado block design / PS)
2. Instantiating all three functional sub-modules (`dmac_csr`, `mm2s_engine`, `s2mm_engine`)
3. Routing every inter-module wire
4. Combining the two channel interrupts into a single `irq` output

This is the module that gets packaged as a Vivado custom IP (`axi_dmac_top_1.0`) and dropped into the block design. The Vivado IP packager infers exactly **five AXI interfaces** from the port naming conventions:

| Interface name | Type | Port prefix |
|---------------|------|-------------|
| S_AXI_LITE | AXI4-Lite slave | `s_axil_` |
| M_AXI_MM2S | AXI4 read master | `m_axi_mm2s_` |
| M_AXI_S2MM | AXI4 write master | `m_axi_s2mm_` |
| M_AXIS_MM2S | AXI4-Stream master | `m_axis_mm2s_` |
| S_AXIS_S2MM | AXI4-Stream slave | `s_axis_s2mm_` |

---

## 2. Parameters

| Parameter | Default | Constraint | Description |
|-----------|---------|------------|-------------|
| `ADDR_WIDTH` | 32 | ≤ 32 (AXI-Lite port is 32-bit) | AXI memory address bus width |
| `DATA_WIDTH` | 32 | 32 or 64 | AXI data bus width in bits |
| `MAX_BURST` | 256 | 1–256 | Maximum burst length in beats passed to both engines |
| `FIFO_DEPTH` | 512 | Power-of-2 | Internal FIFO depth passed to both engines |
| `FIFO_ADDR_WIDTH` | 9 | log2(FIFO_DEPTH) | FIFO pointer width; must equal `$clog2(FIFO_DEPTH)` |

All five parameters propagate **unchanged** to `mm2s_engine`, `s2mm_engine`, and from those engines down to their `addr_prep_4kb` and `axi_stream_fifo` instances. Changing any parameter here changes the behaviour of every sub-module simultaneously.

---

## 3. Port Interface

### 3.1 Global Clocking

```
clk   — single system clock for all sub-modules
rst_n — active-low reset (from proc_sys_reset, clk-synchronized), fans out to all
        sub-modules. Used with MIXED style: synchronous reset in the BRAM-control
        cone (mm2s_engine, s2mm_engine, FIFO pointers — DRC REQP-1839), async reset
        elsewhere (dmac_csr, addr_prep_4kb, FIFO status). See CLAUDE.md.
```

There is **one clock domain only**. The `clk_dma` port of `dmac_csr` is tied to `clk`:

```verilog
.clk_dma(clk),  // Single-clock design: cfg/datapath share one clock domain
```

This means the seven `dmac_pulse_cdc` instances inside `dmac_csr` add 2 cycles of latency to each `stat_*` signal but do not cross a true clock boundary.

### 3.2 AXI4-Lite Slave (S_AXI_LITE)

16 ports (AW/W/B/AR/R channels). Passed verbatim to `dmac_csr`. The CPU/PS uses this interface to:
- Configure source/destination addresses and frame geometry
- Start/stop DMA transfers
- Read status and clear interrupts

### 3.3 MM2S AXI4 Read Master (M_AXI_MM2S)

Read-only AXI4 master. Only AR and R channels are present — no AW/W/B. Driven by `mm2s_engine`. Connects to the memory interconnect to fetch image data from DDR.

### 3.4 MM2S AXI4-Stream Output (M_AXIS_MM2S)

Output stream from the MM2S FIFO to the downstream video pipeline (e.g., AXI-S to Video converter, ISP, DNN accelerator). `m_axis_mm2s_tlast` marks the last beat of an entire frame.

### 3.5 S2MM AXI4-Stream Input (S_AXIS_S2MM)

Input stream from the upstream video/processing pipeline. Data is buffered in the S2MM FIFO and written to DDR.

### 3.6 S2MM AXI4 Write Master (M_AXI_S2MM)

Write-only AXI4 master. AW/W/B channels. Driven by `s2mm_engine`. Connects to DDR memory controller.

### 3.7 Interrupt Output

```verilog
assign irq = mm2s_irq_out | s2mm_irq_out;
```

A single active-high level interrupt. Goes high when any enabled interrupt condition (IOC or error) is asserted on either channel. The CPU must read DMASR on both channels to determine the source.

---

## 4. Internal Wiring

The following table maps each internal wire to its source and destination:

| Signal | Source | Destination | Description |
|--------|--------|-------------|-------------|
| `run_mm2s` | `dmac_csr` | `mm2s_engine.run` | Run/Stop bit |
| `run_s2mm` | `dmac_csr` | `s2mm_engine.run` | Run/Stop bit |
| `mm2s_reset` | `dmac_csr` | `mm2s_engine.sw_reset` | 1-cycle software reset pulse |
| `s2mm_reset` | `dmac_csr` | `s2mm_engine.sw_reset` | 1-cycle software reset pulse |
| `mm2s_circular` | `dmac_csr` | `mm2s_engine.cfg_circular` | Circular mode enable |
| `s2mm_circular` | `dmac_csr` | `s2mm_engine.cfg_circular` | Circular mode enable |
| `mm2s_sa[31:0]` | `dmac_csr` | `mm2s_engine.cfg_sa` | Source address |
| `s2mm_da[31:0]` | `dmac_csr` | `s2mm_engine.cfg_sa` | Destination address |
| `mm2s_hsize/vsize/stride` | `dmac_csr` | `mm2s_engine.cfg_*` | Frame geometry |
| `s2mm_hsize/vsize/stride` | `dmac_csr` | `s2mm_engine.cfg_*` | Frame geometry |
| `mm2s_idle` | `mm2s_engine` | `dmac_csr.mm2s_idle` | Level: engine idle |
| `mm2s_halted` | `mm2s_engine` | `dmac_csr.mm2s_halted` | Level: engine halted |
| `mm2s_ioc` | `mm2s_engine` | `dmac_csr.mm2s_ioc_set` | One-shot pulse: frame done |
| `mm2s_decerr` | `mm2s_engine` | `dmac_csr.mm2s_decerr_set` | One-shot pulse: decode error |
| `mm2s_slverr` | `mm2s_engine` | `dmac_csr.mm2s_slverr_set` | One-shot pulse: slave error |
| `s2mm_idle/halted` | `s2mm_engine` | `dmac_csr.s2mm_idle/halted` | Level status |
| `s2mm_ioc/decerr/slverr/lenerr` | `s2mm_engine` | `dmac_csr.*_set` | One-shot pulses |
| `mm2s_irq_out` | `dmac_csr` | `irq` (via OR) | Channel interrupt |
| `s2mm_irq_out` | `dmac_csr` | `irq` (via OR) | Channel interrupt |

---

## 5. Detailed Function

`axi_dmac_top` has no `always` blocks or `assign` statements other than the single interrupt OR. Its function is entirely structural.

**Instantiation order** in the file:
1. `u_csr` — `dmac_csr` (register bank)
2. `u_mm2s` — `mm2s_engine` (read channel)
3. `u_s2mm` — `s2mm_engine` (write channel)

Both engines are independent and can run simultaneously. MM2S reads from one DDR region while S2MM writes to another with no interference (provided the memory interconnect supports concurrent masters).

### Unconnected CSR outputs

`dmac_csr` exposes four interrupt-enable outputs — `mm2s_ioc_irq_en`, `mm2s_err_irq_en`, `s2mm_ioc_irq_en`, `s2mm_err_irq_en` — that are driven by the DMACR bits. The interrupt-enable masking is applied **inside** `dmac_csr` when forming `mm2s_irq_out` / `s2mm_irq_out`, so these outputs are not needed elsewhere. They are explicitly connected to **open** at the `u_csr` instance:

```verilog
.mm2s_ioc_irq_en(),
.mm2s_err_irq_en(),
.s2mm_ioc_irq_en(),
.s2mm_err_irq_en(),
```

Listing them explicitly (rather than omitting them) keeps the instance's connection count matching the module's port count, avoiding the `Synth 8-7023` / `8-7071` port-mismatch warnings.

---

## 6. Effect on the Whole System

### As the IP Boundary

Every signal that crosses the IP boundary passes through `axi_dmac_top`. From Vivado's perspective this module IS the IP — block design connections are made here.

### Parameter Propagation

A parameter change here (e.g., `FIFO_DEPTH=128`) automatically resizes both FIFOs and updates `ADDR_WIDTH` inside them. Re-synthesis is required after any parameter change.

### Interrupt Sharing

The single `irq` output means the interrupt service routine must check both `MM2S_DMASR` and `S2MM_DMASR`. If only one channel is used, the unused channel's interrupt bits remain 0 (no false triggers), because the unused engine stays in `ST_IDLE` with `stat_ioc/decerr/slverr=0`.

### Clock Topology

Tying `clk_dma = clk` means re-enabling true dual-clock operation requires only:
1. Adding a separate `clk_dma` input port to `axi_dmac_top`
2. `dmac_pulse_cdc` already has `(* ASYNC_REG = "TRUE" *)` on `toggle_out_sync`, so separating `clk_dma` only requires connecting the new clock port to `u_csr.clk_dma`.
3. Connecting `clk_dma` to `u_csr.clk_dma`

No other structural changes are needed.

---

## 7. Checklist Before Re-synthesis

- [ ] Confirm `FIFO_DEPTH` is a power-of-2 and `ADDR_WIDTH = log2(FIFO_DEPTH)` inside the engines
- [ ] Re-run `tcl/package_axi_dmac_ip.tcl` after any port or parameter change
- [ ] Verify Vivado infers exactly 5 AXI interfaces (S_AXI_LITE, M_AXI_MM2S, M_AXI_S2MM, M_AXIS_MM2S, S_AXIS_S2MM)

---

## 8. Update Log

| Date | Change |
|------|--------|
| 2026-06-05 | Initial implementation |
| 2026-06-17 | Reviewed: structural wiring, 5-interface inference, parameter propagation |
| 2026-06-21 | Documented the four `dmac_csr` IRQ-enable outputs connected to open (fixes `Synth 8-7023`/`8-7071`) |
