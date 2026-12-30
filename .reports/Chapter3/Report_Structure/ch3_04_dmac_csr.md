# 3.4 Control/Status Register Block — dmac_csr

## 3.4.1 Overview

The `dmac_csr` module (DMA Controller Control/Status Registers) is the **AXI4-Lite slave** that manages all configuration communication between the CPU and the two DMA engines. It serves three primary functions:

1. **Storing configuration parameters** — address, frame size, stride
2. **Capturing engine status** — idle, halted, IOC, errors
3. **Generating interrupt signals** — based on status bits and enable bits

**RTL file**: `sources_1/new/dmac_csr.v`  
**Parameter**: `ADDR_WIDTH = 32`

---

## 3.4.2 Complete Register Map

### MM2S Channel (offset 0x00 – 0x14)

| Offset | Name | R/W | Reset | Description |
|--------|------|-----|-------|-------------|
| `0x00` | `MM2S_DMACR` | R/W | `0x0000_0000` | MM2S channel control register |
| `0x04` | `MM2S_DMASR` | R/W1C | `0x0000_0001` | MM2S channel status register |
| `0x08` | `MM2S_SA` | R/W | `0x0000_0000` | Source address |
| `0x0C` | `MM2S_HSIZE` | R/W | `0x0000_0000` | Horizontal size (bytes/row) |
| `0x10` | `MM2S_VSIZE` | R/W | `0x0000_0000` | Vertical size (rows/frame) |
| `0x14` | `MM2S_STRIDE` | R/W | `0x0000_0000` | Stride between rows (bytes) |

### S2MM Channel (offset 0x30 – 0x44)

| Offset | Name | R/W | Reset | Description |
|--------|------|-----|-------|-------------|
| `0x30` | `S2MM_DMACR` | R/W | `0x0000_0000` | S2MM channel control register |
| `0x34` | `S2MM_DMASR` | R/W1C | `0x0000_0001` | S2MM channel status register |
| `0x38` | `S2MM_DA` | R/W | `0x0000_0000` | Destination address |
| `0x3C` | `S2MM_HSIZE` | R/W | `0x0000_0000` | Horizontal size |
| `0x40` | `S2MM_VSIZE` | R/W | `0x0000_0000` | Vertical size |
| `0x44` | `S2MM_STRIDE` | R/W | `0x0000_0000` | Stride |

### Capability and Version Registers (offset 0xF8, 0xFC)

| Offset | Name | R/W | Value | Description |
|--------|------|-----|-------|-------------|
| `0xF8` | `DMAC_CAP` | RO | See below | Hardware capability |
| `0xFC` | `DMAC_VER` | RO | `0x2026_0100` | IP version (year 2026, v1.00) |

`DMAC_CAP[7:0]` = `ADDR_WIDTH` (= 32), allowing software to auto-detect the hardware configuration.

---

## 3.4.3 Bit Fields — MM2S_DMACR (0x00)

| Bit | Name | R/W | Description |
|-----|------|-----|-------------|
| [0] | `RS` | R/W | Run/Stop: `1` = start engine, `0` = request stop |
| [1] | `CIRCULAR_EN` | R/W | Circular mode: `1` = auto-restart frames |
| [2] | `SW_RESET` | R/W | Software reset: `1` = reset engine (self-clearing) |
| [11:3] | — | — | Reserved |
| [12] | `IOC_IRQ_EN` | R/W | `1` = enable interrupt on frame completion |
| [13] | — | — | Reserved |
| [14] | `ERR_IRQ_EN` | R/W | `1` = enable interrupt on DECERR/SLVERR |
| [31:15] | — | — | Reserved |

---

## 3.4.4 Bit Fields — MM2S_DMASR (0x04)

| Bit | Name | R/W | Description |
|-----|------|-----|-------------|
| [0] | `HALTED` | RO | `1` = engine is halted (not running) |
| [1] | `IDLE` | RO | `1` = engine is in IDLE state (ready) |
| [11:2] | — | — | Reserved |
| [12] | `IOC_IRQ` | W1C | `1` = frame completed; write `1` to clear |
| [13] | — | — | Reserved |
| [14] | `DMAERR` | W1C | `1` = DECERR from AXI slave; W1C |
| [15] | `SLVERR` | W1C | `1` = SLVERR from AXI slave; W1C |
| [31:16] | — | — | Reserved |

---

## 3.4.5 Bit Fields — S2MM_DMASR (0x34)

Same as MM2S_DMASR but **adds bit [16]**:

| Bit | Name | R/W | Description |
|-----|------|-----|-------------|
| [15:0] | (Same as MM2S) | — | Same as MM2S channel |
| [16] | `LENERR` | W1C | `1` = stream tlast arrived early (wrong length); W1C |
| [31:17] | — | — | Reserved |

---

## 3.4.6 Configuration Register Write Protection

Configuration registers (SA/DA, HSIZE, VSIZE, STRIDE) are **write-locked** while the engine is running:

```
CPU write to SA/HSIZE/VSIZE/STRIDE
  → dmac_csr checks: mm2s_halted (or s2mm_halted)
  → halted == 0 (running):
      → Transaction is accepted but SLVERR (2'b10) is returned on B channel
      → Data is NOT written to the register
  → halted == 1 (stopped):
      → Normal write, returns OKAY (2'b00)
```

This mechanism protects the integrity of the ongoing frame transfer: the CPU cannot change the address or size while the DMA is active.

---

## 3.4.7 AXI4-Lite Slave Protocol

### Decoupled AW and W Handshake

The module uses a **decoupled AW/W** model:

