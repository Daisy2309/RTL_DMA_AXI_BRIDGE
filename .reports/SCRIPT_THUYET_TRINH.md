# SCRIPT THUYẾT TRÌNH BẢO VỆ — 20 PHÚT (bám KE_HOACH_BAO_VE_SLIDES.md)

**Quy ước:**
- Lời thoại tiếng Anh trong khối trích dẫn — **học thuộc ý, không học vẹt từng chữ**.
- `[ngoặc vuông nghiêng]` = chỉ dẫn sân khấu (không đọc).
- **[X]** = số phải điền từ K1/K2 trước khi tập — KHÔNG được bịa.
- `(CẮT-15')` = đoạn bỏ khi phải rút xuống 15 phút.
- Tốc độ chuẩn: ~130 từ/phút. Mỗi slide có ngân sách thời gian + số từ để tự kiểm khi tập.

---

## PHẦN CỦA CHI (S1–S9, ~9 phút 30)

### S1 — Title (0:00–0:30, ~65 từ)
*[Đứng giữa, nhìn hội đồng, cười, nói chậm 2 câu đầu]*

> Good morning, respected committee members and our advisor.
> We are Hoang Thi Linh Chi and Ngo Quy Dat, from the Faculty of Advanced Education.
> Today we present our graduation project: **Design and Implementation of a Basic Direct Memory Access Controller for an Edge Image Processing System**, supervised by Dr. Pham Van Khoa.

### S2 — Outline (0:30–1:00, ~60 từ)
> Our presentation has six parts.
> First, the motivation and the problem.
> Second, our objectives and scope.
> Third, the system architecture and the key design techniques.
> Fourth, how we verified the design.
> Fifth, the implementation results on the Zynq-7000 FPGA.
> And finally, limitations, future work, and our conclusion.

### S3–S4 — Motivation & Problem (1:00–3:00, ~255 từ)
*[Chỉ vào con số 249 MB/s khi đọc đến — đây là con số neo của toàn bài]*

