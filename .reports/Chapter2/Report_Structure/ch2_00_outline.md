# Chapter 2 — Theoretical Foundations (outline)

Canonical file: `Chapter2.tex` (hmcutethesis `\chapter{}` form, English body).
Preview: `pdflatex Chapter2_preview.tex` (`\setcounter{chapter}{1}`).

Chapter 2 is the single theory home for the thesis. Sections 2.2 and 2.3 were
**moved here from Chapter 3** (which is now pure design); their labels/figures/
tables/equations are preserved so cross-references keep resolving.

## Section files

| Section | Title | File | Origin |
|---------|-------|------|--------|
| 2.1 | FPGA and SoC Fundamentals | `ch2_01_fpga_soc.md` | new (written here) |
| 2.2 | AMBA AXI Protocol Fundamentals | `ch2_02_axi_theory.md` | moved from Ch3 (`ch3_01`) |
| 2.3 | DMA Controller Theory | `ch2_03_dma_theory.md` | moved from Ch3 (`ch3_02`) |

---

## 2.1 FPGA AND SOC FUNDAMENTALS  `\label{sec:fpga-soc}`  (new — written here)
- 2.1.1 Field-Programmable Gate Arrays and the SoC Paradigm
  — LUT/FF/BRAM/DSP/routing, RTL→bitstream flow; why FPGA for edge image proc.
- 2.1.2 Target Platform: Xilinx Zynq-7000
  — `xc7z020clg484-1`, PS (dual Cortex-A9) + PL (Artix-7), AXI interconnect.
  — Table `tab:device-resources` (53 200 LUT / 106 400 FF / 140 BRAM36 / 220 DSP),
    numbers from `utilization_report.txt` (device "Available" column).
- 2.1.3 On-Chip Memory and the Data-Movement Problem
  — DDR vs BRAM, the FIFO buffer, forward-pointer to DMA theory.
- Citations: `xilinx_ug585` (Zynq-7000 TRM), `xilinx_ug473` (7-series BRAM).

## 2.2 AMBA AXI PROTOCOL FUNDAMENTALS  `\label{sec:axi-theory}`  (moved from Ch3)
- Overview of AMBA and AXI — Table `tab:axi-usage`
- AXI4-Full: 5 channels (Fig. `fig:2-1`), valid/ready handshake (Fig. `fig:2-2`),
  burst (Table `tab:burst-signals`), RESP codes (Table `tab:resp-codes`)
- AXI4-Lite — Table `tab:axi-lite`
- AXI4-Stream — Table `tab:axis-signals`, Fig. `fig:2-3`
- Comparison of the three variants — Table `tab:axi-compare`
- The 4KB Boundary Constraint `\label{subsec:4kb-intro}` (refs `sec:addr-prep` in Ch3)

## 2.3 DMA CONTROLLER THEORY  `\label{sec:dma-theory}`  (moved from Ch3)
- What is DMA and why needed (PIO vs DMA)
- DMA classification (Simple vs Scatter-Gather)
- 2D DMA and image-frame addressing — Fig. `fig:2-4`, Table `tab:2d-params`,
  Eqs. `eq:line-addr` / `eq:byte-addr` / `eq:total-bytes`
- MM2S and S2MM channels; parallel operation
- Interrupt on Completion (IOC) and W1C
- Circular mode (auto-restart)
- Error flags and classification — Table `tab:error-flags`

## Figures (in `../Images/`, moved from Chapter3/Images)
- `fig2-1_axi4full_channels.png`  → Fig. 2.1  (`fig:2-1`)
- `fig2-2_handshake_timing.png`   → Fig. 2.2  (`fig:2-2`)
- `fig2-3_axi4stream.png`         → Fig. 2.3  (`fig:2-3`)
- `fig2-4_2d_frame.png`           → Fig. 2.4  (`fig:2-4`)
  (moved from Chapter3/Images and renamed `fig3-*` → `fig2-*` to match the chapter format)

## Source of truth
- AXI/DMA prose: moved verbatim from the synced Chapter 3 (gold standard).
- Device numbers: `utilization_report.txt` (`xc7z020clg484-1`).
- Do NOT invent numbers; use `\todo{}` if a value is unavailable.

## Literature citations (from `.reports/References/`)
Added to strengthen the theory; metadata verified from the PDFs' title pages.
- 2.1 streaming image/video data → `bovik2005handbook` (Bovik, *Handbook of Image and Video Processing*, Academic Press, 2005).
- 2.2 AMBA/AXI overview → `arm_axi`, `arm_axi_intro` (ARM, *Introduction to AMBA AXI4*, 102202, 2020).
- 2.3 DMA definition / PIO-vs-DMA → `wadekar2011universal` (ICWET 2011); SoC building block + error detection → `bhagwat2025dma` (ICICV 2025).
- 2.3 multimedia / 2D DMA benefit → `yu2007mdmac` (ITRI, ICME 2007).
- 2.3 scatter-gather feature-rich core → `xilinx_pg021` (Xilinx AXI DMA).
- All entries are in `themeLatex/references.bib` (IEEEtran). Microsemi `CoreAXI4DMAController` HB0739 was left out (no verifiable year on its title page).
