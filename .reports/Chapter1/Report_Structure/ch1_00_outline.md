# Chapter 1 — Introduction (outline)

Canonical file: `Chapter1.tex` (hmcutethesis `\chapter{}` form, English body).
Preview: `pdflatex Chapter1_preview.tex` (`\setcounter{chapter}{0}`).

Fresh content (the old `themeLatex/chapters/Chapter1.tex` was leftover
spectrum-sensing sample text and is no longer included by `main.tex`).

## 1.1 MOTIVATION  `\label{sec:intro-motivation}`
- Edge image processing; FPGA/SoC fit; the data-movement bottleneck (HD frame ~8 MB);
  why a DMA; why 2D frame geometry matters.

## 1.2 OBJECTIVES  `\label{sec:objectives}`
- 8 enumerated goals: dual-channel MM2S/S2MM, 2D addressing, AXI4 compliance,
  CSR/IRQ/W1C/circular, parameterizable Verilog-2001 (32/32/256/512, 100 MHz, Zynq-7000),
  verification, FPGA impl + IP packaging, **analytical performance evaluation**
  (bandwidth analysis + feature-level comparison vs vendor cores; on-board
  benchmarking explicitly deferred to future work).

## 1.3 RELATED WORK  `\label{sec:related-work}`
- Xilinx AXI DMA (`xilinx_pg021`) and Xilinx AXI VDMA (`xilinx_pg020`) as baselines;
  AMBA AXI (`arm_axi`). Gap → compact open 2D dual-channel core. Forward-ref analytical
  bandwidth evaluation + feature comparison to Chapter 4 (`chap:dma-verif`);
  measured on-board comparison = future work.

## 1.4 SCOPE AND LIMITATIONS  `\label{sec:scope}`
- Simple (non-SG) DMA, single clock domain, 32-bit beats, Xilinx 7-series/Zynq target;
  **simulation-based validation** (xsim + post-route static sign-off; no physical-board
  runtime measurement — equipment constraints, deferred to future work);
  out of scope: scatter-gather, >2 channels, width conversion, OoO/interleaving.

## 1.5 RESEARCH METHODOLOGY  `\label{sec:methodology}`
- RTL (Verilog-2001 modular) → xsim verification → Vivado synth/impl (timing/util/power/DRC)
  → IP packaging → analytical evaluation (bandwidth vs full-HD requirements + feature
  comparison with vendor cores from published documentation).

## 1.6 THESIS OUTLINE  `\label{sec:outline}`
- Ch2 Theoretical Foundations (`chap:theory`), Ch3 Micro-architecture (`chap:dma-microarch`),
  Ch4 Verification & FPGA Implementation (`chap:dma-verif`), Ch5 Conclusion.

## Source of truth
- Design facts: `CLAUDE.md` + `sources_1/new/*.v` (dual channel, params, CSR, circular).
- Device: `utilization_report.txt` (`xc7z020`). Target 100 MHz: design goal (CLAUDE.md / synth).
- No fabricated numbers; benchmark numbers live in Chapter 4, not here.
- Citations are real vendor/standard docs only (PG021, PG020, AMBA AXI).

## Notes
- No figures yet (a system-context diagram could be added later under `Images/`).
- `\todo{}` is NOT defined in the build — do not use it; forward-reference instead.
