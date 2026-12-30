# Chapter 3 — Micro-Architecture Design and Detailed Block Diagram of the DMA Controller

## Chapter 3 Table of Contents

> **AXI theory and DMA theory moved to Chapter 2** (now `ch2_02_axi_theory.md`
> and `ch2_03_dma_theory.md`). Chapter 3 is now pure design, starting at System
> Architecture. Section numbers below follow the current PDF; the `ch3_NN` file
> suffixes are kept as-is, so a file's suffix no longer matches its section number.

| Section | Title | File |
|---------|-------|------|
| 3.1 | Overall System Architecture | `ch3_03_system_arch.md` |
| 3.2 | Control/Status Register Block (dmac_csr) | `ch3_04_dmac_csr.md` |
| 3.3 | MM2S Engine — Memory Read to Stream | `ch3_05_mm2s_engine.md` |
| 3.4 | S2MM Engine — Stream Write to Memory | `ch3_06_s2mm_engine.md` |
| 3.5 | 4KB Address Computation Block (addr_prep_4kb) | `ch3_07_addr_prep_4kb.md` |
| 3.6 | AXI-Stream FIFO (axi_stream_fifo) | `ch3_08_axi_stream_fifo.md` |
| 3.7 | Data Flow Report | `ch3_09_flow_report.md` |

---

## List of Figures

> Fig. 3.1–3.4 (AXI4-Full channels, handshake timing, AXI4-Stream, 2D frame)
> **moved to Chapter 2** as Fig. 2.1–2.4. Remaining figures renumbered (order
> matches the current PDF List of Figures):

| Figure | Description | Suggested Tool |
|--------|-------------|----------------|
| Fig. 3.1 | Top-level block diagram of `axi_dmac_top` | Draw.io |
| Fig. 3.2 | Internal cfg_* / stat_* signal routing | Draw.io |
| Fig. 3.3 | CDC pulse synchronizer (toggle synchronizer) | Draw.io / WaveDrom |
| Fig. 3.4 | dmac_csr module block diagram | Draw.io |
| Fig. 3.5 | mm2s_engine FSM (6 states) | Draw.io (state diagram) |
| Fig. 3.6 | Timing diagram: AR/R handshake + FIFO write | WaveDrom |
| Fig. 3.7 | s2mm_engine FSM (8 states) | Draw.io |
| Fig. 3.8 | Timing diagram: AW/W/B handshake with outstanding | WaveDrom |
| Fig. 3.9 | 4KB boundary clamp algorithm (flowchart) | Draw.io |
| Fig. 3.10 | Burst split example at 4KB boundary | Draw.io |
| Fig. 3.11 | 2-stage FIFO architecture (BRAM + output register) | Draw.io |
| Fig. 3.12 | MM2S end-to-end data flow | Draw.io (sequential flow) |
| Fig. 3.13 | S2MM end-to-end data flow | Draw.io |
| Fig. 3.14 | Interrupt flow (IRQ) from engine to CPU | Draw.io |

---

## List of Tables

> The AXI/2D-theory tables **moved to Chapter 2** (now Tables 2.2–2.9: AXI
> variants, burst signals, response codes, AXI4-Full vs Lite, AXI4-Stream
> signals, three-variant comparison, 2D geometry parameters, error flags).
> Chapter 3 tables renumbered as below (matches the current PDF List of Tables):

| Table | Description | In File |
|-------|-------------|---------|
| Table 3.1 | System design parameters | ch3_03 |
| Table 3.2 | Interface descriptions | ch3_03 |
| Table 3.3 | Clock and reset connections in `axi_dmac_top` | ch3_03 |
| Table 3.4 | Complete register map | ch3_04 |
| Table 3.5 | MM2S_DMACR bit fields | ch3_04 |
| Table 3.6 | MM2S_DMASR bit fields (W1C) | ch3_04 |
| Table 3.7 | S2MM_DMASR additional bit field (LENERR) | ch3_04 |
| Table 3.8 | mm2s_engine parameters | ch3_05 |
| Table 3.9 | mm2s_engine key ports | ch3_05 |
| Table 3.10 | mm2s_engine FSM state descriptions | ch3_05 |
| Table 3.11 | S2MM-specific ports (relative to MM2S) | ch3_06 |
| Table 3.12 | s2mm_engine FSM state descriptions | ch3_06 |
| Table 3.13 | LENERR detection scenarios | ch3_06 |
| Table 3.14 | MM2S versus S2MM feature comparison | ch3_06 |
| Table 3.15 | addr_prep_4kb parameters | ch3_07 |
| Table 3.16 | addr_prep_4kb interface | ch3_07 |
| Table 3.17 | Numerical examples for the 4KB clamp computation | ch3_07 |
| Table 3.18 | axi_stream_fifo parameters | ch3_08 |
| Table 3.19 | axi_stream_fifo interface signals | ch3_08 |
| Table 3.20 | Summary of key signal paths | ch3_09 |

---

## General Notes for Chapter 3

- **RTL Language**: Verilog-2001 (no SystemVerilog)
- **Clock model**: Single clock domain (`clk`); `clk_dma` port is currently tied to `clk`
- **Reset**: Active-low `rst_n` (clk-synchronized). Mixed style — synchronous reset in the BRAM-control cone (engines + FIFO pointers, DRC `REQP-1839`), asynchronous elsewhere
- **AXI standards**: AXI4-Full for data masters, AXI4-Lite for CSR, AXI4-Stream for data pipeline
- **Target application**: 2D image frame transfer between DDR memory and image processing IP on Xilinx FPGA
