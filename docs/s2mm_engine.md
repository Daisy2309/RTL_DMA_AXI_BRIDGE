# s2mm_engine — Sub-Module Specification

**File**: `sources_1/new/s2mm_engine.v`  
**Last updated**: 2026-06-21

---

## 1. Introduction

`s2mm_engine` (Stream-to-Memory engine) implements the **write channel** of the DMA Bridge. It accepts pixel data from an AXI4-Stream slave interface, buffers it in an internal FIFO, and writes it to DDR memory via AXI4 burst writes with 2D raster addressing.

Compared to `mm2s_engine`, the S2MM engine is more complex because:

1. **Write path has three channels** (AW + W + B) instead of two (AR + R)
2. **Data must be buffered before issuing the write address** — the engine must ensure the FIFO holds enough beats for a full burst before issuing AW, to avoid write-data starvation on some interconnects
3. **Outstanding burst tracking** is required to avoid sending more AW transactions than the interconnect can buffer
4. **TLAST integrity checking**: if the upstream source sends TLAST before the full HSIZE×VSIZE frame is consumed, the engine flags a length error (`stat_lenerr`)

The engine uses an **8-state FSM** — two more states than MM2S (`ST_WAIT_FIFO` and `ST_WAIT_B`).

---

## 2. Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `ADDR_WIDTH` | 32 | AXI address bus width |
| `DATA_WIDTH` | 32 | AXI/stream data bus width in bits |
| `MAX_BURST` | 256 | Maximum AXI4 burst length in beats |
| `FIFO_DEPTH` | 512 | Depth of the internal stream FIFO (must be power-of-2) |
| `FIFO_ADDR_WIDTH` | 9 | FIFO pointer width; must equal log2(FIFO_DEPTH) |
| `MAX_OUTSTANDING` | 4 | Maximum number of unacknowledged AXI write bursts |

---

## 3. Port Interface

### 3.1 CSR Configuration Inputs

| Port | Width | Description |
|------|-------|-------------|
| `run` | 1 | Run/Stop. A **rising edge** (`run && !run_d`) launches one frame; level is re-sampled at frame end for circular continuation |
| `sw_reset` | 1 | 1-cycle pulse: abort, flush FIFO, return to IDLE |
| `cfg_circular` | 1 | 1 = auto-restart next frame on completion |
| `cfg_sa` | ADDR_WIDTH | Destination address (connected to S2MM_DA register) |
| `cfg_hsize` | 16 | Bytes per raster line |
| `cfg_vsize` | 16 | Number of lines per frame |
| `cfg_stride` | 16 | Bytes between consecutive line start addresses |
| `clr_ioc` | 1 | Legacy clear input. When high it forces `stat_ioc/decerr/slverr/lenerr` low; tied to `1'b0` in `axi_dmac_top` since the stat pulses are already self-clearing |

### 3.2 Status Outputs (to dmac_csr)

| Port | Type | Description |
|------|------|-------------|
| `stat_halted` | Level | 1 when engine is stopped |
| `stat_idle` | Level | 1 when engine has no active transfer |
| `stat_ioc` | Pulse | 1-cycle pulse at frame completion |
| `stat_decerr` | Pulse | 1-cycle pulse on AXI B-channel DECERR |
| `stat_slverr` | Pulse | 1-cycle pulse on AXI B-channel SLVERR |
| `stat_lenerr` | Pulse | 1-cycle pulse when TLAST arrives before frame end |

### 3.3 AXI4 Write Master

**AW channel** (write address, driven by engine):

| Port | Width | Description |
|------|-------|-------------|
| `m_axi_awaddr` | ADDR_WIDTH | Burst start address |
| `m_axi_awlen` | 8 | Burst length − 1 |
| `m_axi_awsize` | 3 | Beat size = log2(BYTES_PER_BEAT) |
| `m_axi_awburst` | 2 | Always `2'b01` (INCR) |
| `m_axi_awvalid` | 1 | Address valid |
| `m_axi_awready` | 1 | Input: interconnect accepted address |

**W channel** (write data, driven by engine):

| Port | Width | Description |
|------|-------|-------------|
| `m_axi_wdata` | DATA_WIDTH | Write data (wired from FIFO output) |
| `m_axi_wstrb` | DATA_WIDTH/8 | Byte strobes (wired from FIFO tkeep) |
| `m_axi_wlast` | 1 | Last beat of burst (combinatorial from `burst_beats_left`) |
| `m_axi_wvalid` | 1 | Write data valid |
| `m_axi_wready` | 1 | Input: interconnect accepted beat |

**B channel** (write response, from interconnect):

| Port | Width | Description |
|------|-------|-------------|
| `m_axi_bresp` | 2 | OKAY/SLVERR/DECERR |
| `m_axi_bvalid` | 1 | Response valid |
| `m_axi_bready` | 1 | Output: always asserted (engine always accepts responses) |

