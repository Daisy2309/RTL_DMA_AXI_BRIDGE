# NHẬN XÉT PHẢN BIỆN LUẬN VĂN TỐT NGHIỆP (GÓC NHÌN HỘI ĐỒNG)

**Đề tài:** Design and Implementation a Basic Direct Memory Access Controller (DMAC) for Edge Image Processing System
**Sinh viên:** Hoàng Thị Linh Chi (22119002/22119902 — xem lỗi bên dưới), Ngô Quý Đạt (21131168)
**GVHD:** TS. Phạm Văn Khoa — **Tài liệu:** THESIS_FINAL_DMA.pdf, 110 trang
**Người nhận xét:** Ủy viên phản biện (vai giả định) — **Ngày:** 14/07/2026

> **Nhận định tổng quát:** Phần lõi kỹ thuật (kiến trúc RTL, bộ 27 test case tự kiểm tra, kết quả synthesis/timing) ở mức **khá so với mặt bằng luận văn tốt nghiệp**, và nhóm trung thực khi tự khai báo giới hạn (mục 5.1). Tuy nhiên báo cáo hiện tại **chưa đủ điều kiện bảo vệ**: sai tên trường ngay trên bìa, thiếu Tóm tắt tiếng Việt, mục lục sai toàn bộ số trang, công thức vỡ (lộ nhãn LaTeX `[eq:...]`), một **mâu thuẫn kết quả nghiêm trọng về 1080p@60fps ngay trong cùng một mục**, không có số liệu tài nguyên của riêng DMA core, không có bất kỳ thí nghiệm nào trên phần cứng thật dù tiêu đề hứa "Edge Image Processing System", và nhiều đoạn văn mang dấu hiệu văn phong AI-generated rõ rệt. Kết luận cuối: **bắt sửa lớn rồi mới cho bảo vệ** (chi tiết mục 16).

---

## 1. TÍNH HỌC THUẬT — Điểm: 5.5/10

**Mục tiêu nghiên cứu:** rõ và đo được (mục 1.2, tr. 23): dual-channel MM2S/S2MM, 2D addressing, tuân thủ AXI4 + ràng buộc 4KB, CSR, verification, implementation, phân tích băng thông. Đây là điểm cộng. Tuy nhiên mục tiêu cuối ("Performance analysis") đã tự hạ cấp thành "analytical" và đẩy đo đạc thật sang future work — tức **mục tiêu "implementation for edge image processing system" trong tiêu đề không bao giờ được kiểm chứng bằng một hệ xử lý ảnh thực**. Toàn bộ "hệ thống xử lý ảnh" trong luận văn chỉ là **loopback nối thẳng MM2S vào S2MM** (mục 4.6.1). Không có camera, không có IP xử lý ảnh, không có khung hình nào được xử lý. Tiêu đề hứa nhiều hơn nội dung — hội đồng chắc chắn truy vấn điểm này.

**Nhầm lẫn nghiên cứu vs. triển khai:** có. Đây về bản chất là một **engineering project** (tái hiện tập con tính năng của Xilinx AXI VDMA), không phải nghiên cứu tạo tri thức mới. Điều đó chấp nhận được với luận văn tốt nghiệp, nhưng báo cáo lại dùng từ "research" xuyên suốt (mục 1.5 "Research Methodology", Disclaimer "the result of our group's research") mà không có câu hỏi nghiên cứu (research question) hay giả thuyết nào được phát biểu. "Research gap" nêu ở mục 1.5 (tr. 27) thực chất là *feature gap* của 2 bài báo được chọn, không phải khoảng trống khoa học được chứng minh có hệ thống.

**Kết luận có được chứng minh không?** Phần lớn có (tất cả test pass, WNS +0.156 ns có bảng), nhưng có các suy diễn vượt bằng chứng:

- Tr. 100, mục 4.7.4: *"The DMA core meets the bandwidth requirement for real-time Full HD image processing up to 1080p @ 60 fps, which is the primary target application of this project"* — **mâu thuẫn trực tiếp** với chính Table 4.12 ngay phía trên (1080p@60: "Fail - Exceeded single-channel capacity") và với đoạn văn ngay sau đó, và với Chương 5 (chỉ nhận 30 fps). Một câu kết luận sai ở đúng chỗ quan trọng nhất của phần kết quả — lỗi **Critical**.
- Abstract (tr. 15) và mục 4.1.1 tuyên bố 27 test case *"covering every sub-module independently"* — **không đúng**: chỉ có 4 unit testbench (FIFO, CSR, S2MM, MM2S) + 1 integration (mục 4.1.1). `addr_prep_4kb` và `dmac_pulse_cdc` **không có testbench riêng**, chỉ được kiểm gián tiếp. Claim quá lời so với bằng chứng.
- Từ "compact" được dùng làm đóng góp chính (mục 1.3, 4.7.5) nhưng **không có số liệu diện tích của riêng core** để chứng minh (xem mục 6).

**Câu cảm tính/không căn cứ:** "superior energy efficiency" (tr. 22, không trích nguồn định lượng); "easily understood alternative" (tr. 24 — dễ hiểu với ai, đo bằng gì?); "harder to audit" nói về vendor core (tr. 101) — nhận định chủ quan không dẫn chứng.

**Điểm cộng học thuật hiếm có:** đoạn tự giới hạn ở mục 5.1 (CDC chưa test thật trong cấu hình tích hợp, không có coverage metrics, timing chỉ 1 lần chạy P&R, số liệu là analytical) — trung thực và đúng chuẩn mực. Nhưng chính đoạn này lại làm lộ độ "non" của phần thực nghiệm.

---

## 2. TÍNH LOGIC CỦA BÁO CÁO — Điểm: 6.0/10

**Cấu trúc vĩ mô tốt:** Ch1 → Ch2 (nền tảng) → Ch3 (thiết kế) → Ch4 (verify + implement) → Ch5, có câu dẫn chuyển chương ở đầu/cuối mỗi chương. Luồng đọc trong Ch3 (top-down: top-level → CSR → engines → addr_prep → FIFO → data flow) là hợp lý và dễ theo.

**Các lỗi logic cụ thể:**

