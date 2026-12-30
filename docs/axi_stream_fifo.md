# axi_stream_fifo — Sub-Module Specification

**File**: `sources_1/new/axi_stream_fifo.v`  
**Last updated**: 2026-06-21

---

## 1. Introduction

`axi_stream_fifo` is a **synchronous AXI4-Stream FIFO** used by both DMA engines as a data buffer between the AXI memory bus and the pixel stream interface.

Its primary roles in the system:

- **MM2S**: buffers AXI read data from DDR before it is emitted to the downstream stream consumer. Allows the AXI read bus to burst ahead of the stream consumer's readiness.
- **S2MM**: buffers incoming stream data from the upstream source before it is written to DDR. Allows the stream to flow continuously even when the AXI write bus is busy (e.g., waiting for AW handshake or B response).

Design characteristics:

- Infers synchronous block RAM (BRAM) from the `mem` array — Vivado will automatically map it to a RAMB18 or RAMB36 primitive
- A 1-entry **output pipeline register** (`bram_out_reg`) provides registered outputs with no combinatorial paths on the data bus
- Supports all AXI4-Stream sideband signals: TKEEP, TUSER, TID, TDEST — all packed into a single wide BRAM word
- Includes status flags, a 16-bit packet counter, and sticky overflow/underflow indicators

---

## 2. Parameters

| Parameter | Default | Range | Description |
|-----------|---------|-------|-------------|
| `DATA_WIDTH` | 32 | 8, 16, 32, 64 | TDATA bus width in bits |
| `USER_WIDTH` | 1 | ≥1 | TUSER sideband width |
| `ID_WIDTH` | 1 | ≥1 | TID sideband width |
| `DEST_WIDTH` | 1 | ≥1 | TDEST sideband width |
| `DEPTH` | 256 | Must be power-of-2 | FIFO memory depth in entries |
| `ADDR_WIDTH` | 8 | Must equal log2(DEPTH) | Pointer width; validated at elaboration |
| `ALMOST_FULL_THRESH` | 240 | 0 < T < DEPTH | `fifo_almost_full` threshold |
| `ALMOST_EMPTY_THRESH` | 16 | 0 < T < DEPTH | `fifo_almost_empty` threshold |

> **Validation**: If `DEPTH != (1 << ADDR_WIDTH)`, elaboration fails with a descriptive error (a `generate` block instantiates an undefined module name).

In this project, both engines instantiate the FIFO with:
```verilog
.DATA_WIDTH(DATA_WIDTH)   // 32
.DEPTH(FIFO_DEPTH)        // 512
.ADDR_WIDTH(FIFO_ADDR_WIDTH) // 9, forwarded from axi_dmac_top
```

`axi_dmac_top` forwards `FIFO_ADDR_WIDTH=$clog2(FIFO_DEPTH)` to both engines, so the FIFO depth/address-width check passes for the default `FIFO_DEPTH=512`.

---

## 3. Port Interface

### 3.1 Global

| Port | Dir | Description |
|------|-----|-------------|
| `clk` | in | System clock |
| `rst_n` | in | Active-low reset. **Mixed style**: pointers/`bram_out_valid` use **synchronous** reset (BRAM-control cone, avoids DRC `REQP-1839`); `packet_count`/`sticky_*` use async reset. |
| `flush` | in | Synchronous soft reset — same effect as rst_n but in-band; useful for software-initiated abort. Clears pointers; does **not** gate the BRAM write (see §9). |

### 3.2 Write Port (AXI4-Stream Slave)

| Port | Dir | Width | Description |
|------|-----|-------|-------------|
| `s_axis_tdata` | in | DATA_WIDTH | Write data payload |
| `s_axis_tkeep` | in | DATA_WIDTH/8 | Byte enables |
| `s_axis_tvalid` | in | 1 | Write valid |
| `s_axis_tready` | out | 1 | FIFO ready to accept data (backpressure) |
| `s_axis_tlast` | in | 1 | End-of-frame marker (stored in FIFO, re-emitted on read) |
| `s_axis_tuser` | in | USER_WIDTH | Sideband user data |
| `s_axis_tid` | in | ID_WIDTH | Stream ID |
| `s_axis_tdest` | in | DEST_WIDTH | Destination |

