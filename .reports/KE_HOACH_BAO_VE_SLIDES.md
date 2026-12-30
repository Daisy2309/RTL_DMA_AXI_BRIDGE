# KẾ HOẠCH THUYẾT TRÌNH BẢO VỆ LVTN (20–30 phút) + KẾ HOẠCH LÀM SLIDE

**Đề tài:** Design and Implementation of a Basic DMAC for an Edge Image Processing System
**Nhóm:** Hoàng Thị Linh Chi & Ngô Quý Đạt — **GVHD:** TS. Phạm Văn Khoa
**Nguyên tắc xuyên suốt** (rút từ nhận xét hội đồng): *"Hội đồng chấm cái các em chứng minh được, không chấm cái các em viết hay."* Mọi slide chỉ chứa số liệu có nguồn (waveform / .rpt / bảng trong thesis). Tuyệt đối KHÔNG nói "1080p@60fps" như mục tiêu đạt được — con số đúng là **1080p@30fps/kênh (249 MB/s cần vs ≈395 MB/s trần lý thuyết)**.

---

## PHẦN 1 — TIMELINE THUYẾT TRÌNH

Thiết kế lõi **20 phút** (an toàn cho slot 20–30'), kèm **phương án giãn lên 25–30'** và **phương án cắt xuống 15'** ở cuối. Tổng slide chính: **19** + backup.

### Timeline chi tiết (bản 20 phút)

| # | Thời gian | Slide | Nội dung & thông điệp chính | Người nói |
|---|-----------|-------|------------------------------|-----------|
| 1 | 0:00–0:30 | S1: Title | Tên đề tài (đúng bản đã sửa: "...OF A BASIC ... FOR AN EDGE..."), 2 SV + MSSV (đã đối chiếu thẻ SV!), GVHD | Chi |
| 2 | 0:30–1:00 | S2: Outline | 6 mục: Motivation → Objectives → Architecture → Verification → Results → Conclusion | Chi |
| 3 | 1:00–3:00 | S3–S4: Motivation & Problem | Edge device phải xử lý ảnh tại chỗ; 1 luồng 1080p@30 BGRA = **249 MB/s mỗi chiều** — CPU copy không kham nổi → cần DMA 2 kênh 2D. Nêu bài toán: đọc frame từ DDR ra stream (MM2S) và ngược lại (S2MM), đồng thời | Chi |
| 4 | 3:00–4:30 | S5: Objectives & Scope | 5–6 mục tiêu đo được (dual-channel, 2D stride, 4KB rule, CSR+IRQ+error, verify bằng simulation, implement trên xc7z020 @100MHz). **Nói rõ scope ngay tại đây:** kiểm chứng bằng xsim + static sign-off; chạy board = future work (chặn trước câu hỏi 19) | Chi |
| 5 | 4:30–6:00 | S6: Related Work & Gap | Bảng so sánh ≥5 công trình (bảng K7 đã điền số **[X]** từ paper). Gap phát biểu **trung thực**: VDMA đã có 2D+circular; đóng góp của nhóm = bản **mở, nhỏ gọn, tự kiểm chứng được** (kèm số LUT core-only) | Chi |
| 6 | 6:00–8:00 | S7–S8: System Architecture | Block diagram top-level (Fig 3.1): 5 AXI interface, 6 module. Chỉ tay theo luồng dữ liệu: DDR→MM2S→FIFO→stream→(IP)→S2MM→DDR. Register map 1 slide (chỉ highlight DMACR/DMASR/SA/HSIZE/VSIZE/STRIDE + **Programming constraints** mới thêm) | Chi |
| 7 | 8:00–9:30 | S9: 2D Addressing | Công thức (2.1)–(2.3) + hình frame buffer stride≠hsize. Ví dụ số: 640×480 trong buffer stride 1024 | Chi |
| 8 | 9:30–11:00 | S10: 4KB Boundary Splitter | Triple-clamp (3.1)–(3.3) + ví dụ 0x10000FF0 → 16B (4 beats) từ Table 3.17. Đây là điểm kỹ thuật "ăn điểm" — nói chậm | Đạt |
| 9 | 11:00–12:00 | S11: FIFO & FSM | FIFO 2 tầng BRAM+output reg, FIFO_DEPTH(512) > MAX_BURST(256) chống deadlock; FSM 6/8 trạng thái (hình thu gọn, đừng đọc từng trạng thái) | Đạt |
| 10 | 12:00–14:30 | S12–S13: Verification | Chiến lược: 4 unit TB + 1 integration TB, self-checking, BFM có random stall + error injection. Ma trận coverage (Table 4.2 đã sửa TC1). **27/27 PASS** + 1–2 waveform ĐÃ LÀM LẠI (nền sáng, chú thích mũi tên): TC 4KB boundary và TC end-to-end verify_mem | Đạt |
| 11 | 14:30–16:30 | S14–S15: Implementation Results | Timing: WNS **+0.156 ns** → fmax ≈ 101.6 MHz; DRC + methodology **0 vi phạm**; power ~0.015 W cho DMA instance. **Bảng utilization CORE-ONLY từ K1: [X] LUT / [X] FF / [X] BRAM / 0 DSP** (đây là câu trả lời cho câu hỏi khó #2 — bắt buộc có trước khi làm slide). IP đóng gói 5 interface + block design PS7 | Đạt |
| 12 | 16:30–17:30 | S16: Bandwidth Analysis | Model BW = N×4B/((N+C_ov)×10ns) với C_ov **đo từ waveform** (K2); biểu đồ BW vs MAX_BURST {16→256}; kết luận: **đạt 1080p@30/kênh; 60fps cần 64-bit → future work**. Nói rõ giả định memory lý tưởng | Đạt |
| 13 | 17:30–18:30 | S17: Limitations (trung thực) | 4 gạch: simulation-only (chưa board); không coverage metrics; 1 lần P&R; LENERR không bắt stream dài + không HW watchdog (CPU sw_reset). Chủ động nêu = tước vũ khí câu 12, 13, 17, 19 | Đạt |
| 14 | 18:30–19:30 | S18: Future Work + Conclusion | Board bring-up (constraint đã chuẩn bị), 64-bit datapath, TUSER error flag, frame counter, AXI VIP + coverage. Kết: đã giao 1 IP DMA 2 kênh 2D mở, 27/27 test, timing sạch trên xc7z020 | Đạt |
| 15 | 19:30–20:00 | S19: Thank you + Q&A | Cảm ơn, mời câu hỏi (để sẵn backup slides) | Cả hai |

### Phương án GIÃN lên 25–30 phút (nếu hội đồng cho slot dài)
Chèn theo thứ tự ưu tiên:
1. **+3': Demo mô phỏng** (sau S13): video ghi màn hình chạy `tb_axi_dmac_top` trong xsim → console PASS 4/4 + waveform zoom vào stride jump. Quay sẵn video 90s, đừng demo live.
2. **+2': CSR chi tiết** (sau S8): W1C "set wins", write-protect SLVERR khi đang chạy, CDC toggle-sync — 1 slide.
3. **+2': Error handling** (sau S13): bảng DECERR/SLVERR/LENERR + chính sách phần mềm (discard frame, sw_reset flush).
4. **+1': Circular mode** cho video liên tục.

### Phương án CẮT xuống 15 phút (nếu bị giới hạn)
- Gộp S3–S4 thành 1 slide (1.5'); bỏ S9 (nói miệng 30s trên S8); S12–S13 gộp còn 1 slide + 1 waveform; S14–S15 gộp còn 1 slide (timing + util core-only trên cùng slide).

### Phân vai
- **Chi:** mở đầu → hết Architecture (S1–S9, ~9.5'). **Đạt:** 4KB → kết (S10–S19, ~10.5').
- ⚠️ Điều chỉnh lại theo phân công làm việc thật của nhóm — hội đồng thường hỏi "phần này ai làm?" và người đứng phần đó phải trả lời sâu được.
- Quy tắc chuyển giao: người trước nói câu bắc cầu ("Để trình bày cách chúng em kiểm chứng thiết kế này, xin mời bạn Đạt").

---

## PHẦN 2 — KẾ HOẠCH LÀM SLIDE

### 2.1 Thông số chung
- **Công cụ:** PowerPoint/Google Slides, khổ **16:9**; template có logo HCMUTE + số trang/tổng (vd. "12/19").
- **Ngôn ngữ slide:** tiếng Anh (nhất quán với thesis — chương trình CLC/FAE); ⚠️ hỏi GVHD xem hội đồng yêu cầu thuyết trình tiếng Anh hay Việt để tập nói đúng thứ tiếng.
- **Typography:** thân ≥ 20pt, tiêu đề 28–32pt; tối đa **5 bullet × 8 từ**/slide; số liệu quan trọng phóng to + màu nhấn (1 màu nhấn duy nhất, khớp logo).
- **Mỗi slide 1 thông điệp**, ghi thành câu khẳng định ở tiêu đề (vd. "All 27 self-checking test cases pass" thay vì "Verification results").

### 2.2 Nguồn hình — tận dụng lại từ thesis (không vẽ mới)
| Slide | Hình lấy từ | Ghi chú |
|---|---|---|
| S7 | Fig 3.1/3.2 (tự vẽ, hội đồng đã khen) | Xuất lại PNG ≥150dpi |
| S9 | Hình 2D stride (Ch2/Ch3) | Thêm ví dụ số bằng callout |
| S10 | Fig 3.9/3.10 + Table 3.17 rút gọn 2 dòng | |
| S11 | Fig 3.11 FIFO + FSM (rút gọn) | FSM chỉ để hình, không bảng chuyển trạng thái |
| S13 | **Waveform đã làm lại theo T1** (nền sáng, crop, mũi tên) | ⛔ Không dùng screenshot xsim nền đen cũ |
| S14–S15 | Bảng 4.10b (core-only, từ K1), Table 4.11 | Bảng ≤ 5 dòng trên slide |
| S16 | **Biểu đồ BW vs MAX_BURST** (vẽ mới từ K2 — biểu đồ duy nhất phải làm mới) | 2 đường MM2S/S2MM |

### 2.3 Backup slides (sau slide Thank you — vũ khí Q&A)
Làm **10–12 backup slide** map thẳng vào 20 câu phản biện (mục 12 nhận xét + mục 6 HUONG_DAN):

| Backup | Trả lời câu hỏi # | Nội dung |
|---|---|---|
| B1 | Q1 | Table 4.12 + câu kết đã sửa: 30fps đạt, 60fps = future work |
| B2 | Q2 | Bảng utilization core-only (out-of-context .rpt screenshot) |
| B3 | Q3–Q4 | Code guard `(cfg_hsize != 0) && (cfg_vsize != 0)` (mm2s_engine.v:210-212) + mục Programming constraints |
| B4 | Q5–Q6 | Model băng thông đầy đủ: C_ov đo được, giả định, vì sao cần board test |
| B5 | Q7 | "$clog2 thuộc IEEE 1364-2005 — đã sửa claim toàn văn" |
| B6 | Q8–Q9 | Code `slv_reg_wren = ... && (!bvalid \|\| bready)` + arready registered 1-cycle pulse (dmac_csr.v:441-448) |
| B7 | Q10–Q11 | Biện luận DECERR slave + WLAST theo AXI spec |
| B8 | Q12–Q14 | LENERR/hang policy: sw_reset flush, TUSER future work |
| B9 | Q15 | Off-by-one FIFO: điều kiện kích hoạt + vì sao engine không gặp |
| B10 | Q16 | CDC: giữ cho dual-clock variant; cfg_* bus cần CDC khác nếu tách clock |
| B11 | Q17, Q20 | BFM limitation + hướng AXI VIP; IOC sticky vs frame counter |
| B12 | Q18–Q19 | Table 4.14 đã sửa BTNU + câu chuyện board nhất quán với §1.4 |

**Mẹo:** khi bị hỏi, nói "Chúng em có chuẩn bị slide cho câu này" rồi nhảy tới backup — gây ấn tượng chuẩn bị kỹ.

### 2.4 Lịch làm slide (7 ngày, khớp lộ trình tuần 4 của HUONG_DAN)

| Ngày | Việc | Phụ thuộc |
|---|---|---|
| N1 | ⚠️ **Chốt số liệu trước:** chạy K1 (util core-only) + K2 (đo C_ov, vẽ biểu đồ BW) — slide S15/S16 không làm được nếu thiếu | Vivado/xsim |
| N1–N2 | Làm lại 4–5 waveform theo quy trình T1 (chỉ cần cái nào lên slide + B-series) | xsim |
| N2 | Dựng khung 19 slide (tiêu đề = thông điệp), đổ hình từ thesis | — |
| N3 | Viết nội dung S1–S11 (Chi), S12–S19 (Đạt); rà số liệu chéo với thesis bản REVISED | Khung xong |
| N4 | Làm 12 backup slide (chép code snippet + bảng từ thesis, mỗi backup 1 câu trả lời in đậm) | — |
| N5 | Tập lần 1 **bấm giờ từng slide**, ghi lại slide nào lố giờ → cắt chữ, không cắt số liệu; quay video demo 90s | Slide xong |
| N6 | Tập lần 2 theo kịch bản 20' và 15'; mỗi người tự trả lời đủ 20 câu phản biện **không nhìn tài liệu** | — |
| N7 | Mock defense với GVHD (điều kiện tái nộp của hội đồng có yêu cầu GVHD xác nhận vấn đáp nội bộ); sửa lần cuối; xuất PDF dự phòng + copy USB | GVHD |

### 2.5 Checklist chống "chết" trên sân khấu
- [ ] Không có chữ "60 fps" ở bất kỳ slide nào trừ phần Future Work
- [ ] Mọi số trên slide truy được về thesis/.rpt (nếu bị hỏi "số này ở đâu ra")
- [ ] Font chữ trong hình waveform đọc được từ cuối phòng (in thử 1 trang, lùi 3m)
- [ ] Slide số liệu core-only dùng số THẬT từ .rpt — không ước lượng
- [ ] Xuất PDF dự phòng (phòng máy hội trường không mở được pptx/font lỗi)
- [ ] Mỗi thành viên nói được phần của người kia ở mức tóm tắt (phòng khi bị hỏi chéo)
- [ ] Video demo nhúng offline (không phụ thuộc mạng/YouTube)
