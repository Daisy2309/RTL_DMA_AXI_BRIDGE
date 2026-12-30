# MOCK DEFENSE — HỎI ĐÁP CHI TIẾT (Giám khảo + Phản biện)

**Mục đích:** tài liệu luyện tập, KHÔNG phải kịch bản để đọc trên sân khấu. Đọc để hiểu ý, tự trả lời lại bằng lời của mình.
**Hai vai giả định:**
- 🎓 **GIÁM KHẢO (GK)** — chủ tịch/ủy viên hội đồng: hỏi tổng quan, học thuật, động lực, đóng góp, tính rõ ràng. Giọng điềm tĩnh, đôi khi cho cơ hội "chữa cháy".
- 🔎 **PHẢN BIỆN (PB)** — ủy viên phản biện: hỏi sâu kỹ thuật, đối chiếu số liệu, xoáy vào mâu thuẫn, không nhân nhượng. Có truy vấn tiếp (pushback) nếu câu trả lời chưa chặt.

**Nguồn xác minh** cho mọi câu trả lời: RTL thật (`sources_1/new/*.v`), `THESIS_FINAL_DMA_REVISED.docx`, `NHAN_XET_PHAN_BIEN_THESIS_DMA.md`, `BAO_CAO_CHINH_SUA_THESIS.md`. Chỗ đánh dấu **[X]** là số liệu nhóm phải tự điền từ Vivado/xsim (K1/K2) — câu trả lời mẫu bên dưới KHÔNG bịa số, chỉ đưa khung câu trả lời.

**Cách dùng:** đọc từng vòng, tự che phần trả lời, tập nói lại trong ≤ 60 giây trước khi xem đáp án mẫu. Với các chủ đề có "vòng truy vấn tiếp", tập phản xạ không chỉ trả lời câu đầu mà còn chịu được 2–3 lượt xoáy liên tiếp.

---

## PHẦN A — ĐỘNG LỰC, MỤC TIÊU, PHẠM VI

### Q1 🎓 GK — "Tại sao lại làm DMA controller, trong khi Xilinx đã có sẵn AXI DMA và AXI VDMA miễn phí trong Vivado?"

**Trả lời:** Đúng là hai IP đó đã tồn tại và có đầy đủ tính năng — VDMA thậm chí đã có 2D và circular buffer. Nhưng chúng là **closed-source**: người dùng không thấy RTL bên trong, không thể tùy biến, không kiểm tra được cách chúng xử lý lỗi hay ranh giới 4KB. Đóng góp của chúng em không phải là tính năng mới, mà là một bản **mở, nhỏ gọn, và có thể kiểm chứng từng dòng** — mọi RTL, mọi testbench, mọi kết quả trong luận văn đều có thể mở ra đọc và chạy lại. Với một pipeline ảnh cố định ở biên, việc bỏ đi cơ chế scatter-gather descriptor phức tạp của vendor core cũng giúp thiết kế nhỏ hơn đáng kể — con số cụ thể là **[X] LUT** so với việc VDMA không công bố số cố định vì phụ thuộc cấu hình.

*[Vòng truy vấn tiếp]*
**PB xoáy:** "'Nhỏ gọn' là so với cái gì? Anh/chị có số nào của VDMA để so sánh không?"
**Trả lời:** Không — và luận văn nói rõ điều này ở Table 4.13: chúng em **cố tình không lập bảng so sánh tài nguyên định lượng**, vì tài nguyên của IP Xilinx phụ thuộc cấu hình và Vivado sinh ra theo instance, không phải con số cố định được công bố. Điều duy nhất chúng em khẳng định được là một **cận trên tuyệt đối**: toàn hệ thống validation — gồm PS7, interconnect, hai BRAM controller, và DMA — chỉ chiếm 7546 LUT và 8050 flip-flop trên một thiết bị xc7z020. Nếu muốn so sánh công bằng, bước tiếp theo đúng đắn là instantiate cả hai IP trong cùng cấu hình và so post-route utilisation — chúng em ghi đây là hướng mở rộng, không tự nhận đã làm.

---

### Q2 🎓 GK — "Tiêu đề đề tài nói 'Edge Image Processing System' nhưng phần 'hệ thống xử lý ảnh' của các em thực chất chỉ là loopback nối MM2S vào S2MM. Vậy tiêu đề có hứa quá lời không?"

**Trả lời:** Đây là một nhận xét công bằng. Trong phạm vi luận văn, chúng em tập trung vào bản thân bộ điều khiển DMA — thành phần hạ tầng cho phép một IP xử lý ảnh (ví dụ bộ lọc, bộ chuyển đổi màu) kết nối vào pipeline mà không cần CPU can thiệp copy dữ liệu. Bài kiểm tra tích hợp dùng loopback vì mục tiêu là **xác nhận tính đúng đắn của đường dữ liệu DMA end-to-end với so khớp bộ nhớ chính xác từng byte**, không phải minh họa một thuật toán xử lý ảnh cụ thể. Chúng em đồng ý rằng tên đề tài nên được hiểu là "hạ tầng DMA phục vụ hệ thống xử lý ảnh tại biên", và nếu được góp ý lại tiêu đề chúng em sẽ làm rõ điều này — ví dụ đổi thành "for edge image-processing pipelines" để tránh gây hiểu nhầm rằng có một thuật toán xử lý ảnh hoàn chỉnh đi kèm.

