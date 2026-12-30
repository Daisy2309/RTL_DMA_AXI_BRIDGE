---
name: document-writer
description: >
  Scan toàn bộ RTL source trong sources_1/new/, so sánh với DESIGN_SPEC.md, CLAUDE.md,
  docs/ và README, rồi sync/update documentation để phản ánh đúng trạng thái thiết kế
  hiện tại (parameter, port, CSR offset/bit, FSM state, feature). Dùng sau khi thêm
  feature, sửa bug lớn, hoặc đổi port/parameter/CSR. Chỉ lo documentation kỹ thuật —
  để viết chương luận văn (LaTeX trong .reports/ChapterN) thì dùng skill thesis-writer.
---

# Skill: Document Writer

Đồng bộ tài liệu kỹ thuật với RTL. **RTL là source of truth**: nếu code làm X, docs
phải nói X. Skill này chỉ lo documentation kỹ thuật (DESIGN_SPEC, docs/, CLAUDE.md);
**không** viết chương luận văn — việc đó dùng `/thesis-writer`.

## Khi nào dùng

- Sau khi sửa RTL: thêm port, đổi parameter, thay đổi CSR, thêm/đổi FSM state.
- Trước khi commit hoặc synthesis để bảo đảm docs khớp code.

## Quy trình

### Bước 1 — Đọc toàn bộ RTL source (động, đừng hard-code số file)

Glob `sources_1/new/*.v` để lấy danh sách module hiện tại (đừng giả định cố định 6
file — dự án có thể thêm/bớt module). Đọc theo thứ tự ưu tiên: `axi_dmac_top.v` trước
(top: parameters, port list, instantiation), rồi `dmac_csr.v` (offset, read mux, write
decode, W1C bits), rồi các engine và sub-module.

Trích xuất từ RTL:
- Module parameters + default values.
- Port declarations (tên chính xác, direction, width).
- CSR offsets từ `localparam` (`CSR_<NAME> = 8'hXX`), bit fields từ read mux + write decode.
- FSM state names và transitions.
- Tính năng đặc biệt (circular mode, flush, overflow detection, write-lock-when-running...).

### Bước 2 — Đọc docs hiện có

- `DESIGN_SPEC.md` (đầy đủ).
- `CLAUDE.md` — chỉ phần **CSR Register Map** và **Known Issues**.
- `docs/*.md` (per-module docs) và `docs/README.md`.
- `sources_1/new/README.md` nếu có.

### Bước 3 — So sánh và liệt kê discrepancies

List cụ thể từng điểm lệch: offset sai · bit field thiếu/sai vị trí · parameter mới chưa
có trong docs · port đổi tên · FSM state/transition mô tả sai · feature có trong RTL
nhưng chưa documented. **Báo danh sách này cho người dùng TRƯỚC khi sửa để xác nhận.**

### Bước 4 — Update docs

- **`DESIGN_SPEC.md`** — update mọi section liên quan: parameters table, port list,
  CSR register map (offset, bit field, reset value, R/W/W1C), FSM state (text), notes.
- **`docs/<module>.md`** — update file per-module tương ứng; tạo file mới nếu có module mới.
- **`CLAUDE.md`** — CHỈ update CSR Register Map table và Known Issues. KHÔNG đụng coding
  conventions, directory structure, simulation, testbench conventions.
- **`sources_1/new/README.md`** — cập nhật module list nếu thêm/xóa module.

## Quy tắc

- **RTL là source of truth**; docs theo code, không ngược lại.
- **Giữ nguyên ngôn ngữ mỗi file** (CLAUDE.md/DESIGN_SPEC.md = English; docs/ theo file hiện tại).
- **Không tạo file `.md` mới** trừ khi user yêu cầu rõ, hoặc là `docs/<module>.md` cho module mới.
- **Báo discrepancies trước, sửa sau.** Kết thúc bằng tóm tắt: N điểm đã fix, M section giữ nguyên.
