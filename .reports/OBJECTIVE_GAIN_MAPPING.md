# MAPPING: OBJECTIVE (§1.2) ↔ GAIN / PROVED (Chương 3–5)

**Nguồn:** `THESIS_FINAL_DMA_REVISED.docx` (bản mới nhất, đã bao gồm fix power ngày 2026-08-01).
**Phương pháp:** tách mỗi objective ở §1.2 thành các **atomic sub-claim** (mệnh đề nhỏ nhất kiểm tra được), rồi truy vết chuỗi bằng chứng **Implemented (Chương 2–3, thiết kế) → Proved (Chương 4, test case/bảng/hình cụ thể) → Restated (Chương 5, Kết luận)**. Chỉ đánh dấu ✅ khi có trích dẫn cụ thể (số bảng/test case), không chấp nhận "chắc là có".

**Kết quả tổng quát:** 8/8 objective có bằng chứng cho phần lõi. Rà xong phát hiện **1 mismatch thật** (đã sửa ở lượt trước — power bị bỏ sót trong Kết luận) và **2 nuance cần bạn biết** (không phải lỗi sai, mà là objective rộng hơn phạm vi đã kiểm chứng thực tế — xem mục cuối). Không có claim nào sai sự thật so với RTL/kết quả.

---

## BẢNG TỔNG HỢP (xem chi tiết từng dòng ở các mục bên dưới)

| # | Objective (§1.2) | Implemented (Ch2–3) | Proved (Ch4) | Restated (Ch5 §5.1) | Trạng thái |
|---|---|---|---|---|---|
| 1 | Dual-channel, concurrent pipeline | §3.3–3.4 | Table 4.9 TC1 (loopback, chạy đồng thời) | Bullet "Architecture and functionality" | ✅ Khớp |
| 2 | 2D frame addressing (hsize/vsize/stride) | §2.3.3, §3.3.4, Eq (2.1)–(2.3) | Table 4.9 TC2 (stride>hsize) | cùng bullet trên | ✅ Khớp |
| 3 | AXI4 compliance (Full/Lite/Stream + 4KB) | §3.2, §3.5 | Table 4.4–4.7, MM2S TC6 (4KB), Table 3.17 | cùng bullet trên | ✅ Khớp |
| 4 | CSR software control (run/reset/IOC/W1C/circular) | §3.2 (Table 3.4–3.7) | Table 4.5–4.7 (IOC, W1C, DECERR/SLVERR/LENERR, circular TC4) | cùng bullet trên | ✅ Khớp |
| 5 | Configurable RTL (Verilog 1364-2005, parameterizable) | Table 3.1/3.8/3.15/3.18 | Chỉ verify ở **1 cấu hình mặc định** | Câu mở đầu §5.1 ("parameterizable") | ⚠️ Khớp một phần — xem Nuance A |
| 6 | Functional verification (module + system) | — | Table 4.4–4.9 (27 TC) | Bullet "Functional verification" | ⚠️ Khớp với caveat đã có sẵn — xem Nuance B |
| 7 | FPGA implementation + IP packaging (timing/util/**power**/DRC + Vivado IP) | — | Table 4.10, 4.11, **4.15**, §4.7.6, Table 4.16 | Bullet "FPGA implementation" + "Reusability" | ✅ Khớp **(đã sửa thiếu power, 2026-08-01)** |
| 8 | Performance analysis (bandwidth vs Full HD + so sánh AXI DMA/VDMA; đo thật = future work) | §4.7.4 | Table 4.12, Table 4.13 | Bullet "Analytical performance evaluation" | ✅ Khớp |

---

## CHI TIẾT TỪNG OBJECTIVE

### Objective 1 — Dual-channel architecture

> *"Design two independent transfer channels... Both channels are designed to operate concurrently, enabling a continuous read–process–write processing pipeline."*

