# AXI DMA Bridge — Phân tích chi tiết từng module

Tài liệu này đi sâu vào cơ chế hoạt động, lý do thiết kế, và các điểm rủi ro của
6 module trong `DMA_MM_S_BRIGDE.srcs/sources_1/new`.

Cấu hình mặc định dùng xuyên suốt tài liệu:
`ADDR_WIDTH=32`, `DATA_WIDTH=32` (⇒ `BYTES_PER_BEAT=4`), `MAX_BURST=256`,
`FIFO_DEPTH=512`, `FIFO_ADDR_WIDTH=9`, `MAX_OUTSTANDING=4`.

---

## 0. Bức tranh tổng thể

Đây là một DMA hai chiều kiểu **AXI VDMA rút gọn**: phần mềm mô tả một "frame" 2D
bằng ba tham số — `HSIZE` (byte/dòng), `VSIZE` (số dòng), `STRIDE` (khoảng cách
byte giữa hai dòng liên tiếp trong bộ nhớ) — và phần cứng tự động quét toàn bộ
frame.

```
                    AXI4-Lite (32-bit, CPU/PS)
                              │
                     ┌────────▼─────────┐
                     │     dmac_csr     │──────► irq
                     │  (14 registers)  │
                     └───┬──────────┬───┘
              cfg_* ─────┘          └───── cfg_*
              stat_* ────┐          ┌───── stat_*
                    ┌────▼────┐  ┌──▼──────┐
       AXI4 Read ◄──┤  mm2s   │  │  s2mm   ├──► AXI4 Write
       (DDR)        │ engine  │  │ engine  │    (DDR)
                    └────┬────┘  └────▲────┘
                         │            │
              AXIS out ◄─┘            └─◄ AXIS in
```

Mỗi engine chứa hai instance con:

| Sub-module | Vai trò |
|---|---|
| `addr_prep_4kb` | Chia một dòng thành các burst hợp lệ (≤4KB boundary, ≤MAX_BURST) |
| `axi_stream_fifo` | Đệm dữ liệu, tách nhịp giữa bus AXI-Full và AXI-Stream |

**Mô hình dữ liệu.** Một frame gồm `VSIZE` dòng. Dòng thứ *i* bắt đầu tại
`SA + i*STRIDE` và dài `HSIZE` byte. Nếu `STRIDE == HSIZE` thì frame là một khối
liên tục; nếu `STRIDE > HSIZE` thì có khoảng trống giữa các dòng (đúng nghĩa
"stride" của ảnh trong framebuffer).

**Phân cấp lặp.** Có ba vòng lặp lồng nhau trong mỗi engine:

```
for each line (VSIZE lần)          ← ST_UPDATE_LINE
    for each burst in line          ← ST_CHECK_LINE → ST_PREP_ADDR
        for each beat in burst      ← ST_READ_DATA / ST_WRITE_DATA
```

---

## 1. `addr_prep_4kb.v` — Bộ tính burst

Module nhỏ nhất (102 dòng) nhưng là nơi quyết định tính **đúng chuẩn AXI** của
toàn hệ thống. Nhiệm vụ: cho một địa chỉ bắt đầu và số byte còn lại của dòng,
trả về mô tả burst hợp lệ lớn nhất có thể.

### 1.1 Ba ràng buộc phải thỏa đồng thời

AXI4 quy định một burst **không được vượt qua biên 4KB**. Lý do là kiến trúc:
biên 4KB là đơn vị page của MMU, và một burst vượt biên có thể rơi vào hai slave
khác nhau sau khi qua interconnect — interconnect không có cách nào tách nó ra.
Ngoài ra `AxLEN` chỉ 8 bit nên tối đa 256 beat.

Code cài đặt bằng clamp ba tầng:

```verilog
// Tầng 1 — khoảng cách tới biên 4KB kế tiếp
wire [12:0] bytes_to_boundary = 13'h1000 - i_addr[11:0];

// Tầng 2 — không vượt quá số byte còn lại của dòng
if (i_bytes_rem < {3'b0, bytes_to_boundary})
    burst_bytes = i_bytes_rem;
else
    burst_bytes = {3'b0, bytes_to_boundary};

// Tầng 3 — không vượt quá MAX_BURST beat
if (burst_bytes > max_burst_bytes)
    burst_bytes = max_burst_bytes;
```

**Tại sao `bytes_to_boundary` phải 13 bit.** Khi `i_addr[11:0] == 0` (địa chỉ
thẳng biên 4KB), kết quả là `0x1000 = 4096`, cần 13 bit. Nếu khai 12 bit thì
`0x1000` bị cắt còn `0x000` — burst dài 0 byte, engine treo. Comment trong code
ghi rõ "SỬA LỖI" ở đúng dòng này, tức đây là bug đã từng xảy ra.

### 1.2 Loại bỏ toán tử chia và nhân

Hai chỗ được viết lại thành phép dịch bit:

```verilog
localparam SHIFT_AMT = $clog2(BYTES_PER_BEAT);   // = 2 khi DATA_WIDTH=32

wire [15:0] max_burst_bytes = MAX_BURST << SHIFT_AMT;          // thay cho *
wire [15:0] beats = (burst_bytes + BYTES_PER_BEAT - 1) >> SHIFT_AMT;  // thay cho /
```

Vì `BYTES_PER_BEAT` luôn là lũy thừa 2, hai cách tương đương về mặt toán học
nhưng khác hẳn về phần cứng: `/` sẽ suy ra một khối chia tổ hợp dài hàng chục
level logic, phá timing; `>>` là nối dây thuần (zero-cost).

Biểu thức `(x + N - 1) >> log2(N)` là idiom **ceiling division** — làm tròn lên.
Điều này quan trọng và cũng là nguồn của một rủi ro, xem §1.5.

### 1.3 `ARSIZE` tự suy

```verilog
localparam [2:0] BURST_SIZE_VAL = SHIFT_AMT;
```

AXI mã hóa `AxSIZE` là log2 của số byte mỗi beat: 0=1B, 1=2B, 2=4B, 3=8B…
Vì `SHIFT_AMT` đã chính là log2 đó, gán trực tiếp là đúng. Ưu điểm: đổi
`DATA_WIDTH` sang 64 thì `AWSIZE/ARSIZE` tự thành `3'b011`, không phải sửa tay.

### 1.4 Guard `beats == 0` và trường hợp `beats == 256`

```verilog
o_burst_len <= (beats == 16'h0) ? 8'h00 : beats[7:0] - 1'b1;
```

`AxLEN` mã hóa **số beat trừ 1**. Hai biên cần kiểm tra:

- **`beats == 0`** (xảy ra khi `i_bytes_rem == 0`): nếu không guard,
  `8'h00 - 1 = 8'hFF` ⇒ burst 256 beat rác, ghi đè bộ nhớ ngoài vùng cho phép.
  Guard clamp về 1 beat. Comment gọi đây là "defense-in-depth" — tuyến phòng thủ
  chính nằm ở guard `cfg_hsize != 0` trong FSM của engine.

