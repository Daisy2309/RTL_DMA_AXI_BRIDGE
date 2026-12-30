# dmac_csr — Sub-Module Specification

**File**: `sources_1/new/dmac_csr.v`  
**Last updated**: 2026-06-17

---

## 1. Introduction

`dmac_csr` is the **Control and Status Register** block of the AXI DMA Bridge. It is the only module in the system that talks to the CPU — all software interaction (configuration, control, interrupt management) goes through this module via an AXI4-Lite slave interface.

Its responsibilities are:

- Implementing a 14-register memory-mapped register bank accessible over AXI4-Lite
- Storing run-time configuration (addresses, frame geometry, interrupt enables) and exposing them as output wires to the DMA engines
- Capturing one-shot `stat_*` pulses from both DMA engines, crossing them into the AXI clock domain via toggle-based CDC synchronizers, and latching them as W1C (Write-1-to-Clear) sticky interrupt bits
- Generating interrupt outputs `mm2s_irq_out` and `s2mm_irq_out` that are OR'd at the top level into `irq`
- Enforcing a **runtime configuration lock**: writes to address/geometry registers are rejected with SLVERR while an engine is running

Also defined in this file: the sub-module `dmac_pulse_cdc` (7 instances instantiated within `dmac_csr`).

---

## 2. Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `ADDR_WIDTH` | 32 | Width of the `mm2s_sa` and `s2mm_da` output registers |

---

## 3. Port Interface

### 3.1 Clocks

| Port | Description |
|------|-------------|
| `clk` | AXI bus clock. All internal registers are synchronous to this. |
| `rst_n` | Active-low asynchronous reset. |
| `clk_dma` | DMA core clock — input to the `dmac_pulse_cdc` instances. Tied to `clk` in the current single-clock design. |

### 3.2 AXI4-Lite Slave

Standard 5-channel AXI4-Lite: AW (write address), W (write data), B (write response), AR (read address), R (read data). All data buses are 32 bits. Address bus is 32 bits (bits [11:0] used for register decode).

### 3.3 MM2S Configuration Outputs (to mm2s_engine)

| Port | Width | Description |
|------|-------|-------------|
| `mm2s_run` | 1 | DMACR[0]: Run/Stop |
| `mm2s_reset` | 1 | DMACR[2]: Software reset pulse (self-clears next cycle) |
| `mm2s_circular` | 1 | DMACR[1]: Circular/auto-restart mode |
| `mm2s_ioc_irq_en` | 1 | DMACR[12]: IOC interrupt enable |
| `mm2s_err_irq_en` | 1 | DMACR[14]: Error interrupt enable |
| `mm2s_sa` | ADDR_WIDTH | SA register |
| `mm2s_hsize` | 16 | HSIZE register |
| `mm2s_vsize` | 16 | VSIZE register |
| `mm2s_stride` | 16 | STRIDE register |

### 3.4 MM2S Status Inputs (from mm2s_engine)

| Port | Description |
|------|-------------|
| `mm2s_halted` | Level: 1 = engine stopped (gates config writes) |
| `mm2s_idle` | Level: 1 = engine idle |
| `mm2s_ioc_set` | One-shot pulse in `clk_dma` domain: frame complete |
| `mm2s_decerr_set` | One-shot pulse: AXI decode error |
| `mm2s_slverr_set` | One-shot pulse: AXI slave error |

S2MM ports mirror MM2S with an extra `s2mm_lenerr_set` pulse for packet-length mismatch.

### 3.5 Interrupt Outputs

| Port | Logic |
|------|-------|
| `mm2s_irq_out` | `(IOC & IOC_EN) \| ((DECERR \| SLVERR) & ERR_EN)` |
| `s2mm_irq_out` | `(IOC & IOC_EN) \| ((DECERR \| SLVERR \| LENERR) & ERR_EN)` |

Both are combinatorial level signals driven by registered sticky bits.

---

## 4. Register Map

Address decode uses `s_axi_awaddr[11:0]` / `s_axi_araddr[11:0]`.

### 4.1 MM2S_DMACR — 0x00 (R/W)

```
31:16   Reserved (read 0, writes ignored)
15      Reserved
14      ERR_IRQ_EN  — 1 = generate irq on DECERR or SLVERR
13      Reserved
12      IOC_IRQ_EN  — 1 = generate irq on frame complete (IOC)
11:3    Reserved
2       RESET       — write 1 to trigger software reset (self-clearing, 1-cycle pulse)
1       CIRCULAR_EN — 1 = auto-restart next frame without CPU intervention
0       RS          — 1 = Run; 0 = Stop
```