| Sub-claim | Implemented | Proved | Ghi chú |
|---|---|---|---|
| Hai kênh độc lập MM2S/S2MM | §3.3 (MM2S), §3.4 (S2MM) | Table 4.7 (MM2S, 6 TC), Table 4.6 (S2MM, 5 TC) | ✅ |
| MM2S đọc DDR → AXI4-Stream | §3.3 | Table 4.7 TC1 "Normal 2D read" | ✅ |
| S2MM nhận stream → ghi DDR | §3.4 | Table 4.6 TC1 "Normal 2D frame" | ✅ |
| **Hoạt động đồng thời**, pipeline liên tục | §4.6.1 kiến trúc loopback (4 dòng `assign` nối thẳng M_AXIS_MM2S↔S_AXIS_S2MM) | **Table 4.9 TC1**: "Both channels are configured and started **together**" — vì kiến trúc streaming qua FIFO, MM2S vẫn đang đọc dòng sau trong khi S2MM đã ghi dòng trước → đồng thời thật, không phải tuần tự | ✅ — đây là bằng chứng mạnh nhất trong 8 objective, vì test case literally chứng minh đúng claim "concurrently" |

**Kết luận:** ✅ Khớp hoàn toàn.

### Objective 2 — Two-dimensional frame addressing

> *"Develop an addressing mechanism based on hsize, vsize, and stride... correct transfer of rectangular image regions, including frame buffers with row padding."*

| Sub-claim | Implemented | Proved |
|---|---|---|
| Công thức `line_addr[i] = base + i×STRIDE` | §2.3.3, Eq (2.1)–(2.3) | — |
| Vùng chữ nhật, STRIDE ≠ HSIZE (row padding) | §3.3.4 | **Table 4.9 TC2** "Non-Contiguous Stride Transfer" — STRIDE=16B > dữ liệu hữu ích, `araddr` bước theo stride trong khi địa chỉ ghi liên tục (Fig 4.12) |

**Kết luận:** ✅ Khớp hoàn toàn — TC2 chính là bài test "row padding" mà objective mô tả.

### Objective 3 — AXI4 protocol compliance

> *"AXI4-Full master... AXI4-Lite slave... AXI4-Stream... all burst transactions satisfy the AXI4 4 KB boundary restriction."*

| Sub-claim | Implemented | Proved |
|---|---|---|
| AXI4-Full master (M_AXI_MM2S, M_AXI_S2MM) | §3.3, §3.4 | Table 4.7, Table 4.6 |
| AXI4-Lite slave (S_AXI_LITE) | §3.2 | Table 4.5 (5 TC) |
| AXI4-Stream (M_AXIS_MM2S, S_AXIS_S2MM) | §3.6 | Table 4.4 (FIFO, 7 TC) |
| 4KB boundary — mọi burst | §3.5, Table 3.17 | **MM2S TC6** "4KB burst split": SA=0x1000\_0FF0 → 2 burst AR, không vượt biên, 8 beat, `stat_ioc` (Table 4.7) |

**Kết luận:** ✅ Khớp hoàn toàn.

### Objective 4 — Software-configurable control interface

> *"CSR module... run/reset control, IOC, W1C status/error flags, optional auto-restart mode."*

| Sub-claim | Implemented | Proved |
|---|---|---|
| Run/reset qua AXI4-Lite | Table 3.4 (register map) | Table 4.5 TC1 |
| IOC qua CDC | Table 3.6 | Table 4.5 TC2 |
| W1C không ảnh hưởng bit khác | Table 3.6 | Table 4.5 TC3 |
| DECERR/SLVERR/LENERR | Table 3.6, 3.7, 3.13 | MM2S TC2/TC3 (Table 4.7), S2MM TC2/TC3 (Table 4.6), CSR TC4 |
| Auto-restart (circular) | §2.1 CIRCULAR_EN | **S2MM TC4** + **MM2S TC4** — cả hai đều test riêng 2-frame circular (Fig 4.7) |

**Kết luận:** ✅ Khớp hoàn toàn.

### Objective 5 — Configurable RTL implementation

> *"Describe the controller in Verilog (IEEE 1364-2005) with parameterizable address width, data width, maximum burst length, and FIFO depth, targeting... Zynq-7000... at 100 MHz."*

