# RÀ SOÁT SLIDE — DMAC_defense_20slides_v2

**Nguồn:** `.reports/DMAC_defense_20slides_v2.pptx (1).pdf` (19 trang PDF, dù tên file ghi "20slides" — kiểm tra lại file .pptx gốc xem có đúng 20 slide, có thể xuất PDF hụt 1 trang).
**Đối chiếu với:** `THESIS_FINAL_DMA_REVISED.docx` (bản đã sửa), `Chapter4/Images/*.png`, `BAO_CAO_CHINH_SUA_THESIS.md`, `MOCK_DEFENSE_QA.md`.

**Tóm tắt nhanh:** 5 chỗ "CHÈN HÌNH" chưa có ảnh — đã xác định đúng file cần dùng cho từng chỗ. Quan trọng hơn: phát hiện **2 lỗi nội dung nghiêm trọng** đang nằm sẵn trên slide, độc lập với các lỗi thesis đã sửa — trong đó có **đúng loại mâu thuẫn 1080p@60fps** mà hội đồng từng bắt lỗi trong thesis, nay lặp lại y hệt trên slide 17.

---

## PHẦN A — 5 CHỖ THIẾU HÌNH (map đúng file)

Danh sách hình thật trong thesis (List of Figures) không khớp số thứ tự với **tên file** trong `Chapter4/Images/` — do một hình bị dời vị trí khi chỉnh sửa (Fig 4.10 "4KB boundary" được chèn sớm hơn, đẩy các hình sau lùi +1 so với tên file cũ). Tôi đã mở từng ảnh để xác nhận nội dung khớp caption thật, bảng dưới đây dùng **đúng tên file vật lý**, không phải số hình danh nghĩa:

| Slide | Placeholder ghi trên slide | Hình thật cần dùng (đã xác nhận nội dung) | File chính xác | Tình trạng ảnh |
|---|---|---|---|---|
| 10 (Unit verification — FIFO & CSR) | "Fig 4.4 — IOC pulse crossing the CDC path" | Fig 4.4 thật: *"CSR TC2 — toggle flip-flop, three-stage synchroniser..."* — đúng chủ đề | `Chapter4/Images/fig4-4_csr_cdc.png` | ⚠️ Ảnh xsim nền đen nguyên GUI, cần crop |
| 14 (Unit verification — S2MM & MM2S) | "Fig 4.10 — two AR bursts split at the 4KB boundary" | Đã mở ảnh, xác nhận đúng: `araddr` bước từ `0x10000FF0`→`0x10001000`, `arlen=03` | `Chapter4/Images/fig4-15_4kb_boundary.png` ⚠️ tên file ghi số 15 nhưng đây mới là hình 4.10 thật | ⚠️ Ảnh xsim nền đen, cần crop |
| 15 (Integration verification) | "Fig 4.11 — end-to-end pipeline waveform" | Đã mở ảnh, xác nhận đúng: `tb_axi_dmac_top` — CSR write → MM2S araddr → luồng stream | `Chapter4/Images/fig4-10_top_e2e.png` ⚠️ tên file ghi số 10 nhưng đây là hình 4.11 thật | ⚠️ Ảnh xsim nền đen, cần crop |
| 16 (Synthesis on Zynq-7000) | "Fig 4.14 — post-route timing summary" | Đã mở ảnh, xác nhận đúng: panel "Design Timing Summary" WNS=0.156ns | `Chapter4/Images/fig4-13_timing.png` ⚠️ tên file ghi số 13 nhưng đây là hình 4.14 thật | 🔴 **Ảnh chụp NGUYÊN CỬA SỔ VIVADO** (menu, Flow Navigator, Tcl Console...) — bắt buộc crop chỉ giữ panel Design Timing Summary trước khi đưa lên slide |
| 17 (Bandwidth/comparison/IP packaging) | "Fig 4.15 — IP Integrator block design" | Đã mở ảnh, xác nhận đúng: sơ đồ block design PS7+SmartConnect+dma+2 BRAM ctrl | `Chapter4/Images/fig4-14_ipi.png` ⚠️ tên file ghi số 14 nhưng đây là hình 4.15 thật | ✅ **Ảnh này sạch, không GUI chrome — dùng thẳng được, không cần chỉnh** |