1. **Trùng lặp 1.3 vs 1.5:** mục 1.3 "Related Work" (tr. 24) bàn 2 IP Xilinx; rồi mục 1.5 "Research Methodology" (tr. 25–27) lại chứa "Literature Review" + "Overview of Existing Architectures" với 2 bài báo [11], [14] và cả đoạn kết luận research gap. Literature review bị xé làm hai và đặt nhầm chỗ — phần tổng quan tài liệu nằm **bên trong mục phương pháp nghiên cứu** là sai cấu trúc kinh điển.
2. **Mâu thuẫn nội tại về ví dụ số:** Table 3.1 (tr. 40) khai `MAX_BURST = 256` là mặc định, nhưng toàn bộ ví dụ vận hành ở mục 3.7.1–3.7.2 (tr. 68–70) dùng `arlen=15` (16 beats), "After 40 bursts of 64 bytes the row is complete" — tức ngầm định MAX_BURST=16 mà **không nói**. Với cấu hình mặc định, một hàng 2560 byte chỉ cần 3 burst (1024+1024+512), không phải 40. Người đọc kỹ sẽ thấy các con số không khớp cấu hình đã khai.
3. **Mâu thuẫn mô tả `arready`:** mục 3.2.7.2 (tr. 46) viết "arvalid latches araddr and **pulses arready for one cycle**"; mục 4.3.8 (tr. 85) lại viết "the CSR's s_axi_arready **is combinational (asserted whenever the read channel is idle)**". Hai mô tả loại trừ nhau về cùng một tín hiệu — ít nhất một chỗ sai.
4. **Table 4.2 (tr. 76) tham chiếu "S2MM TC1a, TC1b"** — các test case này không tồn tại trong Table 4.6 (chỉ có TC1–TC5). Dấu vết của một phiên bản tài liệu cũ chưa đồng bộ.
5. **Mục lục (TOC, tr. 7–12) sai toàn bộ số trang:** TOC ghi Chương 1 tr. 11, thực tế tr. 22; Disclaimer ghi tr. 7, thực tế tr. 13; lệch 11–14 trang ở mọi mục. Tên Chương 3 trong TOC ("MICRO-ARCHITECTURE DESIGN **AND DETAILED BLOCK DIAGRAM** OF THE DMA CONTROLLER") khác tên chương thật (tr. 40: "MICRO-ARCHITECTURE DESIGN OF THE DMA CONTROLLER").
6. Chuyển ý đột ngột: mục 4.7.2 nhắc "deepening the FIFO **from 64 to 512** added no extra BRAM" (tr. 98) — lịch sử "64" này chưa từng được giới thiệu trong báo cáo; người đọc không biết vì sao từng là 64.

---

## 3. CHẤT LƯỢNG KỸ THUẬT — Điểm: 6.5/10

Đây là phần tốt nhất của luận văn, nhưng vẫn còn lỗ hổng mà hội đồng chuyên FPGA sẽ khai thác.

**Những gì ĐẠT (có bằng chứng trong báo cáo):**

- **Kiến trúc & block diagram:** phân khối sạch (CSR / MM2S / S2MM / addr_prep_4kb / axi_stream_fifo), Fig 3.1–3.2 tự vẽ, rõ. Register map (Table 3.4) phỏng theo layout Xilinx AXI DMA (0x00/0x30) — lựa chọn hợp lý.
- **FSM:** đặc tả 6 trạng thái MM2S / 8 trạng thái S2MM bằng bảng chuyển trạng thái + hình (Fig 3.5, 3.7) + state trace từ mô phỏng (Fig 4.6, 4.8) — đầy đủ.
- **FIFO:** two-stage (BRAM + output register), con trỏ MSB-wrap, occupancy tính cả pipeline register, phân tích BRAM inference — đúng kỹ thuật.
- **4KB boundary:** thuật toán triple-clamp có ví dụ số (Table 3.17 — tôi đã kiểm lại số học: đúng), có test TC6 với checker `$fatal` trong BFM — cách verify đúng đắn.
- **Chi tiết đáng khen:** W1C "set wins" race handling (3.2.8); write-protection trả SLVERR khi engine đang chạy (3.2.6, verify ở CSR TC5); run rising-edge detection (3.3.9); FIFO_DEPTH > MAX_BURST được nêu và giải thích chống deadlock (4.1.5); hiểu và xử lý REQP-1839 (sync reset cho BRAM control cone, 4.7.6); phát hiện và giải thích race testbench posedge/negedge (4.1.2) — chi tiết này rất "thật", chứng tỏ có làm.
- **Timing/Utilization/Power/DRC:** có đủ bảng (4.10, 4.11, 4.15), WNS +0.156 ns, critical path được chỉ đích danh (addr_prep_4kb), DRC/methodology 0 vi phạm.

**Những gì THIẾU hoặc SAI (theo checklist bắt buộc):**

1. **Resource Utilization của riêng core — THIẾU (Critical).** Table 4.10 là số của cả `design_bram` validation system (PS7 + SmartConnect + 2 BRAM controller + DMA). Báo cáo tự thừa nhận "The DMA core itself contributes... a small fraction of the logic" nhưng **không đưa con số**. Không thể bảo vệ chữ "compact" và không thể so sánh với AXI DMA/VDMA. Bắt buộc bổ sung synthesis out-of-context của `axi_dmac_top` (LUT/FF/BRAM riêng).
2. **Throughput/Latency — phân tích quá sơ sài.** Công thức 256×4B/(259×10ns) ≈ 395 MB/s chỉ mô hình 3 cycle AW-overhead của **S2MM**. Bỏ qua: (a) MM2S chỉ có **1 outstanding AR** (Table 3.14 tự khai) → mỗi burst chịu trọn read latency của DDR (hàng chục cycle trên Zynq HP port), throughput đọc thực tế thấp hơn đáng kể; (b) overhead FSM 3–4 cycle/burst (PREP→ISSUE→CHECK→UPDATE); (c) hiệu suất DDR controller thực (~70–85%); (d) stride nhỏ làm burst ngắn. **Latency hoàn toàn không được phân tích** (không có con số cấu hình-đến-beat-đầu, không interrupt latency). Con số 395 MB/s vì vậy là cận trên lạc quan, chưa đủ căn cứ để "PASS" 1080p@30 sát mép như Table 4.12 ngụ ý.
3. **Corner case tham số cấu hình — KHÔNG có hàng rào, KHÔNG có test:** điều gì xảy ra khi `VSIZE=0` (RTL nạp `lines_rem <= cfg_vsize - 1` → wrap 65535 dòng?), `HSIZE=0`, `HSIZE` không chia hết cho 4, `STRIDE < HSIZE`, `SA` không align 4 byte? Không một dòng nào trong Ch3/Ch4 đề cập. Đây là câu hỏi hội đồng kinh điển và hiện tại sinh viên sẽ không trả lời được bằng bằng chứng.
4. **Deadlock/hang:** S2MM chờ vô hạn ở `ST_WAIT_FIFO` nếu upstream ngừng gửi giữa frame (không watchdog phần cứng, chỉ dựa CPU sw_reset); LENERR **không phát hiện được stream dài hơn kỳ vọng** (Table 3.13 tự khai "cannot be detected") → dữ liệu thừa nằm lại FIFO làm **lệch frame kế tiếp** — không có phân tích hệ quả, không có cơ chế flush giữa frame.
5. **Error handling policy thiếu nhất quán:** MM2S gặp DECERR vẫn tiếp tục stream dữ liệu rác xuống IP (TC2, tr. 92 "the engine keeps streaming the returned data") — không có in-band error marker (TUSER). Read sai địa chỉ CSR trả `0xDEADBEEF` + **DECERR** trong khi write bị khóa trả **SLVERR** (3.2.7.2 vs 3.2.6) — theo ARM IHI 0022, DECERR về nguyên tắc do interconnect sinh ra; slave tự trả DECERR cần được biện luận.
6. **Lỗi kỹ thuật trong văn bản:** mục 3.4.7 (tr. 59) viết `s_axis_tready = fifo_full` — **thiếu phủ định** (phải là `!fifo_full`); mục 3.2.7.1 viết `slv_reg_wren = aw_received ∧ w_received ∧ (bvalid ∨ bready)` — điều kiện `(bvalid ∨ bready)` vô lý (đúng logic thường là `!bvalid`), không được giải thích; lý giải "WLAST combinational để tránh deadlock khi slave giữ WREADY chờ WLAST" (3.4.4) mô tả một slave **vi phạm chuẩn** — lý do đúng phải là WLAST là thuộc tính của beat cuối, phải hợp lệ cùng WVALID bất kể WREADY.
7. **Verilog-2001 nhưng dùng `$clog2`** (mục 3.5.2, tr. 61): `$clog2` là IEEE 1364-**2005**. Claim "Verilog-2001" lặp ở Abstract, 1.2, 1.5, 3.1.1 đều sai theo nghĩa chặt.
8. **CDC:** hạ tầng toggle-sync 3 tầng + ASYNC_REG là đúng bài bản, NHƯNG cấu hình giao nộp tie `clk_dma = clk` → 7 synchronizer + ~3 cycle latency **vô ích** trong sản phẩm cuối; CDC chỉ được test ở unit TB với clock nhân tạo, chưa bao giờ trong hệ tích hợp (mục 5.1 tự khai). Không nói gì về CDC cho các tín hiệu **level/bus** (cfg_*, run) nếu sau này tách clock — toggle-sync chỉ giải quyết pulse.
9. **Verification methodology:** chỉ directed test, **không code/functional/toggle coverage** (tự khai 5.1), không SVA, không constrained-random, không dùng Xilinx AXI Protocol Checker/VIP để kiểm compliance — BFM tự viết thì ai kiểm BFM? FIFO còn nguyên "known corner" off-by-one tại exact-full (4.2.10) **chưa root-cause** mà đã kết luận "harmless" — với người làm verification, bug chưa hiểu nguyên nhân là bug tiềm ẩn, không được phép gọi là vô hại.
10. **Reset strategy:** có mô tả sync-reset cho BRAM cone và sw_reset abort test (TC5), nhưng board-level: `rst_n` gán chân **T18 "BTN0 (active-low button)"** (Table 4.14) — ZedBoard **không có nút BTN0**; T18 là BTNU và các push-button ZedBoard là **active-high**. Gán reset active-low vào nút active-high nghĩa là hệ thống bị giữ reset khi... không nhấn nút. Chi tiết này cho thấy phần IO constraint chưa từng chạy thật.
11. **So sánh:** với vendor core chỉ ở mức feature (Table 4.13 — chấp nhận được, có biện luận vì sao không so diện tích), nhưng **không so sánh định lượng với chính các bài báo đã dẫn** [11], [14] (ví dụ [14]: 478 MHz, 167 LUT trên Virtex-5 — luận văn không đặt kết quả của mình cạnh các con số này).

