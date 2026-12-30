# Chapter 2 — Theory Figures

TikZ source (`.tex`) and compiled vector (`.pdf`) plus rasterised `.png` for the
AXI / DMA theory figures. Moved here from `Chapter3/Images/` when the AXI and DMA
theory was relocated to Chapter 2, and renamed `fig3-*` → `fig2-*` to match the
chapter format.

## Files

| Printed | File | Description |
|---------|------|-------------|
| Fig. 2.1 | `fig2-1_axi4full_channels.tex` | AXI4-Full five-channel structure |
| Fig. 2.2 | `fig2-2_handshake_timing.tex`  | Valid/ready handshake timing |
| Fig. 2.3 | `fig2-3_axi4stream.tex`        | AXI4-Stream channel structure |
| Fig. 2.4 | `fig2-4_2d_frame.tex`          | 2D image frame (HSIZE/VSIZE/STRIDE) |

`tikzstyles.tex` (copied from Chapter3/Images) holds the shared colour palette and
node styles; every figure `\input`s it.

## draw.io sources (2026-07-07 — preferred for editing)

Per-figure, editable `.drawio` files in the project figure style: **black-and-white
only, square boxes (`rounded=0`), straight/orthogonal connectors, no colours**:

| File | Figure |
|------|--------|
| `fig2-1_axi4full_channels.drawio` | Fig. 2.1 |
| `fig2-3_axi4stream.drawio`        | Fig. 2.3 |
| `fig2-4_2d_frame.drawio`          | Fig. 2.4 |

Fig. 2.2 (handshake timing) is a waveform, not a block diagram — no drawio version.

Workflow: open in draw.io → adjust → **File > Export as > PNG** (150–300 dpi,
transparent off) with the **same basename** as the existing `.png` to update the
figure used by `Chapter2.tex`.

## Build (legacy TikZ)

Compile a single figure (run inside this folder so `\input{tikzstyles}` resolves):

```powershell
pdflatex -interaction=nonstopmode fig2-1_axi4full_channels.tex
```

`Chapter2.tex` references the `.png` by basename (e.g.
`\includegraphics{fig2-1_axi4full_channels.png}`); `main.tex`'s `\graphicspath`
includes `../Chapter2/Images/`, and `Chapter2_preview.tex` uses `../Images/`, so
the filenames resolve without copying.