**Lưu ý khi chèn 4/5 ảnh còn lại (trừ IP Integrator):** đây chính là loại ảnh mà hội đồng đã chê trong bản nhận xét gốc — "screenshot xsim nền đen nguyên trạng, còn nguyên GUI chrome, tên tín hiệu ~4pt khi in". Đừng dán thẳng vào slide. Quy trình tối thiểu trước khi dùng:
1. Crop chỉ vùng tín hiệu liên quan (bỏ toolbar Vivado, thanh cuộn).
2. Đổi theme waveform sang nền sáng (Tools → Settings → Colors trong Vivado) trước khi chụp lại, hoặc invert màu trong ảnh đã có.
3. Phóng to chỉ 6–8 tín hiệu quan trọng nhất (bỏ bớt các dòng không liên quan đến câu chuyện của slide đó).
4. Thêm chú thích mũi tên/khung chỉ đúng sự kiện được nhắc trong caption (ví dụ slide 14: khoanh 2 lần AR handshake, ghi rõ `araddr=0x1000_0FF0 → 0x1000_1000`).

Riêng **fig4-13_timing.png** cần xử lý nặng nhất vì là screenshot toàn màn hình Vivado — chỉ nên giữ đúng bảng "Setup / Hold / Pulse Width" (WNS 0.156ns, WHS 0.018ns, 0 failing endpoints), crop bỏ hẳn phần Device layout phía trên và Flow Navigator bên trái.

---

## PHẦN B — LỖI NỘI DUNG CẦN SỬA NGAY (không phải chỉ thiếu hình)

### 🔴 B-1. Slide 17 — Bảng bandwidth nói 1080p@60fps là "OK", **mâu thuẫn với chính số liệu bên dưới và với thesis đã sửa**

Bảng trên slide:

| Workload | Required | Available |
|---|---|---|
| 1080p @ 30 fps | 249 MB/s | **OK — 1 channel** |
| 1080p @ 60 fps | 498 MB/s | **OK — 2 channels** |

Ngay dòng chú thích bên dưới slide ghi: *"≈395 MB/s sustained per channel"*. Tự đối chiếu: **395 < 498** — nghĩa là theo đúng số trên chính slide này, 1080p@60fps **không đạt**, nhưng ô kết quả lại ghi "OK". "2 channels" ở đây gây hiểu nhầm nghiêm trọng: MM2S (đọc, qua HP0) và S2MM (ghi, qua HP1) là **hai luồng dữ liệu độc lập, phục vụ hai chiều khác nhau của cùng một pipeline** (đọc frame nguồn / ghi frame đã xử lý) — không thể cộng dồn băng thông của chúng lại để phục vụ một yêu cầu 60fps của một chiều duy nhất.

Đây là **đúng loại lỗi Critical #4** mà hội đồng đã bắt trong văn bản thesis cũ ("meets... up to 1080p @ 60 fps") và đã được sửa trong `THESIS_FINAL_DMA_REVISED.docx` (mục 4.7.4). Slide hiện tại đang **tái tạo lại chính xác lỗi đó**, độc lập với thesis. Nếu hội đồng hỏi thẳng câu 1 trong `MOCK_DEFENSE_QA.md` ("Table 4.12 ghi Fail, nhưng slide/kết luận lại nói OK — mục tiêu thật là 30 hay 60fps?") mà slide vẫn còn ghi "OK" thì sẽ lộ ngay mâu thuẫn trước mặt hội đồng.

**Cách sửa:**
```
Dòng 1080p @ 60 fps:  Available = "Fail — exceeds per-channel capacity (395 < 498 MB/s)"
```
Và làm rõ ràng buộc: mỗi kênh (MM2S/S2MM) là một đường bandwidth độc lập, chỉ đạt 1080p@30fps mỗi chiều với cấu hình 32-bit/100MHz hiện tại; 1080p@60fps và 4K là **future work**, cần datapath rộng hơn (64-bit) — khớp đúng với bullet "Wider data path (64/128-bit) for 4K-class workloads" đã có sẵn ở slide 18 (Future work). Sau khi sửa, hai slide sẽ nhất quán với nhau thay vì mâu thuẫn.

### 🔴 B-2. Slide 9 — Sơ đồ FIFO ghi "DEPTH=64" ngay cạnh bullet text ghi "depth 512 beats"