### 3.4 AXI4-Stream Slave Input

| Port | Width | Description |
|------|-------|-------------|
| `s_axis_tdata` | DATA_WIDTH | Incoming pixel data |
| `s_axis_tvalid` | 1 | Source has data |
| `s_axis_tlast` | 1 | Last beat of upstream packet |
| `s_axis_tready` | 1 | Output: wired to FIFO `s_axis_tready` (backpressure) |

---

## 4. FSM Description

### 4.1 State Encoding

```verilog
ST_IDLE        = 3'd0
ST_PREP_ADDR   = 3'd1
ST_WAIT_FIFO   = 3'd2
ST_ISSUE_ADDR  = 3'd3
ST_WRITE_DATA  = 3'd4
ST_WAIT_B      = 3'd5
ST_CHECK_LINE  = 3'd6
ST_UPDATE_LINE = 3'd7
```

### 4.2 State Transition Diagram

```
              sw_reset / !rst_n
                    │
                    ▼
             ┌─────────────┐
          ┌─►│   ST_IDLE   │◄────────────────────────────────────────┐
          │  └──────┬──────┘                                         │
          │         │ run rising edge (run && !run_d), load geometry │
          │         ▼                                                 │
          │  ┌─────────────┐                                         │
          ┌─►│ST_PREP_ADDR │  (assert prep_in_valid → addr_prep_4kb)│
          │  └──────┬──────┘                                         │
          │         │ prep_valid=1                                   │
          │         ▼                                                 │
          │  ┌──────────────┐                                         │
          │  │ST_WAIT_FIFO  │  (wait until FIFO ≥ required_beats)   │
          │  └──────┬───────┘                                         │
          │         │ fifo_occupancy >= required_beats               │
          │         ▼                                                 │
          │  ┌──────────────┐                                         │
          │  │ST_ISSUE_ADDR │  (assert awvalid, capture burst size)  │
          │  └──────┬───────┘                                         │
          │         │ awvalid && awready                             │
          │         ▼                                                 │
          │  ┌──────────────┐                                         │
          │  │ST_WRITE_DATA │  (stream FIFO beats → AXI W channel)  │
          │  └──────┬───────┘                                         │
          │         │ write_burst_active==0 (all beats sent)         │
          │         │                                                 │
          │   outstanding_cnt < MAX_OUT   outstanding_cnt >= MAX_OUT │
          │         │                          │                     │
          │         │                    ┌─────┴──────┐             │
          │         │                    │  ST_WAIT_B │             │
          │         │                    └─────┬──────┘             │
          │         │     outstanding_cnt < MAX_OUT                  │
          │         │◄───────────────────────────────────────────────┘
          │         ▼
          │  ┌───────────────┐
          │  │ST_CHECK_LINE  │
          │  └──────┬────────┘
          │  line_bytes_rem>0 │  line_bytes_rem==0
          └──────────────────┘         │
                                        ▼
                                ┌───────────────┐
                                │ST_UPDATE_LINE │
                                └──────┬────────┘
                         lines_rem>0   │  lines_rem==0
                                       │  (stat_ioc)
                              circular && run ──► ST_PREP_ADDR
                              else ─────────────► ST_IDLE
```

### 4.3 Per-State Datapath Actions

**ST_IDLE**
- `stat_halted = ~run`, `stat_idle = 1`, `m_axi_awvalid = 0`, `write_burst_active = 0`
- On the **rising edge of `run`** (`run && !run_d`):
  - `line_addr = cfg_sa`, `cur_addr = cfg_sa`
  - `line_bytes_rem = cfg_hsize`, `lines_rem = cfg_vsize - 1`
  - Assert `prep_in_valid = 1`
  - Clear `stat_idle`, `stat_halted`

> **Rising-edge start**: `run_d` registers `run` every cycle. Both the combinatorial next-state and the datapath load are gated on `run && !run_d`, so a non-circular transfer runs exactly once per `run` assertion even if software leaves `run` high.

**ST_PREP_ADDR**
- No explicit datapath; `prep_in_valid` is deasserted (set was pulsed at transition)
- Waits for `prep_valid` (1-cycle latency from addr_prep_4kb)

**ST_WAIT_FIFO**
- No output changes; purely waits
- `required_beats = prep_burst_len + 1`
- Guard: `fifo_occupancy >= {7'd0, required_beats}` must be true
- **Rationale**: prevents issuing AW without having the write data ready. Some AXI interconnects have a finite W-buffer depth; sending AW and then stalling W for many cycles can cause protocol deadlock or excessive latency.

