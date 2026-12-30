# TÀI LIỆU GỐC ĐỂ HOÀN THÀNH BIÊN BẢN SỬA ĐỔI, BỔ SUNG LUẬN VĂN

**Mục đích file này:** cung cấp đầy đủ nội dung TRƯỚC/SAU, vị trí, số liệu và căn cứ cho 2 mục bạn cần đưa vào biên bản chính thức. File này KHÔNG phải là biên bản (không có tiêu đề trường/khoa, không có bảng ký tên) — bạn copy nội dung cột "Nội dung đã bổ sung" vào mẫu biên bản của Khoa.

**Đã kiểm tra lại toàn bộ trước khi viết file này** (pandoc re-extract `THESIS_FINAL_DMA_REVISED.docx` + grep xác nhận từng đoạn, 0 mojibake): **cả 2 mục đều đã được bổ sung vào thesis, đúng vị trí, còn nguyên vẹn.**

**Quy ước trích dẫn vị trí:** dùng số Chương/Mục (§) làm định danh chính vì **TOC/số trang chưa được cập nhật lần cuối** (việc này cố tình để cuối cùng, sau khi mọi chỉnh sửa nội dung xong — xem `BAO_CAO_CHINH_SUA_THESIS.md` mục C-08). ⚠️ Sau khi bạn update TOC lần cuối trong Word, hãy tự điền số trang thật vào cột "Trang" bên dưới trước khi nộp biên bản.

---

## MỤC 1 — TÍNH TOÁN VÀ LÝ DO CHỌN THAM SỐ FIFO SIZE

### 1.1 Lý do bổ sung

Bản thảo trước chỉ liệt kê giá trị tham số (Table 3.1: MAX_BURST=256, FIFO_DEPTH=512) kèm ĐÚNG MỘT quy tắc ("FIFO_DEPTH > MAX_BURST") mà không giải thích **vì sao đúng 256 và đúng 512**, chứ không phải một cặp số khác cũng thỏa mãn ">". Đây là khoảng trống giữa "nêu tham số" và "chứng minh tham số" — loại lỗi hội đồng/reviewer hay hỏi ("Vì sao FIFO_DEPTH=512 mà không phải 300 hay 1024?").

### 1.2 Vị trí bổ sung trong thesis

| Trường | Giá trị |
|---|---|
| File | `THESIS_FINAL_DMA_REVISED.docx` |
| Chương/Mục | **Chương 3 → §3.1.2 "Design Parameters"** |
| Vị trí chèn | Ngay sau câu cuối của Table 3.1 (câu "*The design requires FIFO_DEPTH > MAX_BURST so that a single full burst always fits inside the FIFO.*"), trước mục 3.1.3 |
| Trang (đợi cập nhật TOC) | ⚠️ điền sau |

### 1.3 Nội dung TRƯỚC khi sửa (nguyên văn)

> All parameters are propagated down to every sub-module via #() instantiation. The design requires FIFO_DEPTH > MAX_BURST so that a single full burst always fits inside the FIFO.

### 1.4 Nội dung ĐÃ BỔ SUNG (nguyên văn, chèn ngay sau đoạn trên)

> These two values are not independent choices but follow directly from the AXI4 protocol and the target 100 MHz / 32-bit configuration (Section 1.2). MAX_BURST = 256 is the largest burst length AXI4 permits for an INCR burst: the ARLEN/AWLEN field is 8 bits wide and encodes (beats − 1), giving a valid range of 1 to 256 beats. Using the protocol's own ceiling keeps the fixed per-burst handshake overhead small relative to the payload, which is what lets the sustained throughput in Section 4.7.4 approach the 400 MB/s theoretical peak. FIFO_DEPTH must then satisfy two constraints at once: it must exceed MAX_BURST, or a committed burst could outlast the data the FIFO is able to hold while draining concurrently, deadlocking the AXI bus (Section 4.1.5); and the FIFO's wr_ptr/rd_ptr full/empty detection (Section 3.6.6) uses a one-extra-bit binary counter, which requires DEPTH to be an exact power of two, checked at elaboration time in axi_stream_fifo.v. The smallest power of two strictly greater than MAX_BURST = 256 is 512, the value adopted; FIFO_ADDR_WIDTH = log2(512) = 9 bits follows directly, and reaching this depth costs no additional block RAM over a shallower design (Section 4.7.2).