Trong khung sơ đồ `axi_stream_fifo`, tiêu đề ghi: **"axi_stream_fifo (DEPTH=64, DATA_WIDTH=32)"**. Nhưng bullet bên trái cùng slide ghi: *"Two-stage FIFO: inferred BRAM array + output register — depth 512 beats..."*. Hai con số **512 vs 64 mâu thuẫn ngay trên cùng một slide**.

Con số đúng theo thiết kế hiện tại (và theo CLAUDE.md, thesis) là **FIFO_DEPTH = 512**. Số 64 là giá trị **lịch sử** của một phiên bản thiết kế cũ trước khi FIFO được tăng độ sâu để thỏa điều kiện `FIFO_DEPTH > MAX_BURST` (256) — đây cũng chính là chi tiết "64→512" mà hội đồng từng thắc mắc "chưa từng được giới thiệu" và đã được thêm câu giải thích trong thesis bản REVISED (§4.7.2).

**Cách sửa:** đổi tiêu đề sơ đồ thành `axi_stream_fifo (DEPTH=512, DATA_WIDTH=32)`. Nếu muốn giữ giá trị 64 vì lý do minh họa gọn, phải ghi chú rõ "example depth shown; actual = 512" — nhưng đơn giản và an toàn nhất là sửa thẳng thành 512 cho khớp toàn bộ tài liệu.

### 🟡 B-3. Slide 16 & 18 — Con số "14.2% LUT" / "much smaller footprint" đang dùng số của TOÀN HỆ THỐNG, không phải riêng DMA core

Bảng utilization trên slide 16 (7,546 LUT / 8,050 FF / 10 BRAM / 0 DSP, 14.2%/7.6%/7.1%/0%) là số của **`design_bram` — toàn bộ hệ thống validation**, gồm PS7 + SmartConnect + 2 BRAM controller + DMA (đúng như Table 4.10 gốc trong thesis). Slide hiện **không có bất kỳ ghi chú nào** phân biệt điều này, và slide 17 dùng nguyên cụm "much smaller footprint" (so với AXI DMA/VDMA) mà không có số liệu core-only để chứng minh; slide 18 lặp lại "14.2% LUT" trong mục Contributions như thể đó là chi phí của riêng DMA.

Đây chính xác là **câu hỏi phản biện số 2** ("DMA core của các em chiếm bao nhiêu LUT/FF/BRAM?") — điểm yếu nghiêm trọng nhất theo bản nhận xét gốc, và hiện bộ slide **chưa có** con số đó ở bất kỳ đâu.

**Cách sửa (bắt buộc trước khi thuyết trình):**
1. Thêm ghi chú nhỏ dưới bảng ở slide 16: *"Full validation system (PS7 + interconnect + 2× BRAM controller + DMA). DMA core alone: **[X]** LUT / **[X]** FF / **[X]** BRAM (see backup slide)."*
2. Chạy synthesis out-of-context cho riêng `axi_dmac_top` (lệnh Tcl đã có sẵn trong `BAO_CAO_CHINH_SUA_THESIS.md` mục K1) để lấy số **[X]** thật.
3. Thêm 1 backup slide "DMA core-only utilization" — đúng như đã lên kế hoạch ở `KE_HOACH_BAO_VE_SLIDES.md` mục 2.3 (Backup B2), hiện chưa có trong bộ 19 slide.
4. Chỉ sau khi có số này mới nên giữ chữ "much smaller footprint" ở slide 17 — nếu không, nên đổi thành câu trung thực hơn: "no descriptor/scatter-gather machinery, only 5 fixed AXI interfaces" (mô tả tính năng, không phải con số chưa chứng minh được).

### 🟡 B-4. Slide 1 — Tiêu đề vẫn thiếu "AN" trước "Edge Image Processing System"

Tiêu đề trên slide: *"...for Edge Image Processing System"*. Đây đúng là lỗi ngữ pháp mà hội đồng đã bắt trên bìa thesis cũ ("thiếu mạo từ AN"), và đã được sửa trong `THESIS_FINAL_DMA_REVISED.docx` thành *"...for an Edge Image Processing System"*. Slide tiêu đề hiện **chưa đồng bộ** với bản thesis đã sửa.