### 3.3 Read Port (AXI4-Stream Master)

| Port | Dir | Width | Description |
|------|-----|-------|-------------|
| `m_axis_tdata` | out | DATA_WIDTH | Read data (from pipeline register) |
| `m_axis_tkeep` | out | DATA_WIDTH/8 | Byte enables |
| `m_axis_tvalid` | out | 1 | Pipeline register valid = `bram_out_valid` |
| `m_axis_tready` | in | 1 | Downstream ready |
| `m_axis_tlast` | out | 1 | End-of-frame marker |
| `m_axis_tuser` | out | USER_WIDTH | Sideband user data |
| `m_axis_tid` | out | ID_WIDTH | Stream ID |
| `m_axis_tdest` | out | DEST_WIDTH | Destination |

### 3.4 Status Outputs

| Port | Dir | Width | Description |
|------|-----|-------|-------------|
| `fifo_full` | out | 1 | Total occupancy equals DEPTH |
| `fifo_empty` | out | 1 | Both BRAM and pipeline register empty |
| `fifo_almost_full` | out | 1 | Total occupancy ≥ ALMOST_FULL_THRESH |
| `fifo_almost_empty` | out | 1 | Total occupancy ≤ `ALMOST_EMPTY_THRESH` after the FIFO has seen at least one valid beat; held low across reset/flush startup |
| `fifo_occupancy` | out | ADDR_WIDTH+1 | Total entries in BRAM + pipeline register |
| `packet_count` | out | 16 | Frames emitted (increments on `read_en && tlast`); saturates at 0xFFFF |
| `sticky_overflow` | out | 1 | Set when upstream writes while FIFO full; cleared by flush/reset |
| `sticky_underflow` | out | 1 | Set when downstream reads while FIFO empty; cleared by flush/reset |

---

## 4. Internal Architecture

### 4.1 Memory Array

```verilog
reg [SLOT_WIDTH-1:0] mem [0:DEPTH-1];
```

Infers a synchronous **simple dual-port** BRAM in Vivado (one write port, one read port). The array access lives in a **dedicated clock-only `always @(posedge clk)` block** with no reset and no flush term — this is what allows Vivado to map it to a RAMB primitive rather than registers:

```verilog
always @(posedge clk) begin
    if (write_en && !flush)
        mem[wr_ptr[ADDR_WIDTH-1:0]] <= wdata_slot;   // write port
    if (ram_read_en)
        bram_out_reg <= mem[rd_ptr[ADDR_WIDTH-1:0]];  // read port, 1-cycle latency
end
```

The write is suppressed during `flush` so an in-flight beat cannot land at a stale `wr_ptr`. The read into `bram_out_reg` has one cycle of latency.

### 4.2 Packed Memory Slot

All sideband signals are packed into a single `SLOT_WIDTH`-bit word stored in BRAM:

```
SLOT_WIDTH = DATA_WIDTH + KEEP_WIDTH + 1 + USER_WIDTH + ID_WIDTH + DEST_WIDTH

For defaults (DATA_WIDTH=32, USER_WIDTH=1, ID_WIDTH=1, DEST_WIDTH=1):
SLOT_WIDTH = 32 + 4 + 1 + 1 + 1 + 1 = 40 bits

Bit layout (high to low):
  [39:8]  TDATA    (DATA_WIDTH=32 bits)
  [7:4]   TKEEP    (KEEP_WIDTH=4 bits)
  [3]     TLAST    (1 bit)
  [2]     TUSER    (USER_WIDTH=1 bit)
  [1]     TID      (ID_WIDTH=1 bit)
  [0]     TDEST    (DEST_WIDTH=1 bit)
```

