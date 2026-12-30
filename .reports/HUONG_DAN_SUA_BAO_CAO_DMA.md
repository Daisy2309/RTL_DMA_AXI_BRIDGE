# HƯỚNG DẪN SỬA BÁO CÁO LUẬN VĂN DMA — LỘ TRÌNH 4 TUẦN

Tài liệu này bám theo bản nhận xét phản biện (NHAN_XET_PHAN_BIEN_THESIS_DMA.md), chuyển từng lỗi thành việc làm cụ thể. Các khối đánh dấu **[DÁN SẴN]** có thể chép thẳng vào báo cáo sau khi kiểm tra lại; các chỗ **[X]** là số liệu **bắt buộc lấy từ Vivado/xsim của chính nhóm**, không được điền ước lượng.

## 0. NGUYÊN TẮC BẮT BUỘC (đọc trước khi sửa)

1. **Không bịa số.** Mọi con số mới (LUT, cycle, MB/s) phải xuất phát từ report/waveform của nhóm; lưu file `.rpt` và screenshot làm bằng chứng cho buổi bảo vệ.
2. **Mọi thay đổi RTL → chạy lại đủ 27 test case → synth lại → re-package IP** (chính báo cáo tr. 104 đã cảnh báo: không re-package thì implementation dùng bản cũ).
3. **Sửa nội dung trước, layout sau.** TOC/LoF/LoT và số trang chỉ cập nhật ở bước cuối cùng, sau khi mọi chỉnh sửa văn bản đã xong (vì số trang sẽ trôi).
4. **Phần văn nghi vấn AI phải tự viết lại bằng giọng của mình** (mục 5 bên dưới) — tôi chỉ đưa kỹ thuật và 1 ví dụ mẫu, không viết hộ, vì hội đồng sẽ vấn đáp đúng những đoạn đó.
5. Mỗi mục sửa xong thì tick vào checklist mục 7 và ghi 1 dòng vào **bản giải trình chỉnh sửa** (hội đồng thường yêu cầu nộp kèm).

## 1. LỘ TRÌNH

| Tuần | Việc | Cần công cụ |
|---|---|---|
| 1 | Critical #C1–C7 (bìa, Tóm tắt TV, mâu thuẫn 60fps, công thức, tài liệu tham khảo) | Google Docs |
| 2 | Major kỹ thuật #K1–K9 (số liệu core, model băng thông, test bổ sung, sửa mô tả RTL) | Vivado + xsim |
| 3 | Major trình bày + Minor #T1–T6 (waveform, caption, typo, viết lại văn phong) | Docs + công cụ vẽ |
| 4 | Đóng băng layout, cập nhật TOC/LoF, giải trình, tập bảo vệ 20 câu hỏi | — |

---

## 2. TUẦN 1 — CRITICAL

### C1. Trang bìa (tr. 1–2)
- Sửa tên trường thành đúng tên trong template của Khoa FAE (đối chiếu Acknowledgements tr. 14 đang ghi đúng): **"HO CHI MINH CITY UNIVERSITY OF TECHNOLOGY AND EDUCATION"** — bỏ "AND ENGINEERING". Lấy file template bìa chuẩn của Khoa để chắc chắn về dòng chữ và logo.
- **[DÁN SẴN]** tiêu đề (dùng cho CẢ 2 trang bìa, trang nhiệm vụ và mọi evaluation sheet — hiện 3 nơi đang ghi 3 kiểu):
  > DESIGN AND IMPLEMENTATION OF A BASIC DIRECT MEMORY ACCESS CONTROLLER (DMAC) FOR AN EDGE IMAGE PROCESSING SYSTEM
  (thêm "OF", thêm "AN", bỏ dấu chấm cuối; thống nhất "system" số ít mọi nơi).
- MSSV Hoàng Thị Linh Chi: tr. 1 ghi 22119002, tr. 2 ghi 22119902 — kiểm tra thẻ SV, sửa cho khớp cả hai trang.
- "Advisor: PHẠM VĂN KHOA, PhD." — giữ; đồng thời sửa Disclaimer/Acknowledgements: "Professor Pham Van Khoa" → **"Dr. Pham Van Khoa"** (không tự phong học hàm).