---

### Q3 🎓 GK — "Đây là nghiên cứu (research) hay chỉ là một dự án kỹ thuật (engineering project)? Câu hỏi nghiên cứu (research question) của các em là gì?"

**Trả lời:** Thành thật mà nói, đây gần với một **engineering project** hơn: chúng em tái hiện một tập con tính năng của AXI VDMA bằng thiết kế mở, không tạo ra tri thức khoa học mới theo nghĩa có giả thuyết và kiểm định giả thuyết. Từ "research" trong một số chỗ của luận văn — ví dụ tên mục "Research Methodology" — dùng chưa chính xác; quy trình thực chất là một **flow thiết kế và kiểm chứng số**: RTL design → verification → synthesis → packaging → analytical evaluation. Nếu phải phát biểu lại thành câu hỏi kỹ thuật thay vì câu hỏi nghiên cứu, nó sẽ là: "Có thể xây dựng một DMA controller 2D, tuân thủ AXI4, mở hoàn toàn, kiểm chứng được bằng bộ test tự động, mà vẫn đạt timing 100MHz trên FPGA cỡ nhỏ hay không?" — và luận văn trả lời có, với bằng chứng cụ thể.

---

### Q4 🎓 GK — "Phạm vi luận văn dừng ở simulation, chưa chạy board thật. Vậy các em có thực sự tin thiết kế này chạy được trên phần cứng không?"

**Trả lời:** Có, với mức độ tin cậy có điều kiện. Ba lớp bằng chứng ủng hộ điều đó: (1) chức năng được xác nhận bằng 27 test case tự kiểm tra, bao gồm cả integration test so khớp bộ nhớ byte-by-byte; (2) thiết kế đã qua **post-route static sign-off** đầy đủ — timing đóng ở +0.156ns, DRC và methodology check đều 0 vi phạm, nghĩa là netlist đã định tuyến thật trên silicon xc7z020, không phải mô phỏng RTL trừu tượng; (3) constraint IO cho ZedBoard đã được chuẩn bị sẵn. Điều chúng em **chưa** kiểm chứng được là hành vi thời gian thực với DDR controller thật — độ trễ, refresh, tranh chấp interconnect — những yếu tố không xuất hiện trong mô hình bus-functional lý tưởng của testbench. Đây chính là lý do board bring-up là mục future work đầu tiên, không phải việc "có thể làm sau cũng được".

---

## PHẦN B — KIẾN TRÚC & CƠ CHẾ ĐỊNH ĐỊA CHỈ

### Q5 🔎 PB — "Giải thích cơ chế 2D addressing: nếu STRIDE nhỏ hơn HSIZE thì chuyện gì xảy ra?"

**Trả lời:** Về mặt toán học, `line_addr[i] = base_addr + i × STRIDE`. Nếu STRIDE < HSIZE, các hàng ảnh sẽ **chồng lấn lên nhau** trong bộ nhớ — hàng sau ghi đè lên phần cuối của hàng trước. RTL hiện tại **không kiểm tra ràng buộc này bằng phần cứng**; nó được coi là hợp đồng phần mềm (software contract), ghi rõ trong mục "Programming constraints" mới bổ sung: STRIDE phải ≥ HSIZE. Vi phạm ràng buộc này tạo ra hình học truyền không xác định nhưng **không treo bus AXI** — vì mỗi burst vẫn là một giao dịch AXI hợp lệ, chỉ là địa chỉ đích sai theo ý đồ người dùng.

*[Vòng truy vấn tiếp]*
**PB xoáy:** "Vậy tại sao không thêm 1 dòng RTL để chặn nó luôn cho chắc?"
**Trả lời:** Có thể thêm, và đó là cải tiến hợp lý — ví dụ tín hiệu `cfg_ok` gộp cả điều kiện `cfg_stride >= cfg_hsize` giống cách chúng em đã làm với HSIZE/VSIZE khác 0. Chúng em chưa làm vì hai lý do: thời gian còn lại của đợt sửa ưu tiên các lỗi Critical trong văn bản trước, và việc thêm hàng rào phần cứng cho *mọi* ràng buộc cấu hình sẽ cần thêm test case tương ứng để không tự tạo ra "tính năng chưa kiểm chứng" — chúng em liệt kê đây là hạng mục cải tiến gần nhất, không né tránh.

---

### Q6 🔎 PB — "Nếu phần mềm ghi VSIZE = 0 rồi bật RS = 1, engine chuyển bao nhiêu dòng?"

**Trả lời:** Không dòng nào — engine không rời trạng thái IDLE. Trong `mm2s_engine.v` dòng 210–212, điều kiện rời IDLE là `run && !run_d && (cfg_hsize != 16'h0) && (cfg_vsize != 16'h0)`. Nếu VSIZE bằng 0, điều kiện này sai, engine đứng yên ở ST_IDLE vô thời hạn cho đến khi phần mềm ghi lại một VSIZE hợp lệ. Logic tương tự có ở `s2mm_engine.v` dòng 235. Đây chính là hàng rào chặn trước hiện tượng underflow mà lẽ ra sẽ xảy ra nếu code nạp thẳng `lines_rem <= cfg_vsize - 1` mà không kiểm tra trước — 0 trừ 1 sẽ wrap thành 65535 dưới kiểu unsigned 16-bit, engine sẽ tưởng còn 65535 dòng phải xử lý.

