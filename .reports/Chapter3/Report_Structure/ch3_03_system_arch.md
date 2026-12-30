# 3.3 Overall System Architecture

## 3.3.1 Top-Level Module Overview

The `axi_dmac_top` module is the integration point for the entire DMA system. It contains no business logic directly but serves as the **signal routing and connection** layer between sub-modules.

**Module name**: `axi_dmac_top`  
**RTL file**: `sources_1/new/axi_dmac_top.v`  
**Language**: Verilog-2001

---

## 3.3.2 Design Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `ADDR_WIDTH` | 32 | AXI address bus width (bits) |
| `DATA_WIDTH` | 32 | AXI data bus width (bits = 4 bytes/beat) |
| `MAX_BURST` | 16 | Maximum number of beats in one AXI burst |
| `FIFO_DEPTH` | 64 | Internal stream FIFO depth (beats) |
| `FIFO_ADDR_WIDTH` | 6 | log₂(FIFO_DEPTH), computed automatically = 6 |

All parameters are propagated down to every sub-module via `#()` instantiation.

---

## 3.3.3 Five AXI Interfaces

The top-level module exposes exactly 5 AXI interfaces, matching the requirements for Xilinx IP packaging:

```
                    ┌─────────────────────────────────────┐
          CPU ──────► S_AXI_LITE                          │
                    │  (AXI4-Lite Slave)                  │
                    │         ▼                           │
    DDR/MEM ◄───────┤ M_AXI_MM2S          axi_dmac_top  │
                    │  (AXI4-Full Master, Read)           │
                    │                                     │
    DDR/MEM ◄───────► M_AXI_S2MM                         │
                    │  (AXI4-Full Master, Write)          │
                    │                                     │
  IP Downstream ◄───┤ M_AXIS_MM2S                        │
                    │  (AXI4-Stream Master)               │
                    │                                     │
  IP Upstream ───────► S_AXIS_S2MM                       │
                    │  (AXI4-Stream Slave)                │
                    │                                     │
     CPU ◄──────────┤ irq (interrupt)                    │
                    └─────────────────────────────────────┘
```

### Interface Descriptions

| Name | Type | Direction | Function |
|------|------|-----------|----------|
| `S_AXI_LITE` | AXI4-Lite Slave | Input from CPU | Accesses configuration/status registers |
| `M_AXI_MM2S` | AXI4-Full Master (Read) | Output to DDR | Reads image frame data from memory |
| `M_AXI_S2MM` | AXI4-Full Master (Write) | Output to DDR | Writes processed results to memory |
| `M_AXIS_MM2S` | AXI4-Stream Master | Output to IP | Feeds data to the image processing IP |
| `S_AXIS_S2MM` | AXI4-Stream Slave | Input from IP | Receives results from the image processing IP |

---

## 3.3.4 Three Internal Sub-modules

```
axi_dmac_top
├── u_csr  : dmac_csr        ← Control/status register block
├── u_mm2s : mm2s_engine     ← Memory-read, stream-output engine
└── u_s2mm : s2mm_engine     ← Stream-receive, memory-write engine
```

Each engine also instantiates two additional sub-modules internally:
- `addr_prep_4kb` — computes burst length respecting the 4KB boundary constraint
- `axi_stream_fifo` — internal stream data buffer

---

## 3.3.5 Internal Signal Bus

### Configuration Signals (CSR → Engines)

```
                 u_csr
                   │
    ┌──────────────┼──────────────────┐
    ▼              ▼                  ▼
  run_mm2s      run_s2mm          (common)
  mm2s_reset    s2mm_reset
  mm2s_circular s2mm_circular
  mm2s_sa[31:0] s2mm_da[31:0]    ← Source/destination address
  mm2s_hsize    s2mm_hsize        ← Horizontal size (bytes/line)
  mm2s_vsize    s2mm_vsize        ← Vertical size (number of lines)
  mm2s_stride   s2mm_stride       ← Stride between lines
    │
    ▼
  u_mm2s                         u_s2mm
```

### Status Signals (Engines → CSR)

```
  u_mm2s ──► mm2s_idle      u_s2mm ──► s2mm_idle
         ──► mm2s_halted            ──► s2mm_halted
         ──► mm2s_ioc (pulse)       ──► s2mm_ioc (pulse)
         ──► mm2s_decerr (pulse)    ──► s2mm_decerr (pulse)
         ──► mm2s_slverr (pulse)    ──► s2mm_slverr (pulse)
                                    ──► s2mm_lenerr (pulse)
                                                    │
                                                    ▼
                                                 u_csr
```