### C2. Bổ sung Tóm tắt tiếng Việt (chèn ngay sau Abstract, trước List of Figures)
**[DÁN SẴN — bản dịch trung thành từ Abstract của nhóm, đọc lại và chỉnh theo ý mình trước khi dùng]:**

> **TÓM TẮT**
> Luận văn trình bày quá trình thiết kế, kiểm chứng chức năng và hiện thực trên FPGA của một bộ điều khiển truy cập bộ nhớ trực tiếp (DMA) hai kênh, tham số hóa được, giao tiếp theo chuẩn AXI, dành cho các hệ thống xử lý ảnh thời gian thực tại biên. Thiết kế gồm hai kênh độc lập: kênh MM2S đọc khung ảnh hai chiều từ bộ nhớ DDR ngoài và phát ra dưới dạng luồng AXI4-Stream, và kênh S2MM nhận luồng AXI4-Stream rồi ghi ngược về DDR; hai kênh hoạt động đồng thời, tạo thành đường ống đọc–xử lý–ghi liên tục. Cơ chế định địa chỉ khung 2D thông qua các tham số hsize, vsize và stride cho phép truyền các vùng ảnh chữ nhật nằm trong bộ đệm khung có stride tùy ý mà không cần bộ xử lý can thiệp. Khối chia burst chuyên dụng bảo đảm không có burst AXI4 INCR nào vượt qua ranh giới trang 4 KB. Khối thanh ghi điều khiển/trạng thái (CSR) cung cấp điều khiển chạy/dừng, ngắt khi hoàn tất (IOC), các cờ lỗi kiểu ghi-1-để-xóa (DECERR, SLVERR, LENERR) và chế độ tự khởi động lại cho luồng video liên tục. Thiết kế được mô tả bằng Verilog với độ rộng dữ liệu 32 bit, độ dài burst tối đa 256 beat, FIFO sâu 512 beat; được kiểm chứng bằng 27 kịch bản mô phỏng tự kiểm tra trên Vivado xsim, gồm các testbench mức khối và kiểm chứng tích hợp toàn hệ với so khớp bộ nhớ chính xác đến từng byte; toàn bộ kịch bản đều đạt. Sau tổng hợp và hiện thực trên Xilinx Zynq-7000 (xc7z020clg484-1) ở tần số 100 MHz, thiết kế đạt WNS = +0,156 ns (fmax ≈ 101,6 MHz), không vi phạm kiểm tra luật thiết kế và không dùng khối DSP. Bộ điều khiển được đóng gói thành IP Vivado với năm giao diện AXI để tích hợp trực tiếp vào thiết kế khối Zynq.
> **Từ khóa:** bộ điều khiển DMA; AMBA AXI4; FPGA; truyền khung 2D; thiết kế RTL; xử lý ảnh tại biên.

### C3. Xóa mâu thuẫn 1080p@60fps (mục 4.7.4, tr. 100)
- **Xóa nguyên câu:** "The DMA core meets the bandwidth requirement for real-time Full HD image processing up to 1080p @ 60 fps, which is the primary target application of this project."
- **[DÁN SẴN] thay bằng:**
  > At DATA_WIDTH = 32 and 100 MHz, the controller meets the real-time bandwidth requirement of 1080p @ 30 fps processing on each channel (249 MB/s required vs. ≈395 MB/s achievable per channel). The 1080p @ 60 fps and 4K UHD workloads exceed this per-channel ceiling; supporting them requires a wider AXI data path (e.g., 64-bit) or a higher clock frequency, both identified as future work (Section 5.2).
- Table 4.12: đổi ô "Out of scope" của dòng 4K thành **"Fail — exceeds single-channel capacity"** cho nhất quán cách ghi với dòng 60 fps.
- Sửa luôn 2.3.1 (tr. 35): "≈240 MB/s" → "≈249 MB/s" để khớp Table 4.12.