*[Vòng truy vấn tiếp]*
**PB xoáy:** "Vậy sao trong luận văn không thấy nhắc gì đến việc này? Tôi đọc không thấy."
**Trả lời:** Đúng — đây là một thiếu sót thực sự của bản thảo cũ, không phải của RTL. Guard này đã tồn tại trong code từ trước, nhưng luận văn chưa hề mô tả nó bằng văn bản, và cũng chưa có test case xác nhận riêng cho trường hợp zero-geometry. Ở bản sửa gần nhất, chúng em đã thêm mục "Programming constraints" mô tả đúng cơ chế này. Việc còn thiếu — và chúng em thừa nhận thẳng — là **chưa có test case tự động** cho kịch bản VSIZE=0/HSIZE=0; hiện tại bằng chứng chỉ là đọc code, chưa có bằng chứng mô phỏng. Đây là việc bổ sung ưu tiên cao tiếp theo.

---

### Q7 🔎 PB — "HSIZE không chia hết cho 4 byte, ví dụ 2559, thì beat cuối của dòng xử lý ra sao? WSTRB có được điều khiển không?"

**Trả lời:** RTL hiện tại giả định HSIZE luôn là bội số của 4 byte, vì kích thước beat cố định là 32-bit (4 byte) và không có logic byte-enable một phần cho beat cuối. Nếu HSIZE = 2559, phần dư 3 byte cuối cùng sẽ không được xử lý đúng — hoặc bị cắt, hoặc đọc/ghi thừa 1 byte tùy cách bộ đếm byte-remaining được làm tròn. Đây là một **giới hạn thực sự chưa được kiểm chứng**, không phải một trường hợp đã xử lý tốt. Ràng buộc "HSIZE phải là bội số 4" hiện được ghi vào Programming constraints như một hợp đồng phần mềm, tương tự STRIDE. Chúng em không có test case cho trường hợp lệch này, và sẽ không giả vờ là có.

---

### Q8 🔎 PB — "Mục 3.2.7.1 tôi thấy công thức `slv_reg_wren = aw_received ∧ w_received ∧ (bvalid ∨ bready)` — nếu master giữ bready=0 trong khi bvalid=0 thì sao? Logic này có vẻ vô lý."

**Trả lời:** Đây là lỗi hiển thị công thức khi export sang PDF, không phải lỗi RTL. Bản gốc trong Google Docs có dấu gạch phủ định (overline) trên `bvalid`, nhưng gạch đó bị mất khi xuất PDF — nên hội đồng đọc thành `bvalid` thay vì `!bvalid`. RTL thật, ở `dmac_csr.v` dòng 270, là:
```verilog
assign slv_reg_wren = aw_received && w_received && (!s_axi_bvalid || s_axi_bready);
```
Trả lời trực tiếp câu hỏi: nếu `bready=0` và `bvalid=0`, thì `!bvalid = 1`, biểu thức đúng, write mới **vẫn được chấp nhận bình thường** — không có gì vô lý cả, vì không có response nào đang chờ được xác nhận. Điều kiện này chỉ chặn write mới khi có một B-response **đang treo chưa được xác nhận** (`bvalid=1` và `bready=0` cùng lúc), để tránh ghi đè lên response chưa gửi đi. Bản thesis đã sửa lại công thức này bằng ký hiệu code thay vì equation editor để tránh lặp lại lỗi hiển thị.

---

### Q9 🔎 PB — "Mục 3.2.7.2 nói arready là xung 1 chu kỳ, nhưng mục 4.3.8 lại nói arready là combinational. Cái nào đúng?"

**Trả lời:** §3.2.7.2 đúng. `s_axi_arready` là **thanh ghi, xung 1 chu kỳ** — bằng chứng ở `dmac_csr.v` dòng 441–448: nó được gán trong khối `always @(posedge clk or negedge rst_n)`, chỉ bật lên 1 khi `s_axi_arvalid && !s_axi_arready`, rồi tự tắt ngay chu kỳ sau. Mô tả "combinational" ở §4.3.8 là của một phiên bản RTL cũ, đã lỗi thời — chúng em đã viết lại đoạn đó cho khớp với RTL thật, đồng thời sửa luôn phần giải thích lý do bug testbench: race xảy ra không phải vì arready là tổ hợp, mà vì driving `arvalid` đúng cạnh lên mà CSR lấy mẫu, tạo ra race điều kiện giữa hai sự kiện cùng thời điểm trong simulator — nên fix là dời sang cạnh xuống (`@(negedge clk)`), giữ arvalid ổn định nửa chu kỳ trước khi CSR lấy mẫu.

---

## PHẦN C — 4KB BOUNDARY, FIFO, FSM (điểm mạnh — luyện để trình bày tự tin)

### Q10 🎓 GK — "Hãy giải thích cơ chế triple-clamp cho ranh giới 4KB, và tại sao nó cần thiết."