**ST_ISSUE_ADDR**
- On `prep_valid && !m_axi_awvalid`: latch `prep_addr/len/size` into AW registers, assert `m_axi_awvalid`
- On `aw_accepted` (awvalid && awready):
  - `m_axi_awvalid = 0`
  - `burst_beats_left = prep_burst_len + 1` (9-bit, supports up to 256 beats)
  - `write_burst_active = 1`

**ST_WRITE_DATA**
- Per `fifo_rd_ready` (= wvalid && wready, beat consumed):
  - `cur_addr += BYTES_PER_BEAT`
  - `line_bytes_rem -= BYTES_PER_BEAT`
  - `burst_beats_left -= 1`
  - When `burst_beats_left == 1`: `write_burst_active = 0`
  - LENERR: if `fifo_rd_last=1` but this is NOT the last beat of the frame, assert `stat_lenerr`

**ST_WAIT_B**
- No output changes; waits for B-channel responses to arrive
- Since `m_axi_bready=1` always, this drains quickly

**ST_CHECK_LINE** / **ST_UPDATE_LINE** — mirror the MM2S equivalents (same 2D advance logic).

---

## 5. Write Data Path

### 5.1 Data Source

Write data comes **directly** from the FIFO output pipeline register:

```verilog
assign m_axi_wdata = fifo_rd_data;   // FIFO m_axis_tdata
assign m_axi_wstrb = fifo_rd_keep;   // FIFO m_axis_tkeep (all-ones in practice)
```

No intermediate register. The FIFO's pipeline register holds data stable until the W-channel handshake fires.

### 5.2 FIFO Read Enable

```verilog
assign fifo_rd_ready = (state == ST_WRITE_DATA) && m_axi_wvalid && m_axi_wready;
```

The FIFO advances only when:
1. The engine is in ST_WRITE_DATA
2. A W-channel handshake occurs (`wvalid && wready`)

### 5.3 WVALID Management

WVALID is a separate register with set/clear logic:

```verilog
wvalid_set   = (state == ST_WRITE_DATA) && fifo_rd_valid && write_burst_active && !m_axi_wvalid;
wvalid_clear = m_axi_wvalid && m_axi_wready;

if (wvalid_set)
    m_axi_wvalid <= 1'b1;
else if (wvalid_clear) begin
    // Deassert when the burst is done, the FIFO ran dry, or we left ST_WRITE_DATA;
    // otherwise WVALID stays high to stream the next beat back-to-back.
    if ((burst_beats_left == 9'd1) || !fifo_rd_valid || (state != ST_WRITE_DATA))
        m_axi_wvalid <= 1'b0;
end else if (state != ST_WRITE_DATA) begin
    m_axi_wvalid <= 1'b0;
end
```

This keeps WVALID asserted across consecutive beats while data is available, and drops it cleanly after the last beat, when the FIFO empties, or when the FSM leaves ST_WRITE_DATA.

### 5.4 WLAST Generation

```verilog
assign m_axi_wlast = write_burst_active && (burst_beats_left == 9'd1) && m_axi_wvalid;
```

This is **purely combinatorial** and has **no dependency on `m_axi_wready`** — which is critical. Per the AXI4 specification, WLAST must be stable and set before the handshake fires, regardless of WREADY. A WLAST that depended on WREADY would be a protocol violation.

---

## 6. Outstanding Burst Counter

Tracks the number of bursts that have been accepted on the AW channel but whose B-channel responses have not yet been received:

```verilog
on aw_accepted: outstanding_cnt++
on b_accepted:  outstanding_cnt--
```

When `outstanding_cnt >= MAX_OUTSTANDING`, the FSM pauses in ST_WAIT_B after each burst. This prevents the AW channel from overflowing the interconnect's pending-transaction buffer.

With `MAX_OUTSTANDING=4` and typical AXI interconnect buffers of 4–8 entries, this is conservative and safe.

---

## 7. TLAST and Length Error Detection

### 7.1 When TLAST is Monitored

The engine reads from the FIFO's `m_axis_tlast` output (`fifo_rd_last`) during `ST_WRITE_DATA`.

### 7.2 Valid TLAST Condition

TLAST from the upstream stream should arrive when both conditions are true:
- `lines_rem == 0` (last line of frame)
- `line_bytes_rem <= BYTES_PER_BEAT` (last beat of last line)

### 7.3 Error Detection

```verilog
if (fifo_rd_last && !((lines_rem == 0) && (line_bytes_rem <= BYTES_PER_BEAT)))
    stat_lenerr <= 1'b1;
```

If TLAST arrives on any other beat — meaning the upstream source sent fewer bytes than `HSIZE × VSIZE` — `stat_lenerr` fires. The engine does **not** abort; it continues and may write garbage data for the remainder of the frame.

---

## 8. Backpressure Handling

```verilog
assign s_axis_tready = fifo_wr_ready;   // = FIFO s_axis_tready
```