Unpacking uses parameterized offset localparam constants:
```verilog
localparam DEST_OFFSET  = 0;
localparam ID_OFFSET    = DEST_OFFSET + DEST_WIDTH;
localparam USER_OFFSET  = ID_OFFSET   + ID_WIDTH;
localparam TLAST_OFFSET = USER_OFFSET + USER_WIDTH;
localparam TKEEP_OFFSET = TLAST_OFFSET + 1;
localparam TDATA_OFFSET = TKEEP_OFFSET + KEEP_WIDTH;
```

### 4.3 Pointer Scheme (MSB-Flag Full/Empty)

```
wr_ptr, rd_ptr: ADDR_WIDTH+1 bits wide (one extra MSB)

Empty: wr_ptr == rd_ptr (all bits match)
Memory full (DEPTH-1 entries): wr_ptr_next wraps MSB relative to rd_ptr
  fifo_full_w = (wr_ptr_next[ADDR_WIDTH] != rd_ptr[ADDR_WIDTH])
             && (wr_ptr_next[ADDR_WIDTH-1:0] == rd_ptr[ADDR_WIDTH-1:0])
```

Memory index uses the lower ADDR_WIDTH bits: `mem[ptr[ADDR_WIDTH-1:0]]`.

### 4.4 Total Capacity

The FIFO has two storage locations:
1. **BRAM**: holds up to `DEPTH-1` entries (limited by `fifo_full_w`)
2. **Pipeline register** (`bram_out_reg`): holds 1 entry

Total capacity = `(DEPTH-1) + 1 = DEPTH` entries.

`fifo_full` asserts when total occupancy reaches DEPTH:
```verilog
assign fifo_full = fifo_occupancy_w[ADDR_WIDTH];
// fifo_occupancy_w = (wr_ptr - rd_ptr) + bram_out_valid
// MSB of ADDR_WIDTH+1 bit counter = 1 iff value == DEPTH
```

### 4.5 Output Pipeline Register Control

```verilog
bram_ready  = !bram_out_valid || (m_axis_tready && bram_out_valid)
ram_read_en = !fifo_mem_empty_w && bram_ready
```

`bram_ready=1` when either:
- Pipeline register is empty (`!bram_out_valid`) — can accept new data
- Downstream is consuming the current entry (`m_axis_tready && bram_out_valid`) — will be free next cycle

`ram_read_en=1` when BRAM has data AND pipeline register is ready.

Pointer/valid bookkeeping lives in the reset/flush-aware sequential block, while the `bram_out_reg` data capture lives in the separate clock-only array block (§4.1). On `ram_read_en`:
```verilog
// reset/flush-aware block:
bram_out_valid <= 1'b1;
rd_ptr         <= rd_ptr_next;
// clock-only array block:
bram_out_reg   <= mem[rd_ptr[ADDR_WIDTH-1:0]];
```

On `m_axis_tvalid && m_axis_tready` without `ram_read_en` (BRAM empty):
```verilog
bram_out_valid <= 1'b0;   // pipeline drains, no refill
```

`bram_out_reg` itself is **not** reset or flushed — its contents are don't-care whenever `bram_out_valid=0`, which is the only condition that gates the output.

---

## 5. Backpressure and Ready Signal

### 5.1 Normal Operation (FIFO not full)

```verilog
assign s_axis_tready = !fifo_full_active_w;
wire fifo_full_active_w = fifo_full_w && !ram_read_en;
```

`s_axis_tready=1` (FIFO has room) as long as `fifo_full_w=0`.

### 5.2 At Capacity

When BRAM has `DEPTH-1` entries AND pipeline register is full (`bram_out_valid=1`):
- `fifo_full_w=1`
- If `m_axis_tready=0`: `bram_ready=0`, `ram_read_en=0`, `fifo_full_active_w=1`, `s_axis_tready=0`
- If `m_axis_tready=1`: `bram_ready=1`, `ram_read_en=1`, `fifo_full_active_w=0`, `s_axis_tready=1`

This creates a **combinatorial path**: `m_axis_tready → s_axis_tready` at full capacity. This is an intentional design trade-off to allow simultaneous push+pop without losing throughput at the boundary. The path only exists when the FIFO is at maximum occupancy.