---

## 4. PHẦN TỔNG QUAN — Điểm: 4.0/10

- **Có phải literature review thực sự?** Chỉ một phần. Đúng nghĩa review chỉ có 2 bài báo ([11] Chi & Zheng — AHB 4-channel; [14] Ahmed et al. — AHB/APB bridge) được tóm tắt khá kỹ kèm cả hạn chế của [11] (điểm cộng). Nhưng **20 tài liệu trong danh mục thì chỉ ~10 được trích dẫn trong văn bản**; các tài liệu [12], [16], [17], [18], [19], [20] không xuất hiện ở bất kỳ đâu trong nội dung — danh mục "độn".
- **Không có bảng so sánh các nghiên cứu liên quan** (tiêu chí: bus, số kênh, 2D?, error handling, tần số, tài nguyên) — với 6–8 bài DMA đã liệt kê, đây là bảng bắt buộc để dẫn tới research gap một cách thuyết phục.
- **Gap được nêu** (tr. 27: thiếu 2D addressing, thiếu AXI4-Stream, không xét 4KB) nhưng đặt trong mục Methodology và chỉ dựa trên 2 bài — trong khi chính luận văn thừa nhận AXI VDMA **đã có** native 2D + circular (Table 4.13), tức gap thật sự chỉ còn "mở, nhỏ, dễ hiểu" — cần phát biểu trung thực như vậy ngay ở Ch1.
- **Hình mượn không ghi nguồn:** Fig 1.1 (nguồn không rõ), Fig 1.2 (từ [11]), Fig 1.3 (từ [14]) — caption **không có trích dẫn nguồn**; tệ hơn, caption giữ nguyên chữ "the proposed DMA" của bài gốc, khiến người đọc tưởng là thiết kế của nhóm. Đây là lỗi liêm chính trích dẫn phải sửa ngay.
- Đoạn văn tổng hợp "The existing studies demonstrate a common architectural paradigm..." (tr. 27) viết tốt — nhưng chính nó là đoạn mang phong cách AI đậm nhất phần này (xem mục 11).

---

## 5. PHƯƠNG PHÁP THỰC HIỆN — Điểm: 6.0/10

- **Tái hiện được không?** Ở mức khá: có parameter table, register map đầy đủ bit-field, mã Verilog trích cho mọi cơ chế then chốt, cấu trúc testbench + số liệu cấu hình mô phỏng (Table 4.3), quy trình package IP (tcl). Một kỹ sư có kinh nghiệm có thể dựng lại ~80% thiết kế từ báo cáo. Thiếu: **không có phụ lục mã nguồn / link repository**, không có hướng dẫn chạy lại mô phỏng — với luận văn "open alternative to closed vendor IP" thì việc không kèm mã là tự mâu thuẫn với đóng góp tuyên bố.
- **Giải thích lựa chọn:** có ở một số điểm (Simple DMA vs scatter-gather — 2.3.2 với 3 gạch đầu dòng lý do; bit-shift thay divider — 3.5.8; FIFO_DEPTH > MAX_BURST — 4.1.5). Nhưng **thiếu trade-off quan trọng**: vì sao MAX_OUTSTANDING=4 cho S2MM mà MM2S chỉ 1 outstanding? Vì sao directed testbench thay vì UVM/cocotb (chỉ nói "non-UVM" mà không biện luận)? Vì sao không dùng và đo AXI VDMA làm baseline thực nghiệm?
- **Phương án thay thế:** gần như không được thảo luận ngoài scatter-gather. Không có mục "design alternatives considered".

---

## 6. KẾT QUẢ — Điểm: 5.0/10

- **Có:** bảng test case cho từng module (Tables 4.4–4.9), waveform minh họa từng TC, bảng utilization/timing/power (4.10, 4.11, 4.15), bảng bandwidth vs workload (4.12), bảng so sánh feature (4.13). Số học trong các bảng tôi kiểm tra lại (utilization %, 249/498/995 MB/s, ví dụ 4KB Table 3.17, 40 bursts × 64B = 2560B) đều **đúng**.
- **Không có:** (a) số liệu tài nguyên **riêng core** — lỗ hổng lớn nhất (đã nêu mục 3); (b) **benchmark/đối chứng thực nghiệm** — không chạy board, không so throughput đo được với AXI DMA/VDMA; (c) **thống kê** — mọi kết quả là 1 lần chạy (tự khai: 1 seed P&R, không multi-corner); (d) đồ thị — không có biểu đồ nào (throughput vs MAX_BURST, throughput vs HSIZE là 2 đồ thị tối thiểu nên có, RTL đã tham số hóa thì quét tham số rất rẻ); (e) **kiểm chứng chéo**: "≈0.015 W attributed to the dma instance" (tr. 101, 103) không kèm bảng report_power chi tiết.
- **Mâu thuẫn kết quả 1080p@60fps** (đã nêu mục 1) — lỗi nặng nhất của chương kết quả.
- Con số 240 MB/s (mục 2.3.1) vs 249 MB/s (Table 4.12) cho cùng 1080p@30 BGRA — không nhất quán giữa các chương.
- "Equipment constraints" (mục 1.4) làm lý do không chạy board **mâu thuẫn** với việc báo cáo có bảng IO constraint ZedBoard + block design nối PS7: nếu không có board thì viết pin constraint để làm gì; nếu có board thì vì sao không nạp bitstream? Hội đồng sẽ hỏi thẳng câu này.

