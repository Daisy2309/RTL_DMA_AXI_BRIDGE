# thesis-writer — Reference & Conventions

Detailed conventions for the LVTN graduation thesis. SKILL.md loads this only when
needed (progressive disclosure). **Gold standard:** for theme/style open
`.reports/themeLatex/` (the `.sty` + sample stub chapters); for chapter content+format
open an already-synced chapter `.reports/Chapter3/Report_Structure/Chapter3.tex`.

## 0. Canonical layout — chapters live in their own folders (decided)

Each real chapter is **managed in its own folder** `.reports/ChapterN/Report_Structure/`
(so the per-section structure is easy to manage). The hmcutethesis theme machinery lives
in `.reports/themeLatex/` and pulls chapters in via `\input` (relative path). Per chapter:

| File (in `.reports/ChapterN/Report_Structure/`) | Role |
|--------------------------------------------------|------|
| `ChapterN.tex` | **CANONICAL** hmcutethesis chapter — starts at `\chapter{...}`, English body, template tables/figures. This is what `themeLatex/main.tex` `\input`s. Edit HERE. |
| `ChapterN_preview.tex` | Stand-alone driver (`\documentclass`+packages+`\setcounter`+`\input{ChapterN.tex}`) to compile a single-chapter PDF: `pdflatex ChapterN_preview.tex`. |
| `ChapterN_draft_en.tex` | Backup of the earlier standalone English draft (booktabs, standalone preamble). Source content reference; not built. |
| `chN_00_outline.md`, `chN_XX_topic.md` | Per-section content/structure in Markdown — the layer the user manages. |
| `../Images/` (i.e. `.reports/ChapterN/Images/`) | Figures `figN-M_name.pdf/.png/.tex` (TikZ) + `tikzstyles.tex`. |

**Rules:** Edit the canonical `ChapterN.tex` in the per-chapter folder, NOT a copy in
`themeLatex/chapters/`. Keep `ChapterN.tex` pure (`\chapter{}` form, no `\documentclass`)
so both `main.tex` and `ChapterN_preview.tex` can include it. Don't overwrite
`ChapterN_draft_en.tex` (the backup). The `.reports/` tree is **untracked by git** — always
back up before overwriting a chapter.

## 1. Language (decided)

**Body prose = English**, packaged inside the Vietnamese `hmcutethesis` template.
Switch the **structural labels** to English (they default to Vietnamese in `main.tex`):

```latex
\renewcommand{\contentsname}{Contents}
\renewcommand{\listfigurename}{List of Figures}
\renewcommand{\listtablename}{List of Tables}
\renewcommand{\chaptername}{Chapter}
\renewcommand{\bibname}{References}
```

English cross-references: `Fig.~\ref{...}`, `Table~\ref{...}`, `Eq.~(\ref{...})`
(Track B convention) — NOT the template-sample's `Hình~\ref`/`Bảng~\ref`.
Front-matter chapter titles in English: `\chapter*{Declaration}`, `\chapter*{Acknowledgments}`,
`\chapter*{Abstract}` (template sample uses Lời Cam Đoan / Lời Cảm Tạ / Tóm Tắt).

**Keep Vietnamese (do not translate):** the institutional cover text baked into
`hmcutethesis.sty` — "BỘ GIÁO DỤC VÀ ĐÀO TẠO", "TRƯỜNG ĐẠI HỌC SƯ PHẠM KỸ THUẬT
THÀNH PHỐ HỒ CHÍ MINH" (the official university name) and the cover layout. The
`abbreviation` environment header "Danh sách các từ viết tắt" is hardcoded in the `.sty`;
leave it, or override locally only if the user asks.

## 2. hmcutethesis theme machinery & assembly