**Cách sửa:** đổi thành `Design and Implementation of a Basic Direct Memory Access Controller (DMAC) for an Edge Image Processing System` — khớp 100% với thesis.

### 🟢 B-5. Slide 2 — Lỗi chính tả tiêu đề "OVERIEW" → "OVERVIEW"

Thiếu chữ "V". Lỗi nhỏ nhưng nằm ngay slide thứ 2, đập vào mắt hội đồng sớm nhất — nên sửa đầu tiên trong danh sách việc dễ.

### 🟢 B-6. Slide 7 — Nhãn mục sai vị trí trong luồng trình bày

Slide 7 ("2D DMA — transferring image frames") mang nhãn góc trên "**2 · BACKGROUND**", nhưng nó nằm **kẹp giữa hai slide Implementation** (slide 6 "Control-Status Register" trước nó, slide 8 "4KB Boundary" sau nó) — tạo trình tự nhãn mục 3→2→3 gây khó hiểu, ngược với outline đã công bố ở slide 2 (Background phải đứng trước Implementation). Nội dung slide 7 cũng mô tả **tham số thực của thiết kế** (HSIZE/VSIZE/STRIDE, IOC, W1C, Circular) — đây là chi tiết triển khai (implementation), không phải kiến thức nền (background) thuần túy.

**Cách sửa:** đổi nhãn góc trên thành "**3 · IMPLEMENTATION**" cho khớp mạch nội dung, hoặc di chuyển slide này lên ngay sau slide 4 (trước khi vào Implementation) nếu muốn giữ đúng nghĩa "Background". Đồng thời: slide 3–6 dùng kiểu tiêu đề lớn "N.SectionName" (chữ giãn cách), còn slide 7–18 chuyển sang kiểu eyebrow nhỏ "N · SECTION NAME" — hai kiểu định dạng khác nhau cho cùng một vai trò, nên thống nhất lại một kiểu cho toàn bộ deck.

---

## PHẦN C — NỘI DUNG NÊN BỔ SUNG (không phải lỗi, nhưng làm bộ slide chắc hơn)

### C-1. Chưa có slide/bảng nào cho thấy **Register Map** thật (offset 0x00–0xFC)
Toàn bộ 19 slide không có bảng thanh ghi CSR (MM2S_DMACR/DMASR/SA/HSIZE/VSIZE/STRIDE, S2MM tương ứng, DMAC_CAP/VER). Đây là nội dung hội đồng chuyên FPGA rất hay hỏi cụ thể ("Bit 12 của DMASR là gì?"). Gợi ý: thêm 1 slide rút gọn (chỉ 6–7 dòng quan trọng nhất) ngay sau slide 6 (CSR block diagram), hoặc để làm backup slide nếu không đủ thời gian trong phần chính.

### C-2. Chưa có slide "Limitations" chủ động trước Conclusion
Theo `KE_HOACH_BAO_VE_SLIDES.md` (S17) và `MOCK_DEFENSE_QA.md` (Phần H), nên có 1 slide liệt kê chủ động 4 giới hạn: chưa chạy board thật, chưa có coverage metrics hình thức, timing chỉ 1 lần P&R, LENERR không bắt được stream dài hơn kỳ vọng. Bộ slide hiện tại nhảy thẳng từ slide 17 (Bandwidth/IP packaging) sang slide 18 (Conclusion & Future work) mà không chủ động thừa nhận giới hạn — rủi ro bị hội đồng "phát hiện" thay vì nhóm tự nêu trước. Nên chèn 1 slide Limitations giữa 17 và 18.

### C-3. Chưa có backup slide nào cho Q&A
Bộ 19 slide dừng ở "Thank you" — không có slide dự phòng nào phía sau. Theo kế hoạch đã lập (`KE_HOACH_BAO_VE_SLIDES.md` mục 2.3), nên có ít nhất 10–12 backup slide map thẳng vào các câu hỏi khó nhất (utilization core-only, guard zero-geometry, arready/slv_reg_wren, DECERR/WLAST, off-by-one FIFO, board BTNU...). Nội dung trả lời chi tiết cho từng câu đã có sẵn trong `MOCK_DEFENSE_QA.md` — chỉ cần rút gọn thành slide.

