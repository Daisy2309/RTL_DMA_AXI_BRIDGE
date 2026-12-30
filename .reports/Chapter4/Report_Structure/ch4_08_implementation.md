# 4.8 Implementation and IP Packaging

> **⚠️ STATUS 2026-06-25.** (1) Real P&R reports exist for the `design_bram` harness (timing/util/DRC/
> methodology/power, both MAX_BURST=16 and `_256` variants) — see §4.7 banner for figures; DRC 0,
> methodology 0, timing met for both. (2) **Power §4.8.3 estimate (<25 mW) is wrong** — measured total
> on-chip ~**1.4 W** (PS7-dominated; PL ≈0.1 W). (3) IP param **defaults changed** (MAX_BURST 16→256,
> FIFO_DEPTH 64→512) — table in §4.8.5 updated. (4) The block design instantiates the DMA as a
> **packaged IP from `ip_repo`** (`bd_axi_dmac_bram.tcl` uses `-vlnv`), so any RTL change requires
> **re-running `package_axi_dmac_ip.tcl`** before it reaches synthesis (a stale-IP run silently
> implements the old RTL).

---

## 4.8.1 IO Constraints (ZedBoard)

The constraints file `constrs_1/new/axi_dmac_top.xdc` assigns the three top-level standalone ports of `axi_dmac_top` to ZedBoard physical pins for standalone validation:

```tcl
###############################################################################
# ZedBoard - axi_dmac_top
###############################################################################

# Clock 100 MHz
set_property PACKAGE_PIN Y9     [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]
create_clock -period 10.000 -name sys_clk -waveform {0.000 5.000} [get_ports clk]

# Reset (BTN0 — active-low, user pushbutton)
set_property PACKAGE_PIN T18    [get_ports rst_n]
set_property IOSTANDARD LVCMOS33 [get_ports rst_n]

# IRQ → LED0 (visual interrupt indicator)
set_property PACKAGE_PIN T22    [get_ports irq]
set_property IOSTANDARD LVCMOS33 [get_ports irq]
```

**Table 4.9 — IO constraint assignments (ZedBoard)**

| Port | Direction | PACKAGE_PIN | IOSTANDARD | Physical Resource |
|------|-----------|-------------|------------|-------------------|
| `clk` | Input | Y9 | LVCMOS33 | ZedBoard 100 MHz oscillator |
| `rst_n` | Input | T18 | LVCMOS33 | BTN0 (active-low push button) |
| `irq` | Output | T22 | LVCMOS33 | LED0 (green, active-high) |

**Note**: In the actual Zynq PS+PL system (IP integration flow), `clk` is driven by the PS7 `FCLKCLK0` output and `rst_n` by `FCLKRESETN0`. The ZedBoard standalone constraints are used only for the OOC gate-level validation checkpoint.

The AXI interface ports (`m_axi_mm2s_*`, `s_axi_*`, etc.) are not constrained as standalone IOs — they connect to the Zynq PS7 AXI HP/GP slave ports internally in the IP Integrator block design.

---

## 4.8.2 Place and Route Results

After synthesis, implementation is run to generate the final netlist for the target device:

```tcl
opt_design
place_design
route_design
```

**Target**: All timing constraints met — no negative slack on any path after routing.

**Measured results (design\_bram\_wrapper, MAX\_BURST=256, Vivado 2025.1)**:

| Check | Measured Result | Status |
|-------|----------------|--------|
| WNS post-route | +0.156 ns | PASS |
| WHS post-route | +0.018 ns | PASS |
| TNS post-route | 0.000 ns (0 failing endpoints) | PASS |
| DRC violations | 0 | PASS |
| Methodology violations (`report_methodology`) | 0 | PASS |
| RAMB36E1 used | 10 (7.14% of 140) | — |
| Fmax estimate | ~102 MHz | ≥ 100 MHz target |