**Trả lời:** AXI4 quy định một burst INCR không được vượt qua ranh giới trang 4KB — đây là ràng buộc bắt buộc của chuẩn, không phải lựa chọn thiết kế. Module `addr_prep_4kb` tính độ dài burst bằng cách lấy **giá trị nhỏ nhất của ba ràng buộc đồng thời**: (1) số byte còn lại của hàng ảnh hiện tại, (2) số byte còn lại đến ranh giới 4KB kế tiếp — tính trực tiếp từ 12 bit thấp của địa chỉ, (3) MAX_BURST tối đa (256 beat mặc định). Ví dụ cụ thể trong Table 3.17: địa chỉ kết thúc bằng 0xFF0 chỉ còn 16 byte đến ranh giới → burst 4 beat, dừng đúng tại biên, burst kế tiếp bắt đầu sạch tại địa chỉ đã căn chỉnh. Cơ chế được kiểm chứng bằng một test case riêng có checker `$fatal` trong bus-functional model — nếu bất kỳ burst nào vượt biên, mô phỏng dừng ngay lập tức, không chờ đến cuối test mới báo lỗi.

---

### Q11 🔎 PB — "Tại sao FIFO_DEPTH phải lớn hơn MAX_BURST? Nếu không thì sao?"

**Trả lời:** Ràng buộc `FIFO_DEPTH (512) > MAX_BURST (256)` là điều kiện **chống deadlock cấu trúc**, không phải tối ưu hiệu năng. Engine S2MM chỉ phát lệnh AW khi FIFO đã có đủ `required_beats` để phục vụ trọn burst. Nếu FIFO_DEPTH nhỏ hơn hoặc bằng MAX_BURST, có thể xảy ra tình huống: engine đã cam kết một burst dài X beat, nhưng FIFO không bao giờ tích lũy đủ X beat vì trần dung lượng thấp hơn — burst sẽ **treo vĩnh viễn giữa chừng**, vì AXI không cho phép rút ngắn burst đã công bố AWLEN. Với FIFO_DEPTH=512 > MAX_BURST=256, luôn có đủ headroom để một burst đầy 256-beat được phục vụ trọn vẹn ngay cả khi FIFO đang được đổ đầy đồng thời.

---

### Q12 🔎 PB — "Giải thích tại sao WLAST được tính combinational thay vì phụ thuộc WREADY."

**Trả lời:** Theo đặc tả AXI4, WLAST là một **thuộc tính của chính beat dữ liệu cuối cùng** trong burst — nó phải hợp lệ đồng thời với WVALID ngay tại beat đó, và giữ ổn định cho đến khi beat được WREADY chấp nhận. Vì WLAST mô tả *vị trí của beat trong burst*, chứ không phải *phản hồi từ slave*, nó không thể và không nên phụ thuộc vào WREADY. RTL tính WLAST tổ hợp từ bộ đếm `burst_beats_left`: `wlast = write_burst_active && (burst_beats_left == 1) && wvalid`. Nhờ vậy, bất kể chu kỳ nào slave chấp nhận beat cuối, cờ WLAST đã sẵn sàng đi kèm — đúng với quan hệ VALID/payload theo chuẩn, không phải một giải pháp "né deadlock" như mô tả cũ trong bản nháp từng viết nhầm.

---

### Q13 🎓 GK — "27 test case có thực sự bao phủ 'mọi sub-module một cách độc lập' như Abstract từng viết không?"

**Trả lời:** Không hoàn toàn, và chúng em đã sửa lại claim đó. 27 test case gồm 4 unit testbench (FIFO, CSR, MM2S engine, S2MM engine) và 1 integration testbench toàn hệ thống. Hai khối `addr_prep_4kb` và `dmac_pulse_cdc` **không có testbench riêng của chúng** — chúng chỉ được kiểm gián tiếp: `addr_prep_4kb` qua test case TC6 của MM2S (test 4KB boundary), và `dmac_pulse_cdc` qua testbench của CSR (vì CDC nằm trong đường truyền stat_* pulse). Câu văn hiện tại đã viết lại chính xác việc này thay vì nói "covering every sub-module independently" — một tuyên bố quá lời so với bằng chứng thực tế trong Table 4.2.

---

## PHẦN D — KẾT QUẢ TRIỂN KHAI & BĂNG THÔNG (cần số [X])

### Q14 🔎 PB — "DMA core của các em chiếm bao nhiêu LUT/FF/BRAM? Table 4.10 tôi thấy chỉ có số của cả hệ thống validation."

**Trả lời:** *(⚠️ câu trả lời chỉ hoàn chỉnh sau khi chạy K1)* Table 4.10 đúng là số của toàn hệ thống `design_bram` — bao gồm PS7, SmartConnect, hai BRAM controller, và DMA — 7546 LUT, 8050 flip-flop. Con số đó **không phải** con số của riêng DMA core. Chúng em đã bổ sung một bảng riêng, tổng hợp từ synthesis out-of-context của chỉ 5 file RTL thuộc `axi_dmac_top`: **[X] LUT, [X] flip-flop, [X] RAMB36, 0 DSP** — khoảng **[X] phần trăm** của thiết bị xc7z020. Đây là con số đủ điều kiện để bảo vệ chữ "compact" trong phần đóng góp.