- **`beats == 256`** (burst tối đa): `beats` là 16 bit nên `16'h0100`, **không**
  bằng `16'h0`, nên đi nhánh else: `beats[7:0] = 8'h00`, `8'h00 - 1 = 8'hFF`
  ⇒ `AxLEN = 255` ⇒ 256 beat. **Đúng.** Việc so sánh `beats == 16'h0` trên đủ
  16 bit (chứ không phải `beats[7:0] == 0`) chính là điều làm hai trường hợp này
  phân biệt được với nhau. Đây là chi tiết tinh tế, dễ hỏng nếu ai đó "dọn dẹp"
  code thành so sánh 8 bit.

### 1.5 ⚠ Rủi ro: `HSIZE` không chia hết cho `BYTES_PER_BEAT`

Do `beats` làm tròn lên, nếu `HSIZE = 5` (với `BYTES_PER_BEAT = 4`):

- `burst_bytes = 5` → `beats = (5+3)>>2 = 2` → burst 2 beat = **8 byte**.
- MM2S: đọc thừa 3 byte, đẩy **2 beat** (8 byte) ra stream thay vì 5 byte.
- S2MM: **ghi 8 byte vào DDR** trong khi chỉ được phép ghi 5 → hỏng 3 byte kế tiếp.

Bộ đếm `line_bytes_rem` vẫn về 0 đúng (có nhánh clamp `else line_bytes_rem <= 0`),
nên FSM không treo — lỗi diễn ra âm thầm.

Cách khắc phục đúng là dùng `WSTRB` một phần cho beat cuối. Hiện tại không làm
được vì `s_axis_tkeep` bị nối cứng `{BYTES_PER_BEAT{1'b1}}` ở cả hai engine
(xem §2.6). **Kết luận thực dụng: luôn đặt `HSIZE` là bội số của
`DATA_WIDTH/8`.** Nên ghi ràng buộc này vào datasheet và, nếu có thể, thêm
kiểm tra trong CSR trả `SLVERR` khi `HSIZE[1:0] != 0`.

### 1.6 ⚠ Rủi ro: địa chỉ không thẳng hàng

Module không kiểm tra `i_addr[SHIFT_AMT-1:0]`. Nếu `SA` lẻ, AXI coi beat đầu là
truy cập không thẳng hàng, nhưng engine vẫn cộng `cur_addr += BYTES_PER_BEAT`
đều đặn — mô hình địa chỉ của engine và của slave lệch nhau. Nên yêu cầu `SA` và
`STRIDE` thẳng hàng theo `DATA_WIDTH/8`.

### 1.7 Timing

Pipeline đúng **1 chu kỳ**: `o_valid` là bản đăng ký của `i_valid`; dữ liệu ra
được latch cùng lúc. Toàn bộ logic clamp là tổ hợp nằm *trước* thanh ghi, nên
đường tổ hợp dài nhất là chuỗi so sánh 16-bit + mux — ngắn, không phải critical
path.

---

## 2. `axi_stream_fifo.v` — FIFO dùng chung

FIFO đồng bộ, suy ra BRAM, dùng ở cả hai engine nhưng với vai trò ngược nhau:

- **MM2S**: ghi từ kênh R của AXI, đọc ra AXI-Stream. FIFO hấp thụ jitter của DDR.
- **S2MM**: ghi từ AXI-Stream, đọc ra kênh W. FIFO **tích lũy đủ một burst**
  trước khi engine dám phát `AWVALID` (xem §5.3).

### 2.1 Đóng gói sideband

Toàn bộ tín hiệu phụ được ghép thành một "slot" duy nhất để lưu chung một mảng:

```verilog
localparam DEST_OFFSET  = 0;
localparam ID_OFFSET    = DEST_OFFSET + DEST_WIDTH;    // 1
localparam USER_OFFSET  = ID_OFFSET   + ID_WIDTH;      // 2
localparam TLAST_OFFSET = USER_OFFSET + USER_WIDTH;    // 3
localparam TKEEP_OFFSET = TLAST_OFFSET + 1;            // 4
localparam TDATA_OFFSET = TKEEP_OFFSET + KEEP_WIDTH;   // 8
localparam SLOT_WIDTH   = 32+4+1+1+1+1 = 40 bit
```

Cách viết offset cộng dồn khiến việc đổi `USER_WIDTH`/`ID_WIDTH` tự động lan tỏa,
không phải tính lại chỉ số bằng tay. Truy cập dùng cú pháp `+:` (indexed
part-select) của Verilog-2001 — bắt buộc, vì `[TDATA_OFFSET+DATA_WIDTH-1 :
TDATA_OFFSET]` với offset là biến sẽ không hợp lệ.

### 2.2 Con trỏ N+1 bit

```verilog
reg [ADDR_WIDTH:0] wr_ptr, rd_ptr;   // 10 bit cho DEPTH=512
```

Bit dư (MSB) là **bit wrap**. Nó cho phép phân biệt hai trạng thái mà nếu chỉ
dùng 9 bit sẽ trông giống hệt nhau:

- `wr_ptr == rd_ptr` hoàn toàn ⇒ **rỗng**
- lower bits bằng nhau nhưng MSB khác ⇒ **đầy**

```verilog
wire fifo_full_w = (wr_ptr_next[ADDR_WIDTH] != rd_ptr[ADDR_WIDTH]) &&
                   (wr_ptr_next[ADDR_WIDTH-1:0] == rd_ptr[ADDR_WIDTH-1:0]);
```

Đây là kỹ thuật chuẩn, tránh phải nuôi một bộ đếm occupancy riêng (vốn dễ sai khi
đọc/ghi đồng thời).

### 2.3 Tầng pipeline bù latency BRAM

BRAM đồng bộ có **1 chu kỳ latency đọc**: ra lệnh đọc ở chu kỳ N thì dữ liệu có ở
N+1. FIFO xử lý bằng một thanh ghi output tường minh:

```verilog
wire bram_ready  = !bram_out_valid || (m_axis_tready && bram_out_valid);
wire ram_read_en = (!fifo_mem_empty_w) && bram_ready;
```

Đọc chỗ này: **nạp beat kế tiếp từ BRAM khi tầng output đang trống, hoặc khi nó
sắp được lấy đi trong chu kỳ này.** Đó chính xác là điều kiện để không mất dữ
liệu và không bỏ lỡ nhịp.

```verilog
if (ram_read_en) begin
    bram_out_valid <= 1'b1;
    rd_ptr         <= rd_ptr_next;
end else if (m_axis_tready && m_axis_tvalid) begin
    bram_out_valid <= 1'b0;      // rỗng và vừa bị lấy mất → hạ valid
end
```