---

## 7. HÌNH ẢNH — Điểm: 4.0/10

Đã kiểm tra trực quan các trang 1, 3, 15, 16, 25–27, 31–32, 36, 41–42, 50, 55, 61, 65, 81, 95, 104:

- **Waveform (Fig 4.2–4.12): không đọc được.** Screenshot xsim nền đen nguyên trạng, còn nguyên GUI chrome (toolbar, thanh cuộn), tên tín hiệu cỡ ~4pt khi in (kiểm tra tr. 81: cột Name hoàn toàn không đọc nổi). Waveform mà không đọc được tên tín hiệu và giá trị thì **không có giá trị bằng chứng**. Phải crop vùng tín hiệu liên quan, nền sáng, phóng to, chú thích mũi tên vào sự kiện được nói trong caption.
- **Hình mượn (Fig 1.1–1.3):** độ phân giải thấp (ảnh 585×211 / 310×241 px), chữ trong hình nhòe, **không ghi nguồn trong caption** (lỗi trích dẫn — mục 4).
- **Hình tự vẽ (Fig 3.1, 3.2, 3.5, 3.7, 3.9–3.14):** chất lượng khá, phong cách nhất quán, đây là điểm cộng.
- **Đánh số & caption:** không nhất quán — "Fig 1.1 DMA Controller principle" (thiếu dấu chấm sau số) vs "Fig 1.2. ..."; "Fig 4.1 ." (thừa khoảng trắng). List of Figures ghi Fig 3.1 ở tr. 41 nhưng hình nằm tr. 42 (lệch 1 trang ở nhiều entry).
- **Fig 4.13, 4.14** (screenshot bảng utilization/timing của Vivado) trùng nội dung với Table 4.10/4.11 — dư thừa, nên bỏ hoặc đưa phụ lục.
- Tiêu đề danh mục sai ngữ pháp: "LIST OF FIGURE" → "LIST OF FIGURES".

## 8. BẢNG BIỂU — Điểm: 7.0/10

Điểm mạnh nhất về trình bày: 36 bảng, phần lớn cần thiết và thông tin tốt (đặc biệt Table 3.14 so sánh MM2S/S2MM, Table 3.13 LENERR scenarios, Table 4.2 ma trận coverage giao diện×TC — tư duy tốt). Lỗi:

- **Caption đặt DƯỚI bảng** toàn văn — ngược chuẩn (IEEE/hầu hết quy định LVTN: caption bảng đặt TRÊN bảng). Hệ quả kèm theo: caption bị **tách trang khỏi bảng** ít nhất 2 lần (Table 3.2: bảng tr. 41, caption tr. 42; Table 4.8: caption mồ côi đầu tr. 95).
- Trang 41 bị bỏ trống ~3/4 do dàn trang quanh bảng — lỗi layout dễ thấy.
- Table 4.14: nội dung sai thực tế board (BTN0/active-low — mục 3.10).
- Thiếu đơn vị lẻ tẻ: Table 4.3 "MAX_BURST 256" (beats), Table 2.1 "140" (tiles) — nên ghi rõ.
- "LIST OF TABLE" → "LIST OF TABLES".

## 9. CÔNG THỨC — Điểm: 3.0/10

Phần tệ nhất của trình bày:

- **Lộ nhãn tham chiếu LaTeX chưa resolve:** tr. 36 "given by Eq. ([eq:line-addr]), Eq. ([eq:byte-addr]) and Eq. ([eq:total-bytes])"; tr. 61 "Eq. ([eq:clamp-rem]), Eq. ([eq:clamp-bound]) and Eq. ([eq:clamp-max])" — hiển thị nguyên văn dạng link xanh trong PDF. Đồng thời **không một công thức nào được đánh số** trong toàn văn. Đây là bằng chứng tài liệu được soạn ở pipeline khác (LaTeX/Markdown) rồi dán vào Google Docs mà không rà lại — hội đồng nhìn thấy ngay trang 36.
- **Mất nội dung khi convert:** tr. 61 "𝑖_𝑎𝑑𝑑𝑟[11:0] = 0xFF0 gives (4 beats)" — mất giá trị "bytes_to_boundary = 16" trước ngoặc.
- **Sai dấu:** `s_axis_tready = fifo_full` (tr. 59, thiếu phủ định — mục 3.6).
- **Lỗi giãn cách số do convert:** "1. 2 MB", "1. 87 MB", "101. 6 MHz", "+ 0. 156 ns", "479 × 4096 = 0𝑥1077𝐶000" — dấu cách lạc giữa phần nguyên và thập phân, xuất hiện hàng chục lần.
- Ký hiệu ổn (HSIZE/VSIZE/STRIDE dùng nhất quán, biến được giải thích), nhưng quy ước font dao động giữa italic-math, CODE và text thường cho cùng một tên tín hiệu.

## 10. NGÔN NGỮ HỌC THUẬT — Điểm: 6.0/10

Tiếng Anh nhìn chung trôi chảy, thuật ngữ chuyên ngành dùng đúng và nhất quán (MM2S/S2MM, beat/burst, W1C, sticky...). Nhưng:

- **Tiêu đề sai ngữ pháp ngay trang bìa:** "DESIGN AND IMPLEMENTATION **A** BASIC..." (thiếu "OF"), "FOR EDGE IMAGE PROCESSING SYSTEM**.**" (thiếu mạo từ "AN", thừa dấu chấm cuối tiêu đề). Trang nhiệm vụ (tr. 3) lại ghi đúng "Design and implementation **of** a basic... system**s**" — hai trang cạnh nhau, hai tiêu đề khác nhau.
- Lỗi chính tả sót lại: "**xpertise**" (tr. 14), "frame **ddressing**" (tr. 23), "**send_frae** / push / **mpop**" (Table 4.1, tr. 76), "**.the** controller sustains" (tr. 106), cụm lặp đôi "operating in both master-to-many-slave (AHB-Lite) **and master-to-many-slave** modes" (tr. 26 — vế sau chắc chắn phải là mode khác).
- Bảng ABBREVIATION (tr. 20–21) **trùng mục**: TNS, DRC, RTL xuất hiện 2 lần; phần bổ sung cuối không xếp alphabet.
- Danh xưng không nhất quán: bìa ghi "PHẠM VĂN KHOA, PhD." nhưng Disclaimer/Acknowledgements gọi "**Professor** Pham Van Khoa" — ở Việt Nam, "Professor" là học hàm, không được tự phong cho giảng viên có học vị TS. Hội đồng rất để ý lỗi này.
- **MSSV Hoàng Thị Linh Chi khác nhau giữa 2 trang bìa:** 22119002 (tr. 1) vs 2211**99**02 (tr. 2).
- **Tên trường sai trên bìa:** "HCMC UNIVERSITY OF TECHNOLOGY AND **ENGINEERING**" trong khi logo là HCMUTE và Acknowledgements ghi đúng "Ho Chi Minh City University of Technology and **Education**". Sai tên trường trên bìa là lỗi không thể bào chữa.
- Câu quá dài xuất hiện ở 4.7.5 và 5.1 (câu 60–70 từ với 3 lớp mệnh đề chen "—") — nên tách.

---

## 11. PHÁT HIỆN DẤU HIỆU AI-GENERATED

