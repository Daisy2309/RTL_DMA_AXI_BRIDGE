# 3.8 AXI-Stream FIFO — axi_stream_fifo

## 3.8.1 Purpose and Position

The `axi_stream_fifo` module is a **FIFO buffer** for AXI4-Stream data, acting as a decoupling buffer between two different operating domains in the DMA pipeline:

- **MM2S**: Buffers data between AXI read bursts from DDR and the continuous output stream to the IP
- **S2MM**: Buffers data between the incoming stream from the IP and AXI write bursts to DDR

**RTL file**: `sources_1/new/axi_stream_fifo.v`

```
MM2S Engine:
  AXI Read burst ──► [FIFO] ──► M_AXIS_MM2S ──► Downstream IP

S2MM Engine:
  Upstream IP ──► S_AXIS_S2MM ──► [FIFO] ──► AXI Write burst
```

---

## 3.8.2 Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `DATA_WIDTH` | 32 | TDATA width (bits) |
| `USER_WIDTH` | 1 | TUSER width |
| `ID_WIDTH` | 1 | TID width |
| `DEST_WIDTH` | 1 | TDEST width |
| `DEPTH` | 256 | FIFO capacity (beats), must be a power of 2 |
| `ADDR_WIDTH` | 8 | log₂(DEPTH) — e.g., 8 when DEPTH=256 |
| `ALMOST_FULL_THRESH` | 240 | Threshold for fifo_almost_full |
| `ALMOST_EMPTY_THRESH` | 16 | Threshold for fifo_almost_empty |

> **In the DMA design**: `FIFO_DEPTH=64`, `FIFO_ADDR_WIDTH=6`, `DATA_WIDTH=32`

---

## 3.8.3 Interface

### Slave AXI-Stream (Write / Push Side)

| Signal | Direction | Description |
|--------|-----------|-------------|
| `s_axis_tdata` | Input | Input data |
| `s_axis_tkeep` | Input | Byte enable |
| `s_axis_tvalid` | Input | Producer has valid data |
| `s_axis_tready` | Output | FIFO ready to accept (backpressure) |
| `s_axis_tlast` | Input | End of packet/frame |
| `s_axis_tuser` | Input | User-defined metadata |

### Master AXI-Stream (Read / Pop Side)

| Signal | Direction | Description |
|--------|-----------|-------------|
| `m_axis_tdata` | Output | Output data |
| `m_axis_tkeep` | Output | Byte enable |
| `m_axis_tvalid` | Output | FIFO has data ready |
| `m_axis_tready` | Input | Consumer ready to receive |
| `m_axis_tlast` | Output | End of packet/frame |

### Status Signals

| Signal | Description |
|--------|-------------|
| `fifo_full` | FIFO completely full |
| `fifo_empty` | FIFO completely empty |
| `fifo_almost_full` | Occupancy ≥ ALMOST_FULL_THRESH |
| `fifo_almost_empty` | Occupancy ≤ ALMOST_EMPTY_THRESH |
| `fifo_occupancy[ADDR_WIDTH:0]` | Current number of beats in the FIFO |
| `packet_count[15:0]` | Number of packets popped (counted by tlast) |
| `sticky_overflow` | Overflow has occurred (push while full) |
| `sticky_underflow` | Underflow has occurred (pop while empty) |

---

## 3.8.4 Two-Stage FIFO Architecture

### BRAM Memory

```verilog
localparam KEEP_WIDTH = DATA_WIDTH / 8;
localparam SLOT_WIDTH = DATA_WIDTH + KEEP_WIDTH + 1 + USER_WIDTH + ID_WIDTH + DEST_WIDTH;
//                      data        keep          tlast  user       id         dest

reg [SLOT_WIDTH-1:0] mem [0:DEPTH-1];  // BRAM inference
```

Each slot stores the complete information of one AXI-Stream beat: data + keep + last + sideband signals.

### Dual-Pointer with MSB Wrap

```verilog
reg [ADDR_WIDTH:0] wr_ptr;  // ADDR_WIDTH+1 bits (MSB is the "wrap bit")
reg [ADDR_WIDTH:0] rd_ptr;

// Actual BRAM address:
wr_ptr[ADDR_WIDTH-1:0]  // Lower bits = address
wr_ptr[ADDR_WIDTH]      // MSB = identifies which "lap" we are on

// Occupancy (correct even when full):
occupancy = wr_ptr - rd_ptr;  // Naturally overflow-safe with unsigned arithmetic
```

**Advantage**: Distinguishes Empty and Full without an extra flag bit:
- **Empty**: `wr_ptr == rd_ptr` (same lap, same address)
- **Full**: `wr_ptr - rd_ptr == DEPTH` (MSBs differ, lower-order addresses equal)

### Output Pipeline Stage (BRAM → Output Register)

```
BRAM array
  │
  │ ram_read_en (when bram_ready)
  ▼
bram_out_data  (pipeline register)
bram_out_valid (1 when register holds valid data)
  │
  │ read_en = m_axis_tvalid && m_axis_tready
  ▼
m_axis_tdata / tvalid / tlast  (AXI-Stream output)
```

These two stages ensure AXI-Stream protocol compliance: data remains stable (does not change) while `tvalid=1`, regardless of BRAM read latency.

---

## 3.8.5 Read/Write Control Logic

### PUSH Condition (write to FIFO)

```verilog
wire write_en = s_axis_tvalid && s_axis_tready;

// s_axis_tready = NOT full (combinatorial):
wire fifo_full_active = fifo_full && !ram_read_en;
assign s_axis_tready = !fifo_full_active;

// Edge case: if full but a pop is occurring simultaneously (downstream reading),
// backpressure is relaxed — FIFO is "transparent at capacity boundary"
```

### POP Condition (read from BRAM)