### 1.5 Bản dịch tiếng Việt (để bạn viết phần diễn giải trong biên bản, không phải để dán vào thesis — thân bài thesis là tiếng Anh)

> Hai giá trị này không phải lựa chọn độc lập mà suy ra trực tiếp từ chuẩn AXI4 và cấu hình mục tiêu 100MHz/32-bit (§1.2). **MAX_BURST = 256** chính là độ dài burst tối đa mà AXI4 cho phép với burst kiểu INCR: trường ARLEN/AWLEN rộng 8-bit, mã hóa (số beat − 1), cho dải hợp lệ 1–256 beat. Dùng đúng trần của chuẩn giúp overhead bắt tay (handshake) cố định trên mỗi burst nhỏ nhất có thể so với dữ liệu thật, nhờ đó thông lượng sustained (§4.7.4) tiệm cận đỉnh lý thuyết 400 MB/s. **FIFO_DEPTH** khi đó phải thỏa **đồng thời hai ràng buộc**: (1) phải lớn hơn MAX_BURST, nếu không một burst đã cam kết có thể dài hơn dữ liệu mà FIFO giữ được trong khi vẫn đang được đổ đầy đồng thời, gây deadlock bus AXI (§4.1.5); và (2) cơ chế phát hiện đầy/rỗng bằng con trỏ wr_ptr/rd_ptr (§3.6.6) dùng bộ đếm nhị phân thừa 1 bit, đòi hỏi DEPTH phải là **lũy thừa đúng của 2** — được kiểm tra ngay tại thời điểm elaboration trong `axi_stream_fifo.v`. Lũy thừa của 2 nhỏ nhất **lớn hơn nghiêm ngặt** MAX_BURST=256 là **512** — đây chính là giá trị được chọn; FIFO_ADDR_WIDTH = log2(512) = 9 bit suy ra trực tiếp, và đạt độ sâu này không tốn thêm BRAM nào so với một thiết kế nông hơn (§4.7.2).

### 1.6 Bảng tóm tắt chuỗi suy luận (dùng để trình bày trong biên bản hoặc slide bảo vệ bổ sung)

| Bước | Đầu vào | Ràng buộc áp dụng | Kết quả |
|---|---|---|---|
| 1 | Chuẩn AXI4 (bên ngoài, không tự chọn) | ARLEN/AWLEN rộng 8-bit → burst tối đa = 2⁸ = 256 beat | **MAX_BURST = 256** |
| 2 | MAX_BURST = 256 | FIFO_DEPTH > MAX_BURST (chống deadlock, §4.1.5) | FIFO_DEPTH > 256 |
| 3 | Cơ chế con trỏ wr_ptr/rd_ptr (1 bit thừa) | DEPTH phải là lũy thừa của 2 (elaboration check trong RTL) | DEPTH ∈ {2, 4, 8, ..., 256, 512, 1024, ...} |
| 4 | Giao (2) ∩ (3) | Lũy thừa-2 nhỏ nhất > 256 | **FIFO_DEPTH = 512** |
| 5 | FIFO_DEPTH = 512 | FIFO_ADDR_WIDTH = log₂(DEPTH) | **FIFO_ADDR_WIDTH = 9** |

### 1.7 Bổ sung liên quan (đã có sẵn trong §4.7.4, không phải mục mới nhưng nên nhắc trong biên bản vì cùng chủ đề "tính toán tham số dựa trên 100MHz/32-bit")

Ở **§4.7.4** (Chương 4), ngay sau câu *"measuring the delivered throughput on a physical board is identified as future work (Chapter 5)"*, đã bổ sung câu kiểm chứng biên độ (margin check):

> Before accounting for any burst overhead, this 400 MB/s peak already exceeds the 249 MB/s required for real-time 1080p at 30 fps processing (Section 2.3.1) by a factor of about 1.6, confirming that the 100 MHz / 32-bit configuration was chosen with headroom for the target workload rather than being merely sufficient after the fact once burst overhead is subtracted.

→ **249 MB/s** = 1920×1080×4 byte/pixel×30fps (đã có công thức đầy đủ ở §2.3.1 từ trước). **400 MB/s** = 4 byte/beat × 100MHz (§4.7.4). Tỉ lệ dư địa = 400/249 ≈ **1.6×**.

