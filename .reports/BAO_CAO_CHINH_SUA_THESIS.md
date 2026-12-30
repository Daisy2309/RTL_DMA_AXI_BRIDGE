# BÁO CÁO RÀ SOÁT & CHỈNH SỬA LUẬN VĂN — THESIS_FINAL_DMA

> ## ✅ CẬP NHẬT 2026-07-30: ĐÃ SỬA THEO BẢN REVIEW THẬT (hội đồng, 19/07/2026)
>
> `2026_THESIS_REVIEW_FORM_19.pdf` là bản đánh giá **thật sau khi bảo vệ** — khác hẳn bản mô phỏng `NHAN_XET_PHAN_BIEN_THESIS_DMA.md` dùng để chuẩn bị trước đó. Kết quả: **Approved, Excellent, 8.9/10** (9/10 tiêu chí "Meets", chỉ mục #6 "Results validated/compared with baselines" = Partial). Reviewer (Lê Thế Dũng) chỉ yêu cầu đúng **3 bổ sung nhỏ**, cả 3 đã áp dụng vào `THESIS_FINAL_DMA_REVISED.docx`:
> 1. **Theoretical bandwidth + latency** (100MHz/32-bit) — bandwidth lý thuyết 400 MB/s đã có sẵn ở §4.7.4; bổ sung mới: latency lý thuyết config-to-first-beat = **6 chu kỳ / 60ns** (trace tay từ FSM `mm2s_engine.v`+`addr_prep_4kb.v`+`axi_stream_fifo.v`, giả định slave lý tưởng), dẫn chiếu latency CDC đã có sẵn ở §4.3.1 (≈30ns).
> 2. **Giải thích FIFO xử lý stall kéo dài** (TREADY thấp lâu, không mất dữ liệu) — đoạn mới chèn ngay sau code block §3.6.5, grounded vào RTL thật (`bram_ready`, `fifo_full_active`, backpressure lan tới `m_axi_rready`).
> 3. **Nêu rõ giới hạn kiến trúc trong Kết luận** — bullet mới "Architectural boundaries" trong §5.1 (Simple DMA / single clock domain / no data-width conversion), dẫn chiếu lại §1.4/§2.3.2/§4.3.1 đã có.
>
> Kế hoạch chi tiết: `C:\Users\DAISY\.claude\plans\trong-2026-thesis-review-form-19-pdf-ch-linear-forest.md`. Trong lúc thực thi phát hiện và sửa 1 lỗi kỹ thuật của chính script (paragraph style của bullet "Several results..." bị đổi ngoài ý muốn do stale COM object reference) — đã revert về bản backup đã verify đúng; trạng thái cuối: 3 nội dung mới đều đúng vị trí, đúng định dạng bullet, không mojibake, không trùng lặp (verify bằng cả pandoc re-extract lẫn COM trực tiếp).
>
> ⚠️ 3 câu hỏi bảo vệ trong form thật đã có câu trả lời tốt sẵn trong `MOCK_DEFENSE_QA.md` (Q10 cho câu 1; một phần Q5 cho câu 2; Q21+Q9 ghép lại cho câu 3) — chỉ mang tính lưu hồ sơ vì buổi bảo vệ đã qua và đã Approved.
>
> **Cập nhật 2026-08-01 — mismatch Objectives (§1.2) ↔ Conclusion (§5.1):** người dùng hỏi có kiểm tra chưa; rà lại và tìm ra 1 chỗ thật: Objective #7 (§1.2) cam kết đánh giá "timing performance, hardware resource utilization, **power consumption**, and design-rule compliance", nhưng bullet "FPGA implementation" trong §5.1 (đoạn báo cáo đã-đạt-được objective này) chỉ nhắc timing + DRC + utilization, **bỏ sót power** dù số liệu đã có sẵn (Table 4.15: 1.407W tổng hệ thống; §4.7.5: ≈0.015W của riêng DMA). Đã sửa: thêm cụm "and contributing an estimated 0.015 W of dynamic power out of a 1.407 W post-route system total" vào đúng bullet đó, dùng số đã verify sẵn — không bịa số. Trong lúc sửa phát sinh 1 side-effect (gán `.Text=` trên cả đoạn làm cả câu bị in đậm thay vì chỉ nhãn "**FPGA implementation.**") — đã phát hiện qua so sánh với các bullet khác và fix bằng cách un-bold phần thân câu, verify lại bằng cả pandoc lẫn COM. Đầy đủ mapping 8 objective ↔ bằng chứng: `OBJECTIVE_GAIN_MAPPING.md`.
>
> **Cập nhật 2026-08-01 (tiếp) — truy vết nguồn gốc MAX_BURST/FIFO_DEPTH từ requirement:** theo yêu cầu người dùng ("tính toán lại tất cả thông số thiết kế, dựa trên 100MHz/32-bit/1920×1080@30fps"), bổ sung 2 đoạn suy luận mới vào thesis, grounded vào chính RTL (đọc `axi_stream_fifo.v` xác nhận elaboration check `DEPTH != (1<<ADDR_WIDTH)` bắt buộc DEPTH là lũy thừa 2):
> 1. **§3.1.2** (ngay sau câu "FIFO_DEPTH > MAX_BURST" cũ trong Table 3.1): MAX_BURST=256 = trần ARLEN/AWLEN 8-bit của AXI4 (không phải số tùy chọn) → FIFO_DEPTH phải đồng thời thỏa 2 ràng buộc (>MAX_BURST để tránh deadlock, VÀ là lũy thừa 2 vì cơ chế con trỏ wr_ptr/rd_ptr 1-bit-thừa) → 512 là giá trị lũy thừa-2 nhỏ nhất thỏa cả hai → FIFO_ADDR_WIDTH=9.
> 2. **§4.7.4** (ngay sau câu "measuring the delivered throughput... future work"): margin check — 400 MB/s peak (từ 100MHz×32-bit) vượt 249 MB/s cần cho 1080p@30fps (§2.3.1) khoảng 1.6×, chứng minh cấu hình 100MHz/32-bit được chọn có dư địa cho workload mục tiêu, không phải vừa đủ.
>
> Lưu ý kỹ thuật: lần chạy đầu bị lỗi `RPC_E_CALL_REJECTED` (2 tiến trình WINWORD COM xung đột do 1 process orphan từ lượt sửa power trước không quit sạch) — đã xác nhận file KHÔNG hỏng (so hash MD5 với backup trước khi chạy, trùng khớp 100%) trước khi kill process và chạy lại thành công.

> ## ✅ TRẠNG THÁI 2026-07-16: ĐÃ ÁP DỤNG VÀO `THESIS_FINAL_DMA_REVISED.docx`
>
> Toàn bộ mục **C (Critical)**, **D (Major)** không cần số liệu Vivado, và **E (Minor)** đã được áp dụng tự động vào bản copy `THESIS_FINAL_DMA_REVISED.docx` (143 trang, mở tốt trong Word). Bản gốc `THESIS_FINAL_DMA.docx` không bị đụng. Chi tiết:
>
> - **Đã áp dụng:** TÓM TẮT tiếng Việt; xóa hyperlink Google Docs chết (321 link); nhãn `[eq:...]` → số (2.1)–(3.3); sửa cross-ref Table 4.10/4.11; toàn bộ typo bảng E; "Verilog-2001"→"Verilog (IEEE 1364-2005)" (9 chỗ); caption Fig 1.1–1.3 kèm nguồn; viết lại slv_reg_wren/§3.2.7.2+DECERR/WLAST/§3.4.7 tready/§4.3.8 arready/§4.2.10/0xFF0/64→512; mục "Programming constraints" (trước §3.3); ghi chú MAX_BURST=16 (§3.7.1); câu board trung thực (§4.8.1); ghi chú TUSER (§4.5.4) + LENERR flush (§3.4.6); ô 4K "Out of scope"→"Fail"; claim Abstract 27 TC; 240→249 MB/s.
> - **Nhóm đã tự sửa trước đó** (trong bản export 01:57 15/07): tên trường EDUCATION, tiêu đề "OF...AN", BTNU active-high, xóa câu 1080p@60fps.
> - **Sự cố phát hiện & đã sửa:** bản export 01:57 của nhóm bị **hỏng encoding hàng loạt** (UTF-8 đọc nhầm cp1252) — 2.304 chuỗi hỏng (em-dash, quote, NBSP, ≈/≤ trong equation, mũi tên →, tên "PHẠM VĂN KHOA"/"Hoàng Thị Linh Chi — Ngô Quý Đạt") đã được khôi phục toàn bộ trong bản REVISED. ⚠️ **Kiểm tra Google Doc master bằng Ctrl+F "â€"** — nếu master cũng dính thì phải sửa ở nguồn, hoặc lấy bản REVISED làm bản làm việc mới.
> - **Còn chờ bạn:** MSSV vẫn lệch (22119002 ×5 vs 2211**99**02 ×1 — sửa 1 chỗ ở bìa 2 sau khi đối chiếu thẻ SV); 2 chỗ `[TODO: verify source]` ở caption Fig 1.1; đánh số (2.1)…(3.3) cạnh 6 công thức hiển thị (chữ dẫn đã trỏ đúng); toàn bộ mục F bên dưới (số liệu Vivado, related work, waveform, viết lại văn phong, TOC/LoF/LoT làm cuối).

**Nguồn đối chiếu:** `THESIS_FINAL_DMA.docx` (trích text bằng pandoc), `NHAN_XET_PHAN_BIEN_THESIS_DMA.md`, `HUONG_DAN_SUA_BAO_CAO_DMA.md`, và RTL thật trong `sources_1/new/`.
**Ngày:** 2026-07-15.
**Quy ước:** Nội dung thay thế viết bằng tiếng Anh (đúng ngôn ngữ thân bài); phần giải thích bằng tiếng Việt. Chỗ đánh dấu **[X]** là số liệu bắt buộc lấy từ Vivado/xsim của nhóm — KHÔNG được điền ước lượng. Mục đánh dấu ⚠️ **[BẠN TỰ LÀM]** là việc chỉ nhóm làm được.

---

# A. EXECUTIVE SUMMARY

1. **Tất cả lỗi Critical của hội đồng đều xác nhận có thật trong bản docx hiện tại**, trừ 2 điểm: (a) tên Chương 3 trong TOC **đã đúng** (không còn "AND DETAILED BLOCK DIAGRAM"); (b) mục "Tóm Tắt" **không có trong TOC docx** — nhưng trang Tóm tắt tiếng Việt vẫn **hoàn toàn thiếu**, phải bổ sung.
2. **Phát hiện quan trọng nhất của đợt rà soát này** (hội đồng không biết vì chỉ đọc PDF): hai "lỗi logic" bị bắt — `s_axis_tready = fifo_full` (§3.4.7) và `slv_reg_wren = ... (bvalid ∨ bready)` (§3.2.7.1) — **không phải lỗi thiết kế mà là lỗi convert công thức**. Bản gốc dùng **gạch ngang phủ định (overline)** trong equation editor; khi xuất PDF, overline bị mất/đổi thành underline nên hội đồng đọc thành không có phủ định. RTL thật hoàn toàn đúng:
   - `axi_stream_fifo.v:168` → `assign s_axis_tready = !fifo_full_active_w;`
   - `dmac_csr.v:270` → `assign slv_reg_wren = aw_received && w_received && (!s_axi_bvalid || s_axi_bready);`
   → Cách sửa: thay ký hiệu overline bằng ký hiệu `!` dạng code ở cả hai chỗ (mục C-09, C-10 bên dưới). Đây cũng là câu trả lời trọn vẹn cho câu hỏi phản biện số 8.
3. **Mâu thuẫn arready đã phân xử bằng RTL:** `dmac_csr.v:441-448` cho thấy `s_axi_arready` là **thanh ghi, xung 1 chu kỳ** → mô tả ở §3.2.7.2 ĐÚNG, mô tả "combinational" ở §4.3.8 SAI (mô tả của phiên bản cũ). Viết lại §4.3.8 theo mục D-03. (Comment trong `tb_dmac_csr.v:212-214` cũng đang sai giống §4.3.8 — nên sửa cùng lúc.)
4. **Tin tốt cho câu hỏi phản biện số 3:** RTL **đã có guard chặn HSIZE=0/VSIZE=0** ở cả hai engine (`mm2s_engine.v:210-212, 288`; `s2mm_engine.v:235, 325`) — engine đứng yên ở ST_IDLE nếu geometry bằng 0. Luận văn **chưa hề viết ra điều này**. Bổ sung mục "Programming Constraints" (D-06) là biến điểm yếu thành điểm cộng. Còn thiếu: guard cho HSIZE%4≠0, STRIDE<HSIZE, align — khai là software contract; và chưa có test case zero-geometry.
5. Khối lượng sửa: 8 nhóm Critical (làm được ngay trong Google Docs), 12 nhóm Major (một nửa cần Vivado/xsim), ~15 mục Minor. Các đoạn văn bị nghi AI (mục 11 của nhận xét) **nhóm phải tự viết lại bằng giọng của mình** — liệt kê đầy đủ ở mục F, tôi không viết hộ phần này theo đúng nguyên tắc của HUONG_DAN.

---

# B. REVIEW MATRIX (đối chiếu với docx + RTL)

| ID | Nhận xét (rút gọn) | Loại | Mức | Đối chiếu docx/RTL | Trạng thái |
|----|--------------------|------|------|--------------------|------------|
| R01 | Bìa sai tên trường "TECHNOLOGY AND ENGINEERING" | Formatting | Critical | dòng 1, 28 bản trích | ✔ Xác nhận |
| R02 | Tiêu đề bìa thiếu "OF"/"AN" | Formatting | Critical | dòng 9, 36 | ✔ Xác nhận |
| R03 | MSSV lệch 22119002 vs 22119902 | Formatting | Critical | dòng 15 vs 42 | ✔ Xác nhận |
| R04 | Thiếu Tóm tắt tiếng Việt | Academic | Critical | không có "TÓM TẮT" ở bất kỳ đâu | ✔ Xác nhận (riêng entry TOC "Tóm Tắt": không tìm thấy trong docx) |
| R05 | TOC sai số trang; tên Ch3 khác thân bài | Formatting | Critical | Tên Ch3 trong TOC docx **đã đúng**; số trang không kiểm được từ bản trích | ◐ Một phần — số trang phải regenerate cuối cùng |
| R06 | Câu "meets ... up to 1080p @ 60 fps" mâu thuẫn Table 4.12 | Technical | Critical | §4.7.4 | ✔ Xác nhận |
| R07 | Thiếu utilization của riêng core | Technical | Critical | chỉ có số design_bram (7546 LUT/8050 FF) | ✔ Xác nhận — cần Vivado |
| R08 | Công thức lộ nhãn `[eq:...]`, không đánh số, mất giá trị "gives (4 beats)" | Formatting | Critical | 6 nhãn (§2.3.3, §3.5.4); "0xFF0 gives (4 beats)" | ✔ Xác nhận |
| R09 | Fig 1.1–1.3 không ghi nguồn, caption "the proposed DMA" | Academic | Critical | caption dòng 1300/1322/1338 | ✔ Xác nhận |
| R10 | References: [8]=[15], [10]=[13] trùng; [12],[16]–[20] không được cite; [19] không tác giả | Academic | Critical | đã kiểm: đúng toàn bộ ("[16]" trong §3.2.5 là bit index, không phải citation) | ✔ Xác nhận |
| R11 | `s_axis_tready = fifo_full` sai dấu (§3.4.7) | Technical | Major | Lỗi convert overline; RTL đúng (`!fifo_full_active_w`) | ✔ Xác nhận là lỗi hiển thị, không phải lỗi RTL |
| R12 | Waveform Fig 4.2–4.12 không đọc được | Formatting | Major | ảnh nhúng media/*.png | ✔ Xác nhận — nhóm tự chụp lại |
| R13 | Model 395 MB/s bỏ qua read latency MM2S, FSM overhead; không có latency | Technical | Major | §4.7.4 | ✔ Xác nhận — cần đo xsim |
| R14 | Ví dụ §3.7 dùng arlen=15 không khai giả định | Technical | Major | §3.7.1 (dòng 3359-3364); riêng §3.5.5 **đã khai** MAX_BURST=16 | ◐ Chỉ cần thêm 1 câu ở §3.7.1 |
| R15 | arready mâu thuẫn (pulse vs combinational) | Technical | Major | RTL = registered pulse → §4.3.8 sai | ✔ Phân xử xong |
| R16 | `slv_reg_wren` gated bởi "(bvalid ∨ bready)" vô lý | Technical | Major | RTL = `(!bvalid \|\| bready)` — chuẩn; lỗi convert | ✔ Phân xử xong |
| R17 | Không có hàng rào/test HSIZE=0, VSIZE=0, HSIZE%4, STRIDE<HSIZE | Technical | Major | Guard zero-geometry ĐÃ CÓ trong RTL, chưa documented; align/stride chưa có guard; chưa có TC | ◐ Một phần đúng |
| R18 | Literature review xé đôi 1.3/1.5, không bảng so sánh | Academic | Major | §1.5 chứa Literature Review | ✔ Xác nhận |
| R19 | Table 4.14 "BTN0 active-low" sai board ZedBoard | Technical | Major | dòng 4735 | ✔ Xác nhận |
| R20 | Claim "covering every sub-module independently" quá lời | Academic | Major | Abstract dòng 763 | ✔ Xác nhận |
| R21 | "Verilog-2001" nhưng dùng `$clog2` (IEEE 1364-2005) | Technical | Major | 10 chỗ "Verilog-2001"; `$clog2` §3.5.2 | ✔ Xác nhận |
| R22 | Off-by-one FIFO exact-full gọi là "harmless" khi chưa root-cause | Technical | Major | §4.2.10 dòng 3901-3908 | ✔ Xác nhận |
| R23 | WLAST giải thích sai (deadlock/WREADY) | Technical | Major | §3.4.4 dòng 2779-2782 | ✔ Xác nhận |
| R24 | DECERR do slave tự trả cần biện luận; MM2S stream data rác sau DECERR; LENERR không flush | Technical | Major | §3.2.7.2 (0xDEADBEEF+DECERR), §4.5.4, §3.4.6 | ✔ Xác nhận |
| R25 | Table 4.2 tham chiếu "S2MM TC1a/TC1b" không tồn tại | Formatting | Minor | dòng 3661-3662 | ✔ Xác nhận |
| R26 | 4.7.5 dẫn nhầm Table 4.11 (đúng: 4.10); 4.8.2 dẫn nhầm Table 4.12 (đúng: 4.11) | Formatting | Minor | dòng 4696; 4747 | ✔ Xác nhận |
| R27 | Typos: xpertise, ddressing, send_frae, mpop, ".the", "master-to-many-slave" lặp | Formatting | Minor | tất cả tìm thấy | ✔ Xác nhận |
| R28 | 240 vs 249 MB/s không nhất quán | Technical | Minor | §2.3.1 "≈240" vs Table 4.12 "249" | ✔ Xác nhận |
| R29 | LIST OF FIGURE/TABLE; viết tắt trùng TNS/DRC/RTL | Formatting | Minor | dòng 774/898; TNS×2, DRC×2, RTL×2 | ✔ Xác nhận |
| R30 | "Professor Pham Van Khoa" tự phong học hàm | Formatting | Minor | Disclaimer + Acknowledgements | ✔ Xác nhận |
| R31 | "deepening the FIFO from 64 to 512" — lịch sử 64 chưa từng giới thiệu | Academic | Minor | §4.7.2 dòng 4547 | ✔ Xác nhận |
| R32 | Fig 4.13/4.14 trùng Table 4.10/4.11 | Formatting | Minor | dòng 4587/4592 | ✔ Xác nhận |
| R33 | Lỗi giãn cách số "1. 2 MB", "101. 6 MHz" | Formatting | Minor | Trong docx là equation OMML (vd. `$2560×480 = 1.2$ MB`); lỗi chỉ hiện khi render PDF | ◐ Sửa bằng cách gõ lại số dạng text thường |
| R34 | Đoạn văn nghi AI-generated (mục 11 nhận xét) | Academic | Major | các đoạn §1.1, cuối §1.5, §4.1.2/4.6.7/4.9, §5.1, §5.2 | ⚠️ Nhóm tự viết lại (mục F) |
| R35 | "Equipment constraints" mâu thuẫn với bộ constraint ZedBoard | Academic | Major | §1.4 dòng 1272 + §4.8.1 | ✔ Xác nhận — cần câu trung thực (D-08) |

---

# C. REQUIRED FIXES — CRITICAL (làm trong Google Docs, tuần 1)

## C-01. Trang bìa (cả 2 trang) — tên trường, tiêu đề, MSSV

```
VỊ TRÍ: Trang bìa 1 và trang bìa 2

NỘI DUNG CŨ:
  "HCMC UNIVERSITY OF TECHNOLOGY AND ENGINEERING"
  "DESIGN AND IMPLEMENTATION A BASIC DIRECT MEMORY ACCESS CONTROLLER ..."
  Student ID: 22119002 (tr.1) / 22119902 (tr.2)

NỘI DUNG ĐỀ XUẤT:
  HCMC UNIVERSITY OF TECHNOLOGY AND EDUCATION
  (đối chiếu template bìa chuẩn của Khoa — dòng đầy đủ thường là
  "HO CHI MINH CITY UNIVERSITY OF TECHNOLOGY AND EDUCATION")

  DESIGN AND IMPLEMENTATION OF A BASIC DIRECT MEMORY ACCESS CONTROLLER
  (DMAC) FOR AN EDGE IMAGE PROCESSING SYSTEM
  (không dấu chấm cuối; dùng đúng chuỗi này cho cả 2 trang bìa,
  trang nhiệm vụ và mọi evaluation sheet)

LÝ DO: Sai tên trường trên bìa là lỗi không thể bào chữa (nhận xét mục 10);
tiêu đề thiếu "OF"/"AN"; 3 nơi đang ghi 3 kiểu tiêu đề khác nhau.
```
⚠️ **[BẠN TỰ LÀM]** MSSV của Hoàng Thị Linh Chi: đối chiếu **thẻ sinh viên** rồi sửa cho khớp cả hai trang (tôi không có căn cứ để biết 22119002 hay 22119902 là đúng).

## C-02. Bổ sung trang TÓM TẮT tiếng Việt

Chèn ngay sau Abstract, trước LIST OF FIGURES. Dùng bản dịch [DÁN SẴN] trong `HUONG_DAN_SUA_BAO_CAO_DMA.md` mục C2 (đã dịch trung thành từ Abstract, khớp số liệu 27 test case, WNS +0,156 ns, fmax ≈ 101,6 MHz).

⚠️ **[BẠN TỰ LÀM]** Đọc lại bản dịch và chỉnh theo giọng của nhóm trước khi dán (nguyên tắc 0.4 của HUONG_DAN). Nếu sau này thêm test case mới (D-06) thì cập nhật số "27" trong cả Abstract lẫn Tóm tắt.

## C-03. Xóa câu mâu thuẫn 1080p@60fps (§4.7.4)

```
VỊ TRÍ: Chương 4 → §4.7.4, ngay dưới Table 4.12

NỘI DUNG CŨ:
  "The DMA core meets the bandwidth requirement for real-time Full HD
  image processing up to 1080p @ 60 fps, which is the primary target
  application of this project."

NỘI DUNG ĐỀ XUẤT: XÓA HẲN CÂU NÀY. Đoạn văn đứng ngay sau nó đã là kết
luận đúng ("At DATA_WIDTH=32 and 100 MHz, the design meets the real-time
bandwidth requirement for 1080p @ 30 fps image processing on each
channel. The 1080p @ 60 fps and 4K UHD workloads exceed the 395 MB/s
per-channel ceiling..."). Nếu muốn có câu chốt, dùng:

  "At DATA_WIDTH = 32 and 100 MHz, the controller meets the real-time
  bandwidth requirement of 1080p @ 30 fps processing on each channel;
  1080p @ 60 fps and 4K workloads require a wider data path or a higher
  clock frequency and are identified as future work (Section 5.2)."

LÝ DO: Mâu thuẫn trực tiếp với Table 4.12 và Chương 5 — lỗi Critical #4
của hội đồng, là câu hỏi phản biện số 1.
```
Kèm theo: (a) Table 4.12 — nếu ô của dòng 4K đang ghi "Out of scope" thì đổi thành "Fail — exceeds single-channel capacity" cho nhất quán; (b) §2.3.1: "≈240 MB/s" → "≈249 MB/s" (1920×1080×4 B×30 fps = 248,8 MB/s).

## C-04. Công thức: resolve nhãn [eq:], đánh số, khôi phục giá trị mất

1. Ctrl+F **"[eq:"** trong Google Docs — 6 chỗ: §2.3.3 (`eq:line-addr`, `eq:byte-addr`, `eq:total-bytes`) và §3.5.4 (`eq:clamp-rem`, `eq:clamp-bound`, `eq:clamp-max`).
2. Đánh số công thức thủ công, căn phải: 3 công thức 2D addressing → **(2.1), (2.2), (2.3)**; 3 công thức triple-clamp → **(3.1), (3.2), (3.3)**.
3. Sửa câu dẫn: "given by Eq. ([eq:line-addr])..." → **"given by Eqs. (2.1)–(2.3)"**; "...Eq. ([eq:clamp-rem])..." → **"must satisfy conditions (3.1)–(3.3)"**.
4. Khôi phục giá trị bị mất (§3.5.5):
```
NỘI DUNG CŨ:  "For example, i_addr[11:0] = 0xFF0 gives (4 beats), and ..."
NỘI DUNG ĐỀ XUẤT: "For example, i_addr[11:0] = 0xFF0 gives
                   bytes_to_boundary = 0x1000 − 0xFF0 = 16 bytes (4 beats), and ..."
```
5. Gõ lại các con số đang nằm trong equation editor thành text thường để hết lỗi "1. 2 MB"/"101. 6 MHz" khi xuất PDF: kiểm tra các chuỗi `1.2 MB`, `1.87 MB`, `101.6 MHz`, `+0.156 ns`, `479 × 4096`.

## C-05. Caption Fig 1.1–1.3 — ghi nguồn, bỏ "the proposed DMA"

```
NỘI DUNG CŨ → NỘI DUNG ĐỀ XUẤT:
  "Fig 1.1 DMA Controller principle"
    → "Fig 1.1. Basic operating principle of a DMA controller (adapted from [X])"
  "Fig 1.2. System architecture of the proposed DMA"
    → "Fig 1.2. System architecture of the four-channel AHB DMA controller
       proposed by Chi and Zheng (adapted from [11])"
  "Fig 1.3. Proposed AMBA-based DMA controller for SoCs"
    → "Fig 1.3. AMBA-based DMA controller architecture proposed by
       Ahmed et al. (adapted from [12 — số mới sau khi dọn references])"

LÝ DO: Lỗi liêm chính trích dẫn — "proposed" phải gắn với tác giả gốc.
```
⚠️ **[BẠN TỰ LÀM]** Fig 1.1: xác định nguồn thật của hình (nếu không nhớ nguồn → vẽ lại bằng draw.io rồi ghi "redrawn by the authors").

## C-06. Dọn danh mục tài liệu tham khảo

Hiện trạng đã kiểm chứng trong docx: **[8]=[15]** (Wadekar), **[10]=[13]** (Yu); **[12], [16], [17], [18], [19], [20] không được trích dẫn ở bất kỳ đâu trong thân bài**; [11] thiếu đồng tác giả Zheng + venue; [17] còn dấu `*` dính từ web; [19] không có tác giả.

Trình tự an toàn (tránh lệch số dây chuyền) — theo HUONG_DAN mục C6:
1. Thay mọi citation trong văn bản bằng token tạm (`[2]`→`[[PG021]]`, `[11]`→`[[CHI]]`, `[14]`→`[[AHMED]]`, ...).
2. Danh mục mới: giữ [1]–[11] (gộp [15]→[8], [13]→[10]); **[12] mới = Ahmed et al.** (cũ [14]). Các bài cũ [12] Morales, [16], [18], [20] **chỉ giữ nếu** được đưa vào bảng so sánh related work mới (D-07) và được cite thật; **xóa [17], [19]**.
3. Thay token ngược lại; format IEEE thống nhất; bỏ dấu `*`.

⚠️ **[BẠN TỰ LÀM]** Tra IEEE Xplore/Google Scholar hoàn thiện [11] (đủ 2 tác giả Chi & Zheng, tên hội nghị, năm, trang) — không được để "2018." trơ trọi, và tôi không điền hộ để tránh sai metadata.

## C-07. Sửa claim "covering every sub-module independently" (Abstract + §4.1.1)

```
NỘI DUNG CŨ:
  "It is verified through 27 self-checking simulation test cases in
  Vivado xsim, covering every sub-module independently and the full
  system end-to-end..."

NỘI DUNG ĐỀ XUẤT:
  "It is verified through 27 self-checking simulation test cases in
  Vivado xsim: four unit-level testbenches (stream FIFO, CSR, MM2S and
  S2MM engines) and one end-to-end integration testbench with
  byte-accurate memory checks. The addr_prep_4kb and pulse-CDC helper
  blocks are exercised through MM2S TC6 and the CSR testbench,
  respectively."

LÝ DO: addr_prep_4kb và dmac_pulse_cdc không có TB riêng — claim cũ sai
với chính Table 4.2; hội đồng đã bắt (nhận xét mục 1).
```

## C-08. TOC/LoF/LoT — làm CUỐI CÙNG
Tên Chương 3 trong TOC docx đã đúng. Việc còn lại: sau khi **mọi** chỉnh sửa xong → right-click TOC → Update; LoF/LoT của Google Docs phải dò lại số trang **thủ công từng entry** (hiện Fig 3.1 lệch 1 trang). Checklist: TOC khớp 100% số trang bản in cuối.

---

# D. REQUIRED FIXES — MAJOR (kỹ thuật)

## D-01. `s_axis_tready` (§3.4.7) — sửa hiển thị công thức

```
VỊ TRÍ: Chương 3 → §3.4.7

NỘI DUNG CŨ (trong docx là equation, phủ định bằng overline đã mất khi
xuất PDF):  "the push condition is s_axis_tvalid ∧ s_axis_tready (with
s_axis_tready = fifo_full)"

NỘI DUNG ĐỀ XUẤT (bỏ equation editor, dùng chữ code thường):
  "the push condition is s_axis_tvalid && s_axis_tready (with
  s_axis_tready = !fifo_full, see Section 3.6.5), and the pop condition
  is (state == ST_WRITE_DATA) && wvalid && wready."

LÝ DO: RTL đúng (axi_stream_fifo.v:168: assign s_axis_tready =
!fifo_full_active_w). Lỗi nằm ở render overline → phải chuyển sang ký
hiệu "!" không thể hiểu nhầm. Rà luôn MỌI công thức logic khác đang dùng
overline trong equation editor.
```

## D-02. `slv_reg_wren` (§3.2.7.1) — sửa hiển thị + thêm giải thích

```
VỊ TRÍ: Chương 3 → §3.2.7.1

NỘI DUNG CŨ:  "slv_reg_wren = aw_received ∧ w_received ∧ (bvalid ∨ bready)"
(bản gốc có overline trên bvalid, bị mất khi xuất PDF)

NỘI DUNG ĐỀ XUẤT:
  assign slv_reg_wren = aw_received && w_received
                     && (!s_axi_bvalid || s_axi_bready);

  "The last term guards the B channel: a new write is committed only
  when no write response is still pending (!bvalid), or when the pending
  response is being accepted by the master in the same cycle
  (bvalid && bready), which frees the response slot. This prevents a
  register write from overwriting an un-acknowledged BRESP while still
  allowing back-to-back writes with zero idle cycles."

LÝ DO: Khớp nguyên văn dmac_csr.v:270. Trả lời trực tiếp câu phản biện
số 8: nếu master giữ bready=0 khi bvalid=0 thì (!bvalid)=1, write vẫn
được nhận bình thường; nếu bvalid=1 (response chưa được nhận) thì write
mới phải đợi — không mất dữ liệu.
```

## D-03. Viết lại §4.3.8 (arready) — mô tả cũ sai so với RTL

```
VỊ TRÍ: Chương 4 → §4.3.8 "Pre-existing Testbench Fix"

NỘI DUNG CŨ:
  "The axi_read task originally drove s_axi_arvalid on @(posedge clk).
  Because the CSR's s_axi_arready is combinational (asserted whenever
  the read channel is idle), the task's while(!arready) exited
  immediately — before the CSR had sampled arvalid=1 at a clock edge —
  and then de-asserted arvalid, so the read was never latched and rvalid
  never arrived (the read hung). The fix drives the AR phase on
  @(negedge clk) so arvalid is stable before the posedge. The CSR RTL is
  unchanged and also operates correctly inside tb_axi_dmac_top."

NỘI DUNG ĐỀ XUẤT:
  "The axi_read task originally drove s_axi_arvalid on @(posedge clk).
  The CSR registers its AR handshake: s_axi_arready is a one-cycle pulse
  generated after arvalid is sampled high at a clock edge (Section
  3.2.7.2). Driving arvalid at the same posedge at which the CSR samples
  it creates a simulator race: depending on event ordering, the CSR can
  sample the old value of arvalid, miss the request, and never assert
  arready, so rvalid never arrives and the read hangs. The fix drives
  the AR phase on @(negedge clk), so arvalid is stable for half a clock
  period before the CSR samples it. The CSR RTL is unchanged and also
  operates correctly inside tb_axi_dmac_top."

LÝ DO: dmac_csr.v:441-448 chứng minh arready là registered pulse — mô tả
"combinational" là của phiên bản RTL cũ, mâu thuẫn với §3.2.7.2 (đúng).
Giải quyết câu phản biện số 9.
```
Khuyến nghị kèm: sửa comment lỗi thời ở `tb_dmac_csr.v:212-214` cho khớp (tôi có thể sửa nếu bạn đồng ý — thay đổi chỉ là comment, không ảnh hưởng mô phỏng).

## D-04. Sửa lý giải WLAST (§3.4.4)

```
NỘI DUNG CŨ:
  "Why WLAST is combinatorial: if WLAST depended on WREADY, a deadlock
  could occur when the slave holds WREADY low waiting for WLAST. The
  solution is that WLAST does not require WREADY; the slave accepts it..."

NỘI DUNG ĐỀ XUẤT:
  "Why WLAST is combinational: WLAST is an attribute of the final data
  beat of a burst. Per the AXI4 specification [1], it must be valid
  together with WVALID on that beat and remain stable until the beat is
  accepted by WREADY; it therefore cannot be a function of WREADY. The
  engine computes WLAST combinationally from burst_beats_left so that,
  whichever cycle the slave asserts WREADY to accept the last beat,
  WLAST is already asserted alongside it."

LÝ DO: Lý giải cũ mô tả một slave vi phạm chuẩn (giữ WREADY chờ WLAST);
lý do đúng là quan hệ VALID/payload theo spec. Trả lời câu phản biện 11.
```

## D-05. Chính sách lỗi — 3 câu bổ sung (không sửa RTL)

1. **§3.2.7.2** — thêm sau câu "returns 0xDEADBEEF ... with a DECERR response":
> Note that in AMBA AXI, DECERR is normally generated by the interconnect for unmapped addresses; returning it directly from this slave is a deliberate design choice to distinguish "register not implemented" (DECERR) from "register temporarily locked" (SLVERR), and is documented here explicitly.

2. **§4.5.4** (MM2S vẫn stream sau DECERR) — thêm:
> The frame delivered after an AXI read error is therefore not trustworthy; software must discard it upon receiving the error interrupt. Adding an in-band error flag on TUSER is listed as future work.

3. **§3.4.6** (LENERR) — thêm:
> When LENERR is raised, excess beats may remain buffered in the stream FIFO. Software must issue a soft reset on the S2MM channel (DMACR[2]), which flushes the FIFO and returns the engine to idle, before starting the next frame; otherwise the stale beats would be prepended to the following frame.

⚠️ **[BẠN TỰ LÀM]** Câu 3 khai rằng sw_reset flush FIFO — S2MM TC5 trong báo cáo đã chứng minh điều này; hãy đối chiếu lại waveform TC5 một lần trước khi chốt câu chữ.

## D-06. Mục mới "Programming Constraints" (§3.2) + test case

RTL **đã có** guard zero-geometry (`mm2s_engine.v:210-212`, `s2mm_engine.v:235`): engine chỉ rời ST_IDLE khi `run && !run_d && (cfg_hsize != 0) && (cfg_vsize != 0)`. Thêm mục ngắn vào cuối §3.2 (sau register map):

> **Programming constraints.** The register interface assumes the following software contract: HSIZE > 0 and a multiple of 4 bytes; VSIZE > 0; STRIDE ≥ HSIZE; SA/DA word-aligned (4-byte). Zero geometry is rejected in hardware: an engine leaves ST_IDLE only if both HSIZE and VSIZE are non-zero, so setting RS with either parameter equal to zero leaves the channel halted instead of underflowing the line counter. The remaining constraints (alignment, stride ordering) are not checked in hardware and must be guaranteed by the driver; violating them produces undefined transfer geometry but cannot hang the AXI bus.

⚠️ **[BẠN TỰ LÀM]** (khuyến nghị mạnh, ~1 buổi): thêm 2 test case mới — TC (mm2s): `vsize=0, pulse run` → PASS = FSM ở ST_IDLE, không có AR handshake trong 200 cycle; TC (s2mm): `hsize=0` tương tự. Sau đó cập nhật "27" → "29 test cases" ở Abstract, Tóm tắt, §4.1, §5.1. Nếu muốn, tôi viết sẵn code 2 TC này theo chuẩn TB của project (drive `run` trên negedge) — bạn chỉ cần chạy xsim xác nhận PASS.

## D-07. Gộp Related Work (§1.3 + phần review trong §1.5) + bảng so sánh

- Chuyển "Literature Review" + "Overview of Existing Architectures" + đoạn research gap từ §1.5 về §1.3; §1.5 chỉ giữ quy trình 6 bước. Cân nhắc đổi tên §1.5 "RESEARCH METHODOLOGY" → "DESIGN AND VERIFICATION METHODOLOGY" (giảm màu "research" mà hội đồng đã chê là quá lời).
- Thêm bảng so sánh vào §1.3 (khung sẵn — HUONG_DAN mục K7):

| Work | Bus | Channels | 2D frame | Stream I/F | 4KB rule | Error reporting | Fmax / Area | Target |
|---|---|---|---|---|---|---|---|---|
| Chi & Zheng [11] | AHB | 4 | No | No | N/A | Limited | **[X]** | 802.11ah SoC |
| Ahmed et al. [12] | AHB/APB | 1 | No | No | N/A | **[X]** | 478 MHz / 167 LUT (Virtex-5) | Embedded |
| Xilinx AXI DMA [2] | AXI4 | 2 | No (1D) | Yes | Yes | IOC/error | per-config | Generic |
| Xilinx AXI VDMA [3] | AXI4 | 2 | Yes | Yes | Yes | Frame/error | per-config | Video |
| **This work** | AXI4 | 2 | **Yes** | **Yes** | **Yes** | IOC + DEC/SLV/LENERR | 101.6 MHz / **[X]** LUT | Edge imaging |

⚠️ **[BẠN TỰ LÀM]** Điền các ô **[X]** từ chính các bài báo (mở PDF trong `.reports/References/`); thêm 1–2 hàng nữa (Morales, Ma...) nếu giữ các ref cũ [12]/[18]/[20]. Kết bảng bằng 2–3 câu gap **tự viết** — trung thực rằng VDMA đã có 2D+circular, đóng góp của nhóm là bản mở, nhỏ, kiểm chứng được.

## D-08. Table 4.14 (BTN0) + câu chuyện board

```
NỘI DUNG CŨ:  rst_n | in | T18 | BTN0 (active-low ...)

NỘI DUNG ĐỀ XUẤT (Table 4.14):
  rst_n | in | T18 | BTNU (active-high push-button; inverted on-chip)
  — và trong RTL wrapper/constraint ghi rõ cần đảo cực tính:
  assign rst_n_int = ~btn_reset;

Thêm vào §4.8.1:
  "These constraints were prepared for future board bring-up; they have
  not been exercised on hardware within the scope of this project
  (Section 1.4)."
```
⚠️ **[BẠN TỰ LÀM]** Quyết định "câu chuyện board" một lần cho toàn luận văn (câu phản biện 18–19): (a) nếu mượn được ZedBoard 1 buổi → chạy loopback qua PS (~40 dòng C), chụp ảnh — nâng hẳn hạng luận văn; (b) nếu không → giữ câu trung thực ở trên và chuẩn bị trả lời vấn đáp nhất quán với §1.4 "equipment constraints".

## D-09. Model băng thông + latency (§4.7.4) — cần số đo từ xsim

Khung viết lại (điền **[X]** từ đo đạc):
> Per-channel sustained bandwidth is modelled as BW = (N × 4 B) / ((N + C_ov) × 10 ns), where N is the burst length in beats and C_ov the per-burst overhead. For MM2S, which issues a single outstanding read burst, C_ov = t_AR + t_lat + t_FSM = **[X]** cycles as measured in the integration simulation; for S2MM, C_ov ≈ 3 cycles of AW acceptance latency as modelled by the write-slave BFM. With N = 256 this gives ≈ **[X]** MB/s (MM2S) and ≈ 395 MB/s (S2MM). These figures assume an ideal memory slave; on real hardware the Zynq HP-port and DDR-controller latencies (UG585 [5]) and DRAM refresh reduce the delivered rate, which is why on-board measurement is listed as future work.

Kèm: 1 biểu đồ BW vs MAX_BURST ∈ {16,32,64,128,256} (2 đường MM2S/S2MM, tính từ công thức trên, vẽ Sheets/Excel) + 3–4 câu latency (config-to-first-data = **[X]** cycle đo bằng 2 cursor trong TC1; interrupt latency qua CDC ≈ 3 cycle + ISR).

⚠️ **[BẠN TỰ LÀM]** Mở waveform `tb_axi_dmac_top`, đo: t_AR (arvalid→arready), t_lat (arready→rvalid đầu), t_FSM (rlast→arvalid kế). KHÔNG được ước lượng — nguyên tắc 0.1.

## D-10. §4.2.10 — bỏ chữ "harmless", chuyển thành limitation có điều kiện

```
NỘI DUNG CŨ:
  "A known, harmless corner remains: TC2/TC3 fill the FIFO to exactly
  DEPTH=64 with no concurrent draining and then drain; at this
  exact-full boundary the drained count is off by one relative to the
  reported fifo_occupancy. The DMA engines never fill to exactly DEPTH
  without draining concurrently, and the FIFO data path is independently
  proven correct by ... The corner is therefore left as a low-priority
  testbench investigation."

NỘI DUNG ĐỀ XUẤT:
  "A known corner remains open: when TC2/TC3 fill the FIFO to exactly
  DEPTH with no concurrent draining and then drain it, the drained count
  observed by the testbench is off by one relative to the reported
  fifo_occupancy. The root cause has not been isolated; the suspected
  interaction is between the FWFT output register (which holds one beat
  outside the BRAM array) and the occupancy counter at the exact-full
  boundary. The condition requires filling to exactly DEPTH with zero
  concurrent drain, which the DMA engines never do (the W channel or
  the stream master always drains concurrently, and FIFO_DEPTH >
  MAX_BURST guarantees headroom); the FIFO data path is independently
  verified by tb_mm2s_engine, tb_s2mm_engine and tb_axi_dmac_top with
  end-to-end data checks. Until the root cause is isolated, this is
  recorded as a verification limitation rather than dismissed."

LÝ DO: "harmless" khi chưa root-cause là điều hội đồng không chấp nhận
(câu phản biện 15). Bản mới nêu nghi vấn + điều kiện kích hoạt + phạm vi
an toàn, không kết luận quá.
```
⚠️ **[BẠN TỰ LÀM]** (tốt hơn nữa): dump `wr_ptr, rd_ptr, bram_out_valid, fifo_occupancy` cuối TC2 để root-cause thật — nếu tìm ra, thay đoạn trên bằng giải thích + fix TB.

## D-11. "Verilog-2001" → "Verilog (IEEE 1364-2005)"

10 chỗ đã xác nhận (Abstract, §1.2, §1.3, §1.5, §3.1.1×2, §4.1, Table 4.10 "Language", Table 4.13, §5). Ctrl+H: `Verilog-2001` → `Verilog (IEEE 1364-2005)`. Lý do: `$clog2` (§3.5.2) thuộc IEEE 1364-2005. Trả lời câu phản biện 7: "Đúng, $clog2 là 1364-2005, chúng em đã sửa claim."

## D-12. §4.7.2 — giới thiệu lịch sử "from 64 to 512"

```
NỘI DUNG CŨ:  "... so deepening the FIFO from 64 to 512 added no extra BRAM"

NỘI DUNG ĐỀ XUẤT: thêm nửa câu dẫn:
  "An earlier revision of the design used a 64-deep FIFO; the depth was
  increased to 512 to satisfy FIFO_DEPTH > MAX_BURST at the default
  MAX_BURST = 256 (Section 4.1.5). Because a RAMB36 provides 1024 × 36 b,
  deepening the FIFO from 64 to 512 added no extra BRAM."

LÝ DO: Con số 64 chưa từng được giới thiệu — người đọc mất mạch (nhận
xét mục 2.6). Đối chiếu ý "RAMB36" với câu gốc trong docx trước khi dán.
```

## D-13. Utilization của riêng core (§4.7.2) — VIỆC QUAN TRỌNG NHẤT

⚠️ **[BẠN TỰ LÀM]** — cần Vivado, 2 lệnh (HUONG_DAN K1):
```tcl
# Cách nhanh: từ implemented design hiện có
open_run impl_1
report_utilization -hierarchical -file dmac_hier_util.rpt
# Cách chuẩn: synth out-of-context 5 file RTL của core
synth_design -top axi_dmac_top -part xc7z020clg484-1 -mode out_of_context
report_utilization -file dmac_core_ooc.rpt
```
Sau đó thêm "Table 4.10b — Resource utilisation of the axi_dmac_top core alone (out-of-context): **[X]** LUT, **[X]** FF, **[X]** RAMB36, 0 DSP (**[X]**% of xc7z020)". Chỉ sau khi có bảng này mới giữ được chữ "compact" ở §1.3/§4.7.5 (thêm số vào cạnh chữ). Đây là căn cứ trả lời câu phản biện số 2. Lưu cả 2 file `.rpt` làm bằng chứng.

---

# E. MINOR FIXES (bảng find–replace, làm 1 lượt trong Google Docs)

| # | Tìm (Ctrl+F/H) | Thay bằng | Vị trí |
|---|---|---|---|
| 1 | `xpertise` | `expertise` | Acknowledgements |
| 2 | `frame ddressing` | `frame addressing` | §1.2 |
| 3 | `send_frae` | `send_frame` (⚠️ đối chiếu tên task thật trong TB) | Table 4.1 |
| 4 | `mpop` | `pop` (⚠️ đối chiếu TB) | Table 4.1 |
| 5 | `.the controller sustains` | `. The controller sustains` | Chương 5 |
| 6 | `and master-to-many-slave modes` | ⚠️ đọc lại bài Ahmed để lấy đúng mode thứ hai — không đoán | §1.5 (đoạn review [14]) |
| 7 | `LIST OF FIGURE` | `LIST OF FIGURES` | tr. front-matter |
| 8 | `LIST OF TABLE` | `LIST OF TABLES` | tr. front-matter |
| 9 | `Professor Pham Van Khoa` | `Dr. Pham Van Khoa` | Disclaimer + Acknowledgements (2 chỗ) |
| 10 | `S2MM TC1a,`/`TC1b,` | `S2MM TC1,` ... (khớp Table 4.6: chỉ có TC1–TC5) | Table 4.2 |
| 11 | 4.7.5: `(Table 4.11)` cạnh "7546 LUTs and 8050 registers" | `(Table 4.10)` | §4.7.5 |
| 12 | 4.8.2: `(Table 4.12)` cạnh "all timing met" | `(Table 4.11)` | §4.8.2 |
| 13 | `Fig 4.1 .` | `Fig 4.1.` — rà luôn mọi caption về dạng "Fig X.Y." | toàn văn |
| 14 | Bảng ABBREVIATION | Xóa mục trùng (TNS ×2, DRC ×2, RTL ×2), sort A–Z | front-matter |
| 15 | Caption bảng | Chuyển TOÀN BỘ lên TRÊN bảng + "Keep with next" (đặc biệt Table 3.2, Table 4.8) | toàn văn |
| 16 | Fig 4.13, 4.14 | Bỏ hoặc chuyển phụ lục (trùng Table 4.10/4.11) | §4.7 |
| 17 | Hyperlink xanh | Đen toàn bộ cross-reference (hoặc xanh nhất quán) | toàn văn |
| 18 | §3.7.1 đầu mục | Thêm: *"For readability, the walk-through below assumes MAX_BURST = 16 (64-byte bursts). With the default MAX_BURST = 256, the same 2560-byte row is covered by three bursts of 1024, 1024 and 512 bytes instead of forty 64-byte bursts."* (§3.5.5 đã có câu tương tự — chỉ §3.7.1 thiếu) | §3.7.1 |
| 19 | `harder to audit` (§4.7.5) | `larger and more complex to integrate for a fixed-function pipeline` (bỏ nhận định chủ quan) | §4.7.5 |
| 20 | `superior energy efficiency` (§1.1) | `higher energy efficiency` + thêm citation, hoặc bỏ tính từ | §1.1 |

⚠️ **[BẠN TỰ LÀM]** Điền các mục trống trong Graduation Project Assignment (tr. 3): date of assignment/submission, initial materials, content, final product — hỏi GVHD nội dung chuẩn.

---

# F. ⚠️ NHỮNG VIỆC CHỈ NHÓM LÀM ĐƯỢC (tổng hợp — "giữ lại và nhắc")

**Cần Vivado/xsim (tuần 2):**
1. **[D-13]** Utilization core-only (out-of-context) → Table 4.10b. *Quan trọng nhất toàn đợt sửa.*
2. **[D-09]** Đo t_AR / t_lat / t_FSM / config-to-first-data từ waveform → model băng thông mới + biểu đồ BW vs MAX_BURST + đoạn latency.
3. **[D-06]** (Khuyến nghị) 2 test case zero-geometry → cập nhật 27→29. Tôi viết code TB sẵn nếu bạn yêu cầu.
4. **[D-10]** (Khuyến nghị) Root-cause off-by-one FIFO exact-full.
5. **[D-08]** Quyết định câu chuyện board: mượn ZedBoard chạy loopback (nâng hạng rõ rệt) hay giữ tuyên bố trung thực "chưa chạy board".

**Cần thông tin chỉ nhóm có:**
6. **[C-01]** MSSV đúng của Hoàng Thị Linh Chi (đối chiếu thẻ SV).
7. **[C-05]** Nguồn thật của Fig 1.1.
8. **[C-06]** Metadata đầy đủ của ref [11] (Chi & Zheng) từ IEEE Xplore.
9. **[D-07]** Điền ô [X] bảng so sánh related work từ PDF trong `.reports/References/`.
10. **[E-3,4,6]** Đối chiếu tên task TB thật (`send_frame`/`pop`) và mode thứ hai trong bài Ahmed.
11. **[E cuối]** Nội dung Graduation Project Assignment — hỏi GVHD.

**Văn phong — nhóm PHẢI tự viết lại bằng giọng của mình (tuần 3):**
12. Các đoạn nghi AI cao (mục 11 bản nhận xét): đoạn mở §1.1, đoạn tổng hợp cuối §1.5 ("The existing studies demonstrate..."), các đoạn dẫn §4.1.2/§4.6.7/§4.9, đoạn validation-scope §5.1, bullet §5.2 + câu "In summary, this thesis delivers...". Kỹ thuật (HUONG_DAN mục 5): mỗi câu ≤25 từ; thay nhận định chung bằng số của mình; xóa trạng từ khuếch đại (crucially/notably/significantly/unwavering); đọc to — không nói lại được tự nhiên thì chưa phải câu của mình. Ví dụ mẫu cho §1.1 đã có sẵn trong HUONG_DAN mục 5.
13. Khai báo phạm vi dùng công cụ AI theo quy định Khoa (mẫu ở HUONG_DAN mục 5) — kiểm tra quy định trước.
14. **[C-02]** Đọc & chỉnh bản dịch TÓM TẮT tiếng Việt theo ý nhóm.

**Trình bày (tuần 3–4):**
15. **[R12]** Chụp lại toàn bộ waveform Fig 4.2–4.12: theme sáng, 6–10 tín hiệu, crop vùng sóng, chú thích mũi tên, chữ ≥8pt khi in (quy trình 6 bước ở HUONG_DAN T1).
16. **[C-08]** Update TOC/LoF/LoT **cuối cùng**, sau khi đóng băng layout; dò tay từng entry LoF/LoT.
17. Bản giải trình chỉnh sửa từng mục (hội đồng thường yêu cầu nộp kèm) — mỗi mục sửa xong ghi 1 dòng.
18. Tập trả lời 20 câu phản biện (map câu→nguồn trả lời ở HUONG_DAN mục 6; các câu 3, 8, 9 nay đã có câu trả lời chắc từ RTL — xem A.2–A.4 ở trên).

---

# G. FINAL ASSESSMENT

**Đánh giá khả năng bảo vệ SAU khi hoàn thành C + D + E và các mục F:**

| Hạng mục | Trước sửa (theo hội đồng) | Sau sửa (dự kiến) | Ghi chú |
|---|---|---|---|
| Technical Quality | 6.5 | **7.5–8.0** | Guard đã có sẵn trong RTL + giải thích slv_reg_wren/arready/WLAST chuẩn; cộng thêm nếu có số core-only + model băng thông mới |
| Academic Quality | 5.5 | **7.0** | Related work gộp + bảng so sánh + trích nguồn hình + claim vừa với bằng chứng |
| Presentation Quality | 4.0 | **7.0–7.5** | Bìa/Tóm tắt/công thức/caption/waveform sửa xong; phụ thuộc chất lượng waveform chụp lại |
| Defense Readiness | 5.0 | **7.5** | 20 câu phản biện: ~14 câu đã có câu trả lời bằng chứng cứng sau đợt sửa; 3 câu (board, BFM, coverage) trả lời bằng trung thực + future work |

**Kết luận:** Phần lõi kỹ thuật vốn tốt và — quan trọng — RTL hiện tại **đúng** ở cả 3 điểm hội đồng nghi là sai thiết kế (tready, slv_reg_wren, zero-geometry guard). Nghĩa là phần lớn thiệt hại nằm ở khâu soạn thảo/convert, sửa được bằng Google Docs + 1–2 buổi Vivado. Hoàn thành checklist này thì mức **KHÁ** là khả thi chắc chắn; thêm 1 buổi chạy board loopback (D-08a) thì chạm **GIỎI** như chính hội đồng đã gợi ý.