### C4. Sửa toàn bộ công thức
1. Ctrl+F tìm chuỗi **"[eq:"** — có 6 chỗ (tr. 36 và tr. 61). Đánh số công thức theo chương: 2D addressing → (2.1), (2.2), (2.3); triple-clamp → (3.1), (3.2), (3.3). Sửa câu dẫn thành "given by Eqs. (2.1)–(2.3)" và "must satisfy conditions (3.1)–(3.3)".
2. Tr. 61, khôi phục giá trị bị mất: "i_addr[11:0] = 0xFF0 gives **bytes_to_boundary = 16 bytes** (4 beats)".
3. Tr. 59 (mục 3.4.7): `s_axis_tready = fifo_full` → **`s_axis_tready = !fifo_full`** (đối chiếu lại RTL: trong 3.6.5 code đúng là `assign s_axis_tready = !fifo_full_active`).
4. Sửa lỗi giãn cách số do equation editor của Google Docs (gõ lại bằng text thường): "1. 2 MB"→"1.2 MB"; "1. 87 MB"→"1.87 MB"; "101. 6 MHz"→"101.6 MHz"; "+ 0. 156 ns"→"+0.156 ns"; "479 × 4096 = 0x1077C000" kiểm tra lại cách hiển thị. Ctrl+F từng chuỗi trên.

### C5. Caption hình mượn + nguồn (tr. 25–27)
**[DÁN SẴN]:**
- Fig 1.1 → "Fig 1.1. Basic operating principle of a DMA controller (adapted from [8])" — *nếu hình lấy từ nguồn khác thì ghi đúng nguồn đó; nếu không nhớ nguồn thì vẽ lại bằng draw.io.*
- Fig 1.2 → "Fig 1.2. System architecture of the four-channel AHB DMA controller proposed by Chi and Zheng (adapted from [11])".
- Fig 1.3 → "Fig 1.3. AMBA-based DMA controller architecture proposed by Ahmed et al. (adapted from [14])".
- Nguyên tắc: bỏ chữ "the proposed DMA" trần trụi — "proposed" phải gắn với tên tác giả gốc, nếu không người đọc hiểu là thiết kế của nhóm.

### C6. Dọn danh mục tài liệu tham khảo
Hiện trạng: [8]=[15] (Wadekar 2011 trùng), [10]=[13] (Yu 2007 trùng); [12], [16], [17], [18], [19], [20] không được trích dẫn ở bất kỳ đâu; [19] không có tác giả; [11] thiếu đồng tác giả "Zheng" và thiếu venue.

Cách làm an toàn (tránh lệch số dây chuyền):
1. Trong Docs, thay mọi trích dẫn trong văn bản bằng token tạm: `[2]`→`[[PG021]]`, `[14]`→`[[AHMED]]`, v.v.
2. Lập danh mục mới: **giữ [1]–[11] như cũ (gộp [15] vào [8], [13] vào [10]), [12] = Ahmed (cũ [14])**. Các bài cũ [12], [16], [18], [20] chỉ giữ nếu được đưa vào bảng so sánh related work mới (mục K7) và được trích dẫn thật; **xóa [17] và [19]** (chất lượng thấp/không tác giả) trừ khi nhóm thực sự dùng.
3. Tra IEEE Xplore/Google Scholar để hoàn thiện [11] (đủ tên hai tác giả, tên hội nghị, năm, trang) — không được để "2018." trơ trọi.
4. Thay token tạm ngược lại thành số mới. Định dạng thống nhất IEEE: *Tác giả, "Tên bài," in Proc. Tên hội nghị (VIẾT TẮT), Nơi, Năm, tr. x–y.* Bỏ dấu `*` dính từ trang web ở tên tác giả.

### C7. Đồng bộ tên chương & claim sai
- TOC: "MICRO-ARCHITECTURE DESIGN **AND DETAILED BLOCK DIAGRAM** OF..." → sửa theo tên chương thật (tr. 40).
- Abstract + 4.1.1, sửa claim "covering every sub-module independently". **[DÁN SẴN]:**
  > It is verified through 27 self-checking simulation test cases in Vivado xsim: four unit-level testbenches (stream FIFO, CSR, MM2S and S2MM engines) and one end-to-end integration testbench with byte-accurate memory checks. The addr_prep_4kb and pulse-CDC helper blocks are exercised through MM2S TC6 and the CSR testbench, respectively.

---