```verilog
// BRAM ready when the output stage is empty OR the consumer is actively reading:
wire bram_ready = !bram_out_valid || (m_axis_tready && bram_out_valid);

wire ram_read_en = (!fifo_mem_empty) && bram_ready;
```

### CONSUME Condition (read from output register)

```verilog
wire read_en = m_axis_tvalid && m_axis_tready;
// = bram_out_valid && m_axis_tready
```

---

## 3.8.6 Occupancy Calculation

```verilog
// Occupancy = words in BRAM + word in pipeline register
wire [ADDR_WIDTH:0] fifo_occupancy_w = (wr_ptr - rd_ptr) + bram_out_valid;

// Full when MSB is set:
wire fifo_full_w = fifo_occupancy_w[ADDR_WIDTH];  // = 1 when count reaches DEPTH

// Empty when:
wire fifo_mem_empty_w = (wr_ptr == rd_ptr) && !bram_out_valid;
```

**Note**: `bram_out_valid` is included in the occupancy count because that beat has already left the BRAM but has not yet been consumed. This provides an accurate count for the 2-stage pipeline.

---

## 3.8.7 TLAST Handling

`TLAST` is packed into the BRAM slot together with data:

```verilog
// Pack on write:
mem[wr_ptr[ADDR_WIDTH-1:0]] = {tuser, tlast, tkeep, tdata};

// Unpack on read:
{bram_out_tuser, bram_out_tlast, bram_out_tkeep, bram_out_tdata} = mem[rd_ptr[...]];

// Present at output:
assign m_axis_tlast = bram_out_valid ? bram_out_tlast : 1'b0;
```

This ensures `TLAST` is correctly associated with its corresponding data beat despite the BRAM read latency.

---

## 3.8.8 Almost Full/Empty Signals

```verilog
assign fifo_almost_full  = (fifo_occupancy >= ALMOST_FULL_THRESH);
assign fifo_almost_empty = seen_data && (fifo_occupancy <= ALMOST_EMPTY_THRESH);
//                         ↑ only asserted after data has been seen (avoids spurious empty at reset)
```

**Application in DMA**: The `s2mm_engine` module uses `fifo_occupancy` (not `almost_full`) to check `occupancy >= required_beats` in the `ST_WAIT_FIFO` state.

---

## 3.8.9 Error Statistics (Sticky Flags)

```verilog
// Overflow: upstream attempts to push while FIFO is full
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) sticky_overflow <= 1'b0;
    else if (s_axis_tvalid && !s_axis_tready)  // Push failed
        sticky_overflow <= 1'b1;               // Sticky — does not self-clear
end

// Underflow: downstream attempts to pop while FIFO is empty
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) sticky_underflow <= 1'b0;
    else if (m_axis_tready && !m_axis_tvalid)  // Pop failed
        sticky_underflow <= 1'b1;
end
```

The sticky flags do not auto-clear — they are intended for debugging. In a correct design, the DMA engine guarantees that it never pushes when full (thanks to backpressure) and never pops when empty.

---

## 3.8.10 Timing Diagram

```
CLK    ──┐ ┌──┐ ┌──┐ ┌──┐ ┌──┐ ┌──┐ ┌──┐ ┌──
         └─┘  └─┘  └─┘  └─┘  └─┘  └─┘  └─┘

[PUSH side]
s_axis_valid  ──────────────────────────────────
s_axis_ready  ──────────────────────────────────  (FIFO has space)
write_en      ─┐ ┌─┐ ┌─┐ ┌─┐ ┌─┐                (4 beats pushed)
               └─┘ └─┘ └─┘ └─┘ └──────────────

[BRAM read, 1 cycle latency]
ram_read_en   ──┐ ┌─┐ ┌─┐ ┌─┐ ┌─┐
                └─┘ └─┘ └─┘ └─┘ └─
bram_out_valid ────────────────────────────────── (latched until consumed)

[POP side]
m_axis_valid  ─────────────────────────────────
m_axis_ready  ──────────────────────────────────  (consumer ready)
read_en       ──┐ ┌─┐ ┌─┐ ┌─┐ ┌─┐
                └─┘ └─┘ └─┘ └─┘ └─
```

---

## 3.8.11 Inferred BRAM

The RTL writes memory accesses in a synchronous style (clocked write) with no asynchronous reset on the array, allowing Vivado's synthesis tool to infer **Block RAM (BRAM)** rather than distributed RAM (LUT-based):

```verilog
// Write to BRAM (clocked, no reset):
always @(posedge clk) begin
    if (write_en)
        mem[wr_ptr[ADDR_WIDTH-1:0]] <= {pack_data};
end

// Read from BRAM (clocked read):
always @(posedge clk) begin
    if (ram_read_en)
        bram_out_data <= mem[rd_ptr[ADDR_WIDTH-1:0]];
end
```

With `DEPTH=64` and `SLOT_WIDTH=38` bits, the total FIFO size is approximately 2.4 Kbits, fitting within a single BRAM18 on Xilinx devices.

> **Reset of the BRAM-control logic.** Beyond the array itself, every register that
> drives a BRAM control pin (address, `WEBWE`, `ENARDEN`) must avoid asynchronous
> reset, otherwise implementation DRC `REQP-1839` (RAMB36 async control check)
> reports a potential corruption hazard that static timing does not cover. The
> `wr_ptr`/`rd_ptr`/`bram_out_valid` block therefore uses **synchronous** reset
> (`always @(posedge clk)` with `if (!rst_n …)` inside), and the write is **not**
> gated by `flush` (which traces to an asynchronously-reset CSR soft-reset bit) —
> `flush` clears the pointers, so any beat written during flush is don't-care. The
> `packet_count`/`sticky_*` status registers stay on asynchronous reset since they
> are outside the BRAM-control cone.
