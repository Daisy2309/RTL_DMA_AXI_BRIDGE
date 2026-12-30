---
name: ip-package-update
description: >
  Cập nhật tcl/package_axi_dmac_ip.tcl và ip_repo/axi_dmac_top_1.0/ sau khi thêm,
  xóa, hoặc đổi tên RTL module hoặc port trong axi_dmac_top. Script cần tìm đúng
  5 AXI interfaces (S_AXI_LITE, M_AXI_MM2S, M_AXI_S2MM, M_AXIS_MM2S, S_AXIS_S2MM).
  Dùng khi thêm module mới vào top-level hoặc thay đổi port list của axi_dmac_top.
---

# Skill: Cập nhật IP Packaging

> **Phân vai:** skill này giúp **sửa** `tcl/package_axi_dmac_ip.tcl` và các file trong
> `ip_repo/axi_dmac_top_1.0/xgui/`. Bước **chạy** packaging phải do người dùng thực thi
> trong **Vivado Tcl Console** (Claude không gọi được Vivado). Sau khi sửa script, đưa
> đúng lệnh `source {...}` cho người dùng và yêu cầu dán log về để kiểm tra 5 interface.

## Khi nào cần chạy skill này

- Thêm/xóa module vào `axi_dmac_top.v` (instance mới)
- Thêm/đổi/xóa port của `axi_dmac_top` (đặc biệt là AXI ports)
- Muốn cập nhật version IP từ 1.0 lên 1.1, v.v.
- Sau khi fix bug lớn và muốn re-package để dùng trong Block Design

## Cấu trúc IP hiện tại

```
ip_repo/
└── axi_dmac_top_1.0/
    ├── component.xml          ← IP-XACT definition (auto-generated, đừng edit tay)
    ├── xgui/
    │   └── axi_dmac_top_v1_0.tcl   ← GUI parameters: ADDR_WIDTH, DATA_WIDTH, FIFO_DEPTH, MAX_BURST
    └── src/                   ← Copy của RTL files (auto-copied khi package)
        ├── axi_dmac_top.v
        ├── dmac_csr.v
        ├── mm2s_engine.v
        ├── s2mm_engine.v
        ├── axi_stream_fifo.v
        └── addr_prep_4kb.v
```

## Quy trình cập nhật

### Bước 1 — Cập nhật RTL trước

Sửa `sources_1/new/*.v` theo yêu cầu. Đảm bảo:
- `axi_dmac_top` là top module trong Vivado sources_1
- Tất cả port names vẫn theo convention: `s_axil_*`, `m_axi_mm2s_*`, `m_axi_s2mm_*`, `m_axis_mm2s_*`, `s_axis_s2mm_*`

### Bước 2 — Cập nhật tcl/package_axi_dmac_ip.tcl (nếu cần)

Chỉ cần sửa khi thay đổi version hoặc thêm/xóa AXI interface:

```tcl
# Đổi version:
set_property version 1.1 $core

# Nếu thêm AXI interface mới, thêm vào đây:
ipx::infer_bus_interfaces $core
# Script tự động infer, kiểm tra output log xem có đủ 5 interface không
```

### Bước 3 — Chạy trong Vivado Tcl Console

```tcl
source {D:/LVTN_DMA/DMA_MM_S_BRIGDE/DMA_MM_S_BRIGDE.srcs/tcl/package_axi_dmac_ip.tcl}
```

### Bước 4 — Kiểm tra output log

Script sẽ in:
```
INFO: inferred AXI/AXI-Lite/AXI-Stream interfaces: S_AXI_LITE M_AXI_MM2S M_AXI_S2MM M_AXIS_MM2S S_AXIS_S2MM
INFO: axi_dmac_top packaged at .../ip_repo/axi_dmac_top_1.0
```

Nếu thấy `WARNING: expected 5 AXI-family interfaces ... found N` → mở IP Packager GUI,
tab "Ports and Interfaces", map thủ công các port bị miss.

## Nếu thêm module mới vào top (ví dụ: thêm `pixel_scaler`)

1. Thêm instance trong `axi_dmac_top.v`
2. Nếu module có AXI interface riêng ra ngoài top → thêm port vào `axi_dmac_top`
3. Nếu chỉ là internal sub-module (không có port ra ngoài top) → không cần sửa TCL,
   chỉ cần re-run script để sync `ip_repo/src/`
4. Cập nhật `CLAUDE.md` phần "RTL Modules" nếu là module quan trọng

## Nếu thêm parameter mới vào top

Cập nhật `ip_repo/axi_dmac_top_1.0/xgui/axi_dmac_top_v1_0.tcl`:

```tcl
# Thêm parameter mới
ipgui::add_param $IPINST -name "TEN_PARAM" -parent $Page0
set_property display_name "Ten hien thi" [ipgui::get_guiparamspec -name "TEN_PARAM" -of $IPINST]
```