## 3. TUẦN 2 — MAJOR KỸ THUẬT (cần Vivado/xsim)

### K1. Lấy số liệu tài nguyên của RIÊNG DMA core — quan trọng nhất
Hai cách, làm cả hai:
- **Nhanh (5 phút):** mở implemented design hiện có → Tcl Console:
  ```tcl
  open_run impl_1
  report_utilization -hierarchical -file dmac_hier_util.rpt
  ```
  Trong file `.rpt`, tìm dòng instance DMA (tên kiểu `.../dma` hoặc `axi_dmac_top_0`) → đọc LUT/FF/BRAM của riêng nó.
- **Chuẩn (30 phút):** synth out-of-context để có số liệu core độc lập:
  ```tcl
  # Project mới chỉ chứa 5 file RTL của core
  synth_design -top axi_dmac_top -part xc7z020clg484-1 -mode out_of_context
  report_utilization -file dmac_core_ooc.rpt
  ```
- Thêm vào 4.7.2 một bảng mới: "Table 4.10b — Resource utilisation of the axi_dmac_top core alone (out-of-context): **[X]** LUT, **[X]** FF, **[X]** RAMB36, 0 DSP (**[X]**% of xc7z020)". Sau đó mới được giữ chữ "compact" ở 1.3/4.7.5, kèm số.

### K2. Viết lại mô hình băng thông (mục 4.7.4)
1. **Đo từ mô phỏng của chính nhóm** (tb_axi_dmac_top): mở waveform, đo bằng 2 cursor: (a) số cycle từ `arvalid` đến `arready`; (b) từ `arready` đến `rvalid` đầu tiên; (c) số cycle FSM giữa 2 burst liên tiếp (từ `rlast` đến `arvalid` kế). Ghi lại: t_AR = **[X]**, t_lat = **[X]**, t_FSM = **[X]** cycle.
2. **[DÁN SẴN] mô hình mới (điền số đo):**
   > Per-channel sustained bandwidth is modelled as BW = (N × 4 B) / ((N + C_ov) × 10 ns), where N is the burst length in beats and C_ov the per-burst overhead. For MM2S, which issues a single outstanding read burst, C_ov = t_AR + t_lat + t_FSM = [X] cycles as measured in the integration simulation; for S2MM, C_ov ≈ 3 cycles of AW acceptance latency as modelled by the write-slave BFM. With N = 256 this gives ≈ [X] MB/s (MM2S) and ≈ 395 MB/s (S2MM). These figures assume an ideal memory slave; on real hardware the Zynq HP-port and DDR-controller latencies (UG585 [5]) and DRAM refresh reduce the delivered rate, which is why on-board measurement is listed as future work.
3. Thêm 1 biểu đồ: BW theo MAX_BURST ∈ {16, 32, 64, 128, 256} (tính bằng công thức trên, vẽ Excel/Sheets, 2 đường MM2S/S2MM). Đây là biểu đồ duy nhất luận văn đang thiếu mà không tốn thí nghiệm mới.
4. Thêm 3–4 câu **latency**: config-to-first-data = tổng số cycle từ lệnh ghi DMACR[RS]=1 đến beat stream đầu tiên (đo bằng 2 cursor trong TC1) = **[X]** cycle; interrupt latency qua CDC ≈ 3 cycle + ISR.

### K3. Corner case tham số cấu hình (câu hỏi 3–4 của hội đồng)
- Thêm guard vào cả 2 engine (thay đổi nhỏ, ít rủi ro):
  ```verilog
  wire cfg_ok = (cfg_hsize != 16'd0) && (cfg_vsize != 16'd0)
             && (cfg_stride >= cfg_hsize) && (cfg_hsize[1:0] == 2'b00);
  // ST_IDLE: chỉ rời IDLE khi run_rising && cfg_ok
  ```