Byte strobes are honoured: strb[0] covers bits [7:0] (RS/CIRCULAR/RESET); strb[1] covers [15:8] (IOC_IRQ_EN, ERR_IRQ_EN).

### 4.2 MM2S_DMASR — 0x04 (Read; W1C on bits 15:12)

```
31:16   Reserved
15      SLVERR   — sticky: AXI slave error seen on read; write 1 to clear
14      DECERR   — sticky: AXI decode error seen on read; write 1 to clear
13      Reserved
12      IOC      — sticky: frame complete; write 1 to clear
11:2    Reserved
1       IDLE     — live: 1 = engine idle
0       HALTED   — live: 1 = engine halted/stopped
```

**W1C guard**: clearing is blocked if the corresponding `*_set_clk` CDC pulse is active that same cycle (hardware set wins).

### 4.3 MM2S_SA — 0x08 (R/W, write-protected when running)

32-bit source address. Write requires all 4 byte strobes (`wstrb == 4'hF`); partial writes are silently dropped (returns OKAY but does not update register).

### 4.4 MM2S_HSIZE — 0x0C / MM2S_VSIZE — 0x10 / MM2S_STRIDE — 0x14 (R/W, protected)

16-bit fields. `strb[0]` updates bits [7:0]; `strb[1]` updates bits [15:8]. Upper 16 bits always read 0.

### 4.5 S2MM_DMACR — 0x30, S2MM_DMASR — 0x34

Identical layout to MM2S counterparts. S2MM_DMASR has an extra bit:

```
16      LENERR — sticky: TLAST arrived before HSIZE×VSIZE bytes consumed; W1C
```

W1C clear for LENERR uses `strb[2]` and `w_data[16]`.

### 4.6 S2MM_DA — 0x38, S2MM_HSIZE — 0x3C, S2MM_VSIZE — 0x40, S2MM_STRIDE — 0x44

Same rules as MM2S equivalents.

### 4.7 DMAC_CAP — 0xF8 (Read-Only)

```
31:16   0
15:8    ADDR_WIDTH (8-bit capture of the parameter)
7:4     0x1
3:0     0x1
```

### 4.8 DMAC_VER — 0xFC (Read-Only)

```
32'h2026_0100   Year=2026, Minor=01, Patch=00
```

---

## 5. Detailed Function

### 5.1 AXI4-Lite Write Path (Decoupled Handshake FSM)

The write path uses two independent flag registers (`aw_received`, `w_received`) to accept the AW and W channels in any order:

```
AW channel: s_axi_awvalid && !aw_received
  → assert s_axi_awready for 1 cycle
  → latch aw_addr_lat = s_axi_awaddr[11:0]
  → aw_received = 1

W channel: s_axi_wvalid && !w_received
  → assert s_axi_wready for 1 cycle
  → latch w_data_lat, w_strb_lat
  → w_received = 1

slv_reg_wren = aw_received && w_received && (!s_axi_bvalid || s_axi_bready)
  → fires exactly one cycle
  → clears both flags
  → drives B response
```

This is a fully pipelined design: the next AW/W pair can be latched while the B channel is still waiting for `bready` from the master.

### 5.2 Response Generation (write_resp_mux)

Computed combinatorially from `aw_addr_lat` before the write fires:

```
Unknown address       → 2'b11 (DECERR)
SA/DA/HSIZE/VSIZE/STRIDE when engine NOT halted → 2'b10 (SLVERR)
All other valid addresses → 2'b00 (OKAY)
```

Register update is gated: only proceeds when `write_resp_mux == 2'b00`. So SLVERR both informs the master and prevents the write.

### 5.3 AXI4-Lite Read Path

```
AR channel: s_axi_arvalid && !s_axi_arready
  → assert arready for 1 cycle
  → latch araddr_reg = s_axi_araddr[11:0]

R channel (1 cycle later):
  → assert rvalid with rdata from register mux
  → unknown address → rresp=DECERR, rdata=32'hDEADBEEF
  → known address   → rresp=OKAY,   rdata from case statement
```

One outstanding read maximum (rvalid blocks new AR acceptance via `!s_axi_rvalid` guard).

### 5.4 Status Bit Update Priority

All status bits are managed in a single `always @(posedge clk)` block. Within this block:

1. **Hardware set** (CDC pulses, lines 331–338): unconditional `<= 1'b1`
2. **Software clear** (W1C, lines 357–399): conditional on `!*_set_clk`

In Verilog, the last assignment wins. Since the W1C clear includes `&& !*_set_clk`, if a CDC pulse arrives on the same cycle as a CPU clear, the guard prevents the clear assignment from executing, so the hardware set at step 1 wins. This ensures no interrupt is ever lost.

