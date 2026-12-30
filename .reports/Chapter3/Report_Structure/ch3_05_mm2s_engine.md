# 3.5 MM2S Engine — Memory Read to Stream

## 3.5.1 Functional Overview

The `mm2s_engine` module implements the **Memory-to-Stream** data path: it reads a 2D image frame from DDR via an **AXI4-Full Read Master** interface and outputs the data on an **AXI4-Stream Master** interface.

```
cfg_sa, hsize, vsize, stride
        │
        ▼
  ┌─────────────┐   AR channel    ┌──────────┐
  │ mm2s_engine ├────────────────►│          │
  │             │   R channel     │   DDR    │
  │  [FSM]      ◄────────────────┤ (AXI     │
  │     │       │                 │  Slave)  │
  │     ▼       │                 └──────────┘
  │  [FIFO]     │
  │     │       │
  └─────┼───────┘
        ▼ AXI4-Stream
   M_AXIS_MM2S → Downstream IP
```

**RTL file**: `sources_1/new/mm2s_engine.v`

---

## 3.5.2 Parameters and Ports

### Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `ADDR_WIDTH` | 32 | Address width |
| `DATA_WIDTH` | 32 | Data width (4 bytes/beat) |
| `MAX_BURST` | 16 | Maximum burst length (ARLEN+1 ≤ MAX_BURST) |
| `FIFO_DEPTH` | 64 | Internal stream FIFO depth |
| `FIFO_ADDR_WIDTH` | 6 | log₂(FIFO_DEPTH) |

### Key Ports

| Group | Signal | Direction | Description |
|-------|--------|-----------|-------------|
| Control | `run`, `sw_reset`, `cfg_circular` | Input | Commands from CSR |
| Config | `cfg_sa[31:0]`, `cfg_hsize[15:0]`, `cfg_vsize[15:0]`, `cfg_stride[15:0]` | Input | Frame parameters |
| Status | `stat_halted`, `stat_idle`, `stat_ioc`, `stat_decerr`, `stat_slverr` | Output | Status to CSR |
| AXI-AR | `m_axi_araddr`, `m_axi_arlen`, `m_axi_arsize`, `m_axi_arburst`, `m_axi_arvalid`, `m_axi_arready` | Out/In | Read address channel |
| AXI-R | `m_axi_rdata`, `m_axi_rresp`, `m_axi_rlast`, `m_axi_rvalid`, `m_axi_rready` | In/Out | Read data channel |
| AXI-Stream | `m_axis_tdata`, `m_axis_tvalid`, `m_axis_tlast`, `m_axis_tready` | Output | Stream output |

---

## 3.5.3 FSM — Finite State Machine

### Six States

```verilog
localparam ST_IDLE        = 3'd0;
localparam ST_PREP_ADDR   = 3'd1;
localparam ST_ISSUE_ADDR  = 3'd2;
localparam ST_READ_DATA   = 3'd3;
localparam ST_CHECK_LINE  = 3'd4;
localparam ST_UPDATE_LINE = 3'd5;
```

### State Transition Diagram

```
                    ┌─────────────────────────────────────────────┐
                    │                                             │
                    ▼                                             │
              ┌──────────┐  run && !run_d                        │
              │ ST_IDLE  ├──────────────────────►┌─────────────┐ │
              │  (0)     │                       │ ST_PREP_ADDR│ │
              └──────────┘                       │    (1)      │ │
                    ▲                            └──────┬──────┘ │
                    │                                   │prep_   │
                    │                                   │valid   │
                    │                                   ▼        │
                    │                          ┌──────────────┐  │
                    │                          │ST_ISSUE_ADDR │  │
                    │                          │    (2)       │  │
                    │                          └──────┬───────┘  │
                    │                                 │AR hand-  │
                    │                                 │shake ok  │
                    │                                 ▼          │
                    │                          ┌──────────────┐  │
                    │                          │ST_READ_DATA  │  │
                    │                          │    (3)       │  │
                    │                          └──────┬───────┘  │
                    │                                 │rlast &   │
                    │                                 │rvalid    │
                    │                                 ▼          │
                    │              ┌─────────── ┌──────────────┐ │
                    │    line_rem  │ bytes==0   │ST_CHECK_LINE │ │
                    │    ==0       │            │    (4)       │ │
                    │    !circular │            └──────┬───────┘ │
                    │              │ bytes>0           │line_    │
                    │              ▼           ┌───────┘bytes_   │
                    │      ┌──────────────┐    │       rem==0    │
                    └──────┤ST_UPDATE_LINE◄────┘                 │
                           │    (5)       │                       │
                           └─────────────┘                       │
                                  │                              │
                                  │ lines_rem>0 ─────────────────┘
                                  │ (next line)
```