- Thêm 2 test case mới: TC7 (mm2s): `vsize=0, run` → PASS = FSM ở ST_IDLE, không có AR handshake trong 200 cycle; TC8 (s2mm): `hsize=6` (không chia hết 4) → PASS = engine từ chối chạy. Cập nhật "27" thành "29 test cases" ở mọi nơi (Abstract, 4.1, 5.1).
- Thêm vào 3.2 (register map) mục ngắn **"Programming constraints"**: HSIZE > 0, chia hết cho 4; VSIZE > 0; STRIDE ≥ HSIZE; SA/DA align 4 byte; hành vi khi vi phạm = engine không khởi động.
- **Sau khi sửa RTL: chạy lại đủ bộ test + synth + re-package IP** (nguyên tắc 0.2).

### K4. Giải quyết mâu thuẫn arready & slv_reg_wren (mục 3.2.7 vs 4.3.8)
- Mở `dmac_csr.v`, xác định sự thật: `s_axi_arready` là mức tổ hợp hay xung? Sửa **mô tả sai** (một trong hai mục), không cần sửa RTL nếu RTL chạy đúng.
- Với `slv_reg_wren = aw_received && w_received && (bvalid || bready)`: đối chiếu code thật. Nếu code là `!bvalid` → sửa văn bản. Nếu code đúng như văn bản → phải tự giải thích được tại sao không mất write khi master de-assert bready; nếu không giải thích được thì đổi RTL thành điều kiện chuẩn `... && !bvalid` và chạy lại CSR TB.

### K5. Sửa lý giải WLAST (mục 3.4.4)
**[DÁN SẴN] thay đoạn "Why WLAST is combinatorial":**
> WLAST is an attribute of the final data beat of a burst: it must be valid together with WVALID on that beat and remain stable until the beat is accepted by WREADY. It therefore cannot be a function of WREADY; the engine computes it combinationally from burst_beats_left so that, whichever cycle the slave accepts the last beat, WLAST is already asserted alongside it, as required by the AXI4 specification [1].

### K6. Chính sách lỗi — bổ sung biện luận (không cần sửa RTL)
- 3.2.7.2, thêm 1 câu sau "with a DECERR response":
  > Note that in AMBA AXI, DECERR is normally generated by the interconnect for unmapped addresses; returning it directly from this slave is a deliberate choice to distinguish "register not implemented" (DECERR) from "register temporarily locked" (SLVERR), and is documented here explicitly.
- 4.5.4 (MM2S DECERR vẫn stream data): thêm 1 câu thừa nhận hệ quả + hướng xử lý:
  > The frame delivered after an AXI read error is therefore not trustworthy; software must discard it upon receiving the error interrupt. Adding an in-band error flag on TUSER is listed as future work.
- 3.4.6 (LENERR không bắt stream dài): thêm câu về flush giữa frame — kiểm tra RTL xem sw_reset có flush FIFO không (TC5 S2MM nói có) và ghi rõ: khi gặp LENERR, phần mềm phải sw_reset kênh trước frame kế tiếp để xả dữ liệu thừa.

### K7. Gộp Related Work + bảng so sánh (Ch1)
- Chuyển "Literature Review" + "Overview of Existing Architectures" + đoạn research gap từ mục 1.5 về mục 1.3; mục 1.5 chỉ giữ đúng quy trình 6 bước (RTL design → verification → synthesis → packaging → analytical evaluation).
- Thêm bảng vào 1.3 (nhóm tự điền từ các bài đã đọc — đây cũng là cách hợp thức trích dẫn [12], [16], [18], [20] cũ):

| Work | Bus | Channels | 2D frame | Stream I/F | 4KB rule | Error reporting | Fmax / Area | Target |
|---|---|---|---|---|---|---|---|---|
| Chi & Zheng [11] | AHB | 4 | No | No | N/A | Limited | [X] | 802.11ah SoC |
| Ahmed et al. [12] | AHB/APB | 1 | No | No | N/A | [X] | 478 MHz / 167 LUT (Virtex-5) | Embedded |
| Morales et al. [13] | — | [X] | No | No | N/A | [X] | [X] | RISC-V MCU |
| Xilinx AXI DMA [2] | AXI4 | 2 | No (1D) | Yes | Yes | IOC/error | per-config | Generic |
| Xilinx AXI VDMA [3] | AXI4 | 2 | Yes | Yes | Yes | Frame/error | per-config | Video |
| **This work** | AXI4 | 2 | **Yes** | **Yes** | **Yes** | IOC + DEC/SLV/LENERR | 101.6 MHz / [X] LUT (K1) | Edge imaging |