```
.reports/themeLatex/                 # THEME machinery only (not the real chapter content)
├── main.tex            # build entry: documentclass book 12pt, \usepackage{hmcutethesis}
│                       #   \input's Ch3/Ch4 from ../ChapterN/Report_Structure/ChapterN.tex
├── hmcutethesis.sty    # school style: \thesislayout, cover commands, abbreviation env
├── references.bib      # BibTeX, \bibliographystyle{IEEEtran}
├── fig/                # extra figures (real Ch3/Ch4 figs resolve via \graphicspath to
│                       #   ../Chapter3/Images, ../Chapter4/Images)
└── chapters/           # ONLY stubs still on the sample: Chapter1/2/5, frontmatter, appendix
    ├── frontmatter.tex # \chapter*{Declaration / Acknowledgments / Abstract}
    ├── Chapter1.tex, Chapter2.tex, Chapter5.tex
    └── (appendix.tex — referenced by main.tex but MISSING; create or comment the \include)

.reports/Chapter3/Report_Structure/Chapter3.tex   # CANONICAL Ch3 (see §0) — main.tex \input's this
.reports/Chapter4/Report_Structure/Chapter4.tex   # CANONICAL Ch4
```

`main.tex` (already present — edit, don't recreate): preamble loads `listings`+`xcolor`
with `\lstdefinestyle{verilog}`/`{ascii}`, sets `\graphicspath{{fig/}{../Chapter3/Images/}
{../Chapter4/Images/}...}`, and English structural labels (`\contentsname` → Contents …).
Cover metadata via `\ctname{<title>}`, `\cstuname{<student>}`, `\creport{<report type>}`,
`\cnganh{<major>}`, `\csSuperviseA{<supervisor>}`, `\cttime{<month, year>}`, then
`\coverpage`/`\subcoverpage`; `\frontmatter` → `\include{chapters/frontmatter}`;
`\tableofcontents`/`\listoffigures`/`\listoftables`; `abbreviation` env; `\mainmatter` then
`\include{chapters/Chapter1|2|5}` + `\input{../ChapterN/Report_Structure/ChapterN.tex}` for
Ch3/Ch4; `\bibliography{references}`; `\appendix`.

> `themeLatex/` still has **template sample content** (a different student's spectrum-sensing
> project) in `main.tex` cover metadata, `frontmatter.tex`, `abbreviation` list, `references.bib`,
> and `chapters/Chapter1|2|5.tex`. Replace these with AXI DMA content; **keep** `hmcutethesis.sty`,
> the command set, and the structure. Do not edit `hmcutethesis.sty` unless explicitly asked.

### Sectioning & elements (match the template sample exactly)

- Headings: `\chapter{TITLE}` (numbered), `\section{...}`, `\subsection{...}`,
  `\subsubsection{...}`. The sample uppercases chapter/section titles — match that.
- **Figure**:
  ```latex
  \begin{figure}[!t]            % use figure* for full-width / two-column spanning
    \centering
    \includegraphics[height=0.3\textwidth]{fig/<name>.pdf}
    \caption{<English caption>.}
    \label{<label>}
  \end{figure}
  ```
  Sub-figures via `\subfigure[]{...\label{..}}` (the `subfigure` package is loaded).
- **Table** (template style — manual rules, caption ABOVE):
  ```latex
  \begin{table}[h!]
    \footnotesize
    \renewcommand{\arraystretch}{1.5}
    \centering
    \caption{<English caption>.}
    \begin{tabular}{|p{5cm}|p{5cm}|}
      \hline
      \textbf{Col A} & \textbf{Col B} \\ \hline
      ... & ... \\ \hline
    \end{tabular}
    \label{<label>}
  \end{table}
  ```
- **Equation**: `\begin{equation} ... \label{eqNN} \end{equation}`; reference `(\ref{eqNN})`.
- **Citation**: `\cite{key}`; add entries to `references.bib`; style is `IEEEtran`.
- Packages in `main.tex`: `amsmath, amssymb, graphicx, subfigure, multirow, hyperref,
  textcomp, epsfig, setspace`, plus `listings`+`xcolor` with `\lstdefinestyle{verilog}`
  and `\lstdefinestyle{ascii}` already defined (added during the Ch3/Ch4 sync). Verilog
  code: `\begin{lstlisting}[style=verilog]`; ASCII art: `[style=ascii]`. No `booktabs`
  (tables use the manual `\hline` style above).

### Figures

AXI DMA figures live in `.reports/ChapterN/Images/` as `figN-M_<name>.pdf/.png` (TikZ).
They resolve automatically: `main.tex` sets `\graphicspath{...{../Chapter3/Images/}
{../Chapter4/Images/}...}`, so reference figures by **basename only**
(`\includegraphics{figN-M_<name>.png}`) — no copying needed. For single-chapter preview,
`ChapterN_preview.tex` sets `\graphicspath{{../Images/}{./}}`. TikZ sources +
`tikzstyles.tex` + build commands are documented in `.reports/ChapterN/Images/README.md`.

### Build

Full thesis:
```powershell
cd .reports/themeLatex
pdflatex -interaction=nonstopmode main.tex
bibtex main
pdflatex -interaction=nonstopmode main.tex
pdflatex -interaction=nonstopmode main.tex
```
Single chapter preview:
```powershell
cd .reports/Chapter3/Report_Structure
pdflatex -interaction=nonstopmode Chapter3_preview.tex
```
(Claude can run `pdflatex`/`bibtex` via Bash if on PATH; otherwise give the user the commands.)

## 3. Per-section Markdown + the English draft backup

In each `.reports/ChapterN/Report_Structure/`: the per-section content lives in
`chN_00_outline.md` (outline) + `chN_<NN>_<topic>.md` (one file per section) — this is the
structure-management layer the user edits. Authoring flow: outline → section markdown →
figures → reflect into the canonical `ChapterN.tex` (hmcutethesis form, see §0). The earlier
standalone English draft is preserved as `ChapterN_draft_en.tex` (booktabs, standalone
preamble) — a content reference; do not build or overwrite it.

## 4. Source-of-truth & numerical integrity (critical)

The thesis must not contain invented numbers. Pull every concrete value from a real
artifact and keep it traceable:

| Content | Source of truth |
|---------|-----------------|
| Ports / parameters / FSM states / CSR bits | `sources_1/new/*.v` (read the RTL) |
| Register map / offsets | `dmac_csr.v` localparams + `CLAUDE.md` CSR map |
| Timing (WNS/TNS/WHS), utilization (LUT/FF/BRAM/DSP) | Vivado `.rpt` (use `/synthesis-analyzer`) |
| DRC / methodology | `DRC_*.txt`, `methodology_report*.txt` |
| Benchmark throughput / latency / FPS | `.reports/bench_*.txt`, `.reports/benchmark_plan.md` |
| Verification results (pass/fail, TC count) | `CLAUDE.md` Verification Status + `sim_1/new/tb_*.v` |
| Power | `power_power_1*` report |

If a number is not yet available, write an explicit placeholder/`\todo{}` — never guess.

## 5. Chapter map (canonical = ChapterN.tex synced to hmcutethesis)

- **Chapter 3** — Micro-architecture & block diagrams (AXI theory, DMA theory, system
  arch, dmac_csr, mm2s, s2mm, addr_prep_4kb, axi_stream_fifo, data-flow). 18 figures (all
  real PNGs in `Chapter3/Images/`), ~28 tables. Documents the **MAX_BURST=256 / FIFO_DEPTH=512**
  config. See `ch3_00_outline.md`.
- **Chapter 4** — Verification & implementation (sim env, per-TB sections, synthesis,
  implementation). Numbers verified against the `_256` reports (WNS +0.156 ns, LUT 7546,
  power 1.407 W, DRC 0). **All 14 figures are still TODO placeholders.** See `ch4_00_outline.md`
  and `.reports/Chapter4/ch4_plan.md`.

## 6. Don't

- Don't invent measured numbers (timing/util/throughput) — pull from reports.
- Don't change RTL or technical docs from here (that's `document-writer`); thesis prose
  describes the design, it doesn't redefine it.
- Don't edit `hmcutethesis.sty` or translate the institutional cover (official university name).
- Don't overwrite `ChapterN_draft_en.tex` (the backup); edit the canonical `ChapterN.tex`.
  `.reports/` is untracked by git — back up before overwriting a chapter.
- Don't renumber existing figures/tables/sections unless explicitly asked (breaks refs).