**Critical path post-route**: The `addr_prep_4kb` MIN comparator chain (`u_mm2s/cur_addr →
u_prep/o_burst_len`) is the critical path in both MAX\_BURST=16 and MAX\_BURST=256 runs. Post-route
WNS=+0.156 ns for MAX\_BURST=256 (vs +1.158 ns for MAX\_BURST=16) — the wider burst-length
comparators consume approximately 1 ns of additional setup margin. Both close at 100 MHz without
any constraint relaxation. The `REQP-1839` BRAM asynchronous-control DRC rule is **clear**: the
synchronous-reset conversion of all BRAM-control registers (see CLAUDE.md §Reset strategy) resolves
this rule completely.

**Sign-off reports generated**:
```
utilization_report_burst256.txt   — full hierarchy utilization
timing_report_256.txt             — timing summary (WNS / WHS / WPWS / paths)
power_power_1_256/                — power estimate directory
DRC_drc_1_256.txt                 — DRC report (0 violations)
methodology_report_256.txt        — methodology report (0 violations)
```

---

## 4.8.3 Power Estimation

Vivado `report_power` provides a static + dynamic power estimate for the routed netlist. Numbers
below are from `power_power_1_256` (MAX\_BURST=256, design\_bram\_wrapper system, Vivado 2025.1,
confidence level: Medium).

> **Important framing**: The measured power is for the **complete `design_bram_wrapper` system**
> (PS7 + SmartConnect + DMA IP + 2× BRAM controllers + 2× Block RAM). The PS7 processing system
> dominates the power budget. The DMA IP (`dma` instance) itself consumes only ~15 mW dynamic power.

**Table — Post-route power breakdown (design\_bram\_wrapper, MAX\_BURST=256)**

| Component | Power (W) | Note |
|-----------|-----------|------|
| Total On-Chip | **1.407** | Full system including PS7 |
| Dynamic | 1.275 | Switching activity |
| Device Static | 0.132 | Leakage, temperature-dependent |
| PS7 (processing system) | 1.173 | Dominates — Linux kernel, DDR, PLL |
| AXI SmartConnect | 0.068 | Interconnect switching |
| Slice Logic (LUT/FF) | 0.024 | DMA logic + wrappers |
| Block RAM (RAMB36E1 × 10) | 0.018 | FIFO + BRAM controllers |
| DMA IP (`dma` instance) | **~0.015** | DMA controller alone |
| Signals (routing) | 0.027 | — |

The DMA PL logic (Slice + BRAM ≈ 42 mW dynamic) is negligible compared to the PS7 subsystem. In a
production Zynq design where the PS7 powers a full Linux stack, the DMA contributes < 1% of total
system power. This confirms the DMA IP is suitable for embedding in a power-constrained edge image
processing system.

---

## 4.8.4 IP Packaging Steps

After RTL changes (e.g., addition of circular mode), the synthesized checkpoint and IP package must be updated. The flow uses `tcl/package_axi_dmac_ip.tcl`:

### Step 1: Re-synthesize

```tcl
# In Vivado Tcl console
synth_design -top axi_dmac_top -part xc7z020clg484-1 -mode out_of_context
write_checkpoint -force utils_1/imports/synth_1/axi_dmac_top.dcp
```

This updates the `.dcp` file that was stale (pre-circular-mode, per CLAUDE.md Known Issues).

### Step 2: Package IP

```tcl
source tcl/package_axi_dmac_ip.tcl
```

The script performs:

1. Creates a temporary packaging project
2. Adds all RTL sources from `sources_1/new/`
3. Calls `ipx::package_project` which auto-infers AXI interfaces from port names
4. Verifies exactly 5 interfaces are inferred (see Table 4.10)
5. Sets IP metadata: vendor, library, name, version
6. Configures 4 user-visible parameters
7. Generates the IP GUI TCL: `ip_repo/axi_dmac_top_1.0/xgui/axi_dmac_top_v1_0.tcl`
8. Calls `ipx::save_core` → generates `component.xml`

### Step 3: Add to IP Repository