---

## 6. Handshake Definitions

```verilog
write_en = s_axis_tvalid && s_axis_tready    // FIFO write fires
read_en  = m_axis_tvalid && m_axis_tready    // FIFO read fires (downstream consumes)
```

- `write_en=1`: `wdata_slot` is written to `mem[wr_ptr]`, `wr_ptr++`
- `read_en=1` (same as `fifo_rd_ready` in s2mm context): pipeline register has been consumed; may trigger `ram_read_en` to refill

---

## 7. Status and Statistics

### 7.1 fifo_occupancy

```verilog
fifo_occupancy_w = (wr_ptr - rd_ptr) + bram_out_valid
```

`(wr_ptr - rd_ptr)` counts entries in BRAM (unread from memory). Adding `bram_out_valid` includes the pipeline register. This is the total number of data beats buffered in the FIFO at any instant.

### 7.2 Almost-Full / Almost-Empty

```verilog
fifo_almost_full  = (fifo_occupancy_w >= ALMOST_FULL_THRESH)
fifo_almost_empty = fifo_almost_empty_seen_data &&
                    (fifo_occupancy_w <= ALMOST_EMPTY_THRESH)
```

`fifo_almost_empty_seen_data` is cleared by reset and flush, then set after the first accepted write or BRAM-to-output refill. This keeps the flag low during initial startup and after flush until the FIFO has observed real data.

### 7.3 Packet Counter

```verilog
if (read_en && m_axis_tlast && packet_count != 16'hFFFF)
    packet_count <= packet_count + 1;
```

Counts complete frames emitted from the FIFO. Saturates at 65535. Reset and flush both clear it to 0.

### 7.4 Sticky Overflow

```verilog
if (s_axis_tvalid && !s_axis_tready)
    sticky_overflow <= 1'b1;
```

Asserts if the upstream source attempts to push data when the FIFO is full (i.e., the source does not respect backpressure). Cleared only by reset or flush.

### 7.5 Sticky Underflow

```verilog
if (m_axis_tready && !m_axis_tvalid)
    sticky_underflow <= 1'b1;
```

Asserts if the downstream consumer is ready but the FIFO has nothing to offer (FIFO empty while consumer polls). Indicates the consumer is starving. Cleared by reset or flush.

---

## 8. Flush Behaviour

When `flush=1`:
- `wr_ptr=0, rd_ptr=0` (FIFO appears empty immediately)
- `bram_out_valid=0` (pipeline register invalidated)
- `fifo_almost_empty_seen_data=0` (almost-empty flag held low until next valid beat)
- `packet_count=0, sticky_overflow=0, sticky_underflow=0`
- The `mem` array write is suppressed (`write_en && !flush`), so no beat lands during flush

BRAM contents and `bram_out_reg` are **not** zeroed — unnecessary since pointer equality creates the empty condition (`fifo_empty`) and `bram_out_valid=0` gates the output, preventing stale data from being read.

Flush takes effect on the next posedge clk. It is single-cycle.

---

## 9. BRAM Inference Guidance

For Vivado to infer BRAM (rather than distributed RAM):

1. `DEPTH` must be ≥ 512 words for RAMB18 inference. For smaller depths (e.g., 256), Vivado may use LUTs. Force BRAM with a RAM_STYLE attribute if needed:
   ```verilog
   (* ram_style = "block" *) reg [SLOT_WIDTH-1:0] mem [0:DEPTH-1];
   ```