- Kết bảng bằng 2–3 câu gap tự viết, trung thực: VDMA đã có 2D + circular, nên đóng góp của nhóm là bản **mở, nhỏ, kiểm chứng được** — không phải tính năng mới.

### K8. Table 4.14 + câu chuyện board (câu hỏi 18–19)
- Sửa bảng: T18 là **BTNU, push-button active-high** trên ZedBoard → RTL cần đảo: `assign rst_n_int = ~btn_reset;` hoặc ghi rõ constraint chỉ mang tính chuẩn bị.
- Thêm 1 câu trung thực vào 4.8.1:
  > These constraints were prepared for future board bring-up; they have not been exercised on hardware within the scope of this project (Section 1.4).
- **Khuyến nghị mạnh:** nếu mượn được ZedBoard dù chỉ 1 buổi — nạp bitstream design_bram, chạy loopback qua PS (viết ~40 dòng C: config 6 thanh ghi, đợi IRQ, so sánh 2 vùng DDR), chụp ảnh board + terminal. Chỉ một thí nghiệm này nâng hẳn luận văn từ "simulation-only" lên "validated on hardware" và vô hiệu hóa câu hỏi khó nhất của hội đồng.

### K9. Verilog-2001 vs $clog2 + off-by-one FIFO
- Cách rẻ nhất: đổi mọi chỗ "Verilog-2001" → **"Verilog (IEEE 1364-2005)"** (Abstract, 1.2, 1.5, 3.1.1, 5.1). Không sửa RTL.
- Off-by-one exact-full (4.2.10): dump `wr_ptr, rd_ptr, bram_out_valid, fifo_occupancy` tại cuối TC2; nghi vấn chính là occupancy đếm cả beat trong output register trong khi mem chỉ chứa DEPTH−1 beat khi vừa "full". Nếu tìm ra: viết 2–3 câu root cause + sửa TB. Nếu không kịp: viết lại đoạn 4.2.10 thành limitation có điều kiện kích hoạt rõ ràng, bỏ chữ "harmless" trần.

---

## 4. TUẦN 3 — TRÌNH BÀY + MINOR

### T1. Làm lại toàn bộ waveform (Fig 4.2–4.12)
Quy trình cho từng hình: (1) Vivado → Tools → Settings → Colors → chọn theme sáng cho waveform; (2) chỉ giữ 6–10 tín hiệu liên quan, xóa phần còn lại, rút gọn tên (right-click → Rename); (3) zoom đúng cửa sổ sự kiện, đặt marker tại sự kiện chính; (4) screenshot **chỉ vùng sóng** (không toolbar/menu); (5) chú thích mũi tên + nhãn trong PowerPoint/draw.io (ví dụ Fig 4.10: khoanh 2 AR handshake, ghi "araddr=0x1000_0FF0, arlen=3" và "araddr=0x1000_1000, arlen=3"); (6) xuất PNG ≥150 dpi. Chữ trong hình khi in phải ≥ 8pt — in thử 1 trang để kiểm tra.
- Bỏ Fig 4.13, 4.14 (trùng Table 4.10/4.11) hoặc chuyển vào phụ lục.

### T2. Ví dụ mục 3.7 lệch cấu hình
**[DÁN SẴN]** thêm ngay đầu 3.7.1:
> For readability, the walk-through below assumes MAX_BURST = 16 (64-byte bursts). With the default MAX_BURST = 256, the same 2560-byte row is covered by three bursts of 1024, 1024 and 512 bytes instead of forty 64-byte bursts.

### T3. Bảng & caption
- Chuyển **toàn bộ caption bảng lên TRÊN bảng** (chuẩn IEEE); caption hình giữ dưới hình.
- Chống tách trang: bôi đen caption + hàng đầu bảng → Format → Line & paragraph spacing → **Keep with next**. Kiểm tra riêng Table 3.2 (tr. 41–42) và Table 4.8 (tr. 94–95); trang 41 sẽ hết trống sau khi kéo caption lên.
- Table 4.2: "S2MM TC1a, TC1b" → "S2MM TC1, TC3–TC5" (khớp Table 4.6).
- Sửa cross-reference: 4.7.5 "(Table 4.11)" → "(Table 4.10)"; 4.8.2 "(Table 4.12)" → "(Table 4.11)".