```tcl
set_property ip_repo_paths {../ip_repo} [current_project]
update_ip_catalog
```

After this, the IP appears in the Vivado IP catalog under the custom vendor namespace and can be dragged into the IP Integrator block design.

---

## 4.8.5 IP Interface Summary

**Table 4.10 — AXI interface summary for IP packaging**

| Interface Name | AXI Protocol | Master/Slave | Connected To (in PL design) |
|----------------|-------------|-------------|---------------------------|
| `S_AXI_LITE` | AXI4-Lite | Slave | Zynq PS7 M_AXI_GP0 |
| `M_AXI_MM2S` | AXI4-Full | Master | Zynq PS7 S_AXI_HP0 |
| `M_AXI_S2MM` | AXI4-Full | Master | Zynq PS7 S_AXI_HP1 |
| `M_AXIS_MM2S` | AXI4-Stream | Master | Downstream image processing IP |
| `S_AXIS_S2MM` | AXI4-Stream | Slave | Upstream image processing IP (or loopback) |

**Port naming convention** (required for Vivado auto-inference):
- AXI4-Lite prefix: `s_axil_` (e.g., `s_axil_awaddr`, `s_axil_wdata`)
- AXI4-Full MM2S read: `m_axi_mm2s_ar*`, `m_axi_mm2s_r*`
- AXI4-Full S2MM write: `m_axi_s2mm_aw*`, `m_axi_s2mm_w*`, `m_axi_s2mm_b*`
- AXI4-Stream output: `m_axis_mm2s_t*`
- AXI4-Stream input: `s_axis_s2mm_t*`

**IP parameters exposed in GUI**:

| Parameter | Default | Range | Description |
|-----------|---------|-------|-------------|
| `ADDR_WIDTH` | 32 | 32–64 | AXI address width |
| `DATA_WIDTH` | 32 | 32 | AXI data width (fixed at 32 for BRAM compatibility) |
| `FIFO_DEPTH` | **512** | 16–512 | Stream FIFO depth (power of 2; must be > `MAX_BURST`) |
| `MAX_BURST` | **256** | 1–256 | Maximum AXI burst length (constraint: `< FIFO_DEPTH`) |

---

## 4.8.6 IP Integrator Block Design

After packaging, the IP is integrated into a Zynq-based block design (Fig 4.14):

```
┌─────────────────────────────────────────────────────────────────┐
│  Vivado IP Integrator Block Design                              │
│                                                                 │
│  ┌────────────┐   M_AXI_GP0   ┌──────────────────┐            │
│  │  Zynq PS7  │ ─────────── > │  axi_dmac_top    │            │
│  │            │               │  (Custom IP)      │            │
│  │  S_AXI_HP0 │ < ─────────── │  M_AXI_MM2S      │            │
│  │  S_AXI_HP1 │ < ─────────── │  M_AXI_S2MM      │            │
│  │            │               │                   │ M_AXIS_MM2S│
│  │  IRQ_F2P   │ < ──── irq ── │                   │ ─────────> │ Processing IP
│  └────────────┘               │                   │ S_AXIS_S2MM│
│                               └──────────────────┘ <──────── │
└─────────────────────────────────────────────────────────────────┘
```

Key connections:
- `S_AXI_LITE` ← `M_AXI_GP0` (32-bit, CPU register access)
- `M_AXI_MM2S` → `S_AXI_HP0` (32-bit, DDR read, high-performance slave)
- `M_AXI_S2MM` → `S_AXI_HP1` (32-bit, DDR write, separate HP port to avoid read/write contention)
- `irq` → `IRQ_F2P[0]` (PL-to-PS fabric interrupt)
- `clk` ← `FCLKCLK0` (100 MHz from PS PLL)
- `rst_n` ← `FCLKRESETN0` (PS active-low reset)

The use of two separate HP slave ports (`HP0` and `HP1`) for MM2S read and S2MM write avoids AXI interconnect arbitration overhead when both channels are active simultaneously.