### 1.8 Nguồn gốc số liệu (để trả lời nếu bị hỏi "số này lấy ở đâu")

- MAX_BURST=256, FIFO_DEPTH=512, FIFO_ADDR_WIDTH=9: `sources_1/new/mm2s_engine.v`, `sources_1/new/axi_stream_fifo.v` (tham số RTL thật, không phải giả định).
- Ràng buộc lũy thừa-2: `axi_stream_fifo.v` — dòng elaboration-check `if (DEPTH != (1 << ADDR_WIDTH)) FATAL_ADDR_WIDTH_must_equal_log2_of_DEPTH invalid_param_check();`
- Ràng buộc deadlock FIFO_DEPTH>MAX_BURST: đã có sẵn trong thesis tại Table 4.3/§4.1.5 ("*The constraint FIFO_DEPTH > MAX_BURST is mandatory: the S2MM engine waits in ST_WAIT_FIFO until the internal FIFO holds a full burst before issuing the write address, so a FIFO smaller than the burst would deadlock.*").
- 249 MB/s: §2.3.1 (1920×1080×32-bit ≈ 8MB/frame × 30fps).
- 400 MB/s: §4.7.4 (4B/beat × 100MHz).

---

## MỤC 2 — KIỂM TRA VÀ SỬA PHẦN OBJECTIVE CHO KHỚP VỚI KẾT QUẢ Ở CHƯƠNG CUỐI

### 2.1 Phương pháp kiểm tra đã thực hiện

Tách 8 objective ở **§1.2** thành các mệnh đề nhỏ nhất (atomic sub-claim), rồi truy vết từng mệnh đề đến bằng chứng cụ thể ở Chương 3 (implement) → Chương 4 (test case/bảng số liệu) → Chương 5 §5.1 (câu restate trong Kết luận). Chi tiết đầy đủ cả 8 objective (không chỉ mục lỗi) nằm trong file riêng: **`OBJECTIVE_GAIN_MAPPING.md`** — nên đính kèm file đó làm phụ lục cho biên bản nếu hội đồng muốn xem toàn bộ, không chỉ chỗ đã sửa.

### 2.2 Lỗi tìm thấy: Objective #7 ↔ Kết luận không khớp (đã sửa)

**Đối tượng:** Objective #7 trong §1.2 (nguyên văn):
> *"FPGA implementation and IP packaging: Synthesize and implement the proposed architecture, evaluate timing performance, hardware resource utilization, **power consumption**, and design-rule compliance, and package the controller as a reusable Vivado IP."*

**Vấn đề phát hiện:** Objective #7 cam kết đánh giá **4 hạng mục**: timing, utilization, **power**, design-rule compliance. Nhưng bullet tương ứng trong Kết luận §5.1 (bullet "FPGA implementation" — đoạn báo cáo "đã đạt được" objective này) trước khi sửa **chỉ nhắc 3/4 hạng mục**, bỏ sót hoàn toàn power — dù số liệu power đã có sẵn trong thân bài (Table 4.15 §4.8.2).

### 2.3 Vị trí sửa

| Trường | Giá trị |
|---|---|
| Chương/Mục | **Chương 5 → §5.1 "Conclusion"**, bullet "FPGA implementation" |
| Trang (đợi cập nhật TOC) | ⚠️ điền sau |
| Nguồn số liệu dùng để bổ sung | Table 4.15 "Post-route power estimate" (§4.8.2): Total on-chip power = 1.407 W; §4.7.5: "the routed power report attributes ≈0.015 W to the dma instance" |

### 2.4 Nội dung TRƯỚC khi sửa (nguyên văn)

> **FPGA implementation.** The design was synthesised and implemented on the Xilinx Zynq-7000 (xc7z020) device, meeting the 100 MHz timing target with positive worst-case slack and passing the implementation design-rule checks with no violations, while occupying only a small fraction of the available logic (Chapter 4).

### 2.5 Nội dung SAU khi sửa (nguyên văn hiện tại trong docx)

> **FPGA implementation.** The design was synthesised and implemented on the Xilinx Zynq-7000 (xc7z020) device, meeting the 100 MHz timing target with positive worst-case slack and passing the implementation design-rule checks with no violations, while occupying only a small fraction of the available logic **and contributing an estimated 0.015 W of dynamic power out of a 1.407 W post-route system total** (Chapter 4).