*(Nếu K1 chưa chạy, KHÔNG được ứng biến số — trả lời trung thực: "Chúng em đã chuẩn bị lệnh synthesis out-of-context cho việc này, nhưng tại thời điểm bảo vệ [nếu thực sự chưa chạy] chưa có số cuối cùng; đây là hạng mục ưu tiên cao nhất trước ngày bảo vệ.")*

---

### Q15 🔎 PB — "Con số 395 MB/s có tính đến độ trễ đọc DDR thật không? MM2S chỉ có 1 outstanding AR theo Table 3.14."

**Trả lời:** Mô hình hiện tại tính overhead ba chu kỳ chấp nhận AW cho kênh **ghi** (S2MM). Với kênh **đọc** (MM2S), vì chỉ phát 1 AR outstanding tại một thời điểm, mỗi burst phải chịu **trọn vẹn độ trễ đọc** trước khi burst kế tiếp có thể bắt đầu — độ trễ này đo được từ chính waveform mô phỏng của nhóm là **[X] chu kỳ** (t_AR + t_lat + FSM overhead), không phải giả định. Với N=256 beat, throughput đọc thực tế là khoảng **[X] MB/s** — thấp hơn 395 MB/s của kênh ghi. Mô hình mới đưa cả hai con số riêng biệt cho hai kênh thay vì dùng chung một công thức, và nói rõ giả định: đây là mô hình với memory slave lý tưởng; hiệu suất DDR controller thật trên cổng HP của Zynq (độ trễ hàng chục cycle, refresh, tranh chấp interconnect) sẽ làm giảm con số này — đó là lý do đo đạc trên board thật nằm trong future work.

---

### Q16 🎓 GK — "Kết quả timing/DRC nói gì về chất lượng thiết kế?"

**Trả lời:** Sau place-and-route trên xc7z020clg484-1 ở mục tiêu 100MHz, thiết kế đạt **WNS = +0.156 ns**, tương đương fmax khoảng 101.6MHz — nghĩa là toàn bộ đường tín hiệu đều đáp ứng yêu cầu thời gian, không có slack âm ở bất kỳ đâu. Critical path nằm trong logic `addr_prep_4kb` — điều này hợp lý vì đó là khối tính toán số học nhiều nhất trong thiết kế (phép trừ 13-bit, so sánh ba điều kiện đồng thời). Design Rule Check và Methodology Check đều báo **0 vi phạm** — bao gồm cả quy tắc REQP-1839 về reset bất đồng bộ trên control pin của BRAM, được xử lý bằng chiến lược sync-reset riêng cho cone điều khiển BRAM (địa chỉ, write-enable, read-enable) trong khi phần còn lại của thiết kế dùng async-reset chuẩn.

---

## PHẦN E — XỬ LÝ LỖI, CDC, GIỚI HẠN (điểm yếu — luyện kỹ nhất)

### Q17 🔎 PB — "S2MM đứng ở ST_WAIT_FIFO nếu upstream ngừng gửi giữa frame, không có TLAST. Cơ chế phát hiện/thoát bằng phần cứng ở đâu?"

**Trả lời:** Không có. Đây là một giới hạn thực sự, không phải điểm đã xử lý. Nếu upstream IP ngừng gửi vĩnh viễn giữa khung hình mà không phát TLAST, engine S2MM sẽ đứng ở ST_WAIT_FIFO **vô thời hạn** — không có watchdog timer phần cứng để tự thoát. Cơ chế duy nhất hiện có là phần mềm: CPU phải tự nhận ra tình huống này qua việc **không thấy ngắt IOC** trong một khoảng thời gian kỳ vọng, rồi chủ động phát `sw_reset` để đưa engine về idle và flush FIFO. Đây là một hạn chế được liệt kê minh bạch trong mục Limitations — một watchdog timer phần cứng với timeout có thể cấu hình là hướng cải tiến hợp lý cho phiên bản sau.

---

### Q18 🔎 PB — "LENERR không phát hiện được stream dài hơn kỳ vọng. Dữ liệu thừa nằm lại FIFO sẽ ảnh hưởng frame kế tiếp thế nào?"

**Trả lời:** Đúng, theo Table 3.13, cơ chế LENERR hiện tại chỉ phát hiện trường hợp stream **kết thúc sớm hơn** kỳ vọng (TLAST đến trước khi đủ số beat); nó **không phát hiện được** trường hợp stream dài hơn kỳ vọng. Nếu điều đó xảy ra, các beat thừa sẽ nằm lại trong FIFO sau khi frame hiện tại kết thúc, và — nếu không được xử lý — sẽ bị đọc nhầm thành dữ liệu của frame kế tiếp, làm lệch toàn bộ khung hình sau đó. Cơ chế khắc phục hiện có là ở mức phần mềm: khi phát hiện LENERR (cho trường hợp ngắn), hoặc nghi ngờ có lỗi hình học, phần mềm phải phát `sw_reset` trên kênh S2MM trước khi bắt đầu frame kế tiếp — lệnh này flush FIFO và đưa engine về idle, đã được xác nhận trong test case TC5. Chúng em đã bổ sung câu này rõ ràng vào luận văn thay vì để người đọc tự suy luận.

