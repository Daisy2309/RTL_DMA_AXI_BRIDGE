# 3.6 S2MM Engine — Stream Write to Memory

## 3.6.1 Functional Overview

The `s2mm_engine` module implements the **Stream-to-Memory** data path: it receives data from an **AXI4-Stream Slave** interface and writes it to DDR via an **AXI4-Full Write Master** interface.

```
Upstream IP ──► S_AXIS_S2MM
                     │
                     ▼
              ┌─────────────┐   AW channel   ┌──────────┐
              │ s2mm_engine ├───────────────►│          │
              │             │   W  channel   │   DDR    │
              │  [FIFO]     ├───────────────►│ (AXI     │
              │     │       │   B  channel   │  Slave)  │
              │     ▼       ◄───────────────┤          │
              │   [FSM]     │                └──────────┘
              └─────────────┘
```

**RTL file**: `sources_1/new/s2mm_engine.v`  
**Key differences from MM2S**: Adds 2 FSM states (`ST_WAIT_FIFO`, `ST_WAIT_B`), outstanding burst tracking, and the `stat_lenerr` error signal.

---

## 3.6.2 Parameters and Unique Ports

In addition to parameters shared with MM2S, S2MM adds:

| Parameter | Default | Description |
|-----------|---------|-------------|
| `MAX_OUTSTANDING` | 4 | Maximum number of AW bursts without a B response |

S2MM-specific ports (relative to MM2S):

| Port | Direction | Description |
|------|-----------|-------------|
| `clr_ioc` | Input | Clear IOC (BUG-5: currently tied to `1'b0`) |
| `stat_lenerr` | Output | Pulse reporting a stream length error |
| AW/W/B channels | Out/In | AXI4-Full Write Master |
| S_AXIS | Input | AXI4-Stream Slave |

---

## 3.6.3 FSM — Eight States

```verilog
localparam ST_IDLE        = 3'd0;
localparam ST_PREP_ADDR   = 3'd1;
localparam ST_WAIT_FIFO   = 3'd2;  // ← Added vs MM2S
localparam ST_ISSUE_ADDR  = 3'd3;
localparam ST_WRITE_DATA  = 3'd4;
localparam ST_WAIT_B      = 3'd5;  // ← Added vs MM2S
localparam ST_CHECK_LINE  = 3'd6;
localparam ST_UPDATE_LINE = 3'd7;
```

### State Transition Diagram

```
   ST_IDLE ──run rising──► ST_PREP_ADDR
                                │
                           prep_valid
                                │
                                ▼
                          ST_WAIT_FIFO ──── fifo_occupancy >= required_beats ──►┐
                                                                                │
                                                                                ▼
                                                                         ST_ISSUE_ADDR
                                                                                │
                                                                         AW handshake
                                                                                │
                                                                                ▼
                                                                         ST_WRITE_DATA
                                                                                │
                                                              ┌─────────────────┤
                                                              │                 │
                               outstanding >= MAX ◄──burst end──           burst active
                               outstanding < MAX ──────────────────────────────┘(stay)
                                     │
                            ┌────────┴────────┐
                            ▼                 ▼
                        ST_WAIT_B       ST_CHECK_LINE
                            │                 │
                   outstanding<MAX       line_bytes_rem
                            │            ==0? │ >0?
                            └────────────►   │    │
                                         ST_UPDATE_LINE  ST_PREP_ADDR
                                             │
                              ┌──────────────┼──────────────────┐
                              │              │                  │
                         lines==0       lines==0          lines>0
                         circular       !circular
                              │              │                  │
                         ST_PREP_ADDR   ST_IDLE           ST_PREP_ADDR
                         (reload)       (halt)            (next line)
```

### State Description Table

| State | Primary Action | Exit Condition |
|-------|----------------|----------------|
| `ST_IDLE (0)` | Wait for run command | `run && !run_d` → PREP_ADDR |
| `ST_PREP_ADDR (1)` | Request burst computation from addr_prep_4kb | `prep_valid` → WAIT_FIFO |
| `ST_WAIT_FIFO (2)` | Wait for FIFO to accumulate enough data | `fifo_occupancy >= required_beats` → ISSUE_ADDR |
| `ST_ISSUE_ADDR (3)` | Drive AW channel | AW handshake → WRITE_DATA |
| `ST_WRITE_DATA (4)` | Drain FIFO through W channel | Burst done: check outstanding |
| `ST_WAIT_B (5)` | Wait for B responses to reduce outstanding count | `outstanding_cnt < MAX_OUTSTANDING` → CHECK_LINE |
| `ST_CHECK_LINE (6)` | Check `line_bytes_rem` | `==0` → UPDATE_LINE; `>0` → PREP_ADDR |
| `ST_UPDATE_LINE (7)` | Update address for next row | Same as MM2S |

---

## 3.6.4 AXI4-Full Write Master

### AW Channel (Write Address)

```verilog
m_axi_awsize  = 3'b010;   // 4 bytes/beat
m_axi_awburst = 2'b01;    // INCR

// Loaded from addr_prep_4kb in ST_ISSUE_ADDR:
m_axi_awaddr  = prep_addr;
m_axi_awlen   = prep_burst_len;  // AWLEN

// Handshake:
if (awvalid && awready) begin
    outstanding_cnt <= outstanding_cnt + 1;  // Track one more pending B response
    // → transition to ST_WRITE_DATA
end
```

### W Channel (Write Data)