*(Phần in đậm bằng markdown ở trên chỉ để bạn thấy chỗ thêm — trong thesis không có định dạng đặc biệt, câu chảy liền mạch bình thường, chỉ nhãn "**FPGA implementation.**" ở đầu bullet mới in đậm giống các bullet khác.)*

### 2.6 Bảng đối chiếu đầy đủ 8 Objective (tóm tắt từ `OBJECTIVE_GAIN_MAPPING.md` — để biên bản có bức tranh toàn diện, không chỉ chỗ sửa)

| # | Objective (§1.2) | Trạng thái sau rà soát |
|---|---|---|
| 1 | Dual-channel, concurrent pipeline | ✅ Khớp — Table 4.9 TC1 (loopback, "started together") |
| 2 | 2D frame addressing (hsize/vsize/stride) | ✅ Khớp — Table 4.9 TC2 (stride>hsize) |
| 3 | AXI4 compliance (Full/Lite/Stream + 4KB) | ✅ Khớp — Table 4.4–4.7, MM2S TC6 |
| 4 | CSR software control | ✅ Khớp — Table 4.5–4.7 |
| 5 | Configurable RTL (parameterizable) | ⚠️ Khớp một phần — xem mục 2.7.A bên dưới |
| 6 | Functional verification | ⚠️ Khớp với caveat đã công khai từ trước — xem mục 2.7.B |
| 7 | FPGA implementation + IP packaging (timing/util/**power**/DRC + IP) | ✅ **Khớp — đã sửa (mục 2.2–2.5 ở trên)** |
| 8 | Performance analysis | ✅ Khớp — Table 4.12, 4.13 |

### 2.7 Hai điểm cần bạn quyết định thêm — không phải lỗi, chỉ là mức độ chi tiết câu chữ

**A — Objective #5 ("parameterizable"):** RTL có tham số hóa thật (ADDR_WIDTH/DATA_WIDTH/MAX_BURST/FIFO_DEPTH đều là `parameter` trong code), nhưng **toàn bộ 27 test case + synthesis/timing/power chỉ chạy ở đúng 1 cấu hình mặc định**. Không có bằng chứng regression ở tham số khác (VD: MAX_BURST=64 hay DATA_WIDTH=64 chưa từng được tổng hợp/mô phỏng lại). Đây không phải claim sai — RTL đúng là có tham số hóa — nhưng nếu muốn biên bản "khớp tuyệt đối", có thể cân nhắc thêm 1 câu caveat vào §5.1: *"Parameterization was exercised structurally; all results in this thesis were obtained at the single default configuration."* Tôi **chưa** thêm câu này vì objective gốc không tuyên bố "đã test đa cấu hình" nên không có gì sai — để bạn quyết định.

**B — Objective #6 (verify từng module):** 2/6 module (`addr_prep_4kb`, `dmac_pulse_cdc`) không có unit-TB riêng, chỉ verify gián tiếp. **Đây không phải phát hiện mới của đợt rà soát này** — đã được xử lý minh bạch từ một lượt sửa Critical trước đó (Abstract + §4.1.1 đã viết đúng: *"four unit-level testbenches... addr_prep_4kb and pulse-CDC are exercised through MM2S TC6 and the CSR testbench, respectively"*), không còn tuyên bố quá lời "covering every sub-module independently" nữa. Không cần sửa thêm.

---

## CHECKLIST NHANH CHO BẠN TRƯỚC KHI NỘP BIÊN BẢN

- [x] Mục 1 (tính toán FIFO size) — đã bổ sung vào §3.1.2, verify xong (pandoc + không mojibake)
- [x] Mục 2 (Objective ↔ Conclusion) — đã rà soát 8/8 objective, sửa 1 lỗi thật (power), 2 nuance đã ghi rõ để bạn tự quyết
- [ ] ⚠️ Điền số trang thật vào các ô "Trang" ở trên — làm SAU KHI update TOC lần cuối (không làm trước, vì số trang sẽ trôi nếu còn sửa nội dung khác)
- [ ] ⚠️ Quyết định có thêm câu caveat cho Nuance A (mục 2.7.A) hay không
- [ ] Nếu hội đồng yêu cầu đính kèm phụ lục chi tiết: dùng `OBJECTIVE_GAIN_MAPPING.md` (toàn bộ 8 objective) làm phụ lục