| Sub-claim | Implemented | Proved |
|---|---|---|
| Verilog IEEE 1364-2005 | Toàn bộ RTL dùng `$clog2` | ✅ đã sửa nhất quán claim "Verilog-2001"→"Verilog (IEEE 1364-2005)" ở lượt sửa trước |
| Tham số hóa ADDR_WIDTH/DATA_WIDTH/MAX_BURST/FIFO_DEPTH | Table 3.1, 3.8, 3.15, 3.18 (khai báo `parameter` trong RTL) | **⚠️ Không có** run tổng hợp/mô phỏng nào ở giá trị tham số khác mặc định. Đã kiểm tra: `MAX_BURST=16` chỉ xuất hiện như "ví dụ minh họa cho dễ đọc" ở §3.7.1, không phải một lần chạy simulation/synthesis thật với tham số đó |
| Target Zynq-7000 @ 100MHz | §2.1.2 | Table 4.11 (timing closure tại 100MHz) |

**Kết luận:** ⚠️ **Khớp một phần** — xem **Nuance A** ở cuối file. Không sai, nhưng "parameterizable" là claim rộng hơn bằng chứng thực nghiệm.

### Objective 6 — Functional verification

> *"Verify both the individual hardware modules and the complete DMA system using comprehensive self-checking simulation testbenches."*

| Sub-claim | Implemented | Proved |
|---|---|---|
| Verify từng module | — | 4 unit TB: FIFO (Table 4.4, 7 TC), CSR (Table 4.5, 5 TC), S2MM (Table 4.6, 5 TC), MM2S (Table 4.7, 6 TC) = 23 TC |
| Verify hệ thống hoàn chỉnh | — | Integration TB (Table 4.9, 4 TC) — tổng 27 TC |
| Self-checking | §4.1 | Tất cả TB dùng `$fatal`/so khớp tự động, không đọc waveform bằng tay |

**Kết luận:** ⚠️ **Khớp với caveat đã công khai từ trước** — xem **Nuance B**. Không phải lỗi mới, chỉ nhắc lại để bạn nắm đủ bức tranh khi đọc mapping này.

### Objective 7 — FPGA implementation and IP packaging

> *"Synthesize and implement... evaluate timing performance, hardware resource utilization, power consumption, and design-rule compliance, and package the controller as a reusable Vivado IP."*

| Sub-claim | Proved |
|---|---|
| Timing | Table 4.11 — WNS +0.156ns, fmax≈101.6MHz |
| Resource utilization | Table 4.10 — 7546 LUT/8050 FF/10 BRAM/0 DSP (toàn hệ thống validation; core-only chưa có — xem ghi chú) |
| **Power** | Table 4.15 — 1.407W tổng, ≈0.015W DMA — **giờ đã được restate đúng trong Kết luận (fix 2026-08-01)** |
| Design-rule compliance | §4.7.6 — 0 vi phạm DRC + methodology |
| Vivado IP reusable | §4.8.3, Table 4.16 — 5 AXI interface |

**Kết luận:** ✅ **Khớp hoàn toàn** — đây là objective vừa được sửa ở lượt trước (bullet "FPGA implementation" trong §5.1 trước đó thiếu hẳn phần "power consumption" dù dữ liệu đã có sẵn ở Table 4.15; đã bổ sung câu "...contributing an estimated 0.015 W of dynamic power out of a 1.407 W post-route system total").

*(Ghi chú không phải mismatch objective↔conclusion, mà là hạn chế đã biết từ trước: Table 4.10 là utilization của toàn hệ thống validation (PS7+interconnect+2 BRAM ctrl+DMA), chưa có bảng tách riêng core — đây là mục "D-13" còn treo trong `BAO_CAO_CHINH_SUA_THESIS.md`, cần chạy Vivado out-of-context nếu muốn có số core-only.)*

### Objective 8 — Performance analysis

> *"Analyze the theoretical transfer bandwidth... compare with bandwidth requirements of Full HD... evaluate against Xilinx AXI DMA and AXI VDMA through feature-level comparison. Experimental performance measurements on physical hardware are considered future work."*

