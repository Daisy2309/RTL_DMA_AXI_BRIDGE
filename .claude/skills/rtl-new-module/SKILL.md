---
name: rtl-new-module
description: >
  Tạo module Verilog-2001 mới từ đầu đúng template dự án AXI DMA: header Xilinx,
  module parameters, port theo AXI prefix convention (m_axi_, m_axis_, s_axis_, cfg_,
  stat_), FSM 3-always-block (sequential / combinatorial next_state / datapath),
  binary localparam state encoding, async rst_n + sw_reset, và quy tắc mixed
  sync/async reset cho BRAM-control cone. Dùng khi cần file .v mới cho engine hoặc
  sub-module. Skeleton ở templates/module_template.v.
---

# Skill: Tạo Module RTL Mới

Tạo file Verilog-2001 mới tại `sources_1/new/<module>.v` đúng convention dự án.
Tên file = tên module (snake_case).

## Quy trình

1. **Xác nhận với người dùng**: tên module, chức năng, danh sách port (đặc biệt có
   AXI master/slave/stream interface nào ra ngoài không).
2. **Đọc** [templates/module_template.v](templates/module_template.v) làm skeleton.
   Đọc thêm 1 module engine hiện có (`sources_1/new/mm2s_engine.v` hoặc
   `s2mm_engine.v`) nếu cần tham chiếu pattern AXI cụ thể — RTL hiện có là chuẩn vàng.
3. **Sinh file** `sources_1/new/<module>.v`: thay `<module>`, parameters, port list,
   state encoding, và logic. Xóa block AXI không dùng.
4. **Add vào Vivado**: nhắc người dùng Add Sources → Add Files.
5. Nếu module được instantiate vào `axi_dmac_top.v` → chạy `/ip-package-update` để
   sync `tcl/package_axi_dmac_ip.tcl` và `ip_repo/`.

## Quy tắc bắt buộc

- **Verilog-2001 thuần**: `always @(*)` (không `always_comb`), không `logic`,
  `unique/priority case`, `interface`, `string`, `automatic`. Không `$clog2` trong
  port declaration (chỉ trong localparam). Không `$display` trong RTL.
- **FSM 3-always-block**: sequential (`state <= next_state`), combinatorial
  (`always @(*)` có `default: next_state = ST_IDLE`), datapath riêng.
- **`sw_reset` luôn gập vào điều kiện reset của FSM**: `if (!rst_n || sw_reset)`.
- **stat_* là one-shot pulse**: mọi `output reg stat_*` phải `<= 1'b0` mặc định mỗi
  cycle (đặt ở đầu nhánh `else`), trừ `stat_idle`/`stat_halted` là level.
- **Naming**: port prefix `m_axi_`, `m_axis_`, `s_axis_`, `cfg_`, `stat_`, `clk`,
  `rst_n`; state `ST_<NAME>` uppercase; localparam UPPER_SNAKE_CASE.

## Quy tắc RESET (mixed sync/async — bắt buộc đúng, xem CLAUDE.md)

`rst_n` active-low đã được `proc_sys_reset` đồng bộ về `clk`, nên async/sync tương đương
về hành vi — nhưng **vị trí** quyết định DRC:

- **Sync reset** (`always @(posedge clk)`, test `if (!rst_n ...)` BÊN TRONG): MỌI register
  nằm trong combinational cone lái chân control của RAMB36 — address, write-enable
  (`WEBWE`), read-enable (`ENARDEN`). Bắt buộc để clear DRC **REQP-1839**. Áp dụng cho
  toàn bộ register của engine (mm2s/s2mm) và khối con trỏ/`bram_out_valid` của FIFO.
- **Async reset** (`always @(posedge clk or negedge rst_n)`): mọi register KHÔNG chạm
  control của BRAM — CSR, addr_prep, status/sticky.

Khi tạo module mới: **nếu register của nó lái control BRAM → dùng sync reset cho
block đó**, còn lại async. Template mặc định là async (FSM thường không nằm trong
BRAM cone); chuyển block sang sync nếu cần.
