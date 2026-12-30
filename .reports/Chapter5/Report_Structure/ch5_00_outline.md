# Chapter 5 — Conclusion and Future Work (outline)

Canonical file: `Chapter5.tex` (hmcutethesis `\chapter{}` form, English body).
Preview: `pdflatex Chapter5_preview.tex` (`\setcounter{chapter}{4}`).

Fresh content (the old `themeLatex/chapters/Chapter5.tex` was leftover
spectrum-sensing sample text — RPMNet — and is no longer included by `main.tex`).

## 5.1 CONCLUSION  `\label{sec:conclusion}`
- Restates the objective (compact dual-channel 2D AXI DMA for edge image processing)
  and confirms the goals of `sec:objectives` are met **within the simulation-based
  validation scope of `sec:scope`** (functional simulation + post-route static sign-off).
- Achievement bullets (each cross-referencing the chapter that documents it):
  - Architecture/functionality → `chap:dma-microarch`
  - Functional verification (all TBs pass) → `chap:dma-verif`
  - FPGA implementation (xc7z020, 100 MHz, DRC-clean, small footprint) → `chap:dma-verif`
  - Reusability (Vivado IP, 5 AXI interfaces)
  - Analytical performance evaluation (~395 MB/s per channel, meets 1080p60;
    feature-level comparison vs AXI DMA/VDMA) → `chap:dma-verif`
- Closing: lightweight open alternative to vendor cores.

## 5.2 FUTURE WORK  `\label{sec:future-work}`
- Ties each direction to a current limitation (`sec:scope`):
  scatter-gather DMA (`\cite{xilinx_pg021}`), multi-clock (activate the existing CDC),
  wider/converting data path, more channels + arbitration, memory-efficiency tuning,
  larger/richer formats (4K), **on-board benchmarking + system integration**
  (measure throughput/latency on the ZedBoard, benchmark vs VDMA/AXI-DMA —
  validation in this thesis is simulation-based per `sec:scope`),
  portability (other FPGAs / ASIC).

## Source of truth
- Achievements/results: cross-reference Chapters 3 & 4; no numbers restated that
  could drift (exact timing/util/power live in Chapter 4).
- Verification "all testbenches pass": CLAUDE.md Verification Status + `sim_1/new/tb_*.v`.
- Device `xc7z020`: `utilization_report.txt`.
- `\cite{xilinx_pg021}` is the real Xilinx AXI DMA product guide (already in references.bib).

## Notes
- Wired into `main.tex` via `\input{../Chapter5/Report_Structure/Chapter5.tex}`
  (replaced the old `\include{chapters/Chapter5}`); References (`\bibliography{references}`)
  render immediately after this chapter.