**Kiểm chứng throughput đầy đủ:** với `bram_out_valid=1` và `tready=1` liên tục,
`bram_ready=1` mọi chu kỳ ⇒ `ram_read_en=1` mọi chu kỳ ⇒ đạt **1 beat/chu kỳ**,
không có bong bóng. Đây là điều mà cách cài đặt ngây thơ (chờ output rỗng hẳn mới
đọc) sẽ tụt xuống 1 beat/2 chu kỳ.

**Độ trễ ghi→đọc:** ghi ở chu kỳ N (`wr_ptr` cập nhật cuối N) → N+1 thấy không
rỗng, phát `ram_read_en` → cuối N+1 `bram_out_reg` có dữ liệu → `tvalid` ở N+2.
Tổng **2 chu kỳ**.

### 2.4 Occupancy tính cả tầng pipeline

```verilog
wire [ADDR_WIDTH:0] fifo_occupancy_w = (wr_ptr - rd_ptr) + bram_out_valid;
```

Chi tiết `+ bram_out_valid` rất quan trọng: beat nằm ở tầng output đã bị `rd_ptr`
tính là "đã đọc" khỏi mảng, nhưng nó **vẫn còn trong FIFO** dưới góc nhìn người
dùng. Nếu bỏ số hạng này, S2MM sẽ thiếu đúng 1 beat khi kiểm tra
`fifo_occupancy >= required_beats`, dẫn tới burst bị đói giữa chừng — vi phạm
giả định "đã có đủ dữ liệu" của §5.3.

Hệ quả phụ: sức chứa thực tế là `DEPTH + 1 = 513` beat, trong khi
`fifo_full = fifo_occupancy_w[ADDR_WIDTH]` chỉ bật ở 512. Sai lệch 1 slot theo
hướng an toàn (báo đầy sớm hơn thực tế).

### 2.5 Reset đồng bộ — quyết định có chủ ý

Toàn bộ phần con trỏ dùng `always @(posedge clk)` **không** có `negedge rst_n`,
trái với quy ước async của `dmac_csr`. Comment trong file giải thích đầy đủ:

> `wr_ptr`/`rd_ptr`/`bram_out_valid` lái thẳng chân địa chỉ (ADDR*) và enable
> (ENARDEN) của RAMB36. Nếu reset bất đồng bộ, các chân điều khiển BRAM có thể
> glitch khi `rst_n` nhả → hỏng nội dung, và STA không kiểm được
> (**DRC REQP-1839**).

REQP-1839 là DRC của Vivado cấm nguồn async-reset lái chân điều khiển block RAM.
Vì `rst_n` đến từ `proc_sys_reset` (đã đồng bộ với `clk` và giữ nhiều chu kỳ),
reset đồng bộ cho hành vi tương đương mà hợp lệ về mặt DRC.

Cùng lý do đó, khối ghi mảng **cố ý không gate bằng `flush`**:

```verilog
always @(posedge clk) begin
    if (write_en) mem[wr_ptr[ADDR_WIDTH-1:0]] <= wdata_slot;
    if (ram_read_en) bram_out_reg <= mem[rd_ptr[ADDR_WIDTH-1:0]];
end
```

`flush` bắt nguồn từ `*_cr_reset_r` (async-reset trong CSR); đưa nó vào đây sẽ
khiến một reg async-reset lái chân `WEBWE` — lại vi phạm REQP-1839. An toàn vì
`flush` đã đưa cả hai con trỏ về 0 ở khối trên, nên byte lỡ ghi trong lúc flush
là don't-care (FIFO rỗng ngay sau đó).

Đây là ví dụ tốt cho báo cáo: **một quyết định RTL bị chi phối bởi ràng buộc của
công nghệ đích, không phải bởi lý thuyết thuần túy.**

### 2.6 Kiểm tra tham số lúc elaboration

```verilog
generate
    if (DEPTH != (1 << ADDR_WIDTH))
        FATAL_ADDR_WIDTH_must_equal_log2_of_DEPTH invalid_param_check();
endgenerate
```

Thủ thuật hay: Verilog-2001 không có `$fatal` lúc elaboration, nên cố tình
instantiate một module **không tồn tại**. Nếu tham số sai, trình biên dịch báo
"module not found" kèm đúng cái tên đã mô tả lỗi. Rẻ và hiệu quả.

### 2.7 ⚠ Đường tổ hợp xuyên FIFO

```verilog
wire fifo_full_active_w = fifo_full_w && !ram_read_en;
assign s_axis_tready    = !fifo_full_active_w;
```

Khi FIFO đầy, `m_axis_tready` truyền tổ hợp qua `bram_ready → ram_read_en →
fifo_full_active_w → s_axis_tready`. Comment trong code thừa nhận: *"AXI isolation
broken only at capacity"*.

Đánh giá: hợp lý — cho phép ghi và đọc đồng thời ở trạng thái đầy, giữ throughput.
Nhưng cần biết khi phân tích timing: ở tần số cao, đường `tready` này có thể trở
thành critical path, nhất là nếu phía upstream cũng có logic tổ hợp trên `tready`.
Nếu gặp vấn đề timing, giải pháp là chấp nhận mất 1 chu kỳ ở biên đầy bằng cách
đặt `s_axis_tready = !fifo_full_w`.

### 2.8 ⚠ `sticky_underflow` là cờ giả

```verilog
if (m_axis_tready && !m_axis_tvalid) sticky_underflow <= 1'b1;
```

Trong AXI-Stream, "consumer sẵn sàng mà producer chưa có dữ liệu" là trạng thái
**hoàn toàn bình thường**, không phải lỗi. Cờ này sẽ bật gần như ngay lập tức
trong mọi lần chạy. Không gây hại (nó không được nối ở top level), nhưng đừng
dùng để chẩn đoán. `sticky_overflow` (`tvalid && !tready`) cũng tương tự — đó chỉ
là backpressure bình thường, không phải mất dữ liệu.

### 2.9 Cổng không nối

Ở instance MM2S, các cổng `fifo_full`, `fifo_empty`, `fifo_almost_*`,
`packet_count`, `sticky_*`, `fifo_occupancy` **không được liệt kê** trong danh
sách nối tên. Verilog cho phép, và synthesis sẽ cắt bỏ logic tương ứng. Chỉ S2MM
dùng `fifo_occupancy`.

---

## 3. `dmac_csr.v` — Register bank AXI4-Lite

549 dòng, module lớn nhất. Chứa hai module: `dmac_csr` và helper `dmac_pulse_cdc`.

### 3.1 Bản đồ thanh ghi