| Sub-claim | Proved |
|---|---|
| Băng thông lý thuyết | §4.7.4 (400 MB/s peak, ≈395 MB/s sustained — đã bổ sung latency lý thuyết ở lượt sửa trước) |
| So với Full HD (1080p@30) | **Table 4.12** — 249 MB/s cần vs 395 MB/s đạt = Pass; 1080p@60/4K = Fail, đúng nhất quán (đã sửa mâu thuẫn cũ) |
| So sánh tính năng với AXI DMA/VDMA | **Table 4.13** |
| Đo thật trên board = future work | §1.4, §5.2 — khai rõ, không có claim đo thật nào lẻn vào |

**Kết luận:** ✅ Khớp hoàn toàn — objective tự giới hạn rõ ràng ("theoretical", "feature-level", đo thật deferred), và kết quả đúng y như giới hạn đó, không thừa không thiếu.

---

## HAI NUANCE CẦN BẠN QUYẾT ĐỊNH (không phải lỗi — là lựa chọn về mức độ trung thực của câu chữ)

### Nuance A — Objective 5: "parameterizable" chưa được regression-test ở tham số khác

RTL có khai báo `parameter` cho ADDR_WIDTH/DATA_WIDTH/MAX_BURST/FIFO_DEPTH (đúng, kiểm tra được trong code), nhưng **toàn bộ 27 test case, toàn bộ synthesis/timing/utilization/power đều chạy ở đúng 1 cấu hình mặc định** (DATA_WIDTH=32, MAX_BURST=256, FIFO_DEPTH=512). Không có bằng chứng nào (mô phỏng hay tổng hợp) cho thấy thiết kế còn đúng ở, ví dụ, MAX_BURST=64 hay DATA_WIDTH=64.

Đây **không phải nói dối** — "parameterizable" mô tả đúng cấu trúc RTL (tham số tồn tại, có thể đổi). Nhưng nếu hội đồng hỏi xoáy "các em có chạy thử với tham số khác không?", câu trả lời trung thực là "không, chỉ kiểm chứng ở cấu hình mặc định" — giống hệt tinh thần "không bịa số" đã áp dụng xuyên suốt các lần sửa trước.

**Không có gì cần sửa trong thesis** — đây chỉ là điều bạn nên biết trước khi có ai hỏi. Nếu muốn, có thể thêm 1 câu ngắn vào §5.1 kiểu: *"Parameterization was exercised structurally (RTL declares configurable ADDR_WIDTH/DATA_WIDTH/MAX_BURST/FIFO_DEPTH); all simulation, synthesis and timing results in this thesis were obtained at the single default configuration."* — nhưng tôi để tùy bạn, vì đây là caveat rất nhẹ và objective gốc không tuyên bố "đã test đa cấu hình".

### Nuance B — Objective 6: 2/6 module không có unit-TB riêng

`addr_prep_4kb` và `dmac_pulse_cdc` không có testbench độc lập — chỉ được kiểm gián tiếp qua MM2S TC6 và CSR TC2. **Đây KHÔNG phải phát hiện mới** — đã được xử lý ở lượt sửa Critical trước đó (mục C-07 trong `BAO_CAO_CHINH_SUA_THESIS.md`): Abstract và §4.1.1 đã viết lại chính xác thành *"four unit-level testbenches... addr_prep_4kb and pulse-CDC are exercised through MM2S TC6 and the CSR testbench, respectively"* — không còn tuyên bố "covering every sub-module independently" nữa.

Vì vậy Objective 6 ("verify individual hardware modules") vẫn đúng về mặt tinh thần (mọi module ĐỀU được verify, chỉ khác là 2/6 module verify gián tiếp thay vì có TB riêng) — và văn bản thân bài đã minh bạch hóa đúng sự khác biệt này rồi. Không cần sửa thêm.

---

## TÓM TẮT CHO BẠN

- **1 mismatch thật đã tìm và sửa:** Objective #7 (power) — xong.
- **6/8 objective khớp hoàn toàn**, mỗi mệnh đề đều truy được về ít nhất 1 bảng/test case cụ thể trong Chương 4.
- **2/8 objective (5, 6) khớp với nuance đã biết** — không phải lỗi, không cần sửa bắt buộc; đã ghi rõ để bạn tự quyết có muốn thêm câu caveat hay không.
- Không phát hiện thêm claim nào trong §1.2 vượt quá bằng chứng thực tế theo kiểu "nói một đằng làm một nẻo" như trường hợp power.
