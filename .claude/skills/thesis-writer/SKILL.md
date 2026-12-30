---
name: thesis-writer
description: >
  Viết / chỉnh sửa nội dung luận văn tốt nghiệp (LVTN) cho project AXI DMA theo template
  chính thức trường HCMUTE hmcutethesis. Chapter canonical sống trong từng folder riêng
  .reports/ChapterN/Report_Structure/ChapterN.tex (\chapter form, body tiếng Anh, nhãn cấu
  trúc English); theme machinery (hmcutethesis.sty, main.tex, references.bib IEEEtran) ở
  .reports/themeLatex/ và \input các chapter đó; mỗi chapter có ChapterN_preview.tex để
  compile lẻ và ChapterN_draft_en.tex backup. Dùng khi viết/sửa mục luận văn, thêm
  figure/bảng/equation/citation, hoặc tổng hợp kết quả synthesis/benchmark. RTL và report là
  source of truth, KHÔNG bịa số. Khác với document-writer (sync tài liệu kỹ thuật).
---

# Skill: Thesis Writer (LVTN — HCMUTE hmcutethesis)

Soạn nội dung học thuật cho luận văn tốt nghiệp theo template trường **ĐH Sư phạm Kỹ thuật
TP.HCM** (`hmcutethesis.sty`). Skill này viết **văn bản mô tả thiết kế** (prose, bảng, hình,
công thức, LaTeX) — không sửa RTL, không sửa tài liệu kỹ thuật (việc đó là `document-writer`).

**Nguyên tắc tối thượng: RTL và report là source of truth, KHÔNG bịa số.** Mọi giá trị
đo (timing, utilization, throughput, FPS, power) phải lấy từ artifact thật; chưa có →
placeholder `\todo{}`, không đoán.

## Layout & quyết định đã chốt (bám sát)

1. **Chapter canonical nằm trong folder riêng** — KHÔNG sửa bản copy trong `themeLatex/chapters/`:
   - `.reports/ChapterN/Report_Structure/ChapterN.tex` = bản **chính thức** (hmcutethesis,
     bắt đầu `\chapter{...}`, không preamble). Đây là file `main.tex` `\input`. **Sửa ở đây.**
   - `ChapterN_preview.tex` = driver compile lẻ 1 chương (`pdflatex ChapterN_preview.tex`).
   - `ChapterN_draft_en.tex` = backup bản nháp English standalone cũ (booktabs). **Đừng ghi đè.**
   - `chN_00_outline.md` + `chN_<NN>_<topic>.md` = nội dung/cấu trúc per-section (Markdown).
   - `themeLatex/` chỉ chứa máy theme: `hmcutethesis.sty`, `main.tex`, `references.bib`, và
     stub mẫu `chapters/Chapter1|2|5.tex` + `frontmatter.tex`.
2. **Ngôn ngữ**: body **tiếng Anh** trong template Việt; nhãn cấu trúc đã English-hoá trong
   `main.tex` (`\contentsname` → Contents …); cross-ref `Fig.~\ref`/`Table~\ref`/`Eq.~(\ref)`.
   **Giữ tiếng Việt**: tên trường trên cover trong `hmcutethesis.sty` (đừng dịch, đừng sửa .sty).

## Trước khi viết — luôn làm

1. Đọc [reference.md](reference.md) (layout đầy đủ, cover commands, style figure/table/
   equation/citation, bảng source-of-truth, lệnh build).
2. **Mở chapter đã sync làm mẫu vàng**: `.reports/Chapter3/Report_Structure/Chapter3.tex`
   (cấu trúc `\chapter/\section` UPPERCASE, bảng `|p{}|`+`\hline`, `lstlisting[style=verilog]`,
   equation, cross-ref English). Bám sát style/độ sâu/đánh số đó.
3. Đọc đúng **source of truth** cho nội dung sắp viết (xem bảng trong reference.md).

## Workflow theo loại việc

### A. Viết / sửa một mục chương

1. Sửa file canonical `.reports/ChapterN/Report_Structure/ChapterN.tex` (KHÔNG phải themeLatex).
   Giữ nó dạng `\chapter{}` thuần (không thêm `\documentclass`) để cả `main.tex` lẫn
   `ChapterN_preview.tex` đều `\input` được.
2. Viết `\section`/`\subsection` tiếng Anh; bảng `|p{}|`+`\hline` (`\caption` phía trên,
   `\footnotesize`, `\arraystretch{1.5}`); equation `\label{eqNN}`; cross-ref English.
3. Cập nhật section markdown `chN_<NN>_<topic>.md` + `chN_00_outline.md` tương ứng để giữ
   layer quản lý cấu trúc đồng bộ.

### B. Thêm figure

1. Đặt hình vào `.reports/ChapterN/Images/` (`figN-M_<name>.pdf/.png`; TikZ source
   `figN-M_<name>.tex` + `\input{tikzstyles}`). Cập nhật `Images/README.md`.
2. Trong `ChapterN.tex` tham chiếu **basename** (`\includegraphics{figN-M_<name>.png}`) —
   `main.tex` đã set `\graphicspath{...{../ChapterN/Images/}...}` nên tự resolve, không cần copy.
   Figure float `\begin{figure}[!t]…\caption{…}\label{fig:…}`.

### C. Draft từ RTL / tổng hợp kết quả

- Từ RTL: đọc module → prose + bảng + hình; dùng đúng thuật ngữ trong `DESIGN_SPEC.md`/`docs/`.
- Tổng hợp kết quả: lấy số từ report thật (chạy `/synthesis-analyzer` để trích WNS/TNS/util/DRC).
  Lưu ý cấu hình canonical hiện tại là **MAX_BURST=256 / FIFO_DEPTH=512**, số khớp report `_256`.

### D. Citation / code

- Citation: `\cite{key}` + thêm entry vào `.reports/themeLatex/references.bib` (IEEEtran).
- Code Verilog: `\begin{lstlisting}[style=verilog]` (style đã có sẵn trong `main.tex` và
  trong `ChapterN_preview.tex`); ASCII art dùng `[style=ascii]`.

## Quy tắc bắt buộc

- **Sửa chapter canonical trong `.reports/ChapterN/Report_Structure/ChapterN.tex`**, không
  sửa bản trong `themeLatex/chapters/`. Giữ `ChapterN.tex` dạng `\chapter{}` thuần.
- **Body English, nhãn cấu trúc English; cover/tên trường giữ tiếng Việt; KHÔNG sửa .sty.**
- **Không bịa số đo** — pull từ RTL/report; chưa có thì `\todo{}`/placeholder.
- **Không đổi RTL hay docs kỹ thuật** từ skill này (dùng `document-writer`/`/rtl-*`).
- **Đừng ghi đè `ChapterN_draft_en.tex`** (backup). `.reports/` không được git track → backup
  trước khi ghi đè bất kỳ chapter nào.
- Bảng dùng `\hline` (không booktabs); figure tham chiếu basename; equation có `\label`.
- **Không renumber** figure/table/section đã có trừ khi được yêu cầu (vỡ cross-reference).
- Bám **chapter đã sync làm mẫu vàng** — copy style trước khi sáng tạo.