### C-4. Slide 3 (Introduction) thiếu con số định lượng neo bài
Hiện tại chỉ có bullet định tính ("Communication delays bandwidth limitations"). Nên thêm 1 con số cụ thể: **1080p @ 30fps ≈ 249 MB/s mỗi chiều** — đây là con số xuất hiện lại ở slide 17 (Required column), nên giới thiệu sớm ở slide 3 để tạo mạch nhất quán "vấn đề → giải pháp → kết quả đo được" xuyên suốt bài.

### C-5. Slide 17 nên phân tách rõ băng thông đọc (MM2S) và ghi (S2MM)
Con số "≈395 MB/s sustained per channel" hiện dùng chung cho cả hai kênh. Theo phân tích trong `MOCK_DEFENSE_QA.md` (Q15), MM2S chỉ có 1 outstanding AR nên băng thông đọc thực tế thấp hơn kênh ghi — đây là điểm hội đồng khai thác được. Nếu đã đo được số riêng cho MM2S (mục K2 trong kế hoạch), nên tách thành 2 dòng số thay vì gộp chung "per channel", để không bị hỏi vặn lộ ra ngay tại chỗ.

### C-6. Slide 4 (DMA system overview — BR/BG, Flow-Through/Fly-By) nên ghi chú đây là lý thuyết nền, không phải kiến trúc của chính thiết kế
Sơ đồ BR (Bus Request)/BG (Bus Grant) mô tả DMA kiểu bus arbitration cổ điển (kiểu 8237/AHB shared-bus) — thiết kế thật trong luận văn dùng kiến trúc AXI master/slave point-to-point, **không có** cơ chế BR/BG này. Nếu không ghi chú, hội đồng có thể hỏi "BR/BG của thiết kế em nằm ở đâu trong RTL?" và câu trả lời đúng là "đây là mô hình lý thuyết tổng quát, thiết kế thật dùng handshake AXI valid/ready thay cho BR/BG" — nên có sẵn 1 dòng chữ nhỏ ghi rõ điều này trên slide để tránh bị hiểu nhầm là đặc tả của chính thiết kế.

---

## PHẦN D — CHECKLIST TỔNG HỢP THEO ƯU TIÊN

**🔴 Phải sửa trước khi tập (sai số liệu, có thể bị hỏi xoáy ngay):**
- [ ] B-1: Slide 17 — sửa "1080p@60fps: OK" → "Fail — exceeds per-channel capacity"
- [ ] B-2: Slide 9 — sửa "DEPTH=64" → "DEPTH=512" trong sơ đồ FIFO
- [ ] B-3: Slide 16/18 — thêm ghi chú "toàn hệ thống, không phải riêng core" + chạy K1 lấy số core-only thật, thêm backup slide

**🟡 Nên sửa (nhất quán với thesis đã revise, tăng độ tin cậy):**
- [ ] B-4: Slide 1 — thêm "an" trước "Edge Image Processing System"
- [ ] B-6: Slide 7 — sửa nhãn "2·BACKGROUND"→"3·IMPLEMENTATION" hoặc dời vị trí slide; thống nhất kiểu heading toàn deck

**🟢 Nhanh, dễ, không tốn thời gian:**
- [ ] B-5: Slide 2 — "OVERIEW" → "OVERVIEW"

**📌 Chèn 5 hình còn thiếu (Phần A):**
- [ ] Slide 10 ← `fig4-4_csr_cdc.png` (crop, nền sáng)
- [ ] Slide 14 ← `fig4-15_4kb_boundary.png` (crop, nền sáng)
- [ ] Slide 15 ← `fig4-10_top_e2e.png` (crop, nền sáng)
- [ ] Slide 16 ← `fig4-13_timing.png` (crop nặng — bỏ toàn bộ cửa sổ Vivado, chỉ giữ panel Timing Summary)
- [ ] Slide 17 ← `fig4-14_ipi.png` (dùng thẳng, không cần chỉnh)

**➕ Bổ sung nếu còn thời gian (Phần C, tăng độ chắc chắn khi bảo vệ):**
- [ ] C-2: Thêm 1 slide Limitations trước Conclusion
- [ ] C-3: Làm 10–12 backup slide theo `MOCK_DEFENSE_QA.md`
- [ ] C-1: Thêm bảng register map rút gọn (chính hoặc backup)
- [ ] C-4, C-5, C-6: các ghi chú làm rõ số liệu/phạm vi
