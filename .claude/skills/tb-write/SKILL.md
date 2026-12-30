---
name: tb-write
description: >
  Viết mới hoặc sửa testbench Verilog-2001 cho project AXI DMA theo chuẩn dự án.
  Dùng khi tạo TB mới, thêm test case, kết nối port mới của DUT vào TB, hoặc fix TB
  bị hang/sai. Cung cấp: task AXI-Lite (axi_lite_write/read), task wait_for_irq có
  timeout + $fatal, format $display "[%0t] ...", drive run/sw_reset trên negedge,
  $finish ở cuối. Template đầy đủ ở templates/tb_template.v.
---

# Skill: Viết / Sửa Testbench

Viết testbench Verilog-2001 cho các module trong `sources_1/new/` theo đúng convention
dự án. Testbench đặt tại `sim_1/new/tb_<module>.v`.

## Quy trình

1. **Xác định DUT**: đọc `sources_1/new/<module>.v` để lấy **danh sách port chính xác**
   (tên, direction, width) và các tín hiệu `stat_*`/`cfg_*` cần kích/quan sát. Không
   bao giờ đoán port — port mới thêm vào engine phải được nối, nếu không TB hang.
2. **Xác định test cases** cần phủ (happy path + corner: vsize/hsize=0, partial last
   beat, early-TLAST, decerr/slverr, circular...).
3. **Sinh file** `sim_1/new/tb_<module>.v` dựa trên `templates/tb_template.v` (đọc file
   đó để lấy skeleton: task AXI-Lite, wait_for_irq, stimulus). Thay `<module>`, port
   list, và thân từng test case.
4. **Thêm vào Vivado**: Add Sources → Simulation Sources (nhắc người dùng nếu cần).

> Template đầy đủ: [templates/tb_template.v](templates/tb_template.v). Đọc nó trước khi
> viết file mới thay vì tái tạo từ trí nhớ.

## Khi SỬA một TB bị lỗi (không phải viết mới)

1. Đọc file TB hiện tại + DUT để tìm điểm lệch.
2. Các lỗi thường gặp, theo thứ tự nghi ngờ:
   - **Poll sai tín hiệu**: TB chờ một `stat_*` cũ trong khi DUT đã chuyển sang
     `stat_*` mới (ví dụ engine thêm port mới → early-TLAST set `stat_lenerr` chứ
     không còn set `stat_decerr`). Phải khai báo `wire stat_<moi>`, nối
     `.stat_<moi>(stat_<moi>)`, đổi target của vòng poll.
   - **Port mới của DUT để floating** → kết quả sim không xác định.
   - **`run`/`sw_reset` drive trên `@(posedge clk)`** → mất rising-edge, engine kẹt
     `ST_IDLE`, mọi `stat_*` timeout (xem Quy tắc bên dưới).
   - **Vòng `while (cond) @(posedge clk)` không có cap** → hang khi cond không tới.
3. Sửa tối thiểu, giữ nguyên các test case đang PASS và ngôn ngữ display của file.

## Quy tắc bắt buộc

- **Drive `run`/`sw_reset` trên `@(negedge clk)`, KHÔNG bao giờ `@(posedge clk)`.**
  Engine khởi động trên `run && !run_d`; đổi `run` ở posedge đua với lúc engine sample
  → rớt cạnh lên → engine kẹt `ST_IDLE` (im lặng, mọi `stat_*` timeout). `tb_axi_dmac_top`
  drive `run` qua CSR (AXI-Lite) nên ra từ register; unit TB drive trực tiếp PHẢI dùng negedge.
- **Timeout trên mọi vòng chờ**: không dùng `while (cond) @(posedge clk)` không giới hạn
  — dùng pattern `wait_for_irq`/đếm cycle có `$fatal` khi quá hạn.
- **Không để port DUT floating**: mọi port phải được nối (input mới: `1'b0` hoặc signal).
- **`$fatal(1, "...")` cho assertion fail** — không dùng `$error` hay chỉ `$display`.
- **Khai báo biến `integer` trước `begin`** (Verilog-2001, không khai báo giữa block).
- **Verilog-2001 thuần**: không `automatic`, `string`, `fork-join_none`, `always_comb`.
- **Giữ nguyên ngôn ngữ display** của file đang sửa (tiếng Việt hay English) — preserve.
- **`$display("[%0t] CATEGORY: message", $time)`** cho mọi output có timestamp;
  `$finish` sau khi tất cả test case PASS.