When the FIFO is full (engine is not consuming fast enough), `s_axis_tready=0` stalls the upstream stream source. The upstream source must hold its data until tready rises.

The FIFO fills when `ST_WAIT_FIFO` delays the next burst (accumulating data) or when the AXI interconnect stalls write acceptance.

---

## 9. Circular Mode

Identical mechanism to MM2S: at `ST_UPDATE_LINE` when `lines_rem==0`, if `cfg_circular && run`, geometry is reloaded and the engine re-enters `ST_PREP_ADDR`. `stat_ioc` fires every frame.

---

## 10. Sub-Module Instances

### addr_prep_4kb (u_prep_wr)

Computes safe burst length for the next AXI write, respecting 4KB boundaries. Identical to the MM2S instance but inputs come from the S2MM line address state.

See [addr_prep_4kb.md](addr_prep_4kb.md).

### axi_stream_fifo (u_fifo)

Buffers incoming stream data before it is written to DDR. The FIFO is written by the upstream AXI-Stream source and read by the AXI W channel.

```
Write side: s_axis_tdata/tvalid/tlast → FIFO input (s_axis ready = s_axis_tready = s2mm tready)
Read side:  fifo_rd_data/valid/last → m_axi_wdata/wvalid source
Occupancy:  fifo_occupancy monitored to gate ST_WAIT_FIFO → ST_ISSUE_ADDR transition
Flush:      sw_reset → flush
```

See [axi_stream_fifo.md](axi_stream_fifo.md).

---

## 11. Effect on the Whole System

### Data Flow

`s2mm_engine` is the **sink** for image data — it is the last stage before data lands in DDR. Correctness of the written frame depends on:

1. The upstream source providing exactly `HSIZE × VSIZE` bytes per frame (enforced by `stat_lenerr` detection)
2. The DDR address range not overlapping with the MM2S source region (software responsibility)

### Interaction with dmac_csr

- `stat_lenerr` — unique to S2MM — maps to DMASR bit [16]. If enabled via ERR_IRQ_EN, it generates an interrupt on packet-length mismatch.
- `stat_halted` — gates CPU writes to S2MM_DA/HSIZE/VSIZE/STRIDE

### Interaction with mm2s_engine

The two engines are independent. However, a loopback system (MM2S → processing → S2MM) creates a data-rate coupling: if S2MM stalls (FIFO full, interconnect slow), it backpressures the processing pipeline, which backpressures MM2S via `m_axis_mm2s_tready=0`.

### ST_WAIT_FIFO Latency

This state can introduce per-burst latency equal to the time it takes the upstream source to fill the FIFO with `required_beats` words. For a high-rate stream (e.g., 100 Mpix/s at 32-bit), this delay is negligible. For a bursty or slow source, this can cause the S2MM engine to pipeline stalls, increasing total frame write time.

To minimize ST_WAIT_FIFO wait time, increase `FIFO_DEPTH` or keep the upstream source running at full speed.

---

## 12. Differences from mm2s_engine

| Feature | mm2s_engine | s2mm_engine |
|---------|-------------|-------------|
| AXI channels | AR + R | AW + W + B |
| FSM states | 6 | 8 |
| FIFO role | Output buffer (AXI→stream) | Input buffer (stream→AXI) |
| FIFO level check | Not needed (R data arrives naturally) | ST_WAIT_FIFO gate before issuing AW |
| TLAST generation | Must generate one per frame | Must verify one received per frame |
| Error source | R channel rresp | B channel bresp + TLAST mismatch |
| Outstanding tracking | Not needed (one burst at a time) | outstanding_cnt ≤ MAX_OUTSTANDING |
| WLAST | N/A | Combinatorial from burst_beats_left |

---

## 13. Update Log

| Date | Change |
|------|--------|
| 2026-06-05 | Initial implementation |
| 2026-06-07 | Fixed WLAST to remove m_axi_wready dependency (AXI protocol violation) |
| 2026-06-07 | Fixed WVALID leak at burst end |
| 2026-06-17 | Reviewed: FSM, outstanding counter, LENERR detection confirmed correct |
| 2026-06-21 | Updated to match RTL: documented `run` rising-edge start (`run && !run_d`), corrected WVALID set/clear logic, added FIFO_ADDR_WIDTH parameter, clarified `clr_ioc` behavior |
| 2026-06-23 | Reset converted **async → synchronous** for all four sequential blocks (`outstanding_cnt`, `m_axi_wvalid`, FSM state, FSM datapath): `always @(posedge clk)` with `if (!rst_n \|\| sw_reset)` inside. Required because `state` and `m_axi_wvalid` feed the FIFO BRAM-control cone via `fifo_rd_ready = (state==ST_WRITE_DATA) && m_axi_wvalid && m_axi_wready` — async reset there violates DRC `REQP-1839`. `rst_n` already clk-synchronized so behavior is unchanged. |