| Offset | Tên | Kiểu |
|---|---|---|
| 0x00 | `MM2S_DMACR` | RW |
| 0x04 | `MM2S_DMASR` | RO + W1C |
| 0x08 | `MM2S_SA` | RW (khóa khi chạy) |
| 0x0C | `MM2S_HSIZE` | RW (khóa khi chạy) |
| 0x10 | `MM2S_VSIZE` | RW (khóa khi chạy) |
| 0x14 | `MM2S_STRIDE` | RW (khóa khi chạy) |
| 0x30–0x44 | `S2MM_*` | như trên |
| 0xF8 | `DMAC_CAP` | RO |
| 0xFC | `DMAC_VER` | RO — `0x2026_0100` |

**Bit layout `DMACR`:** `[0]`=RS (run/stop), `[1]`=CIRCULAR, `[2]`=RESET
(self-clearing), `[12]`=IOC_IRQ_EN, `[14]`=ERR_IRQ_EN.

**Bit layout `DMASR`:** `[0]`=HALTED, `[1]`=IDLE, `[12]`=IOC_IRQ,
`[14]`=DECERR, `[15]`=SLVERR, `[16]`=LENERR (chỉ S2MM).

Bố cục này bám sát AXI VDMA của Xilinx, nên driver quen thuộc dễ port sang.
Đã kiểm chứng: mọi biểu thức nối bit trong khối read mux đều đủ đúng 32 bit và
vị trí bit khớp với khối write.

**`DMAC_CAP` = `{16'h0, CAP_ADDR_WIDTH, 4'h1, 4'h1}`** — cho phép driver đọc
runtime để biết IP được tổng hợp với `ADDR_WIDTH` bao nhiêu, thay vì hard-code.
Thực hành tốt cho IP tái sử dụng.

### 3.2 Write FSM: AW và W tách rời

Đây là điểm mạnh nhất của module. Nhiều thiết kế non tay giả định AW đến trước
hoặc cùng lúc với W — sai, vì AXI4-Lite quy định hai kênh **độc lập hoàn toàn**
và master có quyền gửi W trước AW.

Giải pháp: hai khối `always` riêng, mỗi khối latch kênh của mình vào cờ + thanh
ghi tạm:

```verilog
// Kênh AW
if (s_axi_awvalid && !aw_received) begin
    s_axi_awready <= 1'b1;
    aw_received   <= 1'b1;
    aw_addr_lat   <= s_axi_awaddr[11:0];
end else if (slv_reg_wren) begin
    aw_received   <= 1'b0;    // chỉ hạ cờ khi giao dịch đã thực sự hoàn tất
    s_axi_awready <= 1'b0;
end else
    s_axi_awready <= 1'b0;    // awready là xung 1 chu kỳ
```

Giao dịch chỉ chạy khi hội đủ ba điều kiện:

```verilog
assign slv_reg_wren = aw_received && w_received && (!s_axi_bvalid || s_axi_bready);
```

Vế thứ ba xử lý **backpressure kênh B**: nếu master chưa nhận response cũ
(`bvalid=1, bready=0`), không được bắt đầu giao dịch mới — nếu không, response
thứ hai sẽ đè lên response thứ nhất. Comment "FIXED" ở cả hai khối cho thấy đây
là bug đã được sửa: phiên bản trước hạ cờ quá sớm và mất giao dịch.

### 3.3 Khóa cấu hình theo trạng thái phần cứng

```verilog
A_MM2S_SA, A_MM2S_HSIZE, A_MM2S_VSIZE, A_MM2S_STRIDE:
    write_resp_mux = (mm2s_halted) ? 2'b00 : 2'b10;   // OKAY : SLVERR
```

và lệnh ghi chỉ được thực thi khi `write_resp_mux == OKAY`.

**Vì sao dùng `mm2s_halted` (tín hiệu thật từ engine) chứ không dùng bit RS?**
Vì tồn tại một khoảng thời gian sau khi CPU ghi `RS=0` mà engine **vẫn đang chạy
nốt** burst/frame hiện tại. Nếu khóa theo RS, CPU sẽ được phép ghi `HSIZE` mới
ngay lập tức, trong khi engine đang dùng giá trị cũ → cấu hình đổi giữa chừng
frame, dữ liệu hỏng. Dùng `halted` đóng chặt cửa sổ race này. Đây là thiết kế
đúng và đáng nêu trong báo cáo.

Ngoài ra, địa chỉ không tồn tại → `DECERR` (write) hoặc `DECERR` + `0xDEADBEEF`
(read). Trả lỗi thay vì im lặng bỏ qua giúp driver phát hiện sai sót sớm.

### 3.4 Sticky W1C và xử lý race set-vs-clear

Các bit trạng thái là **sticky**: được set bởi xung một chu kỳ từ engine, giữ
mức cho tới khi CPU xóa bằng cách ghi 1 (write-1-to-clear).

Vấn đề kinh điển: nếu CPU ghi xóa **đúng chu kỳ** mà engine phát xung set, mất
sự kiện → interrupt biến mất, phần mềm treo chờ mãi. Code xử lý tường minh:

```verilog
// Ưu tiên cao nhất: set từ phần cứng, đặt trước case ghi
if (mm2s_ioc_set_clk) mm2s_sr_ioc_irq <= 1'b1;
...
// Trong case ghi DMASR:
if (w_data_lat[12] && !mm2s_ioc_set_clk) mm2s_sr_ioc_irq <= 1'b0;
```

Hai lớp bảo vệ: (a) điều kiện `&& !*_set_clk` chặn lệnh xóa khi có set đồng thời;
(b) ngay cả khi lọt, lệnh set nằm **trước** trong cùng khối `always` nên gán sau
sẽ thắng — nhưng ở đây lệnh xóa nằm sau, nên điều kiện (a) mới là thứ thực sự
giữ đúng. Quy tắc: **set thắng clear**. Đúng hướng — thà báo interrupt thừa còn
hơn mất.

### 3.5 `dmac_pulse_cdc` — toggle synchronizer

```verilog
always @(posedge clk_in or negedge rst_n)
    if (!rst_n) toggle_in <= 1'b0;
    else if (pulse_in) toggle_in <= ~toggle_in;

(* ASYNC_REG = "TRUE" *) reg [2:0] toggle_out_sync;
always @(posedge clk_out or negedge rst_n)
    toggle_out_sync <= {toggle_out_sync[1:0], toggle_in};

assign pulse_out = toggle_out_sync[2] ^ toggle_out_sync[1];
```

Cơ chế: xung ở domain nguồn → **lật mức** một flip-flop (biến sự kiện thoáng qua
thành mức bền vững) → 3 tầng FF ở domain đích → XOR hai tầng cuối phát hiện cạnh
→ tái tạo xung.

Vì sao không đồng bộ trực tiếp `pulse_in`? Một xung 1 chu kỳ ở domain nhanh có
thể **hoàn toàn biến mất** giữa hai cạnh clock của domain chậm. Mức thì không mất.