### T4. Bảng find-replace typo (Ctrl+H từng dòng)

| Tìm | Thay bằng | Vị trí |
|---|---|---|
| xpertise | expertise | tr. 14 |
| frame ddressing | frame addressing | tr. 23 |
| send_frae | send_frame *(đối chiếu tên task thật trong TB)* | Table 4.1 |
| mpop | pop *(đối chiếu TB)* | Table 4.1 |
| .the controller sustains | . The controller sustains | tr. 106 |
| and master-to-many-slave modes | *(đọc lại bài [14] để lấy đúng mode thứ hai — nhiều khả năng là single-master; không đoán)* | tr. 26 |
| LIST OF FIGURE | LIST OF FIGURES | tr. 16 |
| LIST OF TABLE | LIST OF TABLES | tr. 18 |
| Professor Pham Van Khoa | Dr. Pham Van Khoa | tr. 13, 14 |

- Bảng ABBREVIATION: xóa mục trùng (TNS, DRC, RTL xuất hiện 2 lần), sort A–Z, "DSP — Digital Signal Processing (DSP48 slice)".
- Đặt màu chữ đen cho mọi cross-reference đang xanh (bôi đen → chọn màu), hoặc chấp nhận xanh nhưng phải nhất quán toàn văn.
- Điền đủ Graduation Project Assignment (tr. 3): date of assignment/submission, initial materials, content, final product — hỏi GVHD nội dung chuẩn.

### T5. Đánh số hình
- Thống nhất "Fig X.Y." (có dấu chấm sau số): sửa "Fig 1.1 DMA" → "Fig 1.1. DMA", "Fig 4.1 ." → "Fig 4.1.".
- Sau khi đóng băng layout (tuần 4), rà lại từng entry LoF/LoT bằng Ctrl+F "Fig " — hiện Fig 3.1 ghi tr. 41 nhưng nằm tr. 42.

### T6. TOC/LoF/LoT — làm CUỐI CÙNG
- Đảm bảo mọi tiêu đề chương/mục dùng đúng Heading 1/2/3 → Insert → Table of contents → sau mọi chỉnh sửa: right-click TOC → Update. Google Docs không tự sinh LoF/LoT → cập nhật tay từng số trang, kiểm tra chéo 100%.
- Sửa lỗi heading dính số: "3.3.3.1Six States" → thêm khoảng trắng; bỏ cấp đánh số sâu bất thường "3.1.7.0.1 Step 1" → đổi thành đoạn văn in đậm "Step 1 — ..." không đánh số.

---

## 5. VĂN PHONG & XỬ LÝ NGHI VẤN AI

Đây là phần chỉ nhóm tự làm được. Các đoạn bị đánh dấu nghi ngờ cao trong bản nhận xét (mục 11): đoạn mở 1.1, đoạn tổng hợp cuối 1.5, các đoạn dẫn 4.1.2/4.6.7/4.9, đoạn "validation scope" 5.1, và 5.2.

**Kỹ thuật viết lại (áp dụng cho từng đoạn):**
1. Mỗi câu một ý, ≤ 25 từ; cắt các mệnh đề chen giữa hai dấu "—".
2. Thay nhận định chung bằng con số của chính mình ("significantly increased the demand" → con số MB/s, fps).
3. Xóa trạng từ khuếch đại: crucially, notably, significantly, unwavering — trừ khi định lượng được.
4. Đọc to bằng tiếng Anh của mình; nếu không nói lại được tự nhiên thì câu đó chưa phải của mình.

**Ví dụ mẫu (đoạn mở 1.1):**
- Trước: "The rapid growth of intelligent edge devices has significantly increased the demand for embedded image-processing systems capable of performing computation directly on local hardware."
- Sau (giọng sinh viên, có số): "Edge devices such as surveillance cameras and drones increasingly must process images on the device itself, because streaming raw video to a server adds latency and bandwidth cost. A single 1080p/30fps stream already requires moving about 249 MB of pixel data per second inside the device."