**Nguyên tắc:** không thể khẳng định tuyệt đối một đoạn do AI viết; dưới đây là đánh giá **dấu hiệu văn phong + bằng chứng chuỗi công cụ**, kèm mức nghi ngờ. Điều quan trọng cần tách bạch: **bằng chứng cho thấy khối lượng công việc kỹ thuật là có thật** (bug testbench posedge/negedge được mô tả đến mức delta-cycle, fix task FWFT pop, số liệu nhất quán chéo giữa waveform–bảng–văn bản, lỗi off-by-one tự khai) — nghi vấn AI tập trung ở **khâu viết văn bản**, không phủ nhận khâu thiết kế.

**Bằng chứng khách quan về pipeline soạn thảo:** các nhãn `Eq. ([eq:clamp-rem])` lộ nguyên văn (tr. 36, 61) chứng minh văn bản được soạn bằng LaTeX/Markdown có cross-reference tự động rồi mới chuyển sang Google Docs (PDF producer: "Google Docs Renderer"). Đây là quy trình điển hình khi nội dung được sinh/soạn bởi công cụ bên ngoài rồi dán vào.

| # | Vị trí / trích dẫn | Dấu hiệu | Nghi ngờ |
|---|---|---|---|
| 1 | §1.1 mở đầu: *"The rapid growth of intelligent edge devices has significantly increased the demand for..."* + chuỗi liệt kê UAV/ADAS/surveillance | Câu mở template kinh điển của LLM; "significantly increased the demand", "superior energy efficiency"; đoạn dài, trơn, không một trích dẫn số liệu | **75%** |
| 2 | Acknowledgements: *"invaluable guidance, encouragement, and support"*, *"insightful advice, and unwavering support"* | Boilerplate cảm ơn — phổ biến ở cả người viết lẫn AI; có typo "xpertise" (dấu vết chỉnh tay) | 30% |
| 3 | Abstract | Cực kỳ nén, đúng chuẩn cấu trúc, mật độ thông tin cao đều tăm tắp; kiểu "It is verified through 27 self-checking..." | 60% |
| 4 | §1.5 đoạn tổng hợp: *"The existing studies demonstrate a common architectural paradigm that has been well validated, consisting of..."* → *"These limitations define the research gap addressed in this thesis"* | Cấu trúc tổng–phân–hợp hoàn hảo, câu dài đa tầng, cadence đều; kiểu chốt "define the research gap" | **80%** |
| 5 | Ch2 toàn chương | Văn giáo trình mượt, mỗi mục một bảng so sánh gọn; ít lỗi bất thường so với phần front-matter; em-dash chen giữa câu dày đặc (*"— grouped into configurable logic blocks —"*, *"— a dual-core ARM Cortex-A9... —"*) — thói quen cú pháp đặc trưng LLM xuất hiện ở tần suất cao bất thường | 65% |
| 6 | Ch3: các đoạn giải thích quanh code (vd. 3.2.8 race condition, 3.6.4 two-stage FIFO) | Nội dung kỹ thuật cụ thể, khớp code — khả năng cao là **AI viết lại/diễn giải từ code và ghi chú thật** của nhóm; văn phong vẫn đều và "giáo khoa" | 50% |
| 7 | §4.1.2: *"A subtle but important convention applies to every unit testbench..."*; §4.6.7: *"This testbench is the highest-confidence level"*; §4.9: *"a single, well-understood testbench timing hazard"*; §4.7.6: *"Crucially, both design-rule and methodology sign-off are clean"* | Giọng senior-engineer tự tin, adverb đặc trưng ("Crucially", "subtle but important", "notably"); mô tả TC theo template Objective/Configuration/Stimulus/Pass condition lặp 27 lần đều tăm tắp | **70%** |
| 8 | §5.1 đoạn "validation scope": *"multi-seed or PVT corner analysis"*, *"coverage closure"*, *"should be read as a single data point rather than a guaranteed bound"* | Vốn từ vựng verification công nghiệp (coverage closure, PVT corner, multi-seed) vượt xa mặt bằng sinh viên đại học; cấu trúc "First... Second... Third... Fourth..." hoàn hảo | **80%** |
| 9 | §5.2 Future work | 8 bullet đều nhau, mỗi bullet 1–2 câu cân đối, chốt bằng câu tổng kết "In summary, this thesis delivers..." | 70% |
| 10 | Các cụm từ đếm được toàn văn | "therefore/thereby" dày; "correspondingly", "accordingly", "precisely because"; ngược lại **không** thấy "Nowadays/In conclusion/It is worth noting/plays an important role" — tức nếu có dùng AI thì là thế hệ mô hình mới/có chỉnh sửa, không phải AI thô | — |

**Tín hiệu "lệch pha" đáng chú ý nhất (lý do nghi ngờ chính):** độ chênh giữa chất lượng ngôn ngữ của phần thân (Ch2–Ch5: tiếng Anh gần như bản ngữ, thành ngữ kỹ thuật chuẩn như *"side-step the FWFT exact-full corner"*, *"silently builds the previous version"*) và phần do con người trực tiếp thao tác (bìa sai ngữ pháp "Implementation a", "frame ddressing", "xpertise", TOC sai, MSSV lệch). Người viết được phần thân ở trình độ đó không thể để "Design and Implementation a Basic" trên bìa. Sự lệch pha này là chỉ dấu điển hình của văn bản lai người–máy.

