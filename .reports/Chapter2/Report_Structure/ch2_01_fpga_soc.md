# 2.1 FPGA and SoC Fundamentals

New section (written for Chapter 2; not moved from Chapter 3). Frames the platform
and the data-movement problem, then hands off to the AXI theory (2.2) and DMA
theory (2.3).

## 2.1.1 Field-Programmable Gate Arrays and the SoC Paradigm
- FPGA = reconfigurable fabric: LUTs, FFs, BRAM, DSP, routing, I/O; RTL → synth →
  place&route → bitstream.
- Why FPGA for edge image processing: spatial parallelism, deterministic latency,
  energy efficiency vs CPU/GPU; one+ pixel/clock pipelines.
- SoC paradigm: hard processor + programmable fabric on one die.

## 2.1.2 Target Platform: Xilinx Zynq-7000
- Device `xc7z020clg484-1`: PS (dual ARM Cortex-A9) + PL (Artix-7), joined by AMBA
  AXI ports. PS configures the DMA over a control interface; the PL controller moves
  frames DDR <-> processing data-path.
- Table `tab:device-resources`: 53 200 LUT / 106 400 FF / 140 RAMB36 / 220 DSP.
  Source of truth: `utilization_report.txt` (device "Available" column).
- Citation: `xilinx_ug585` (Zynq-7000 TRM).

## 2.1.3 On-Chip Memory and the Data-Movement Problem
- Two tiers: external DDR (frames, burst/high-latency) vs on-chip BRAM (RAMB36E1,
  36 Kb, single-cycle) used for the elastic stream FIFO.
- The data-movement problem: HD frame (1920x1080, 32-bit) ~8 MB; real-time rate =>
  continuous high bandwidth no CPU copy loop can serve => motivates DMA (2.3) over
  the AXI interfaces (2.2).
- Citation: `xilinx_ug473` (7-series memory resources).

## Source of truth
- Device numbers: `utilization_report.txt` (`xc7z020clg484-1`).
- No fabricated numbers.