Thuộc tính `ASYNC_REG="TRUE"` chỉ thị Vivado đặt các FF này cạnh nhau trên cùng
slice, tối đa hóa MTBF metastability và cấm retiming/optimization qua chúng.

**Giới hạn:** hai xung liên tiếp cách nhau ngắn hơn ~2 chu kỳ của `clk_out` sẽ
lật `toggle_in` hai lần và bị đích nhìn thành **không có xung nào**. Với các sự
kiện thưa (hoàn tất frame, lỗi bus) thì an toàn. Nếu sau này có sự kiện tần suất
cao, cần thêm cơ chế ack/handshake.

**Trong thiết kế hiện tại `clk_dma == clk`** (top nối `.clk_dma(clk)`), nên 7
instance CDC này chỉ là độ trễ 3 chu kỳ thuần túy. Chúng tồn tại như hạ tầng sẵn
sàng cho phương án tách clock trong tương lai — hợp lý về mặt kiến trúc, nhưng
nên nêu rõ trong báo cáo rằng **đường CDC chưa được kiểm chứng thực sự** vì chưa
từng chạy ở hai clock khác nhau.

### 3.6 ⚠ Bug thật: kênh đọc có thể nuốt một giao dịch

Đây là phát hiện đáng chú ý nhất trong toàn bộ rà soát.

```verilog
// Khối AR — chấp nhận địa chỉ vô điều kiện, KHÔNG nhìn rvalid
if (s_axi_arvalid && !s_axi_arready) begin
    s_axi_arready <= 1'b1;
    araddr_reg    <= s_axi_araddr[11:0];
end else
    s_axi_arready <= 1'b0;

// Khối R — chỉ tạo dữ liệu khi rvalid đang rảnh
if (s_axi_arready && s_axi_arvalid && !s_axi_rvalid) begin
    s_axi_rvalid <= 1'b1;
    ...
end else if (s_axi_rvalid && s_axi_rready)
    s_axi_rvalid <= 1'b0;
```

Kịch bản hỏng:

| Chu kỳ | Sự kiện |
|---|---|
| N | `rvalid=1` từ lần đọc trước, master chưa `rready`. Master phát `arvalid` cho lần đọc kế. |
| N | `arready=0` ⇒ khối AR set `arready<=1`, latch địa chỉ. |
| N+1 | `arready=1 && arvalid=1` ⇒ **AR handshake xảy ra**, master coi địa chỉ đã được nhận. |
| N+1 | Nhưng khối R thấy `rvalid` vẫn 1 ⇒ điều kiện `!s_axi_rvalid` sai ⇒ **không tạo R beat nào**. |
| N+2 | `arready<=0`. Master đã hạ `arvalid`. Địa chỉ đã mất. |

Kết quả: một giao dịch đọc được chấp nhận nhưng **không bao giờ có response** →
master treo vĩnh viễn chờ `RVALID`.

Điều kiện kích hoạt: đọc liên tiếp với `RREADY` bị trễ. Với CPU đơn giản đọc
tuần tự (`rready` luôn 1) thì không gặp; nhưng một master có pipeline hoặc
interconnect có backpressure sẽ gặp.

**Cách sửa** — chặn `arready` khi kênh R đang bận:

```verilog
if (s_axi_arvalid && !s_axi_arready && !s_axi_rvalid) begin
```

Một dòng. Nên sửa trước khi nghiệm thu.

### 3.7 Bất đối xứng reset

`dmac_csr` dùng **async reset** (`negedge rst_n`) ở mọi khối, còn ba module
datapath dùng **sync reset**. Không phải bất nhất do sơ suất: CSR không lái chân
BRAM nào nên không vướng REQP-1839, và async reset cho phép thanh ghi về giá trị
an toàn ngay cả khi clock chưa chạy. Nên ghi rõ lý do này trong báo cáo để tránh
bị hỏi vặn ở buổi bảo vệ.

---

## 4. `mm2s_engine.v` — Memory → Stream

### 4.1 FSM 6 trạng thái

```
        ┌──────────────────────────────────────────┐
        │                                          │
   ┌────▼───┐  run↑   ┌───────────┐ prep  ┌────────┴──┐
   │  IDLE  ├────────►│ PREP_ADDR ├──────►│ISSUE_ADDR │
   └────▲───┘         └─────▲─────┘ valid └─────┬─────┘
        │                   │                   │ AR handshake
        │             ┌─────┴──────┐            │
        │             │ CHECK_LINE │◄───────────┤
        │             └─────┬──────┘  RLAST ┌───▼──────┐
        │                   │ bytes==0      │READ_DATA │
        │             ┌─────▼──────┐        └──────────┘
        └─────────────┤UPDATE_LINE │
        lines==0 &&   └─────┬──────┘
        !circular           │ lines>0 → PREP_ADDR
```

- **`ST_IDLE`** — chờ **cạnh lên** của `run`, kèm kiểm tra geometry.
- **`ST_PREP_ADDR`** — giữ `prep_in_valid`, chờ `prep_valid`.
- **`ST_ISSUE_ADDR`** — phát `ARVALID`, giữ tới khi `ARREADY`.
- **`ST_READ_DATA`** — nhận beat, đẩy vào FIFO, giảm bộ đếm; thoát khi `RLAST`.
- **`ST_CHECK_LINE`** — còn byte trong dòng? quay lại `PREP_ADDR` : sang `UPDATE_LINE`.
- **`ST_UPDATE_LINE`** — cộng `STRIDE`, nạp lại `HSIZE`; hết dòng thì `IOC` + về IDLE
  hoặc tự khởi động lại nếu circular.

### 4.2 Khởi động theo cạnh, không theo mức

```verilog
if (run && !run_d && (cfg_hsize != 16'h0) && (cfg_vsize != 16'h0))
```

Điều kiện xuất hiện **hai lần**: trong `next_state` (tổ hợp) và trong datapath
(tuần tự). Bắt buộc phải khớp nhau — nếu lệch, FSM chuyển trạng thái mà bộ đếm
không được nạp (hoặc ngược lại).

Ý nghĩa: **một lần assert `run` = đúng một frame.** Giữ `run=1` không tạo frame
thứ hai; muốn chạy liên tục phải bật `CIRCULAR`. Đây là ngữ nghĩa rõ ràng, nhưng
khác Xilinx VDMA (nơi RS là mức) — cần ghi vào tài liệu driver.

Guard geometry chặn hai lỗi: `cfg_vsize == 0` sẽ khiến `cfg_vsize - 1` tràn ngược
thành `0xFFFF` (65535 dòng!), và `cfg_hsize == 0` sẽ đẩy `beats=0` vào
`addr_prep_4kb`.

### 4.3 Đường ghi FIFO tổ hợp — "C2 fix"

Đây là sửa lỗi quan trọng nhất của module, và comment trong code mô tả rất rõ:

```verilog
assign fifo_wr_valid = (state == ST_READ_DATA) && m_axi_rvalid;
assign fifo_wr_data  = m_axi_rdata;
assign m_axi_rready  = (state == ST_READ_DATA) && fifo_wr_ready;
```

Điểm mấu chốt: `write_en` của FIFO là `fifo_wr_valid && fifo_wr_ready`, còn AXI
handshake là `m_axi_rvalid && m_axi_rready`. Thay hai định nghĩa trên vào, **hai
biểu thức này bằng hệt nhau**:

```
write_en      = (state==READ_DATA) && rvalid && fifo_wr_ready
AXI handshake = rvalid && (state==READ_DATA) && fifo_wr_ready
```

Nhờ vậy **không thể** có chuyện beat được nhận trên bus mà không vào được FIFO.
Phiên bản cũ đăng ký `fifo_wr_valid/data` trễ 1 chu kỳ sau `m_axi_rready` tổ hợp
— khi FIFO đầy đúng chu kỳ kế, beat đã nhận bị **mất âm thầm**: frame hỏng, không
cờ lỗi nào bật. Loại bug này cực khó tìm trên phần cứng thật.

Việc gate `m_axi_rready` bằng `state == ST_READ_DATA` là phòng thủ thêm: một slave
lỗi phát `RVALID` ngoài burst không thể chèn dữ liệu rác vào stream.

### 4.4 TLAST

```verilog
assign fifo_wr_last = (lines_rem == 16'h0) && (line_bytes_rem <= BYTES_PER_BEAT);
```

Đánh dấu beat cuối của dòng cuối = ranh giới frame. Dùng giá trị **hiện tại**
(chưa trừ) của bộ đếm nên đúng ngay tại beat đang bắt tay; FIFO chỉ latch nó khi
`write_en`, nên không có nguy cơ ghi nhầm.

### 4.5 Vòng lặp bộ đếm

```verilog
if (m_axi_rvalid && m_axi_rready) begin
    cur_addr <= cur_addr + BYTES_PER_BEAT;
    if (line_bytes_rem >= BYTES_PER_BEAT)
        line_bytes_rem <= line_bytes_rem - BYTES_PER_BEAT;
    else
        line_bytes_rem <= 16'h0;      // clamp, chống tràn ngược
end
```

Nhánh `else` là guard cho trường hợp `HSIZE` không chia hết (§1.5) — bộ đếm về 0
sạch thay vì wrap thành 65533.

Trong `ST_UPDATE_LINE`, chú ý thứ tự gán khi circular:

```verilog
line_addr <= line_addr + cfg_stride;   // gán #1
...
if (lines_rem == 0 && cfg_circular && run)
    line_addr <= cfg_sa;               // gán #2 — thắng
```

Trong cùng một khối `always` tuần tự, gán không chặn sau cùng thắng. Đúng và hợp
lệ, nhưng dễ gây hiểu nhầm khi đọc lướt.

### 4.6 ⚠ Lỗi bus không làm dừng engine

```verilog
if (m_axi_rvalid && m_axi_rready) begin
    if (m_axi_rresp == 2'b11) stat_decerr <= 1'b1;
    if (m_axi_rresp == 2'b10) stat_slverr <= 1'b1;
end
```

Chỉ **báo cáo**, không hủy transfer. Engine đọc tiếp toàn bộ frame với dữ liệu
rác. DMA thương mại thường chuyển sang trạng thái ERROR và dừng ngay khi gặp
`DECERR` (địa chỉ không tồn tại — mọi beat sau đó cũng vô nghĩa).

Đề xuất cải tiến: thêm `ST_ERROR`, vào đó khi `RRESP` báo lỗi, tự hạ `stat_idle`
và chờ `sw_reset`. Đây là hạng mục tốt để đưa vào phần "hướng phát triển".

### 4.7 ⚠ Không có pipelining địa chỉ

MM2S phát **một AR tại một thời điểm**, chờ hết `RLAST` mới tính burst kế. Với độ
trễ DDR điển hình 20–50 chu kỳ, mỗi ranh giới burst mất chừng đó chu kỳ chết.
Với burst 256 beat thì overhead ~10–20%; với `HSIZE` nhỏ (burst ngắn) thì hiệu
suất tụt thảm.

Bất đối xứng đáng chú ý: S2MM **có** cơ chế outstanding (`MAX_OUTSTANDING=4`) cho
kênh ghi, còn MM2S thì không cho kênh đọc. Nếu cần tăng băng thông đọc, đây là
chỗ sửa có lợi nhất — tách `ST_ISSUE_ADDR` thành FSM độc lập chạy song song với
`ST_READ_DATA`, dùng bộ đếm outstanding tương tự S2MM.

### 4.8 ⚠ Bẫy `halted` khi cấu hình sai

Nếu CPU đặt `RS=1` trong khi `HSIZE=0`: FSM ở lại `IDLE` (guard chặn), nhưng
datapath vẫn chạy `stat_halted <= ~run` = **0**. Mà CSR khóa ghi cấu hình khi
`halted == 0` ⇒ **mọi lệnh ghi `HSIZE` đều trả `SLVERR`** — không sửa được.

Thoát ra được: ghi `RS=0` vào `DMACR` (thanh ghi này không bị khóa) → `halted`
lên 1 → ghi cấu hình bình thường. Nhưng driver không biết trước sẽ bối rối.

Sửa gọn: `stat_halted <= ~run || (cfg_hsize == 0) || (cfg_vsize == 0);`

---

## 5. `s2mm_engine.v` — Stream → Memory

Cấu trúc song đối với MM2S nhưng phức tạp hơn, vì **kênh ghi AXI khắt khe hơn
kênh đọc**: khi đã phát `AWVALID` với `AWLEN = N`, master **bắt buộc** phải cung
cấp đủ `N+1` beat dữ liệu. Không có cách nào hủy hay rút ngắn.

### 5.1 FSM 8 trạng thái

Thêm hai trạng thái so với MM2S:

```
IDLE → PREP_ADDR → WAIT_FIFO → ISSUE_ADDR → WRITE_DATA ─┬→ WAIT_B ─┐
                       ▲                                │          │
                       │                                └──────────┼→ CHECK_LINE
                       └────────────────────────────────────────────┘  → UPDATE_LINE
```

### 5.2 `ST_WAIT_FIFO` — trạng thái quan trọng nhất

```verilog
wire [8:0] required_beats = {1'b0, prep_burst_len} + 9'd1;

ST_WAIT_FIFO:
    if (fifo_occupancy >= {7'd0, required_beats}) next_state = ST_ISSUE_ADDR;
```

**Chờ đủ dữ liệu cho cả burst rồi mới cam kết địa chỉ.** Đây là câu trả lời cho
ràng buộc nêu ở đầu §5: nếu phát `AW` trước rồi mới hy vọng stream cấp đủ dữ liệu,
một producer chậm sẽ khiến burst treo giữa chừng, khóa kênh ghi của toàn bộ
interconnect vô thời hạn.