### State Description Table

| State | Primary Action | Exit Condition |
|-------|----------------|----------------|
| `ST_IDLE` | `stat_idle=1`, `stat_halted=~run` | `run && !run_d` → PREP_ADDR |
| `ST_PREP_ADDR` | Issues request to `addr_prep_4kb` | `prep_valid` → ISSUE_ADDR |
| `ST_ISSUE_ADDR` | Drives AR channel, holds `arvalid` | AR handshake (`arvalid & arready`) → READ_DATA |
| `ST_READ_DATA` | Receives R data, writes to FIFO, counts bytes | `rlast & rvalid & rready` → CHECK_LINE |
| `ST_CHECK_LINE` | Checks `line_bytes_rem` | `==0` → UPDATE_LINE; `>0` → PREP_ADDR |
| `ST_UPDATE_LINE` | Updates `line_addr`, `lines_rem` | `lines_rem==0 & !circular` → IDLE; else → PREP_ADDR |

---

## 3.5.4 2D Addressing

### Address State Variables

```verilog
reg [ADDR_WIDTH-1:0] line_addr;       // Base address of the current row
reg [ADDR_WIDTH-1:0] cur_addr;        // Current burst address within the row
reg [15:0]           line_bytes_rem;  // Bytes remaining in the current row
reg [15:0]           lines_rem;       // Number of rows remaining
```

### Initialization (on transition from IDLE to PREP_ADDR)

```verilog
line_addr      <= cfg_sa;
cur_addr       <= cfg_sa;
line_bytes_rem <= cfg_hsize;
lines_rem      <= cfg_vsize - 1;
```

### Update in ST_READ_DATA (per received beat)

```verilog
cur_addr       <= cur_addr + BYTES_PER_BEAT;       // = 4 bytes
line_bytes_rem <= line_bytes_rem - BYTES_PER_BEAT; // count down
```

### Update in ST_UPDATE_LINE (advance to next row)

```verilog
line_addr      <= line_addr + cfg_stride;     // jump by STRIDE
cur_addr       <= line_addr + cfg_stride;     // reset to start of new row
line_bytes_rem <= cfg_hsize;                  // reset byte counter
lines_rem      <= lines_rem - 1;              // decrement row counter
```

### Example: 640×480 Frame, stride=4096

```
Frame: HSIZE=2560, VSIZE=480, SA=0x10000000, STRIDE=4096

Row 0: line_addr=0x10000000, cur_addr=0x10000000..0x100009FC
        (2560/4 = 640 beats, may require multiple bursts due to 4KB/MAX_BURST limits)

Row 1: line_addr=0x10001000, cur_addr=0x10001000..0x100019FC
        (STRIDE=4096=0x1000, 1536 bytes of padding are skipped)

Row 479: line_addr=0x10000000 + 479×4096 = 0x1077C000
```

---

## 3.5.5 AXI4-Full Read Master

### AR Channel (Read Address)

```verilog
// Fixed parameters
m_axi_arsize  = 3'b010;   // 4 bytes/beat
m_axi_arburst = 2'b01;    // INCR (incrementing address)

// Loaded from addr_prep_4kb output in ST_ISSUE_ADDR:
m_axi_araddr  = prep_addr;
m_axi_arlen   = prep_burst_len;  // 0-based: 0=1beat, 15=16beats

// Handshake: hold arvalid until arready
if (arvalid && arready) → transition to ST_READ_DATA, clear arvalid
```