**Khai báo sử dụng công cụ AI:** kiểm tra quy định của Khoa/Trường; nếu được phép có khai báo, thêm 1 đoạn vào Disclaimer:
> Trong quá trình soạn thảo văn bản, nhóm có sử dụng công cụ AI để hỗ trợ kiểm tra ngữ pháp và diễn đạt tiếng Anh ở các phần [liệt kê]. Toàn bộ kiến trúc, mã RTL, testbench, thí nghiệm và số liệu là do nhóm thực hiện, kiểm chứng và chịu trách nhiệm.

Khai báo trung thực + trả lời vấn đáp vững là phòng tuyến tốt nhất; giấu thì một câu hỏi xoáy vào đúng đoạn văn "quá mượt" là đủ mất điểm nặng.

---

## 6. TUẦN 4 — CHUẨN BỊ BẢO VỆ (map 20 câu hỏi → nguồn câu trả lời)

| Câu hỏi (theo bản nhận xét) | Câu trả lời lấy từ đâu |
|---|---|
| 1. Mâu thuẫn 60fps | Đã xóa ở C3 — trả lời: "mục tiêu là 30fps, câu cũ là lỗi soạn thảo, đã sửa + giải trình" |
| 2. Tài nguyên core | Bảng mới K1 — học thuộc 3 con số LUT/FF/BRAM |
| 3–4. VSIZE=0, HSIZE lẻ | Guard + TC7/TC8 ở K3 — demo waveform nếu bị hỏi |
| 5–6. Throughput thực | Model mới K2 + biểu đồ; nói rõ giả định và vì sao cần board test |
| 7. $clog2 | "Đúng, $clog2 thuộc IEEE 1364-2005; chúng em đã sửa claim" |
| 8–9. slv_reg_wren, arready | Kết quả đối chiếu RTL ở K4 — phải mở được đúng dòng code khi hội đồng yêu cầu |
| 10–11. DECERR/WLAST | Đoạn biện luận K5, K6 |
| 12–13. Treo WAIT_FIFO, LENERR | K6 + software contract; thừa nhận không có HW watchdog, nêu future work |
| 14. Stream data rác sau DECERR | K6 |
| 15. Off-by-one FIFO | Root cause hoặc limitation viết lại ở K9 |
| 16. CDC thừa | Trả lời: giữ cho biến thể dual-clock, chi phí [X] FF (đếm từ K1); thừa nhận cfg_* bus cần CDC khác nếu tách clock |
| 17. BFM ai kiểm? | Thừa nhận hạn chế; nêu Table 4.2 coverage matrix + hướng AXI VIP làm future work |
| 18–19. BTN0/board | K8 — trả lời trung thực theo phương án đã chọn |
| 20. Frame counter | Thừa nhận sticky 1 bit; nêu VDMA có frame count; đề xuất thêm counter làm future work |

Tập dượt: mỗi thành viên tự trả lời 20 câu không nhìn tài liệu, 1 buổi mock defense với GVHD.

## 7. CHECKLIST NGHIỆM THU TRƯỚC KHI NỘP

- [ ] 2 trang bìa giống hệt nhau, đúng tên trường, đúng MSSV, tiêu đề chuẩn
- [ ] Có trang TÓM TẮT tiếng Việt
- [ ] Ctrl+F "[eq:" = 0 kết quả; mọi công thức có số
- [ ] Ctrl+F "60 fps" — không còn chỗ nào nói "meets 60 fps"
- [ ] Có bảng tài nguyên core-only với số thật từ .rpt
- [ ] 29/29 test case pass sau khi thêm guard (log lưu lại)
- [ ] Mỗi tài liệu tham khảo được trích dẫn ≥ 1 lần; không còn ref trùng
- [ ] Mọi hình mượn có "(adapted from [x])"
- [ ] In thử 5 trang có waveform — đọc được tên tín hiệu bằng mắt thường
- [ ] TOC/LoF/LoT cập nhật cuối cùng, khớp 100% số trang
- [ ] Bản giải trình chỉnh sửa từng mục + khai báo AI (nếu Khoa yêu cầu)