Đây cũng chính là lý do ràng buộc **`FIFO_DEPTH > MAX_BURST`** (512 > 256): nếu
FIFO nhỏ hơn burst tối đa, điều kiện `occupancy >= required_beats` không bao giờ
thỏa → deadlock cứng.

Đây cũng là lý do chi tiết `+ bram_out_valid` ở §2.4 không thể bỏ.

### 5.3 ⚠ Deadlock khi packet ngắn

Mặt trái của `ST_WAIT_FIFO`: nếu stream **kết thúc sớm** (producer gửi `TLAST`
khi mới có 10 beat trong khi burst cần 64), `fifo_occupancy` sẽ không bao giờ đạt
`required_beats`. FSM **kẹt vĩnh viễn** ở `ST_WAIT_FIFO`.

Cờ `stat_lenerr` không cứu được, vì nó chỉ được đánh giá trong `ST_WRITE_DATA` —
mà FSM chưa bao giờ tới đó.

Thoát ra chỉ bằng `sw_reset`. Không có timeout, không có cờ báo.

Đề xuất khắc phục (chọn một):

1. **Phát hiện TLAST sớm ở WAIT_FIFO**: nếu FIFO chứa một beat có `tlast` mà vẫn
   chưa đủ `required_beats`, hạ `required_beats` xuống đúng số beat đang có, phát
   burst ngắn hơn, và bật `stat_lenerr`.
2. **Timeout counter**: sau N chu kỳ ở `WAIT_FIFO` không có tiến triển → bật
   `stat_lenerr` + chuyển sang trạng thái abort.

Phương án 1 đúng đắn hơn về mặt dữ liệu (không mất beat nào), phương án 2 dễ cài
hơn. Đây là hạng mục nên nêu rõ trong phần hạn chế của báo cáo.

### 5.4 `WLAST` không phụ thuộc `WREADY`

```verilog
assign m_axi_wlast = write_burst_active && (burst_beats_left == 9'd1) && m_axi_wvalid;
```

Comment trong header ghi: *"Fixed AXI4 Protocol Violation (WLAST): Removed
m_axi_wready dependency to prevent deadlock."*

Lý do: AXI cấm tuyệt đối để `VALID` (và các tín hiệu đi kèm nó) phụ thuộc tổ hợp
vào `READY`. Nếu `WLAST` phụ thuộc `WREADY`, và slave lại quyết định `WREADY` dựa
trên `WLAST`, ta có **vòng lặp tổ hợp** — treo cứng trong mô phỏng, hoặc mạch
không tổng hợp được.

### 5.5 Logic `WVALID` set/clear tường minh

```verilog
assign wvalid_set   = (state == ST_WRITE_DATA) && fifo_rd_valid
                      && write_burst_active && !m_axi_wvalid;
assign wvalid_clear = m_axi_wvalid && m_axi_wready;

if (wvalid_set)
    m_axi_wvalid <= 1'b1;
else if (wvalid_clear) begin
    if ((burst_beats_left == 9'd1) || !fifo_rd_valid || (state != ST_WRITE_DATA))
        m_axi_wvalid <= 1'b0;
end else if (state != ST_WRITE_DATA)
    m_axi_wvalid <= 1'b0;
```

Đọc kỹ nhánh `wvalid_clear`: sau một beat được nhận, `WVALID` **giữ nguyên mức 1**
nếu còn beat và FIFO còn dữ liệu — đó là điều cho phép đạt 1 beat/chu kỳ. Chỉ hạ
khi (a) vừa gửi beat cuối, (b) FIFO cạn, hoặc (c) rời trạng thái. Nhánh cuối
(`else if state != WRITE_DATA`) là chốt an toàn chống "WVALID leak" — đúng như
comment header mô tả.

Nhờ `ST_WAIT_FIFO` bảo đảm đủ dữ liệu, trường hợp (b) trên thực tế không xảy ra
giữa burst — nhưng để đó là phòng thủ đúng đắn.

### 5.6 Outstanding write và chống tràn ngược

```verilog
reg [7:0] outstanding_cnt;
case ({aw_accepted, b_accepted})
    2'b10:   outstanding_cnt <= outstanding_cnt + 8'd1;
    2'b01:   outstanding_cnt <= (outstanding_cnt > 8'h0) ? outstanding_cnt - 8'd1 : 8'h0;
    default: outstanding_cnt <= outstanding_cnt;   // 2'b11 → giữ nguyên, đúng
endcase
```

Cho phép tối đa **4 burst chưa nhận `B` response**, che giấu độ trễ write-response
của DDR. `2'b11` (AW và B cùng lúc) giữ nguyên — đúng, vì +1−1 = 0.

Guard chống tràn ngược có comment giải thích kịch bản cụ thể: một `B` response
đến muộn từ burst trước `sw_reset`, sau khi counter đã bị xóa. Nếu wrap
`0 → 0xFF`, điều kiện `outstanding_cnt >= MAX_OUTSTANDING` sẽ **luôn đúng** ⇒ FSM
kẹt vĩnh viễn ở `ST_WAIT_B`. Loại bug này chỉ lộ ra sau hàng giờ chạy — guard rất
đáng giá.

**Thứ tự AXI vẫn đúng** dù có outstanding: AW cho burst kế chỉ được phát sau khi
toàn bộ W của burst trước đã gửi xong (FSM tuần tự qua `ST_WRITE_DATA`), nên thứ
tự dữ liệu W khớp thứ tự địa chỉ AW như AXI yêu cầu.

### 5.7 `stat_lenerr` — phát hiện packet ngắn

```verilog
if (fifo_rd_last && !((lines_rem == 16'h0) && (line_bytes_rem <= BYTES_PER_BEAT)))
    stat_lenerr <= 1'b1;
```

Bật khi `TLAST` xuất hiện **trước** khi tiêu thụ đủ `HSIZE × VSIZE` byte — tức
producer gửi ít dữ liệu hơn phần mềm đã khai báo.

**Không phát hiện chiều ngược lại**: nếu stream dài hơn frame, phần dữ liệu thừa
chỉ nằm lại trong FIFO và sẽ bị hiểu nhầm là đầu frame kế. Nên cân nhắc thêm cờ
cho trường hợp này, hoặc tự động flush FIFO ở cuối frame.

### 5.8 ⚠ `TKEEP` bị bỏ qua

```verilog
.s_axis_tkeep ({BYTES_PER_BEAT{1'b1}}),   // nối cứng all-ones
```

`TKEEP` đến từ stream bên ngoài **bị vứt bỏ**; FIFO luôn lưu all-ones, và
`m_axi_wstrb = fifo_rd_keep` nên `WSTRB` cũng luôn all-ones.