### 5.5 Software Reset (mm2s_cr_reset_r / s2mm_cr_reset_r)

DMACR[2] is written to 1 by software. The always block immediately forces it back to 0:

```verilog
// Default at start of else block:
mm2s_cr_reset_r <= 1'b0;
...
// CPU write (comes later in same block, wins by last-assignment):
if (slv_reg_wren && ...) mm2s_cr_reset_r <= w_data_lat[2];
```

On the cycle the write fires: `mm2s_cr_reset_r` becomes 1 (write wins).  
On the next cycle: `mm2s_cr_reset_r` returns to 0 (default wins).  
Result: exactly one-cycle pulse on `mm2s_reset` output.

---

## 6. dmac_pulse_cdc Sub-Module

Defined at the bottom of `dmac_csr.v`. Not a separate file.

### Purpose

Converts a one-shot pulse in `clk_dma` domain into a one-shot pulse in `clk` domain without losing events. Uses the **toggle-then-detect-edge** pattern, which is glitch-safe across any frequency ratio.

### Implementation

```verilog
// clk_in domain: toggle on each pulse
always @(posedge clk_in or negedge rst_n)
    if (!rst_n) toggle_in <= 0;
    else if (pulse_in) toggle_in <= ~toggle_in;

// clk_out domain: 3-stage synchronizer
always @(posedge clk_out or negedge rst_n)
    if (!rst_n) toggle_out_sync <= 3'b0;
    else toggle_out_sync <= {toggle_out_sync[1:0], toggle_in};

// Edge detect
assign pulse_out = toggle_out_sync[2] ^ toggle_out_sync[1];
```

**Latency**: 2 cycles (clk_out) from toggle to pulse_out.  
**Throughput**: one pulse per minimum 3× clk_out cycles (to avoid missing back-to-back pulses).

### Seven Instances

| Instance | Signal |
|----------|--------|
| `cdc_mm2s_ioc`    | mm2s_ioc_set    → mm2s_ioc_set_clk    |
| `cdc_mm2s_decerr` | mm2s_decerr_set → mm2s_decerr_set_clk |
| `cdc_mm2s_slverr` | mm2s_slverr_set → mm2s_slverr_set_clk |
| `cdc_s2mm_ioc`    | s2mm_ioc_set    → s2mm_ioc_set_clk    |
| `cdc_s2mm_decerr` | s2mm_decerr_set → s2mm_decerr_set_clk |
| `cdc_s2mm_slverr` | s2mm_slverr_set → s2mm_slverr_set_clk |
| `cdc_s2mm_lenerr` | s2mm_lenerr_set → s2mm_lenerr_set_clk |

> `toggle_out_sync` is marked with `(* ASYNC_REG = "TRUE" *)`, so Vivado CDC analysis can place these FFs correctly if `clk_dma` is later separated from `clk`.

---

## 7. Effect on the Whole System

### Gatekeeper Role

`dmac_csr` is the **only** module that accepts CPU commands. Every DMA operation begins and ends here:
- Writing RS=1 starts a transfer
- Writing RESET=1 aborts it
- Reading DMASR tells the CPU the transfer outcome

### Configuration Lock Enforcement

The SLVERR-on-running protection in `dmac_csr` is the only mechanism preventing the engines from receiving mid-transfer geometry changes. Without this, a CPU write to HSIZE while a transfer is active would corrupt the line counter in `mm2s_engine` and produce torn image frames.

### Interrupt Delivery Path

```
Engine stat_ioc (1 cycle pulse)
  → dmac_pulse_cdc (2 cycle CDC delay)
  → mm2s_sr_ioc_irq sticky bit
  → mm2s_irq_out (combinatorial: IOC & IOC_EN)
  → top-level irq (OR with s2mm)
  → PS GIC → CPU ISR
```

Total hardware latency from frame-done event to irq assertion: ~3 clock cycles.

### Software Driver Requirements

1. Configure registers only when `HALTED=1` (or before setting RS=1)
2. Set `IOC_IRQ_EN=1` in DMACR before setting RS=1 to enable frame-done interrupts
3. In ISR: read DMASR to identify source, write 1 to the corresponding bit to clear it
4. Do not read-modify-write DMASR (RMW risks accidentally clearing a just-arrived interrupt). Write only the specific W1C bit.

---

## 8. Update Log

| Date | Change |
|------|--------|
| 2026-06-05 | Initial implementation |
| 2026-06-17 | Reviewed: confirmed W1C race protection, runtime config lock, CDC instances |
| 2026-06-18 | Added: `(* ASYNC_REG = "TRUE" *)` on `toggle_out_sync` in `dmac_pulse_cdc` |