> Edge devices such as smart cameras and drones increasingly need to process images directly on the device.
> Sending raw video to a server adds latency and bandwidth cost.
>
> Let us look at the numbers.
> One Full-HD frame, 1920 by 1080 pixels, with four bytes per pixel, is about eight megabytes.
> At thirty frames per second, this means about **249 megabytes per second** of pixel data — in each direction.
> If the CPU copies this data itself, it has almost no time left for real work.
>
> The standard solution is Direct Memory Access.
> A DMA controller moves data between memory and the processing hardware, while the CPU only configures it and waits for an interrupt.
>
> (CẮT-15') For image processing, a simple one-dimensional DMA is not enough.
> (CẮT-15') Image frames live in memory as rows separated by a fixed stride, so the DMA must understand two-dimensional geometry.
>
> So our problem statement is: design a DMA controller that, first, reads a 2D image frame from DDR memory and streams it to a processing IP — we call this channel MM2S, memory-to-stream.
> Second, it receives the processed stream and writes it back to DDR — this is channel S2MM, stream-to-memory.
> And both channels must run at the same time, so the system forms a continuous read–process–write pipeline.

### S5 — Objectives & Scope (3:00–4:30, ~195 từ)
*[Mục tiêu đọc nhanh theo bullet; đoạn scope nói CHẬM và rõ — đây là câu chặn trước câu hỏi về board]*

> From this problem, we set six measurable objectives.
> One: a dual-channel controller with independent MM2S and S2MM engines.
> Two: native two-dimensional frame addressing with HSIZE, VSIZE, and STRIDE parameters.
> Three: full compliance with the AXI4 four-kilobyte boundary rule.
> Four: a software interface with control and status registers, interrupts, and error reporting.
> Five: functional verification with self-checking simulation.
> And six: implementation on the Zynq-7000 device at one hundred megahertz.
>
> About the scope — we want to be clear from the beginning.
> The design is validated by functional simulation in Vivado xsim, and by post-route static sign-off: timing, utilisation, power, and design-rule analysis.
> Running on a physical board was out of scope for this project due to equipment constraints; we have prepared the IO constraints for it, and we list board bring-up as future work.
>
> (CẮT-15') We also fixed the data width at thirty-two bits and left advanced AXI features, such as out-of-order transactions, out of scope.

### S6 — Related Work & Gap (4:30–6:00, ~190 từ)
*[Chỉ theo từng dòng của bảng so sánh; giọng trung thực, không nói quá]*

> This table compares our design with existing work.
> Chi and Zheng built a four-channel DMA, but on the older AHB bus, with no 2D support.
> Ahmed and colleagues reached very high frequency on AHB, but again one-dimensional only.
> On the commercial side, Xilinx AXI DMA supports streams but only 1D transfers.
> Xilinx Video DMA supports full 2D and circular buffers — but it is a closed IP.
>
> So, to be honest with the committee: the features themselves already exist in commercial cores.
> Our contribution is different.
> We provide an **open, compact, and fully verifiable** implementation: every line of RTL, every testbench, and every result in this thesis can be inspected and reproduced.
> For a fixed edge pipeline, this also removes the descriptor machinery that makes vendor cores larger.
>
> The core itself uses only **[X]** look-up tables — we will show this number in the results section.

### S7–S8 — System Architecture (6:00–8:00, ~255 từ)
*[Cầm bút laser, đi theo LUỒNG DỮ LIỆU trên block diagram, đừng đọc tên module khơi khơi]*

> This is the top-level architecture.
> The controller exposes five AXI interfaces: one AXI4-Lite slave for configuration, two AXI4 masters to the memory, and two AXI4-Stream ports to the processing IP.
>
> Let me follow the data.
> The CPU writes the frame geometry into the CSR block, and sets the run bit.
> The MM2S engine then reads the frame from DDR through its AXI master, pushes the data into a stream FIFO, and the FIFO feeds the processing IP over AXI4-Stream.
> On the way back, the processed stream enters the S2MM FIFO, and the S2MM engine writes it to DDR in AXI bursts.
> Both engines share one address-preparation block that enforces the four-kilobyte rule, which Dat will explain.
> When a frame completes, the engine raises an interrupt through the CSR.
>
> The register map follows the layout of the Xilinx AXI DMA, so driver code feels familiar.
> Each channel has a control register, a status register with write-one-to-clear error flags, and four geometry registers: source or destination address, HSIZE, VSIZE, and STRIDE.
>
> One detail we want to highlight: the hardware rejects zero geometry.
> An engine leaves idle only if both HSIZE and VSIZE are non-zero, so a mis-programmed frame cannot underflow the line counter.
> The remaining rules — alignment and stride ordering — are documented as a software contract in the thesis.

### S9 — 2D Addressing (8:00–9:30, ~185 từ)
*[Chỉ vào hình frame buffer: hàng ảnh nằm cách nhau STRIDE]*

> Now the two-dimensional addressing.
> In memory, an image row starts every STRIDE bytes, but only HSIZE bytes of each row are useful data.
> The address of row *i* is simply the base address plus *i* times STRIDE — equation 2.1 in our thesis.
>
> For example: a region 640 pixels wide inside a frame buffer with a 1024-byte stride.
> The engine transfers 640 bytes, then jumps the address forward by 1024, and repeats for VSIZE rows.
> The processing IP receives a clean, continuous stream — it never sees the gaps.
>
> (CẮT-15') This is exactly what lets software crop a rectangular window from a larger frame with zero CPU copies.
>
> The engine walks this geometry with two nested counters: bytes remaining in the current row, and lines remaining in the frame.
> When both reach zero, the frame is complete, the engine raises the interrupt-on-complete flag, and — if circular mode is enabled — it reloads the geometry and starts the next frame automatically, for continuous video.
>
> *[Câu bắc cầu — nhìn sang Đạt]* To explain how each row becomes legal AXI bursts, I would like to invite Dat.

---

## PHẦN CỦA ĐẠT (S10–S19, ~10 phút 30)

### S10 — 4KB Boundary Splitter (9:30–11:00, ~190 từ)
*[Điểm kỹ thuật đắt giá nhất — nói chậm, dùng ví dụ số trên slide]*

> Thank you, Chi.
> AXI4 has a strict rule: a burst must never cross a four-kilobyte address boundary.
> Our address-preparation block enforces this with what we call a triple clamp.
>
> For every burst, it computes three limits.
> First, the bytes remaining in the current row.
> Second, the bytes to the next four-kilobyte boundary — computed directly from the low twelve address bits.
> Third, the maximum burst size, 256 beats in our default configuration.
> The burst length is the minimum of the three.
>
> Here is a concrete case from the thesis.
> The address ends in hex F-F-0, so only sixteen bytes remain before the boundary.
> Sixteen bytes is four beats — so the engine issues a four-beat burst, reaches the boundary exactly, and the next burst starts clean at the aligned address.
>
> We verified this in a dedicated test case, where the bus-functional model contains a checker that kills the simulation immediately if any burst crosses a boundary.
> The design uses shifts instead of dividers, so this logic is cheap and fast.

### S11 — FIFO & FSMs (11:00–12:00, ~130 từ)
> Between each engine and the stream port sits a FIFO, built from block RAM with a registered output stage — this is what the timing analysis later shows as a clean, fast path.
>
> One sizing rule matters: the FIFO depth, 512 beats, is strictly larger than the maximum burst, 256.
> The S2MM engine only issues a write burst when the FIFO already holds enough beats, so a burst can never starve in the middle — this rule prevents bus deadlock by construction.
>
> Each engine is a compact finite-state machine — six states for read, eight for write.
> (CẮT-15') The write engine also tracks up to four outstanding write responses, so consecutive bursts overlap and the bus stays busy.

### S12–S13 — Verification (12:00–14:30, ~320 từ)
*[Slide ma trận coverage trước, rồi waveform. Khi chiếu waveform: chỉ mũi tên chú thích, đừng kể lể]*

> Now, how do we know the design is correct?
>
> Our verification has two levels.
> At the unit level, four testbenches target the FIFO, the CSR block, and the two engines, one by one.
> At the system level, an integration testbench instantiates the full controller, with a memory model on both AXI masters and a loopback on the stream ports.
>
> All tests are self-checking.
> The testbench computes what memory should contain, reads it back, and compares byte by byte — if any word differs, the simulation fails with a fatal error.
> No result depends on a human reading a waveform.
>
> The bus-functional models are intentionally hostile.
> The write slave randomly stalls its ready signal fifty percent of the time, delays responses, and can inject error codes.
> This stresses the handshake logic far beyond a friendly memory.
>
> We also test the error paths explicitly: decode errors and slave errors on the AXI side, and a length mismatch — L-E-N-E-R-R — when the stream ends earlier than the configured frame.
> And we test the software reset: aborting a transfer mid-frame and confirming the engine returns to idle with the FIFO flushed.
>
> In total, **twenty-seven self-checking test cases — and all twenty-seven pass**.
>
> *[Chuyển sang waveform]* Two examples.
> This waveform shows the four-kilobyte test: you can see the burst stop exactly at the boundary, and the next address start aligned.
> And this one is the full system test: MM2S reads the pattern, it loops through the stream back into S2MM, and the final memory comparison passes for every single word.
>
> (CẮT-15') One honest note: coverage was not measured with formal metrics; we relied on directed tests mapped to a feature matrix — this is listed in our limitations.

### S14–S15 — Implementation Results (14:30–16:30, ~250 từ)
*[Slide timing/DRC trước, slide bảng utilization core-only sau — 3 con số LUT/FF/BRAM phải thuộc lòng]*

> After verification, we synthesised and implemented the design with Vivado on the Zynq-7000, device X-C-7-Z-0-2-0.
>
> Timing: at the one-hundred-megahertz target, the worst negative slack is **plus 0.156 nanoseconds** — timing is met, with a maximum frequency of about 101.6 megahertz.
> The critical path is inside the address-preparation logic, which is expected: it is the arithmetic heart of the design.
> Design-rule check and methodology check both report **zero violations**.
>
> Resources — and this is the number that defines "compact".
> The DMA core alone, synthesised out of context, uses **[X] look-up tables, [X] flip-flops, [X] block-RAM tiles, and zero DSP slices** — about **[X] percent** of this device.
> *[Nếu bị hỏi nguồn: "from the out-of-context utilisation report, we have it in the backup slide"]*
> The routed power report attributes only about fifteen milliwatts of dynamic power to the DMA instance — suitable for a power-constrained edge device.
>
> Finally, we packaged the controller as a Vivado IP with all five interfaces recognised automatically, and validated it inside a block design connected to the Zynq processing system.
> (CẮT-15') Any RTL change goes through the same pipeline: re-run all tests, re-synthesise, re-package.

### S16 — Bandwidth Analysis (16:30–17:30, ~135 từ)
*[Chỉ vào biểu đồ BW vs MAX_BURST]*

> Is this fast enough for our target application?
> We model per-channel bandwidth as burst payload over burst time, including the per-burst overhead measured from our own simulation — **[X]** cycles for the read channel, about three for the write channel.
>
> At 256-beat bursts, the write channel sustains about **395 megabytes per second**; the read channel about **[X]**.
> Full-HD at thirty frames per second needs 249 — so the controller meets its target application, **1080p at thirty frames per second, on each channel**.
> Sixty frames per second or 4K would need a sixty-four-bit data path — that is future work, not a claim.
> These figures assume an ideal memory; real DDR efficiency is why board measurement matters.

### S17 — Limitations (17:30–18:30, ~130 từ)
*[Giọng thẳng thắn, không xin lỗi — đây là slide "tước vũ khí"]*

> We state our limitations openly.
> First, validation is simulation-based; the design has not run on a physical board yet.
> Second, we used directed tests without formal coverage metrics.
> Third, the timing result is a single place-and-route run, not a multi-corner analysis.
> And fourth, the length-error mechanism detects a stream that ends too early, but not one that runs too long; recovery relies on a software reset, which flushes the FIFO between frames.
>
> We believe stating these clearly is better than discovering them in question time.
> *[Dừng 1 nhịp — hội đồng thường gật ở đây]*

### S18 — Future Work & Conclusion (18:30–19:30, ~135 từ)
> For future work: first, board bring-up on the ZedBoard — the constraints are already prepared.
> Second, a sixty-four-bit data path for 1080p60 and 4K.
> Third, an in-band error flag on the stream, and a hardware frame counter for high-rate video.
> And fourth, adopting the Xilinx AXI verification IP and coverage closure.
>
> To conclude: we designed, verified, and implemented a dual-channel, two-dimensional DMA controller on AXI4.
> Twenty-seven out of twenty-seven self-checking tests pass; timing closes at one hundred megahertz with zero design-rule violations; and the core is packaged as a reusable Vivado IP.
> We deliver it as an open, compact, and verifiable alternative for edge image pipelines.

### S19 — Thank you (19:30–20:00, ~40 từ)
> That concludes our presentation.
> Thank you, committee members, and thank you, Dr. Khoa, for your guidance.
> We are ready for your questions.
> *[Cả hai đứng; Chi cầm remote chuyển sang backup slide khi được hỏi]*

---

## PHỤ LỤC A — CÂU ĐỠ KHI VẤN ĐÁP (cả hai học thuộc)

| Tình huống | Câu nói |
|---|---|
| Được hỏi đúng câu có backup | "Thank you — we prepared a slide for exactly this question." *[mở B-slide tương ứng]* |
| Cần thời gian nghĩ | "That is a good question. Let me point to the exact place in our design…" *[mở code/slide, vừa mở vừa nghĩ]* |
| Không biết | "We have not tested that case, so we cannot claim it. Our expectation is …, and we would verify it by adding a test case that …" — **không đoán bừa thành khẳng định** |
| Bị hỏi phần của người kia | Người phụ trách trả lời chính; người kia bổ sung 1 câu. KHÔNG nhìn nhau im lặng |
| Hỏi về câu chữ trong thesis (nghi AI) | Trả lời bằng nội dung kỹ thuật của chính đoạn đó + chỉ vào RTL/waveform tương ứng — chứng minh làm chủ nội dung |

## PHỤ LỤC B — 5 CON SỐ PHẢI THUỘC NHƯ SỐ ĐIỆN THOẠI
1. **249 MB/s** — nhu cầu 1080p@30 BGRA mỗi chiều (1920×1080×4×30).
2. **+0.156 ns / 101.6 MHz** — WNS và fmax.
3. **27/27 PASS** — tổng test case (cập nhật nếu thêm TC zero-geometry → 29/29).
4. **512 > 256** — FIFO_DEPTH > MAX_BURST, lý do chống deadlock.
5. **[X] LUT / [X] FF / [X] BRAM / 0 DSP** — core-only (điền từ K1, thuộc cả 4 số).

## PHỤ LỤC C — CHECKLIST TRƯỚC KHI TẬP
- [ ] Điền hết **[X]** (K1: utilization core-only; K2: C_ov và BW MM2S) — script chưa hoàn chỉnh khi còn [X]
- [ ] Nếu thêm TC zero-geometry: đổi "twenty-seven" → "twenty-nine" ở S12 và Phụ lục B
- [ ] Hỏi GVHD ngôn ngữ bảo vệ; nếu tiếng Việt → yêu cầu bản dịch script
- [ ] Tập đọc to từng phần, bấm giờ: Chi ≤ 9'30, Đạt ≤ 10'30; lố ở đâu cắt câu (CẮT-15') ở đó trước
- [ ] Mỗi người đọc trơn phần mình 3 lần, sau đó tập KHÔNG nhìn script, chỉ nhìn slide
