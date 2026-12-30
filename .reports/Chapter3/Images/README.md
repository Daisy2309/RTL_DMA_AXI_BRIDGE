# Chapter 3 — Functional Block Diagrams

TikZ source (`.tex`) and compiled vector (`.pdf`) for the functional block
diagrams mentioned in the Chapter 3 markdown reports. All diagrams are
`standalone` documents that compile independently to a tightly-cropped PDF.

## Files

> The AXI/DMA theory figures were moved to Chapter 2 (`../../Chapter2/Images/`,
> `fig2-1..4_*`, printed Fig. 2.1–2.4). The remaining Chapter 3 figures were then
> renumbered so that the file basename matches the printed number (`fig3-N` =
> Fig. 3.N).

| Printed | File | Description |
|---------|------|-------------|
| Fig. 3.1  | `fig3-1_toplevel.tex`       | Top-level block diagram of `axi_dmac_top` |
| Fig. 3.2  | `fig3-2_signal_routing.tex` | Internal `cfg_*` / `stat_*` routing |
| Fig. 3.3  | `fig3-3_cdc_sync.tex`       | CDC toggle pulse synchroniser |
| Fig. 3.4  | `fig3-4_dmac_csr.tex`       | `dmac_csr` module block diagram |
| Fig. 3.5  | `fig3-5_mm2s_fsm.tex`       | `mm2s_engine` FSM (6 states) |
| Fig. 3.6  | `fig3-6_mm2s_timing.tex`    | Timing: AR/R handshake + FIFO write |
| Fig. 3.7  | `fig3-7_s2mm_fsm.tex`       | `s2mm_engine` FSM (8 states) |
| Fig. 3.8  | `fig3-8_s2mm_timing.tex`    | Timing: AW/W/B handshake (outstanding bursts) |
| Fig. 3.9  | `fig3-9_4kb_flowchart.tex`  | 4KB clamp algorithm flowchart |
| Fig. 3.10 | `fig3-10_burst_split.tex`   | Burst split at a 4KB boundary |
| Fig. 3.11 | `fig3-11_fifo_arch.tex`     | Two-stage FIFO architecture |
| Fig. 3.12 | `fig3-12_mm2s_flow.tex`     | MM2S end-to-end data flow |
| Fig. 3.13 | `fig3-13_s2mm_flow.tex`     | S2MM end-to-end data flow |
| Fig. 3.14 | `fig3-14_irq_flow.tex`      | Interrupt (IRQ) flow |

`tikzstyles.tex` holds the shared colour palette and node styles; every figure
`\input`s it.

> Figures 3.6 and 3.8 (timing diagrams) and 3.10 (burst-split example) are
> waveform/illustrative figures rather than block diagrams.

## draw.io sources (2026-07-07 — preferred for editing)

Per-figure, editable `.drawio` files in the project figure style: **black-and-white
only, square boxes (`rounded=0`), straight/orthogonal connectors, no colours**.
One file per figure, same basename as the `.png`:

`fig3-1_toplevel`, `fig3-2_signal_routing`, `fig3-3_cdc_sync`, `fig3-4_dmac_csr`,
`fig3-5_mm2s_fsm`, `fig3-7_s2mm_fsm`, `fig3-9_4kb_flowchart`, `fig3-10_burst_split`,
`fig3-11_fifo_arch`, `fig3-12_mm2s_flow`, `fig3-13_s2mm_flow`, `fig3-14_irq_flow`
(all `.drawio`).

Figs 3.6 / 3.8 (timing waveforms) have no drawio version. The old multi-page
`Chapter3_figs_*.drawio` files (colour style, old fig3-1..18 numbering) are
superseded; a copy is kept in `../../_backup_20260707/`.

Workflow: open in draw.io → adjust → **File > Export as > PNG** with the same
basename to update the figure used by `Chapter3.tex`.

## Build

Compile a single figure (run inside this folder so `\input{tikzstyles}` resolves):

```powershell
pdflatex -interaction=nonstopmode fig3-1_toplevel.tex
```

Compile all of them:

```powershell
Get-ChildItem fig*.tex | ForEach-Object { pdflatex -interaction=nonstopmode $_.Name }
```

## Use in Chapter3.tex

The PDFs are ready for `\includegraphics`. Replace the `\figplaceholder{...}`
calls, e.g.:

```latex
\begin{figure}[htbp]
  \centering
  \includegraphics[width=0.85\linewidth]{Chapter3/Images/fig3-5_toplevel.pdf}
  \caption{Top-level block diagram of \texttt{axi\_dmac\_top}.}
  \label{fig:3-5}
\end{figure}
```

Make sure the main thesis preamble has `\usepackage{graphicx}` and a graphics
path, e.g. `\graphicspath{{Chapter3/Images/}}`, so the filenames resolve.