Hệ quả: **không thể ghi một phần word**. Kết hợp với việc `beats` làm tròn lên
(§1.5), mọi `HSIZE` không chia hết cho 4 sẽ ghi đè byte ngoài vùng đích. Nối
`s_axis_tkeep` với `TKEEP` thật của stream là bước đầu để hỗ trợ đúng, nhưng vẫn
cần logic tạo `WSTRB` cho beat cuối của mỗi dòng.

### 5.9 Cổng chết

```verilog
.clr_ioc(1'b0),   // ở axi_dmac_top
```

Comment giải thích: `stat_*` đã là xung tự xóa nên không cần ack ngoài. Toàn bộ
khối `if (clr_ioc)` trong engine là code chết — synthesis sẽ cắt. Nên xóa khỏi
mã nguồn để tránh gây hiểu nhầm khi đọc.

---

## 6. `axi_dmac_top.v` — Tích hợp

Module thuần nối dây, không có logic ngoài một dòng:

```verilog
assign irq = mm2s_irq_out | s2mm_irq_out;
```

Một đường IRQ chung; phần mềm phải đọc cả hai `DMASR` để biết nguồn. Chuẩn mực
cho IP nhúng (tiết kiệm chân interrupt của PS).

### 6.1 Ràng buộc tham số

```verilog
parameter FIFO_ADDR_WIDTH = 9  // must equal log2(FIFO_DEPTH);
                               // FIFO_DEPTH > MAX_BURST required
```

Hai ràng buộc, mức độ bảo vệ khác nhau:

- `FIFO_ADDR_WIDTH == log2(FIFO_DEPTH)` — **có** kiểm tra tự động (§2.6).
- `FIFO_DEPTH > MAX_BURST` — **chỉ là comment**. Vi phạm ⇒ S2MM deadlock ở
  `ST_WAIT_FIFO` (§5.2), không có cảnh báo nào. Nên thêm một `generate` check
  tương tự, ví dụ trong `s2mm_engine`.

### 6.2 Một domain clock

```verilog
.clk_dma(clk),   // Single-clock design
```

Toàn bộ thiết kế chạy trên một clock. Hệ quả:

- 7 instance `dmac_pulse_cdc` chỉ còn tác dụng làm trễ 3 chu kỳ.
- Đường CDC **chưa từng được kiểm chứng** ở điều kiện thật.
- Nếu sau này tách clock (ví dụ AXI-Lite 100MHz, datapath 200MHz), còn phải xử lý
  thêm: các bus cấu hình `cfg_sa/hsize/vsize/stride` hiện đi thẳng qua biên
  domain **không có đồng bộ hóa**. Chúng "an toàn" hiện tại chỉ nhờ khóa ghi khi
  `halted` (giá trị tĩnh trong lúc engine chạy). Với hai clock thật, cần thêm cơ
  chế handshake hoặc quy tắc "chỉ đổi khi halted" phải được bảo đảm bằng phần
  cứng ở cả hai phía.

### 6.3 Cổng để hở

```verilog
.mm2s_ioc_irq_en(),  .mm2s_err_irq_en(),
.s2mm_ioc_irq_en(),  .s2mm_err_irq_en(),
```

Các enable này được dùng **bên trong** CSR để tạo `irq_out`, nên không cần đưa ra
ngoài. Để hở là đúng.

---

## 7. Tổng hợp phát hiện

Xếp theo mức độ ưu tiên xử lý:

| # | Vấn đề | Module | Mức độ | Hướng sửa |
|---|---|---|---|---|
| 1 | AR chấp nhận khi R đang bận ⇒ mất giao dịch đọc, master treo | `dmac_csr` §3.6 | **Cao** | Thêm `&& !s_axi_rvalid` vào điều kiện `arready` |
| 2 | Deadlock ở `ST_WAIT_FIFO` khi packet ngắn | `s2mm_engine` §5.3 | **Cao** | Phát hiện `TLAST` sớm hoặc thêm timeout |
| 3 | `HSIZE` không bội số 4 ⇒ ghi đè bộ nhớ | `addr_prep_4kb` §1.5 | **Cao** | Ràng buộc trong CSR + hỗ trợ `WSTRB` một phần |
| 4 | `TKEEP` bị bỏ qua, `WSTRB` luôn all-ones | `s2mm_engine` §5.8 | Trung bình | Nối `TKEEP` thật, sinh `WSTRB` cho beat cuối |
| 5 | Lỗi bus không hủy transfer | cả hai engine §4.6 | Trung bình | Thêm `ST_ERROR` |
| 6 | `halted` kẹt 0 khi geometry sai ⇒ không sửa được cấu hình | cả hai engine §4.8 | Trung bình | `stat_halted <= ~run \|\| geometry_invalid` |
| 7 | MM2S không pipeline địa chỉ đọc | `mm2s_engine` §4.7 | Hiệu năng | Outstanding AR như S2MM |
| 8 | Đường tổ hợp `tready` xuyên FIFO khi đầy | `axi_stream_fifo` §2.7 | Timing | Đánh giá sau STA |
| 9 | `sticky_underflow` là cờ giả | `axi_stream_fifo` §2.8 | Thấp | Định nghĩa lại hoặc bỏ |
| 10 | `FIFO_DEPTH > MAX_BURST` không được kiểm tra | top §6.1 | Thấp | Thêm `generate` check |
| 11 | Code chết `clr_ioc` | `s2mm_engine` §5.9 | Thấp | Xóa |
| 12 | Stream dài hơn frame không bị phát hiện | `s2mm_engine` §5.7 | Thấp | Thêm cờ hoặc flush cuối frame |

## 8. Những điểm làm tốt

Để cân bằng, đây là các quyết định thiết kế đáng ghi nhận trong báo cáo:

- **Write FSM AXI4-Lite tách kênh AW/W đúng chuẩn**, kể cả backpressure kênh B (§3.2).
- **Khóa cấu hình theo `halted` thật thay vì bit RS** — đóng đúng cửa sổ race (§3.3).
- **Xử lý race set-vs-clear của sticky bit**, ưu tiên set (§3.4).
- **Đường ghi FIFO tổ hợp trong MM2S** — chứng minh được không mất beat (§4.3).
- **`ST_WAIT_FIFO` trong S2MM** — hiểu đúng ràng buộc khắt khe của kênh ghi AXI (§5.2).
- **Guard chống tràn ngược `outstanding_cnt`** — bắt được lỗi hiếm, khó tái hiện (§5.6).
- **Reset đồng bộ có chủ ý cho BRAM control** kèm lý do DRC cụ thể (§2.5).
- **Loại bỏ toán tử `*` và `/`** khỏi datapath (§1.2).
- **Kiểm tra tham số lúc elaboration** bằng module không tồn tại (§2.6).
- **`DMAC_CAP` cho phép driver tự khám phá cấu hình** thay vì hard-code (§3.1).