2. The array write and read live in a **dedicated `always @(posedge clk)` block with no async reset and no flush term** on the array (`if (write_en) mem[...] <= ...`). Mixing the array with the async-reset/flush pointer logic causes Vivado to report "Set and reset with same priority" and fall back to registers (`Synth 8-7137` / `8-4767`); keeping the array in its own clocked block avoids this. ✓
3. The read is synchronous with a registered output (`bram_out_reg`): ✓
4. Single read port and single write port (simple dual-port): ✓
5. **No async-reset register may drive a BRAM control pin** (address / `WEBWE` / `ENARDEN`), otherwise DRC `REQP-1839` fires. Therefore the pointer/`bram_out_valid` block uses **synchronous** reset, and the write is **not** gated by `flush` (`flush` traces to the async-reset CSR soft-reset bit; pointers are cleared on flush so any byte written during flush is don't-care). ✓

For `DEPTH=512, SLOT_WIDTH=40`: total memory = 512 × 40 = 20480 bits. This fits in one RAMB36 (36 Kbits).

---

## 10. Effect on the Whole System

### In MM2S Engine

The FIFO decouples the AXI read bus from the stream output:
- The AXI bus can burst ahead up to `DEPTH` beats while the downstream consumer stalls
- When the downstream stalls (`m_axis_tready=0`), the FIFO fills and `fifo_wr_ready=0` backpressures the AXI R channel via `m_axi_rready=0`
- `m_axis_tlast` from the FIFO carries the frame-end marker, which was written into the FIFO by `mm2s_engine` based on its `is_last_beat_of_frame` condition (last beat of the last line)

### In S2MM Engine

The FIFO decouples the incoming stream from the AXI write bus:
- The stream can write up to `DEPTH` beats ahead while the engine is in ST_WAIT_FIFO or ST_ISSUE_ADDR
- The `fifo_occupancy` output is directly monitored by `s2mm_engine` to gate the ST_WAIT_FIFO → ST_ISSUE_ADDR transition
- `m_axis_tlast` from the FIFO is monitored for LENERR detection
- `s_axis_tready = fifo_wr_ready` is exposed directly as `s_axis_s2mm_tready` at the top level

### Throughput Impact

The FIFO has a **2-cycle read latency** (BRAM read + pipeline register). This means the first beat appears at `m_axis_tvalid=1` two cycles after the first `write_en`. This latency is absorbed within the engines' FSM wait states.

At steady state with no stalls, the FIFO achieves **1 beat per clock** throughput in both read and write directions simultaneously.

### FIFO Depth Sizing

`FIFO_DEPTH=512` (default) provides:
- Buffer for 512 beats × 4 bytes = 2048 bytes
- Enough to absorb AXI burst round-trip latency (typically 10–30 cycles at 100 MHz)
- Enough for `s2mm_engine` to accumulate `MAX_BURST=256` beats before issuing AW

Increasing `FIFO_DEPTH` improves resilience to long AXI latencies at the cost of more BRAM.

---

## 11. Update Log

| Date | Change |
|------|--------|
| 2026-06-13 | Initial implementation |
| 2026-06-17 | Fixed: `fifo_full` now uses `fifo_occupancy_w[ADDR_WIDTH]` (was 1 entry early) |
| 2026-06-17 | Fixed: `sticky_underflow` implemented (was always 0) |
| 2026-06-17 | Fixed: `packet_count` saturates at 0xFFFF (was wrapping) |
| 2026-06-17 | Fixed: `generate` parameter validation for DEPTH vs ADDR_WIDTH |
| 2026-06-17 | Added: inline comment on combinatorial m_axis_tready → s_axis_tready path |
| 2026-06-18 | Fixed: `fifo_almost_empty` is held low across reset/flush and until the first valid beat |
| 2026-06-21 | Restructured for BRAM inference: moved `mem` write + `bram_out_reg` read into a dedicated clock-only `always` block (no async reset / no flush on the array), gated the write with `!flush`; `bram_out_reg` no longer reset (gated by `bram_out_valid`). Fixes `Synth 8-4767`/`8-7137`. Also moved pointer-helper wire declarations above `ram_read_en` (fixes `Synth 8-6901`) |
| 2026-06-23 | DRC `REQP-1839` cleanup: pointer/`bram_out_valid` block changed from async to **synchronous** reset; **removed `!flush`** from the BRAM write (now `if (write_en)`) since `flush` traces to an async-reset CSR bit. `packet_count`/`sticky_*` keep async reset. |