---

### Q19 🔎 PB — "MM2S gặp DECERR vẫn tiếp tục stream dữ liệu rác xuống IP xử lý ảnh. Vì sao không có in-band error marker?"

**Trả lời:** Đúng như vậy — khi gặp DECERR trên kênh đọc, engine **không dừng lại**, nó tiếp tục stream dữ liệu đã nhận được (kể cả nếu đó là dữ liệu rác từ một địa chỉ không hợp lệ) xuống IP xử lý ảnh phía sau, đồng thời set cờ trạng thái `stat_decerr`. Không có cờ lỗi in-band nào gắn trên chính luồng AXI4-Stream — ví dụ qua tín hiệu TUSER — để báo cho IP xử lý ảnh biết beat này không đáng tin. Hệ quả: **frame nhận được sau lỗi đọc là không đáng tin cậy**, và trách nhiệm loại bỏ nó thuộc về phần mềm khi nhận được ngắt lỗi — không phải phần cứng downstream tự phát hiện được. Việc thêm cờ TUSER để đánh dấu beat lỗi ngay trên luồng là một cải tiến rõ ràng, được liệt kê trong future work.

---

### Q20 🔎 PB — "7 bộ toggle-synchronizer 3 tầng đang chạy trong khi clk_dma = clk. Có ích gì trong cấu hình giao nộp?"

**Trả lời:** Trong cấu hình giao nộp hiện tại, đúng là **không có ích lợi thực tế** — vì `clk_dma` được nối trực tiếp vào `clk` (thiết kế single-clock), hạ tầng CDC toggle-sync 3 tầng cùng ASYNC_REG chỉ thêm độ trễ khoảng 3 chu kỳ cho mỗi pulse `stat_*` mà không giải quyết vấn đề gì thực sự — vì không có ranh giới clock domain nào để vượt qua. Lý do hạ tầng này vẫn tồn tại là để thiết kế **sẵn sàng cho biến thể dual-clock** trong tương lai, nơi engine chạy ở clock riêng biệt với AXI-Lite interface. Điều quan trọng cần thừa nhận: cơ chế toggle-sync này **chỉ giải quyết được tín hiệu dạng pulse** (stat_ioc, stat_decerr, v.v.), không giải quyết được tín hiệu dạng mức hoặc bus nhiều bit như `cfg_hsize/vsize/stride` hay `run` — nếu thực sự tách clock trong tương lai, các tín hiệu đó cần một cơ chế CDC khác (ví dụ 2-flop synchronizer cho từng bit kèm handshake, hoặc FIFO CDC cho toàn bộ bus cấu hình), chưa được thiết kế trong phạm vi luận văn này.

---

### Q21 🔎 PB — "FIFO có một 'known corner' off-by-one tại exact-full nhưng lại kết luận là 'harmless' khi chưa root-cause. Với người làm verification, đây có phải bug tiềm ẩn không?"

**Trả lời:** Ý kiến đó hợp lý và chúng em đã sửa cách diễn đạt. Corner xảy ra khi TC2/TC3 đổ FIFO đến **đúng** DEPTH mà không có drain đồng thời, rồi mới rút ra — số lượng rút được lệch 1 so với `fifo_occupancy` báo cáo. Nghi vấn chính là tương tác giữa thanh ghi output FWFT (giữ 1 beat ngoài mảng BRAM) và bộ đếm occupancy tại đúng biên full. Chúng em **chưa root-cause được nguyên nhân gốc**, và bản sửa mới không còn gọi nó là "harmless" nữa — thay vào đó ghi rõ: điều kiện kích hoạt corner này (đổ đầy chính xác DEPTH, zero drain đồng thời) **không bao giờ xảy ra trong hai engine thật**, vì kênh W hoặc stream master luôn drain đồng thời, và ràng buộc FIFO_DEPTH > MAX_BURST đảm bảo luôn còn headroom. Đường dữ liệu FIFO được xác nhận đúng độc lập bởi 3 testbench khác có kiểm tra dữ liệu end-to-end. Nhưng chúng em đồng ý: một bug chưa hiểu nguyên nhân vẫn là rủi ro tiềm ẩn nếu điều kiện kích hoạt bị phá vỡ ở một cấu hình khác trong tương lai — đây được ghi là giới hạn kiểm chứng, không phải kết luận đã đóng.

---

### Q22 🔎 PB — "BFM tự viết thì ai xác nhận BFM đúng chuẩn AXI? Sao không dùng Xilinx AXI Protocol Checker hay AXI VIP có sẵn?"

**Trả lời:** Đây là một giới hạn thật của phương pháp luận, không có gì để bào chữa. Các bus-functional model trong testbench — memory slave, write slave với random stall và error injection — đều do nhóm tự viết dựa trên hiểu biết về đặc tả AXI4, và **không có công cụ độc lập nào xác nhận** rằng chính các BFM đó tuân thủ chuẩn tuyệt đối. Chúng em không dùng Xilinx AXI Protocol Checker hay AXI VIP vì giới hạn thời gian của đồ án và độ phức tạp tích hợp IP đó vào testbench hiện có. Điều chúng em **có** làm để giảm rủi ro: BFM cố tình "khó tính" — random stall 50%, delay response, error injection có chủ đích — để bộ điều khiển phải chứng minh nó xử lý đúng trong điều kiện bất lợi, không chỉ điều kiện lý tưởng. Nhưng đây vẫn là **directed test dựa trên BFM tự viết**, không có coverage metrics hình thức (code/functional/toggle coverage), không constrained-random. Áp dụng AXI VIP và đo coverage closure là hướng cải tiến ưu tiên cao được liệt kê trong future work.