### R Channel (Read Data)

```verilog
// Backpressure: accept data only when FIFO has space
m_axi_rready = fifo_wr_ready;

// On each received beat (rvalid && rready):
fifo_wr_data  = m_axi_rdata;
fifo_wr_valid = 1'b1;        // write to FIFO
cur_addr     += BYTES_PER_BEAT;
line_bytes_rem -= BYTES_PER_BEAT;

// AXI error detection
if (m_axi_rresp == 2'b11) stat_decerr = 1'b1;  // DECERR
if (m_axi_rresp == 2'b10) stat_slverr = 1'b1;  // SLVERR

// Last beat of burst → transition to CHECK_LINE
if (m_axi_rlast) → ST_CHECK_LINE
```

### TLAST on AXI-Stream

The very last beat of the **entire frame** (last row, last byte) must set `fifo_wr_last=1` so the downstream IP knows the frame has ended:

```verilog
// Condition for last beat of frame:
is_last_beat = (lines_rem == 0) && (line_bytes_rem <= BYTES_PER_BEAT);
              // ↑ last row             ↑ last beat of the row

fifo_wr_last = is_last_beat && rvalid && rready;
```

---

## 3.5.6 Internal FIFO

The MM2S engine uses an internal `axi_stream_fifo` instance to decouple AXI bursts from the continuous output stream:

```
AXI Read bursts ──► fifo_wr (PUSH) ──► [FIFO 64 beats] ──► m_axis (POP)
                    when rvalid&&rready                      when downstream ready
```

- **Backpressure**: If FIFO is full → `fifo_wr_ready=0` → `m_axi_rready=0` → DDR slave must wait
- **Flow**: The downstream IP reads data at its own rate, independent of the AXI burst timing

---

## 3.5.7 Circular Mode

```verilog
// In ST_UPDATE_LINE, when lines_rem == 0:
if (cfg_circular && run) begin
    // Reload geometry → return to PREP_ADDR immediately
    line_addr      <= cfg_sa;
    cur_addr       <= cfg_sa;
    line_bytes_rem <= cfg_hsize;
    lines_rem      <= cfg_vsize - 1;
    stat_ioc       <= 1'b1;          // Still signals frame completion
    // next_state = ST_PREP_ADDR
end else begin
    stat_ioc       <= 1'b1;
    // next_state = ST_IDLE
end
```

In circular mode, `stat_ioc` still pulses every frame so the CPU can monitor progress, but the engine never stops.

---

## 3.5.8 stat_* Signals — One-Cycle Pulses

All `stat_*` signals default to `0` every cycle:

```verilog
// Synchronous reset (the engine's sequential blocks all use sync reset so no
// async-reset register reaches the FIFO BRAM-control cone -> DRC REQP-1839).
always @(posedge clk) begin
    if (!rst_n) begin
        stat_ioc    <= 1'b0;
        stat_decerr <= 1'b0;
        stat_slverr <= 1'b0;
    end else begin
        stat_ioc    <= 1'b0;   // ← default 0 every cycle
        stat_decerr <= 1'b0;
        stat_slverr <= 1'b0;
        
        // Set only under specific conditions:
        if (frame_done)     stat_ioc    <= 1'b1;  // 1-cycle pulse
        if (rresp == 2'b11) stat_decerr <= 1'b1;
        if (rresp == 2'b10) stat_slverr <= 1'b1;
    end
end
```

The CSR latches these pulses via the CDC synchronizer into sticky bits in the DMASR register.

---

## 3.5.9 Run Rising-Edge Detection

```verilog
always @(posedge clk) begin   // synchronous reset (see §3.5 reset note)
    if (!rst_n) run_d <= 1'b0;
    else        run_d <= run;
end

// Only start a new frame on the rising edge of run:
wire run_rising = run && !run_d;
```

This prevents the engine from re-entering the start loop if `run` remains continuously asserted (in single-shot mode). Each write of `RS=1` triggers exactly one frame.
