# Lecturer — Reference (Syllabus + Ngân hàng câu hỏi hội đồng)

File tra cứu cho skill `lecturer`. **Mọi câu hỏi kèm "con trỏ nguồn"** để tự kiểm chứng
trước khi chấm — KHÔNG viết sẵn số liệu bịa. Khi cần con số, đọc report thật rồi mới trả lời.

---

## 1. Syllabus — Danh sách khái niệm PHẢI nắm

Đánh dấu mức: ⭐ cơ bản (chắc chắn bị hỏi) · ⭐⭐ nâng cao · ⭐⭐⭐ khó/bẫy.

### A. Nền tảng AXI & DMA
- ⭐ AXI4 vs AXI4-Lite vs AXI4-Stream — dùng ở đâu trong thiết kế (S_AXI_LITE cho CSR,
  M_AXI_MM2S/S2MM cho DDR, M_AXIS/S_AXIS cho stream). Nguồn: [docs/README.md](docs/README.md) hierarchy.
- ⭐ Handshake VALID/READY; burst (AxADDR/AxLEN/AxSIZE/AxBURST=INCR); beat; TLAST/WLAST.
- ⭐ DMA là gì, vì sao cần (giải phóng CPU khỏi copy dữ liệu); MM2S vs S2MM.
- ⭐⭐ Outstanding transaction, backpressure.