---

## PHẦN F — SO SÁNH, ĐÓNG GÓP, TÀI LIỆU THAM KHẢO

### Q23 🎓 GK — "Đóng góp thực sự của luận văn này là gì, nói một câu?"

**Trả lời:** Một bộ điều khiển DMA hai kênh, tuân thủ AXI4 đầy đủ (bao gồm ràng buộc 4KB), hỗ trợ định địa chỉ khung ảnh hai chiều gốc — không phải add-on — được thiết kế mở hoàn toàn bằng Verilog, kiểm chứng bằng 27 kịch bản mô phỏng tự động có so khớp bộ nhớ chính xác, và đã đóng gói thành IP Vivado sẵn sàng tích hợp, với timing đóng sạch trên FPGA thật. Nói ngắn gọn: **một thay thế mở, nhỏ gọn, và kiểm chứng được cho lớp IP DMA hướng video của Xilinx** — không phải tính năng mới, mà là tính minh bạch và khả năng tùy biến mà IP đóng không cung cấp được.

---

### Q24 🔎 PB — "So với chính hai bài báo các em trích dẫn — Chi & Zheng, Ahmed và cộng sự — kết quả của các em thế nào?"

**Trả lời:** *(⚠️ cần điền số [X] từ chính paper trước khi trả lời đầy đủ)* Về mặt tính năng, thiết kế của chúng em vượt trội hơn cả hai: Chi & Zheng làm DMA 4 kênh trên bus AHB nhưng không có 2D; Ahmed và cộng sự đạt tần số rất cao — 478MHz với chỉ 167 LUT trên Virtex-5 — nhưng cũng chỉ 1D trên AHB/APB bridge. Thiết kế của chúng em nhắm vào AXI4 hiện đại hơn, có 2D addressing gốc, có AXI4-Stream, có ràng buộc 4KB — những thứ không bài nào trong hai bài đó xử lý. Về mặt con số thuần túy như tần số hay diện tích, chúng em **chưa đặt cạnh nhau được một cách công bằng** vì công nghệ FPGA khác nhau (Virtex-5 65nm so với Zynq-7000 28nm) khiến so sánh trực tiếp Hz hay LUT dễ gây hiểu nhầm — bảng so sánh trong luận văn tập trung vào tính năng thay vì con số tuyệt đối vì lý do đó.

---

### Q25 🎓 GK — "Tôi thấy trong danh mục tham khảo có tài liệu không được trích dẫn ở đâu trong thân bài, và có hai cặp tài liệu trùng nhau. Việc này ảnh hưởng gì đến chất lượng luận văn?"

**Trả lời:** Đây là lỗi biên tập cần sửa, chúng em thừa nhận thẳng. Có 2 cặp tài liệu bị liệt kê trùng (cùng một công trình xuất hiện 2 lần với số khác nhau), và một số tài liệu trong danh mục 20 mục chỉ khoảng một nửa được trích dẫn thực sự trong văn bản — phần còn lại là "độn" danh mục, không phục vụ lập luận cụ thể nào. Chúng em đã dọn lại: khử trùng, và với mỗi tài liệu còn giữ, đảm bảo nó được trích dẫn ít nhất một lần trong thân bài — thường bằng cách đưa vào bảng so sánh related work mở rộng. Tài liệu nào không phục vụ mục đích rõ ràng đã được loại khỏi danh mục thay vì giữ lại cho "đủ số lượng".

---

## PHẦN G — TÍNH HỌC THUẬT & VĂN PHONG (câu hỏi nhạy cảm — trả lời điềm tĩnh, không phòng thủ)

### Q26 🎓 GK — "Một số đoạn trong luận văn có văn phong rất mượt, cấu trúc rất đều — ví dụ đoạn mở đầu Chương 1, hay đoạn tổng hợp cuối phần Related Work. Các em có dùng công cụ AI để viết những đoạn này không?"

**Trả lời:** Chúng em có sử dụng công cụ AI hỗ trợ trong quá trình soạn thảo — chủ yếu để kiểm tra ngữ pháp, cải thiện cách diễn đạt tiếng Anh, và đôi khi giúp diễn giải lại các ghi chú kỹ thuật thô của nhóm thành văn xuôi mạch lạc hơn. Nhưng chúng em muốn khẳng định rõ: **toàn bộ kiến trúc, mã RTL, testbench, thí nghiệm, và số liệu là do nhóm tự thực hiện, tự kiểm chứng, và tự chịu trách nhiệm** — không có phần nào trong đó do AI tạo ra. Nếu hội đồng muốn kiểm tra mức độ làm chủ nội dung, chúng em sẵn sàng giải thích chi tiết bất kỳ đoạn nào, kể cả những đoạn có văn phong mượt nhất, bằng chính hiểu biết kỹ thuật của mình — ví dụ giải thích lại chính xác vì sao WLAST phải combinational, hay vì sao FIFO_DEPTH phải lớn hơn MAX_BURST, mà không cần nhìn tài liệu.