```
  AW channel: awvalid → (latch addr) → aw_received = 1
  W  channel: wvalid  → (latch data) → w_received  = 1
  
  Write enable: slv_reg_wren = aw_received && w_received && (!bvalid || bready)
  
  After write: clear aw_received, w_received
               set bvalid = 1
               clear bvalid when bready (B handshake)
```

This allows the AW and W channels to arrive asynchronously (AXI4-Lite does not require simultaneity), providing flexibility for the master.

### Register Read

The read path is simpler:
```
arvalid → latch araddr → arready pulse (1 cycle)
→ mux data based on araddr → rdata valid next cycle
→ rvalid = 1 until rready
```

An invalid address returns `0xDEAD_BEEF` (debug marker).

---

## 3.4.8 W1C Logic and Race Condition Handling

The IOC, DECERR, SLVERR, and LENERR bits are **W1C (Write-1-to-Clear)**:

```
always @(posedge clk or negedge rst_n) begin
    // IOC bit for MM2S:
    if (mm2s_ioc_pulse_sync)           // Engine asserts pulse → SET
        mm2s_dmasr_ioc <= 1'b1;
    else if (slv_reg_wren &&           // CPU W1C write → CLEAR
             addr == MM2S_DMASR &&
             wdata[12] == 1'b1 &&
             !mm2s_ioc_pulse_sync)     // ← Race protection: don't clear if set is happening
        mm2s_dmasr_ioc <= 1'b0;
end
```

**Race condition**: If the engine asserts `stat_ioc` at the exact moment the CPU is clearing the bit, **set wins** — the bit stays `1`. This ensures the CPU never misses an interrupt.

---

## 3.4.9 CDC Pulse Synchronizer (dmac_pulse_cdc)

### Problem

The `stat_*` signals from the engines are one-cycle pulses in the `clk_dma` domain. If fed directly into `dmac_csr` in the `clk` domain, they could suffer metastability or be lost entirely.

### Solution: Toggle Synchronizer

```
clk_dma domain:
  pulse_in → toggle FF: toggle = toggle XOR pulse_in
                          (level changes each time a pulse arrives)

clk domain (3-stage sync chain):
  toggle → [FF1] → [FF2] → [FF3]
           (ASYNC_REG attribute for synthesis)

Pulse reconstruction in clk domain:
  pulse_out = toggle_sync[2] XOR toggle_sync[1]
  (edge detection on the synchronized signal)
```

```
clk_dma: ──┐ ┌──┐ ┌──┐ ┌──────┐ ┌──
           └─┘  └─┘  └─┘      └─┘

pulse_in: ─┐ ┌─┐
           └─┘ └──────────────────

toggle:   ─┐   ┌───────────────────
           └───┘

[clk domain - 3 stage sync, ~3 clk latency]

pulse_out:         ─┐ ┌─┐
                   └─┘ └──────────
```

**8 instances** in the design:
- MM2S: `ioc_sync`, `decerr_sync`, `slverr_sync`
- S2MM: `ioc_sync`, `decerr_sync`, `slverr_sync`, `lenerr_sync`

> **Note**: The current design ties `clk_dma = clk`, so no real crossing occurs. The CDC infrastructure is ready for a dual-clock variant.

---

## 3.4.10 Interrupt Logic (IRQ)

```verilog
// MM2S IRQ
assign mm2s_irq_out = (mm2s_dmasr_ioc   & mm2s_ioc_irq_en) |
                      ((mm2s_dmasr_decerr | mm2s_dmasr_slverr) & mm2s_err_irq_en);

// S2MM IRQ (adds LENERR)
assign s2mm_irq_out = (s2mm_dmasr_ioc   & s2mm_ioc_irq_en) |
                      ((s2mm_dmasr_decerr | s2mm_dmasr_slverr |
                        s2mm_dmasr_lenerr) & s2mm_err_irq_en);
```

**Two independent interrupt types**:
- **IOC interrupt**: Enabled via `DMACR[12]` = `IOC_IRQ_EN` → signals normal frame completion
- **Error interrupt**: Enabled via `DMACR[14]` = `ERR_IRQ_EN` → signals AXI or stream length errors

Software can independently enable either or both interrupt types for each channel.

---

## 3.4.11 dmac_csr Block Diagram

```
                          dmac_csr
┌──────────────────────────────────────────────────────────────────┐
│                                                                  │
│  S_AXI_LITE ──► [AW/W Handshake]                                │
│                        │                                        │
│                        ▼                                        │
│                 [Write Address     ─────────────────────────►   │
│                  Validation]       SLVERR (if config && !halt)  │
│                        │                                        │
│                        ▼                                        │
│               [Register Write MUX]                              │
│               ┌────────────────────────────────────┐            │
│               │ MM2S_DMACR │ MM2S_DMASR │ MM2S_SA │ ...        │
│               │ S2MM_DMACR │ S2MM_DMASR │ S2MM_DA │ ...        │
│               └────────────────────────────────────┘            │
│                        │                  ▲                     │
│                        │                  │                     │
│         stat pulses    │          [CDC Sync × 7]                │
│         (mm2s_ioc,     │                  │                     │
│          s2mm_lenerr,  │       Engine stat_* (clk_dma)          │
│          etc.)─────────┘                                        │
│                                                                  │
│  [Read Data MUX] ──► S_AXI_LITE rdata                          │
│                                                                  │
│  [IRQ Logic] ──► mm2s_irq_out, s2mm_irq_out                    │
│                                                                  │
│  [Config Output] ──► run, circular, sa, hsize, vsize, stride   │
└──────────────────────────────────────────────────────────────────┘
```