**Important note**: All `stat_*` signals from the engines are **one-cycle pulses** (one-shot), not levels. The CSR latches them into sticky bits in the DMASR register.

### Interrupt Signal

```verilog
assign irq = mm2s_irq_out | s2mm_irq_out;
```

The MM2S and S2MM channels each have independent interrupts from the CSR, OR-ed together to produce a single `irq` signal for the CPU.

---

## 3.3.6 Clock Domain

The current design runs in a **single clock domain**:

| Signal | Connection in axi_dmac_top |
|--------|---------------------------|
| `clk` | All sub-modules |
| `clk_dma` (port of dmac_csr) | Tied to `clk` |
| `rst_n` | Active-low reset (clk-synchronized via `proc_sys_reset`). Mixed usage: **synchronous** reset in the BRAM-control cone (`mm2s_engine`, `s2mm_engine`, FIFO pointers) to satisfy DRC `REQP-1839`; **asynchronous** reset elsewhere (`dmac_csr`, `addr_prep_4kb`, FIFO status). |

`clk_dma` exists in the RTL as a reserved port for a potential future dual-clock design. The CDC infrastructure (toggle synchronizer) is already present in `dmac_csr` but no real clock domain crossing currently occurs.

---

## 3.3.7 Detailed Block Diagram

```
                              axi_dmac_top
┌─────────────────────────────────────────────────────────────────────┐
│                                                                     │
│  S_AXI_LITE ──────────────────────────────┐                        │
│                                           ▼                        │
│                                    ┌─────────────┐                 │
│                                    │   u_csr     │                 │
│                                    │  dmac_csr   │                 │
│                                    └──────┬──────┘                 │
│                                           │ cfg_* / stat_* / irq   │
│                    ┌──────────────────────┼──────────────────┐     │
│                    ▼                      │                  ▼     │
│            ┌───────────────┐              │      ┌───────────────┐ │
│            │    u_mm2s     │              │      │    u_s2mm     │ │
│            │  mm2s_engine  │              │      │  s2mm_engine  │ │
│            │               │              │      │               │ │
│            │ ┌───────────┐ │              │      │ ┌───────────┐ │ │
│            │ │addr_prep  │ │              │      │ │addr_prep  │ │ │
│            │ │  _4kb     │ │              │      │ │  _4kb     │ │ │
│            │ └───────────┘ │              │      │ └───────────┘ │ │
│            │ ┌───────────┐ │              │      │ ┌───────────┐ │ │
│            │ │axi_stream │ │              │      │ │axi_stream │ │ │
│            │ │  _fifo    │ │              │      │ │  _fifo    │ │ │
│            │ └───────────┘ │              │      │ └───────────┘ │ │
│            └───────┬───────┘              │      └───────┬───────┘ │
│                    │                      │              │          │
│  M_AXI_MM2S ◄──────┘                     │              └──────► M_AXI_S2MM  │
│  M_AXIS_MM2S ◄─────┘                     │              └──────► S_AXIS_S2MM │
│                                           │                        │
│                                    ┌──────┘                        │
│                                    ▼                               │
│                              irq = OR(mm2s_irq, s2mm_irq) ───────► irq │
└─────────────────────────────────────────────────────────────────────┘
```

---

## 3.3.8 General Operation Flow

**Step 1 — CPU configuration** (via S_AXI_LITE):
```
Write MM2S_SA    = 0x10000000  (source address of image frame in DDR)
Write MM2S_HSIZE = 2560        (640 pixels × 4 bytes/pixel)
Write MM2S_VSIZE = 480         (480 rows)
Write MM2S_STRIDE= 4096        (4KB stride)
Write MM2S_DMACR = 0x00001001  (IOC_IRQ_EN=1, RS=1 → start)
```

**Step 2 — DMA operates autonomously**:
- `mm2s_engine` reads bursts from DDR following the 2D address pattern
- Data flows through the internal FIFO → out via M_AXIS_MM2S

**Step 3 — CPU receives interrupt**:
```
IRQ fired → CPU reads MM2S_DMASR → IOC bit = 1
CPU writes MM2S_DMASR = 0x00001000  (clear IOC via W1C)
CPU restarts (or automatically if circular mode is enabled)
```