```verilog
// Data source from FIFO:
m_axi_wdata = fifo_rd_data;
m_axi_wstrb = 4'hF;        // All bytes valid (32-bit)

// WLAST — COMBINATORIAL (does not depend on WREADY):
assign m_axi_wlast = write_burst_active && (burst_beats_left == 9'd1) && m_axi_wvalid;

// WVALID — held high throughout burst when data is available:
// Set:   when ST_WRITE_DATA && FIFO has data && burst active && !wvalid
// Clear: when burst ends or state exits ST_WRITE_DATA

// Burst tracking:
if (awvalid && awready)
    burst_beats_left <= prep_burst_len + 1;  // Convert AWLEN → beat count

if (wvalid && wready && write_burst_active)
    burst_beats_left <= burst_beats_left - 1;

if (burst_beats_left == 0)
    write_burst_active <= 0;  // Burst complete
```

**Why WLAST is combinatorial**: If WLAST depended on WREADY, a deadlock could occur when the slave holds WREADY low waiting for WLAST. The solution: WLAST does not require WREADY; the slave accepts it whenever it is ready.

### B Channel (Write Response)

```verilog
// Always accept B responses:
m_axi_bready = 1'b1;

// When B response arrives:
if (bvalid && bready) begin
    outstanding_cnt <= outstanding_cnt - 1;
    if (m_axi_bresp == 2'b11) stat_decerr <= 1'b1;
    if (m_axi_bresp == 2'b10) stat_slverr <= 1'b1;
end
```

---

## 3.6.5 Outstanding Burst Mechanism

### Problem to Solve

AXI4 allows a master to issue multiple AW requests without waiting for a B response to each. However, without a limit, the slave's AW buffer can overflow.

### Solution: Outstanding Counter

```verilog
reg [2:0] outstanding_cnt;   // 0 to MAX_OUTSTANDING (=4)

// Increment when AW is issued:
if (awvalid && awready) outstanding_cnt++;

// Decrement when B is received:
if (bvalid && bready) outstanding_cnt--;

// Block new AW when limit is reached:
// In ST_WRITE_DATA, when burst ends:
if (!write_burst_active) begin
    if (outstanding_cnt >= MAX_OUTSTANDING)
        next_state = ST_WAIT_B;     // Wait for a B response first
    else
        next_state = ST_CHECK_LINE; // Can continue
end
```

### ST_WAIT_FIFO State

Before issuing an AW request, the engine must ensure the FIFO has enough data to fill the burst:

```verilog
required_beats = prep_burst_len + 1;  // Convert AWLEN → beat count

// In ST_WAIT_FIFO:
if (fifo_occupancy >= required_beats)
    next_state = ST_ISSUE_ADDR;
else
    next_state = ST_WAIT_FIFO;  // Wait for more data from upstream
```

This prevents issuing an AW request before there is enough data to write, reducing the risk of a W channel underflow.

---

## 3.6.6 LENERR Detection

`stat_lenerr` is unique to the S2MM channel and has no MM2S equivalent:

```verilog
// In ST_WRITE_DATA, while draining the FIFO:
if (fifo_rd_valid && fifo_rd_ready) begin
    // If TLAST arrives BEFORE the expected number of bytes:
    if (fifo_rd_last && !is_last_expected_beat)
        stat_lenerr <= 1'b1;  // Stream shorter than HSIZE × VSIZE
end

// is_last_expected_beat = (lines_rem == 0) && (line_bytes_rem <= BYTES_PER_BEAT)
// = True when this is the last beat of the frame per configuration
```

### LENERR Scenarios

| Situation | LENERR |
|-----------|--------|
| `tlast` at the correct time (last beat of frame) | `0` — normal |
| `tlast` arrives earlier than expected | `1` — upstream IP sent too little data |
| `tlast` never arrives (stream longer than expected) | `0` — this case cannot be detected |

LENERR helps the CPU detect communication errors with the image processing IP (e.g., the IP sends the wrong number of pixels).

---

## 3.6.7 Internal FIFO — Opposite Direction from MM2S

```
S_AXIS ──► FIFO ──► W channel
(stream in)  (buffer)  (burst out)

Push condition: s_axis_tvalid && s_axis_tready (= !fifo_full)
Pop condition:  ST_WRITE_DATA && wvalid && wready (= FIFO drain)
```

The upstream IP can send data continuously; the FIFO accumulates it until `required_beats` is reached, at which point the engine issues an AW request. The upstream IP does not need to be aware of AXI burst alignment.

---

## 3.6.8 MM2S vs S2MM Comparison

| Feature | MM2S | S2MM |
|---------|------|------|
| **Data direction** | Memory → Stream | Stream → Memory |
| **AXI channels used** | AR + R | AW + W + B |
| **FSM state count** | 6 | 8 |
| **FIFO direction** | Engine writes, downstream reads | Upstream writes, engine reads |
| **Outstanding tracking** | Not needed (1 AR at a time) | Yes (up to 4) |
| **Wait for data** | No (read on-demand) | Yes (ST_WAIT_FIFO) |
| **Wait for response** | No (R = data channel) | Yes (ST_WAIT_B for B channel) |
| **TLAST generation** | Engine generates (at frame end) | Engine checks (from upstream) |
| **Unique error** | — | `LENERR` (early tlast) |
| **WLAST/RLAST** | RLAST from slave | WLAST generated by engine (combinatorial) |