### B. Kiến trúc & từng module
- ⭐ Sơ đồ khối tổng & luồng dữ liệu 2 chiều. Nguồn: [sources_1/new/axi_dmac_top.v](sources_1/new/axi_dmac_top.v).
- ⭐ CSR register map (offset/bit), W1C status, interrupt (IOC/ERR). Nguồn: [docs/dmac_csr.md](docs/dmac_csr.md), [CLAUDE.md](CLAUDE.md).
- ⭐ MM2S FSM 6-state: IDLE→PREP_ADDR→ISSUE_ADDR→READ_DATA→CHECK_LINE→UPDATE_LINE. Nguồn: [sources_1/new/mm2s_engine.v:89](sources_1/new/mm2s_engine.v#L89).
- ⭐ S2MM FSM 8-state: thêm WAIT_FIFO, WAIT_B. Nguồn: [sources_1/new/s2mm_engine.v:79](sources_1/new/s2mm_engine.v#L79).
- ⭐⭐ addr_prep_4kb — thuật toán tính burst không vượt biên 4KB. Nguồn: [docs/addr_prep_4kb.md](docs/addr_prep_4kb.md).
- ⭐⭐ axi_stream_fifo — BRAM FIFO, pipeline register, status flags. Nguồn: [docs/axi_stream_fifo.md](docs/axi_stream_fifo.md).

### C. Quyết định thiết kế then chốt ("tại sao")
- ⭐⭐ **2D / stride addressing**: frame không liên tục trong DDR; STRIDE ≠ HSIZE. Nguồn: CLAUDE.md "Architecture Notes".
- ⭐⭐ **4KB boundary split**: bắt buộc theo AXI4 spec (burst không cross 4KB page).
- ⭐⭐ **W1C (write-1-to-clear)** cho DMASR; phần mềm clear IOC/DECERR/SLVERR/LENERR.
- ⭐⭐ **CDC toggle handshake** bắt `stat_*` pulse (dù hiện single-clock, `clk_dma` tie vào `clk`).
- ⭐⭐ **Circular / auto-restart mode** (DMACR[1]): reload cfg tại frame boundary, FSM ở
  PREP_ADDR thay vì IDLE. Nguồn: CLAUDE.md "Circular / Auto-restart Mode".
- ⭐⭐⭐ **Mixed async/sync reset**: sync reset CHỈ trong BRAM-control cone (address/WE/RE) để
  clear **DRC REQP-1839**; async reset phần còn lại. Nguồn: CLAUDE.md "Reset strategy".

### D. Verification & kết quả
- ⭐ Chiến lược TB (unit TB mỗi module + top-level end-to-end `verify_mem`). Nguồn: [sim_1/new/](sim_1/new/).
- ⭐⭐ Vì sao drive `run`/`sw_reset` trên **`@(negedge clk)`** (tránh race làm mất rising edge
  → engine kẹt IDLE). Nguồn: CLAUDE.md "Testbench Conventions".
- ⭐ Kết quả PASS: top 4/4, mm2s 5/5, s2mm 5/5, csr PASS. Nguồn: CLAUDE.md "Verification Status".
- ⭐⭐ Timing/util/power @ `MAX_BURST=256`, `FIFO_DEPTH=512` — **đọc report thật** (dùng
  `/synthesis-analyzer`), không nhớ vẹt.
- ⭐⭐⭐ Benchmark FullHD vs Xilinx VDMA/AXI-DMA. Nguồn: [.reports/benchmark_plan.md](.reports/benchmark_plan.md).

---

## 2. Ngân hàng câu hỏi hội đồng

### Nhóm 1 — Kiến trúc & protocol (⭐)
1. Vì sao chọn giao thức **AXI**? Ba biến thể AXI4/AXI4-Lite/AXI4-Stream dùng ở interface
   nào trong IP này? → *Nguồn kiểm chứng*: 5 AXI interface trong axi_dmac_top + docs/README.md.
2. **MM2S và S2MM khác nhau** thế nào về hướng dữ liệu và loại master (read vs write)?
3. Mô tả **handshake VALID/READY**. Nếu READY luôn 0 thì sao (deadlock/backpressure)?
4. IP giao tiếp CPU qua đâu? (S_AXI_LITE → CSR). Phần mềm khởi động DMA thế nào? → *Nguồn*:
   startup C sequence trong docs/README.md.

### Nhóm 2 — Thiết kế chi tiết ("tại sao") (⭐⭐)
5. Vì sao phải **tách burst tại biên 4KB**? Cho `SA=0x0000_0FC0`, `HSIZE=256B`,
   `DATA_WIDTH=32` → burst đầu dài bao nhiêu beat? → *Nguồn*: addr_prep_4kb.v + docs.
6. Giải thích **FSM S2MM 8-state**. Vì sao cần `ST_WAIT_FIFO` và `ST_WAIT_B` mà MM2S không
   có? → *Nguồn*: s2mm_engine.v:79.
7. **STRIDE** để làm gì? Khác HSIZE ra sao? Ví dụ ảnh 640-wide trong frame buffer stride 1024.
8. **W1C** hoạt động thế nào? Vì sao status bit phải W1C thay vì RW thường?
9. Thiết kế **single-clock** mà vẫn có **CDC toggle synchronizer** — để làm gì, có thừa không?
   → *Nguồn*: CLAUDE.md (clk_dma tie vào clk; hạ tầng CDC hiện diện nhưng chưa dùng).
10. **Circular mode** hoạt động ra sao? De-assert `run` giữa chừng thì FSM thoát khi nào?

### Nhóm 3 — Reset & DRC (⭐⭐⭐, dễ bị "bắt")
11. Vì sao dự án dùng **reset hỗn hợp** (async chỗ này, sync chỗ kia)? Ranh giới ở đâu?
12. **DRC REQP-1839** là gì và cách thiết kế xử lý? Register nào bắt buộc sync reset? → *Nguồn*:
    CLAUDE.md "Reset strategy" (BRAM-control cone: address/WEBWE/ENARDEN).
13. `rst_n` đến từ `proc_sys_reset` đã đồng bộ — vì sao điều đó khiến async ≈ sync ở đây?

### Nhóm 4 — Verification (⭐⭐)
14. **Chiến lược kiểm chứng**? Unit TB vs top-level end-to-end. Bao nhiêu test case, kết quả?
    → *Nguồn*: CLAUDE.md "Verification Status" (đọc để lấy đúng số PASS).
15. Vì sao TB **drive `run` trên negedge**? Chuyện gì xảy ra nếu drive trên posedge? → *Nguồn*:
    CLAUDE.md "Testbench Conventions".
16. TB kiểm tra đúng dữ liệu bằng cách nào (`verify_mem`)? Có test 256-beat burst đầy chưa?
    → *Nguồn*: CLAUDE.md "Known Issues" (chưa có TB full 256-beat).

### Nhóm 5 — Kết quả & đánh giá (⭐⭐)
17. Chạy ở clock bao nhiêu? **WNS/TNS** ra sao, có đạt timing không? → *Bắt buộc đọc report*
    (`/synthesis-analyzer`), config `MAX_BURST=256`/`FIFO_DEPTH=512`. **KHÔNG nói số từ trí nhớ.**
18. **Utilization** LUT/FF/BRAM/DSP bao nhiêu, trên device nào? → *Đọc report thật*.
19. So với **Xilinx VDMA / AXI-DMA** IP thì thiết kế này hơn/kém gì? → *Nguồn*: benchmark_plan.md.
20. Đạt bao nhiêu **FPS** cho FullHD? → *Chỉ trả lời nếu benchmark đã có số*; chưa có → nói rõ.

### Nhóm 6 — Câu "bẫy" / known issues (⭐⭐⭐)
21. `clr_ioc` của s2mm_engine bị tie `1'b0` (**BUG-5**) — ảnh hưởng gì, vì sao chấp nhận được?
    → *Nguồn*: docs/README.md bug table + CLAUDE.md Known Issues.
22. So sánh `fifo_occupancy >= {7'd0, required_beats}` bị **width-mismatch** — sai chức năng
    không? Sửa thế nào? → *Nguồn*: CLAUDE.md Known Issues.
23. `addr_prep_4kb` dùng `beats[7:0]-1` (truncation) — vì sao "tình cờ đúng" với MAX_BURST=256?
24. FIFO ALMOST_FULL/EMPTY threshold chưa update cho DEPTH=512 — có gây lỗi không? Vì sao?
25. Hạn chế lớn nhất của thiết kế & **hướng phát triển** (future work, Ch5)?

> **Cách chấm (Mode B)**: với mỗi câu, sau khi sinh viên trả lời → phân loại ✅/⚠️/❌, chỉ chỗ
> thiếu, rồi đưa đáp án mẫu **có trích nguồn**. Với câu Nhóm 5, luôn mở report đọc số thật
> trước khi khẳng định; nếu report chưa tồn tại, dạy sinh viên câu trả lời trung thực:
> *"số này lấy từ report Vivado sau khi chạy implementation, cấu hình MAX_BURST=256"*.

---

## 3. Bản đồ file → nội dung (chi tiết)

| File | Nội dung dùng để giảng |
|---|---|
| [sources_1/new/axi_dmac_top.v](sources_1/new/axi_dmac_top.v) | Top wiring, 5 AXI interface, tie `clk_dma=clk`, `clr_ioc=0` |
| [sources_1/new/dmac_csr.v](sources_1/new/dmac_csr.v) | AXI4-Lite FSM, register map, W1C, `dmac_pulse_cdc` toggle sync |
| [sources_1/new/mm2s_engine.v](sources_1/new/mm2s_engine.v) | 6-state FSM, TLAST từ lines_rem/line_bytes_rem, circular |
| [sources_1/new/s2mm_engine.v](sources_1/new/s2mm_engine.v) | 8-state FSM, WLAST, outstanding, LENERR, WAIT_FIFO/WAIT_B |
| [sources_1/new/addr_prep_4kb.v](sources_1/new/addr_prep_4kb.v) | Thuật toán biên 4KB, pipeline 1 cycle |
| [sources_1/new/axi_stream_fifo.v](sources_1/new/axi_stream_fifo.v) | BRAM FIFO, FWFT, pipeline reg, sticky flags, flush |
| [docs/](docs/) | 1 file/module: intro + chức năng chi tiết + system impact |
| [CLAUDE.md](CLAUDE.md) | Parameter, CSR map, reset strategy, circular, known issues, verification status |
| [DESIGN_SPEC.md](DESIGN_SPEC.md) | Spec tổng thể (đọc để đối chiếu thuật ngữ) |
| [.reports/benchmark_plan.md](.reports/benchmark_plan.md) | Kế hoạch benchmark FullHD vs Xilinx VDMA/AXI-DMA |
| `.reports/ChapterN/Report_Structure/ChapterN.tex` | Mạch luận văn Ch1–Ch5 (bám cho Mode D) |
| `DMA_MM_S_BRIGDE.runs/**/*.rpt`, `*_report*_256.txt` | Số timing/util/power/DRC thật |