*[Vòng truy vấn tiếp — đây là câu hỏi hội đồng CÓ THỂ dùng để kiểm tra thật]*
**PB xoáy (kiểm tra thật):** "Được, vậy giải thích lại cho tôi — không nhìn slide — tại sao 'FIFO_DEPTH phải lớn hơn MAX_BURST' lại là điều kiện chống deadlock, chứ không phải chỉ là tối ưu hiệu năng?"
**Trả lời (phải tự nói được, không học vẹt):** *[Xem lại Q11 ở trên — đây chính xác là phép thử "làm chủ nội dung". Nếu trả lời trôi chảy câu này mà không cần nhìn giấy, câu hỏi AI-generated coi như đã được trả lời bằng hành động, không chỉ bằng lời hứa.]*

---

### Q27 🎓 GK — "Luận văn từng có một câu kết luận nói đạt được 1080p@60fps, nhưng bảng kết quả ngay phía trên lại ghi 'Fail' cho đúng workload đó. Giải thích mâu thuẫn này thế nào?"

**Trả lời:** Đó là một lỗi soạn thảo thực sự — một câu kết luận sai vị trí, viết trong lúc chỉnh sửa và không được đối chiếu lại với chính bảng số liệu ngay phía trên nó. Chúng em đã rà lại toàn bộ và xóa câu đó, thay bằng kết luận đúng và nhất quán với Table 4.12: thiết kế đáp ứng băng thông thời gian thực cho **1080p tại 30 khung hình/giây trên mỗi kênh** — đây là mục tiêu thực sự đạt được, có bằng chứng. Workload 1080p@60fps hoặc 4K UHD vượt quá trần băng thông của cấu hình 32-bit/100MHz hiện tại; đạt được chúng đòi hỏi datapath rộng hơn (ví dụ 64-bit) hoặc tần số cao hơn — đây là future work, được nói rõ như vậy, không còn nhập nhằng với kết quả đã đạt.

---

## PHẦN H — TỔNG KẾT: ĐIỂM MẠNH NÊN NHẤN & ĐIỂM YẾU CẦN CHUẨN BỊ

### 🟢 5 điểm mạnh nên chủ động nhấn mạnh khi trình bày (không đợi bị hỏi)
1. **Triple-clamp 4KB boundary** với ví dụ số kiểm chứng được (Table 3.17) — chi tiết kỹ thuật "thật" nhất, khó ngụy tạo.
2. **27/27 test case tự kiểm tra**, có BFM cố tình khó tính (random stall, error injection) — phương pháp luận verification nghiêm túc hơn mặt bằng đồ án tốt nghiệp thông thường.
3. **Timing sạch tuyệt đối:** WNS +0.156ns, DRC/methodology 0 vi phạm trên FPGA thật — không phải ước lượng.
4. **Zero-geometry guard đã có sẵn trong RTL** (`mm2s_engine.v:210-212`) — bằng chứng thiết kế đã nghĩ đến corner case, dù văn bản từng quên nhắc.
5. **Tự nhận giới hạn một cách chủ động** (mục 5.1) — hội đồng đánh giá cao sự trung thực học thuật hơn là che giấu.

### 🔴 5 điểm yếu cần chuẩn bị kỹ nhất (khả năng bị hỏi cao nhất)
1. **Số liệu utilization core-only [X]** — nếu chưa có số khi bảo vệ, đây là lỗ hổng lớn nhất, không thể lấp bằng lời nói.
2. **Chưa chạy board thật** — trả lời nhất quán: đã chuẩn bị constraint, chưa chạy vì [lý do thật], liệt kê là future work đầu tiên — không né tránh câu hỏi "có board hay không".
3. **Không có coverage metrics hình thức** — thừa nhận thẳng, không cố biện minh bằng "chúng em nghĩ đã đủ".
4. **LENERR không bắt được stream dài + không watchdog phần cứng** — trả lời bằng cơ chế phần mềm (sw_reset flush) đã có, không giả vờ đã giải quyết hoàn toàn.
5. **Off-by-one FIFO exact-full chưa root-cause** — nói rõ điều kiện kích hoạt không xảy ra trong thực tế sử dụng, nhưng không gọi là "harmless".

### 📋 Nguyên tắc trả lời chung khi bị dồn vào thế khó
- **Không đoán số.** Nếu không có số thật, nói "chúng em chưa đo được con số này, đây là hướng bổ sung ưu tiên" — tuyệt đối không ước lượng thành khẳng định.
- **Thừa nhận trước, giải thích sau.** Câu mở đầu kiểu "Đúng, đây là một giới hạn thật" luôn tốt hơn cố gắng bao biện ngay lập tức.
- **Luôn có một layer "chúng em đã nghĩ đến, nhưng chưa làm vì..."** thay vì "chúng em không nghĩ đến điều đó" — vì phần lớn các câu hỏi khó ở trên đã CÓ sẵn một phần trả lời trong RTL, chỉ là văn bản luận văn chưa viết ra.