**Kết luận mục 11:** ước lượng tổng thể **60–70% khả năng có sự tham gia đáng kể của AI trong khâu soạn văn bản** (đặc biệt Ch1 mở đầu, đoạn tổng hợp related work, các đoạn diễn giải Ch4, mục 5.1–5.2), trên nền công việc kỹ thuật có thật. Khuyến nghị xử lý: (a) đối chiếu quy định liêm chính học thuật của Khoa về công cụ AI và yêu cầu nhóm **khai báo minh bạch** phạm vi sử dụng; (b) trong buổi bảo vệ, hội đồng nên kiểm tra vấn đáp sâu chính những đoạn nghi ngờ cao (#4, #7, #8) — nếu sinh viên làm chủ nội dung, trả lời được, thì vấn đề còn lại chỉ là khai báo; nếu không giải thích được chính câu chữ của mình, đó là căn cứ đánh giá nghiêm khắc.

---

## 12. GÓC NHÌN HỘI ĐỒNG — 20 CÂU HỎI PHẢN BIỆN KHÓ NHẤT

1. Table 4.12 ghi 1080p@60fps "Fail", nhưng ngay dưới đó các em viết "meets ... up to 1080p @ 60 fps, which is the primary target application". Câu nào đúng? Mục tiêu chính của đề tài rốt cuộc là 30 hay 60 fps?
2. DMA core của riêng các em chiếm bao nhiêu LUT/FF/BRAM? Không có con số đó thì căn cứ nào gọi thiết kế là "compact" so với AXI DMA/VDMA?
3. Nếu phần mềm ghi VSIZE = 0 rồi set RS = 1, RTL nạp `lines_rem <= cfg_vsize - 1` — engine sẽ chuyển bao nhiêu dòng? Có test case nào chứng minh không?
4. HSIZE không chia hết cho 4 byte (ví dụ 2559) thì beat cuối của dòng xử lý thế nào? WSTRB có được điều khiển không, hay các em ngầm ràng buộc phần mềm? Ràng buộc đó ghi ở đâu trong register map?
5. MM2S chỉ có 1 outstanding AR (Table 3.14). Với read latency của cổng HP Zynq cỡ 20–30 cycle, throughput đọc thực còn bao nhiêu so với 395 MB/s? Vì sao mô hình băng thông ở 4.7.4 chỉ tính 3 cycle overhead của kênh ghi?
6. Con số 395 MB/s chưa tính hiệu suất DDR controller, refresh, tranh chấp interconnect. Các em dám cam kết 1080p@30 (cần 249 MB/s) chạy được ngoài đời không, dựa trên bằng chứng nào?
7. `$clog2` có trong Verilog-2001 không? Các em tuyên bố "Verilog-2001" bao nhiêu lần trong luận văn?
8. Giải thích điều kiện `slv_reg_wren = aw_received && w_received && (bvalid || bready)`. Nếu master giữ bready=0 trong khi bvalid=0, chuyện gì xảy ra? Vì sao không phải `!bvalid`?
9. `arready` của CSR là xung 1 chu kỳ (mục 3.2.7.2) hay tổ hợp mức (mục 4.3.8)? Hai chỗ mô tả ngược nhau — RTL thật là gì?
10. Vì sao slave CSR tự trả DECERR cho địa chỉ đọc không hợp lệ trong khi theo ARM IHI 0022 DECERR do interconnect sinh? Vì sao read lỗi → DECERR nhưng write bị khóa → SLVERR — logic phân loại ở đâu?
11. Lý giải "WLAST combinational để tránh deadlock vì slave giữ WREADY chờ WLAST" — một slave AXI hợp chuẩn có được phép làm thế không? Vậy lý do thật sự WLAST phải độc lập WREADY là gì?
12. Upstream IP ngừng gửi vĩnh viễn giữa frame (không TLAST): S2MM đứng ở ST_WAIT_FIFO mãi mãi? Cơ chế phát hiện/thoát bằng phần cứng ở đâu? Nếu chỉ trông vào CPU, CPU biết bằng cách nào ngoài việc "đợi mãi không thấy IOC"?
13. LENERR không phát hiện được stream dài hơn kỳ vọng — dữ liệu thừa nằm trong FIFO sẽ phá frame kế tiếp như thế nào? Giữa hai frame có flush FIFO không? Chỉ ra đoạn RTL.
14. MM2S gặp DECERR vẫn stream dữ liệu rác xuống IP xử lý ảnh mà không có cờ lỗi in-band. Hệ xử lý ảnh phía sau làm sao biết frame hỏng? Vì sao không abort hoặc gắn TUSER?
15. Off-by-one tại exact-full của FIFO (mục 4.2.10): root cause là gì? Chưa tìm ra nguyên nhân mà kết luận "harmless" — nếu điều kiện "engine không bao giờ fill đúng DEPTH khi không drain" bị phá vỡ ở cấu hình khác thì sao?
16. 7 bộ toggle-synchronizer 3 tầng đang chạy với clk_dma = clk: tốn bao nhiêu FF, thêm 3 cycle latency IRQ để làm gì trong cấu hình giao nộp? Khi tách clock thật, các tín hiệu mức và bus cfg_* (sa/hsize/vsize/stride), run — CDC bằng gì? Toggle-sync chỉ lo pulse.
17. BFM tự viết thì ai xác nhận BFM đúng chuẩn AXI? Vì sao không dùng Xilinx AXI Protocol Checker/AXI VIP có sẵn trong Vivado? Không có coverage — các em ước lượng đã phủ bao nhiêu phần trăm hành vi?
18. Table 4.14 gán rst_n vào T18 gọi là "BTN0, active-low". ZedBoard có nút tên BTN0 không, và push-button ZedBoard là active-high hay active-low? Với gán chân này, hệ thống ở trạng thái gì khi không ai chạm vào nút?
19. Các em viết IO constraint cho ZedBoard, vẽ block design nối PS7, đóng gói IP — nhưng khai "equipment constraints" nên không chạy board. Giải thích mâu thuẫn này. Có board hay không?
20. Circular mode ở frame rate cao: IOC là sticky 1 bit — nếu CPU chưa kịp W1C mà frame kế đã xong, phần mềm mất dấu số frame. VDMA có frame counter; thiết kế các em đếm frame bằng gì?

**Điểm sinh viên dễ bị đánh trượt nhất:** câu 1 (mâu thuẫn tự thân), câu 2 (không có số liệu), câu 3–4 (không có test, không có hàng rào), câu 19 (mâu thuẫn về board). Đây đều là những câu **không thể trả lời vòng vo** vì bằng chứng nằm ngay trong báo cáo.

---

## 13. GÓC NHÌN PHẢN BIỆN — YÊU CẦU SỬA TRƯỚC KHI CHO BẢO VỆ

**CRITICAL (bắt buộc, chưa sửa chưa được bảo vệ):**
1. Sửa tên trường trên bìa (University of Technology and **Education**); sửa tiêu đề đúng ngữ pháp và thống nhất với trang nhiệm vụ; sửa MSSV lệch giữa 2 trang bìa.
2. Bổ sung **Tóm tắt tiếng Việt** (TOC có mục "Tóm Tắt" nhưng toàn văn không có trang này).
3. Regenerate toàn bộ TOC/LoF/LoT đúng số trang; đồng bộ tên Chương 3.
4. Xóa/sửa câu "meets ... up to 1080p @ 60 fps..." (mục 4.7.4) — thống nhất kết luận 30 fps với Table 4.12 và Chương 5.
5. Bổ sung bảng resource utilization của **riêng axi_dmac_top** (synthesis out-of-context), tách khỏi hệ validation.
6. Sửa toàn bộ công thức: resolve các nhãn `[eq:...]`, đánh số công thức, khôi phục giá trị bị mất ("gives **16 bytes** (4 beats)"), sửa `s_axis_tready = !fifo_full`.
7. Ghi nguồn trích dẫn vào caption Fig 1.1–1.3 và viết lại caption (bỏ "the proposed DMA" gây hiểu nhầm); rà lại danh mục tham khảo: loại trùng [8]=[15], [10]=[13]; bổ sung trích dẫn trong văn bản hoặc loại bỏ [12], [16]–[20]; chuẩn hóa định dạng IEEE; bổ sung tác giả cho [19].

**MAJOR (phải sửa để bảo vệ thuyết phục):**
8. Làm lại toàn bộ waveform: crop, nền sáng, phóng chữ, chú thích sự kiện; bỏ Fig 4.13–4.14 trùng bảng.
9. Viết lại mô hình throughput: thêm read-latency + FSM overhead cho MM2S, nêu giả định hiệu suất DDR; thêm ít nhất 1 đồ thị throughput vs MAX_BURST; bổ sung phân tích latency.
10. Thống nhất ví dụ vận hành mục 3.7 với MAX_BURST=256 hoặc khai rõ giả định MAX_BURST=16.
11. Giải quyết mâu thuẫn arready (3.2.7.2 vs 4.3.8) và giải thích đúng điều kiện slv_reg_wren; sửa lý giải WLAST.
12. Bổ sung mục "ràng buộc tham số cấu hình" (HSIZE/VSIZE=0, HSIZE % 4 ≠ 0, STRIDE < HSIZE, SA lệch align) — hoặc thêm hàng rào RTL + test case, hoặc khai contract phần mềm rõ ràng trong register map.
13. Gộp 1.3 + phần review trong 1.5 thành một mục Related Work duy nhất, thêm bảng so sánh ≥5 công trình, đối chiếu kết quả của mình với [11], [14] ở Chương 4.
14. Sửa Table 4.14 (tên nút, cực tính reset) và nói thật trạng thái board; sửa claim "covering every sub-module independently"; sửa "Verilog-2001" → "Verilog-2001 với $clog2 (IEEE 1364-2005)" hoặc thay bằng localparam tính tay.
15. Root-cause off-by-one FIFO exact-full hoặc chuyển thành limitation có phân tích điều kiện kích hoạt.
16. Khai báo minh bạch phạm vi sử dụng công cụ AI trong soạn thảo (theo quy định của Khoa).

**MINOR:**
17. Sửa typo: xpertise, ddressing, send_frae, mpop, ".the controller", cụm lặp "master-to-many-slave"; thống nhất 240 vs 249 MB/s; "LIST OF FIGURES/TABLES"; bỏ trùng TNS/DRC/RTL trong bảng viết tắt; thống nhất "PhD" (bỏ "Professor"); điền các mục trống trong Graduation Project Assignment; chuyển caption bảng lên trên bảng + chống tách trang; thống nhất định dạng "Fig X.Y."; sửa khoảng trắng số "101. 6"; bỏ màu xanh hyperlink khi in.

---

## 14. CHẤM ĐIỂM

| Hạng mục | Điểm /10 | Căn cứ chính |
|---|---|---|
| Hình thức | 4.0 | Bìa sai tên trường, thiếu Tóm tắt TV, TOC sai toàn bộ, công thức vỡ, waveform không đọc được — dù bảng biểu và hình tự vẽ tốt |
| Nội dung | 6.0 | Cấu trúc tốt, chi tiết thiết kế đầy đủ; trừ vì mâu thuẫn 60fps, tổng quan mỏng, ví dụ số lệch cấu hình |
| Kỹ thuật | 6.5 | RTL + verification unit/integration nghiêm túc, timing/DRC sạch; trừ vì thiếu coverage, thiếu số liệu core, corner tham số hở, throughput model sơ sài |
| Đóng góp | 5.0 | Bản tái hiện tập con VDMA mở và có tài liệu tốt; nhưng không mã kèm theo, không đo đạc thật → đóng góp khó kiểm chứng |
| Khả năng bảo vệ | 5.0 | Nhiều câu hỏi ở mục 12 hiện không có bằng chứng để trả lời; nếu sinh viên nắm chắc RTL thì cứu được |
| Tính mới | 3.5 | AXI VDMA đã có mọi tính năng chính; tính mới chỉ ở "mở + nhỏ + dễ hiểu" và chưa được định lượng |
| Tính ứng dụng | 6.5 | IP đóng gói 5 giao diện, register map giống Xilinx, dùng được trong pipeline Zynq nếu kiểm chứng thêm trên board |
| **TỔNG** | **5.5/10** | |

**Xếp loại hiện trạng: TRUNG BÌNH.** (Nếu sửa hết mục Critical + Major và bảo vệ vấn đáp tốt, phần lõi kỹ thuật đủ sức đưa luận văn lên mức **KHÁ**, chạm **GIỎI** nếu bổ sung được kết quả chạy board.)

---

## 15. KẾ HOẠCH CHỈNH SỬA (SẮP THEO ƯU TIÊN)

| # | Vị trí | Vấn đề | Mức độ | Cách sửa | Ví dụ sửa |
|---|---|---|---|---|---|
| 1 | Bìa (tr. 1–2) | Sai tên trường; tiêu đề sai ngữ pháp; MSSV lệch 22119002/22119902 | Critical | Sửa cả 2 trang bìa, đối chiếu thẻ SV | "HCMC University of Technology and Education — DESIGN AND IMPLEMENTATION **OF** A BASIC DIRECT MEMORY ACCESS CONTROLLER (DMAC) FOR **AN** EDGE IMAGE PROCESSING SYSTEM" |
| 2 | Sau Abstract (tr. 15) | Thiếu trang Tóm tắt tiếng Việt dù TOC liệt kê | Critical | Dịch Abstract sang tiếng Việt, chèn trước LoF | "Luận văn trình bày thiết kế, kiểm chứng chức năng và hiện thực FPGA của bộ điều khiển DMA hai kênh..." |
| 3 | TOC (tr. 7–12) | Toàn bộ số trang sai (lệch 11–14); tên Ch3 khác thân bài | Critical | Regenerate TOC/LoF/LoT tự động sau khi chốt layout | TOC ghi "1 INTRODUCTION ... 22" |
| 4 | §4.7.4 (tr. 100) | Câu "meets ... up to 1080p @ 60 fps, which is the primary target" mâu thuẫn Table 4.12 | Critical | Xóa câu; viết lại kết luận | "The core meets real-time 1080p@30fps per channel; 1080p@60fps requires a 64-bit datapath (Section 5.2)." |
| 5 | §4.7.2 (tr. 97–98) | Chỉ có utilization cả hệ validation, không có số của riêng core | Critical | Chạy `synth_design -mode out_of_context` cho axi_dmac_top, thêm bảng | "axi_dmac_top standalone: X LUT / Y FF / Z RAMB36 (≈N% of xc7z020)" |
| 6 | §2.3.3 (tr. 36), §3.5.4 (tr. 61) | Lộ nhãn "Eq. ([eq:line-addr])"; công thức không đánh số; mất giá trị "gives (4 beats)" | Critical | Đánh số (2.1)...(3.3); resolve mọi tham chiếu; khôi phục số bị mất | "given by Eq. (2.1)–(2.3)"; "0xFF0 gives bytes_to_boundary = 16 (4 beats)" |
| 7 | Fig 1.1–1.3 (tr. 25–27) | Hình mượn không ghi nguồn; caption "the proposed DMA" gây hiểu nhầm | Critical | Thêm trích dẫn vào caption, viết lại caption trung lập | "Fig 1.2. Four-channel AHB DMA architecture of Chi & Zheng (adapted from [11])" |
| 8 | References (tr. 109–110) | [8]=[15], [10]=[13] trùng; [12],[16]–[20] không được trích dẫn; [19] không tác giả; format lộn xộn | Critical | Khử trùng, đánh số lại, mỗi ref phải được cite ít nhất 1 lần, chuẩn IEEE | Gộp [15]→[8]; [13]→[10]; cite [12] tại 1.5 hoặc xóa |
| 9 | §3.4.7 (tr. 59) | "s_axis_tready = fifo_full" sai dấu | Major | Sửa phủ định, rà mọi công thức tương tự | "s_axis_tready = **!**fifo_full" |
| 10 | Fig 4.2–4.12 (tr. 78–96) | Waveform nền đen, chữ không đọc được, còn GUI chrome | Major | Crop vùng tín hiệu, nền trắng, ≥8pt, chú thích mũi tên sự kiện | Fig 4.10: đóng khung 2 lần AR handshake, ghi "araddr=0x1000_0FF0, arlen=3" ngay trên hình |
| 11 | §4.7.4 (tr. 99–100) | Model 395 MB/s bỏ qua read latency MM2S, FSM overhead, hiệu suất DDR; không phân tích latency | Major | Viết lại model 2 kênh riêng; thêm đồ thị throughput vs MAX_BURST; thêm mục latency | "MM2S sustained ≈ 1024B/((256+L_rd+4)×10ns) với L_rd = 25 cycle → ≈ 359 MB/s" |
| 12 | §3.7.1–3.7.2 (tr. 68–70) | Ví dụ dùng arlen=15 trong khi mặc định MAX_BURST=256 | Major | Khai rõ "ví dụ này dùng MAX_BURST=16 cho gọn" hoặc tính lại với 256 | "With MAX_BURST=256: row = 3 bursts (1024+1024+512 B)" |
| 13 | §3.2.7.2 vs §4.3.8 | Mô tả arready mâu thuẫn (pulse vs combinational) | Major | Đối chiếu RTL, sửa một trong hai mô tả | Giữ mô tả đúng theo dmac_csr.v, xóa mô tả sai |
| 14 | §3.2.7.1 (tr. 46) | slv_reg_wren gated bởi "(bvalid ∨ bready)" không giải thích được | Major | Kiểm tra RTL; nếu là `!bvalid` thì sửa văn bản; nếu đúng như viết thì phân tích + thêm TC | "slv_reg_wren = aw_received && w_received && !bvalid" |
| 15 | §3.3–3.4, Ch4 | Không có hàng rào/test cho HSIZE=0, VSIZE=0, HSIZE%4≠0, STRIDE<HSIZE | Major | Thêm mục "Programming constraints" trong 3.2 + ít nhất 2 TC bất thường | "Writes with VSIZE=0 are rejected (SLVERR) / clamped to 1; TC: vsize=0 → engine stays IDLE" |
| 16 | §1.3 + §1.5 | Literature review xé đôi, nằm trong Methodology; không bảng so sánh | Major | Gộp thành 1.3 Related Work: 2 IP Xilinx + ≥4 bài báo + bảng so sánh + gap | Bảng: Work / Bus / Channels / 2D / Error / Fmax / Area |
| 17 | §4.8.1, Table 4.14 | "BTN0, active-low" — ZedBoard không có BTN0; button active-high | Major | Sửa thành BTNU (T18) + mạch đảo/OR với FCLK_RESET0_N; nói rõ chưa chạy board | "rst_n = ~BTNU (T18, active-high push-button, inverted)" |
| 18 | Abstract, §4.1.1 | Claim "covering every sub-module independently" sai với addr_prep_4kb, pulse_cdc | Major | Sửa claim hoặc thêm 2 unit TB nhỏ | "four unit benches plus one integration bench; addr_prep_4kb is exercised via MM2S TC6" |
| 19 | §3.5.2 và mọi chỗ "Verilog-2001" | $clog2 không thuộc Verilog-2001 | Major | Đổi claim thành Verilog-2005 hoặc thay $clog2 | "described in Verilog (IEEE 1364-2005)" |
| 20 | §4.2.10 | Off-by-one exact-full chưa root-cause nhưng kết luận "harmless" | Major | Debug đến nguyên nhân (nghi vấn: tương tác fifo_full_active với ram_read_en) hoặc phát biểu limitation kèm điều kiện kích hoạt | "Root cause: occupancy counts pipeline reg, so mem-full occurs at DEPTH+1..." |
| 21 | Table 4.2 (tr. 76) | Tham chiếu TC1a/TC1b không tồn tại | Minor | Đồng bộ với Table 4.6 | "S2MM TC1, TC3–TC5" |
| 22 | §4.7.5, §4.8.2 | Dẫn nhầm Table 4.11/4.12 (đúng: 4.10/4.11) | Minor | Sửa cross-reference | "(Table 4.10)"; "(Table 4.11)" |
| 23 | Toàn văn | Typos: xpertise, ddressing, send_frae, mpop, ".the", "master-to-many-slave" lặp; 240 vs 249 MB/s; "1. 2 MB", "101. 6 MHz" | Minor | Soát chính tả + tìm-thay khoảng trắng số | "extensive expertise"; "2D frame addressing"; "≈249 MB/s" thống nhất |
| 24 | Tr. 16–21 | "LIST OF FIGURE/TABLE"; bảng viết tắt trùng TNS/DRC/RTL, không sort | Minor | Sửa tiêu đề, khử trùng, sort A–Z | "LIST OF FIGURES" |
| 25 | Tr. 3, 13–14 | Assignment sheet bỏ trống các mục; "Professor" vs "PhD" | Minor | Điền đủ; thống nhất "Dr." | "Advisor: Dr. Pham Van Khoa" |
| 26 | Layout | Caption bảng nằm dưới + tách trang (Table 3.2, 4.8); tr. 41 trống 3/4 | Minor | Caption lên trên bảng, bật keep-with-next | — |

---

## 16. KẾT LUẬN CUỐI CỦA GIÁM KHẢO

☐ Cho bảo vệ ngay
☐ Cho bảo vệ sau khi sửa nhỏ
☑ **BẮT SỬA LỚN RỒI MỚI BẢO VỆ**
☐ Không đủ điều kiện bảo vệ

**Giải thích:**

1. **Vì sao không phải "không đủ điều kiện":** khối lượng công việc là có thật và không nhỏ — một RTL DMA hai kênh với 4KB splitter, CSR đầy đủ W1C/write-lock, 27 test case tự kiểm tra có integration loopback so khớp bộ nhớ từng word, timing closure và DRC sạch trên xc7z020. Nhiều chi tiết (race testbench delta-cycle, REQP-1839, FWFT pop fix) không thể bịa. Nền tảng này đủ để bảo vệ **sau khi sửa**.

2. **Vì sao không thể cho bảo vệ ngay hoặc sửa nhỏ:** (a) các lỗi hình thức ở mức "không thể trình ra hội đồng" — sai tên trường trên bìa, thiếu Tóm tắt tiếng Việt (thường là yêu cầu bắt buộc của quy định trình bày), TOC sai toàn bộ, công thức lộ mã nguồn soạn thảo; (b) **một kết luận kết quả tự mâu thuẫn** (1080p@60) nằm ngay trung tâm chương kết quả; (c) thiếu dữ liệu tài nguyên của riêng core khiến đóng góp chính ("compact, open alternative") không có bằng chứng; (d) mâu thuẫn "equipment constraints" vs bộ constraint ZedBoard cần được giải trình trung thực; (e) dấu hiệu AI trong văn bản đủ đậm (60–70%) để yêu cầu khai báo minh bạch và kiểm tra vấn đáp — kết hợp với (a)–(d), tổng rủi ro với nhóm trong buổi bảo vệ hiện tại là rất cao.

3. **Điều kiện tái nộp:** hoàn tất 8 mục Critical + tối thiểu các mục Major #9–#19 trong bảng mục 15; nộp bản giải trình từng mục; GVHD xác nhận đã kiểm tra vấn đáp nội bộ với hai sinh viên về các câu hỏi mục 12 (đặc biệt câu 1–6). Thời gian đề nghị: 3–4 tuần.

4. **Lời khuyên thẳng cho nhóm:** phần các em làm tốt nhất — RTL và bộ test — lại là phần bị lớp vỏ trình bày cẩu thả và những câu chữ "quá mượt không phải của mình" che mất. Hội đồng chấm cái các em **chứng minh được**, không chấm cái các em **viết hay**. Sửa cho bản báo cáo trung thực đúng bằng cái các em đã làm, nắm chắc từng dòng RTL để trả lời 20 câu ở mục 12, thì đề tài này bảo vệ được ở mức Khá một cách đàng hoàng.

---
*Bản nhận xét lập theo yêu cầu rà soát khắt khe chuẩn hội đồng; mọi nhận định về dấu hiệu AI là đánh giá xác suất dựa trên đặc điểm văn phong, không phải kết luận pháp lý.*

