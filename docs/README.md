# AXI DMA Bridge — Sub-Module Documentation Index

This folder contains one specification file per RTL module. Each file covers introduction, detailed function, and system impact of that module.

## Module Hierarchy

```
axi_dmac_top              ← Top-level IP wrapper
├── dmac_csr              ← AXI4-Lite register bank + CDC synchronizers
│   └── dmac_pulse_cdc    (defined inside dmac_csr.v, documented in dmac_csr.md)
├── mm2s_engine           ← Memory-to-Stream DMA channel (read)
│   ├── addr_prep_4kb     ← 4KB burst calculator
│   └── axi_stream_fifo   ← Output data buffer
└── s2mm_engine           ← Stream-to-Memory DMA channel (write)
    ├── addr_prep_4kb     ← 4KB burst calculator
    └── axi_stream_fifo   ← Input data buffer
```

## Documents

| File | Module | Role |
|------|--------|------|
| [axi_dmac_top.md](axi_dmac_top.md) | `axi_dmac_top` | Top-level integration, port list, internal wiring |
| [dmac_csr.md](dmac_csr.md) | `dmac_csr` | Register map, AXI4-Lite FSM, W1C logic, CDC sync |
| [mm2s_engine.md](mm2s_engine.md) | `mm2s_engine` | 6-state FSM, TLAST generation, circular mode |
| [s2mm_engine.md](s2mm_engine.md) | `s2mm_engine` | 8-state FSM, WLAST, outstanding tracking, LENERR |
| [addr_prep_4kb.md](addr_prep_4kb.md) | `addr_prep_4kb` | 4KB boundary algorithm, 1-cycle pipeline |
| [axi_stream_fifo.md](axi_stream_fifo.md) | `axi_stream_fifo` | BRAM FIFO, pipeline register, status flags |

## Quick Register Reference

| Offset | Register | Key Bits |
|--------|----------|----------|
| 0x00 | MM2S_DMACR | [0]=RS [1]=CIRCULAR [2]=RESET [12]=IOC_EN [14]=ERR_EN |
| 0x04 | MM2S_DMASR | [0]=HALTED [1]=IDLE [12]=IOC(W1C) [14]=DECERR(W1C) [15]=SLVERR(W1C) |
| 0x08 | MM2S_SA | Source address (write-protected when running) |
| 0x0C | MM2S_HSIZE | Bytes per line |
| 0x10 | MM2S_VSIZE | Lines per frame |
| 0x14 | MM2S_STRIDE | Bytes between line starts |
| 0x30 | S2MM_DMACR | Same layout as MM2S_DMACR |
| 0x34 | S2MM_DMASR | Same as MM2S + [16]=LENERR(W1C) |
| 0x38 | S2MM_DA | Destination address |
| 0x3C | S2MM_HSIZE | Bytes per line |
| 0x40 | S2MM_VSIZE | Lines per frame |
| 0x44 | S2MM_STRIDE | Bytes between line starts |
| 0xF8 | DMAC_CAP | [15:8]=ADDR_WIDTH (read-only) |
| 0xFC | DMAC_VER | `0x2026_0100` (read-only) |

## Software Startup Sequence

```c
// 1. Wait until channel is halted
while (!(read(MM2S_DMASR) & 0x1)) {}

// 2. Configure geometry (only valid when HALTED=1)
write(MM2S_SA,     frame_base_addr);
write(MM2S_HSIZE,  bytes_per_line);
write(MM2S_VSIZE,  num_lines);
write(MM2S_STRIDE, stride_bytes);

// 3. Enable IOC interrupt and start
write(MM2S_DMACR, 0x00001001);   // IOC_EN=1, RS=1

// 4. In ISR: check and clear interrupt
uint32_t sr = read(MM2S_DMASR);
if (sr & (1<<12)) write(MM2S_DMASR, (1<<12));   // clear IOC
if (sr & (1<<14)) write(MM2S_DMASR, (1<<14));   // clear DECERR
if (sr & (1<<15)) write(MM2S_DMASR, (1<<15));   // clear SLVERR
```

## Known Open Issues

| ID | Module | Issue |
|----|--------|-------|
| BUG-5 | `s2mm_engine` | `clr_ioc` input is tied to `1'b0` in `axi_dmac_top`; synthesis can remove it but the port remains for API compatibility |

## Resolved Issues

| ID | Module | Resolution |
|----|--------|------------|
| BUG-1 | `mm2s_engine` | Removed `total_bytes_rem` 32-bit counter; TLAST is now generated from `lines_rem` and `line_bytes_rem` |
| BUG-2 | `dmac_csr` | Added `(* ASYNC_REG = "TRUE" *)` on `toggle_out_sync` in `dmac_pulse_cdc` |
| BUG-3 | `axi_stream_fifo` | Added a seen-data latch so `fifo_almost_empty` stays low across reset/flush and until the first valid beat |
| BUG-4 | Both engines | Forward `FIFO_ADDR_WIDTH=$clog2(FIFO_DEPTH)` from `axi_dmac_top` to engine FIFO instances |
