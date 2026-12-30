# mm2s_engine — Sub-Module Specification

**File**: `sources_1/new/mm2s_engine.v`  
**Last updated**: 2026-06-21

---

## 1. Introduction

`mm2s_engine` (Memory-to-Stream engine) implements the **read channel** of the DMA Bridge. It fetches a 2D image frame from DDR memory using AXI4 burst reads and emits the pixel data as an AXI4-Stream to a downstream processing pipeline.

The key design goals are:

- Respect the AXI4 specification's 4KB boundary rule on every burst
- Support 2D raster addressing with configurable stride (allowing non-contiguous frame rows in DDR)
- Decouple the AXI read bus from the stream output using an internal FIFO
- Assert `TLAST` exactly once per frame on the output stream
- Support a circular (auto-restart) mode for continuous frame streaming without CPU intervention
- Launch exactly **one frame per `run` assertion** in non-circular mode, using rising-edge detection on `run`

The engine uses a **6-state FSM** with a 3-always-block structure (sequential state, combinatorial next-state, sequential datapath), as required by the project coding conventions.

---

## 2. Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `ADDR_WIDTH` | 32 | AXI address bus width |
| `DATA_WIDTH` | 32 | AXI/stream data bus width in bits |
| `MAX_BURST` | 256 | Maximum AXI4 burst length in beats |
| `FIFO_DEPTH` | 512 | Depth of the output data FIFO (must be power-of-2) |
| `FIFO_ADDR_WIDTH` | 9 | FIFO pointer width; must equal log2(FIFO_DEPTH) |

Derived: `BYTES_PER_BEAT = DATA_WIDTH / 8`. With defaults: 4 bytes/beat.

---

## 3. Port Interface

### 3.1 CSR Configuration Inputs

| Port | Width | Description |
|------|-------|-------------|
| `run` | 1 | Run/Stop. A **rising edge** (`run && !run_d`) launches one frame; level is re-sampled at frame end for circular continuation |
| `sw_reset` | 1 | 1-cycle pulse: abort transfer, flush FIFO, return to IDLE |
| `cfg_circular` | 1 | 1 = auto-restart next frame at end of current frame |
| `cfg_sa` | ADDR_WIDTH | Source address: DDR start of frame (line 0, byte 0) |
| `cfg_hsize` | 16 | Horizontal size: bytes per raster line |
| `cfg_vsize` | 16 | Vertical size: number of lines per frame |
| `cfg_stride` | 16 | Stride: bytes between consecutive line start addresses |

### 3.2 Status Outputs (to dmac_csr)

| Port | Type | Description |
|------|------|-------------|
| `stat_halted` | Level | 1 when engine is stopped and not processing |
| `stat_idle` | Level | 1 when engine has no active transfer |
| `stat_ioc` | Pulse | 1-cycle pulse at frame completion |
| `stat_decerr` | Pulse | 1-cycle pulse on AXI DECERR response |
| `stat_slverr` | Pulse | 1-cycle pulse on AXI SLVERR response |

All `stat_*` pulses default to `0` every cycle and are set for exactly one cycle.

### 3.3 AXI4 Read Master

Only AR and R channels — no write capability.

**AR channel** (driven by engine):

| Port | Width | Description |
|------|-------|-------------|
| `m_axi_araddr` | ADDR_WIDTH | Burst start address (computed by addr_prep_4kb) |
| `m_axi_arlen` | 8 | Burst length minus 1 (ARLEN from addr_prep_4kb) |
| `m_axi_arsize` | 3 | Beat size = log2(BYTES_PER_BEAT) |
| `m_axi_arburst` | 2 | Always `2'b01` (INCR) |
| `m_axi_arvalid` | 1 | Address valid |

`m_axi_arready` (input from interconnect): handshake completes when both valid and ready.

**R channel** (driven by interconnect):

| Port | Width | Description |
|------|-------|-------------|
| `m_axi_rdata` | DATA_WIDTH | Read data beat |
| `m_axi_rresp` | 2 | Response: OKAY=00, EXOKAY=01, SLVERR=10, DECERR=11 |
| `m_axi_rlast` | 1 | Last beat of the burst |
| `m_axi_rvalid` | 1 | Data valid |
| `m_axi_rready` | 1 | Output: tied to `fifo_wr_ready` (FIFO backpressure) |

### 3.4 AXI4-Stream Master Output

| Port | Width | Description |
|------|-------|-------------|
| `m_axis_tdata` | DATA_WIDTH | Pixel data |
| `m_axis_tvalid` | 1 | Output valid (= FIFO pipeline register valid) |
| `m_axis_tlast` | 1 | 1 on the last beat of the entire frame |
| `m_axis_tready` | 1 | Input from downstream: backpressure |

---

## 4. FSM Description

### 4.1 State Encoding

```verilog
ST_IDLE        = 3'd0
ST_PREP_ADDR   = 3'd1
ST_ISSUE_ADDR  = 3'd2
ST_READ_DATA   = 3'd3
ST_CHECK_LINE  = 3'd4
ST_UPDATE_LINE = 3'd5
```

### 4.2 State Transition Diagram

```
              sw_reset / !rst_n
                    │
                    ▼
             ┌─────────────┐
             │   ST_IDLE   │◄────────────────────────────────────────┐
             └──────┬──────┘                                         │
                    │ run rising edge (run && !run_d)                 │
                    │ (load geometry, set prep_in_valid)             │
                    ▼                                                 │
             ┌─────────────┐                                         │
          ┌─►│ST_PREP_ADDR │  (assert prep_in_valid=1)              │
          │  └──────┬──────┘                                         │
          │         │ prep_valid=1                                   │
          │         ▼                                                 │
          │  ┌──────────────┐                                         │
          │  │ST_ISSUE_ADDR │  (latch araddr/arlen, assert arvalid)  │
          │  └──────┬───────┘                                         │
          │         │ arvalid && arready                             │
          │         ▼                                                 │
          │  ┌──────────────┐                                         │
          │  │ ST_READ_DATA │  (receive R beats, fill FIFO)          │
          │  └──────┬───────┘                                         │
          │         │ rvalid && rready && rlast                      │
          │         ▼                                                 │
          │  ┌──────────────┐                                         │
          │  │ST_CHECK_LINE │                                         │
          │  └──────┬───────┘                                         │
          │  line_bytes_rem>0 │  line_bytes_rem==0                   │
          └──────────────────┘         │                             │
                                        ▼                             │
                                ┌───────────────┐                    │
                                │ST_UPDATE_LINE │                    │
                                └──────┬────────┘                    │
                         lines_rem>0   │  lines_rem==0               │
                         prep_in_valid │  (stat_ioc pulse)           │
                                       │                             │
                              circular && run ──────────────► ST_PREP_ADDR
                              else ─────────────────────────► ST_IDLE
```

### 4.3 Per-State Datapath Actions

**ST_IDLE**
- Outputs: `stat_halted = ~run`, `stat_idle = 1`, `m_axi_arvalid = 0`
- On the **rising edge of `run`** (`run && !run_d`):
  - Loads `line_addr = cfg_sa`, `cur_addr = cfg_sa`
  - `line_bytes_rem = cfg_hsize`, `lines_rem = cfg_vsize - 1`
  - Asserts `prep_in_valid = 1` (triggers addr_prep_4kb pipeline)
  - Clears `stat_idle`, `stat_halted`

> **Rising-edge start**: `run_d` registers `run` every cycle. Both the combinatorial next-state (`ST_IDLE → ST_PREP_ADDR`) and the datapath load are gated on `run && !run_d`, so a non-circular transfer runs exactly once per `run` assertion even if software leaves `run` high.

**ST_PREP_ADDR**
- Holds `prep_in_valid = 1` continuously
- Waits for `prep_valid` from `addr_prep_4kb` (arrives next cycle, 1-cycle latency)

**ST_ISSUE_ADDR**
- On `prep_valid && !m_axi_arvalid`: latches `prep_addr/len/size` into AR registers, asserts `m_axi_arvalid`
- On `arvalid && arready`: deasserts `m_axi_arvalid`
- Transitions on handshake completion

**ST_READ_DATA**
- Per `m_axi_rvalid && m_axi_rready` beat:
  - `cur_addr += BYTES_PER_BEAT`
  - `line_bytes_rem -= BYTES_PER_BEAT` (floor at 0)
  - Error detection: rresp → stat_decerr / stat_slverr pulses
- FIFO write: `fifo_wr_valid = rvalid && rready` (registered one cycle)
- FIFO tlast: `fifo_wr_last = is_last_beat_of_frame` (see TLAST section)
- Transitions on `rlast` (end of current burst, not end of line/frame)

**ST_CHECK_LINE**
- If `line_bytes_rem > 0`: assert `prep_in_valid`, go back to ST_PREP_ADDR (more bursts needed for this line)
- If `line_bytes_rem == 0`: go to ST_UPDATE_LINE

**ST_UPDATE_LINE**
- `line_addr += cfg_stride`
- `cur_addr = line_addr + cfg_stride` (new line start)
- `line_bytes_rem = cfg_hsize`
- If `lines_rem > 0`: `lines_rem--`, assert `prep_in_valid`, go to ST_PREP_ADDR
- If `lines_rem == 0`: frame done
  - Assert `stat_ioc` pulse
  - Circular mode: reload geometry, go to ST_PREP_ADDR
  - Normal mode: `stat_idle=1`, `stat_halted=~run`, go to ST_IDLE

---

## 5. TLAST Generation

The output stream must assert `m_axis_tlast` exactly once per frame — on the last data beat — regardless of how many AXI bursts the frame was split into.

The last-beat condition is derived **directly from the 2D geometry counters** (no separate byte-total counter, no multiplier). The frame's final beat is the final beat of the final line:

```verilog
wire is_last_beat_of_frame;
assign is_last_beat_of_frame = (lines_rem == 16'h0) &&
                               (line_bytes_rem <= BYTES_PER_BEAT) &&
                               m_axi_rvalid && fifo_wr_ready;
```

- `lines_rem == 0` — this is the last line of the frame
- `line_bytes_rem <= BYTES_PER_BEAT` — this is the last beat of that line
- `m_axi_rvalid && fifo_wr_ready` — a beat is actually being accepted into the FIFO

The flag is registered alongside the FIFO write so it stays aligned with `fifo_wr_valid`:

```verilog
fifo_wr_valid <= m_axi_rvalid && m_axi_rready;
fifo_wr_last  <= is_last_beat_of_frame;
```

The FIFO stores `tlast` alongside `tdata` (packed in the memory slot). When the FIFO emits that entry, `m_axis_tlast` goes high.

> **Note**: Because TLAST is computed from the same `lines_rem` / `line_bytes_rem` counters that drive addressing, no 32-bit `total_bytes_rem` register and no 16×16 multiplier are needed. Frame size is bounded only by the 16-bit HSIZE and VSIZE fields.

---

## 6. Backpressure Handling

The FIFO provides natural backpressure:

```verilog
m_axi_rready = fifo_wr_ready   // = s_axis_tready of the FIFO
```

When the downstream stream consumer stops accepting data (`m_axis_tready=0`), the FIFO fills up, `fifo_wr_ready` falls, and `m_axi_rready=0` stalls the AXI read data channel. The AXI interconnect holds `rvalid` and waits.

The AR channel is **not** affected by backpressure directly — the engine will not issue a new AR until the previous burst's `rlast` is received (engine stays in ST_READ_DATA until then).

---

## 7. Error Handling

| Condition | Detection | Response |
|-----------|-----------|----------|
| AXI DECERR | `m_axi_rresp == 2'b11` on any R beat | `stat_decerr` 1-cycle pulse |
| AXI SLVERR | `m_axi_rresp == 2'b10` on any R beat | `stat_slverr` 1-cycle pulse |

The engine **does not abort** on error. It continues reading remaining beats from the burst (to maintain AXI protocol compliance — you cannot drop a burst mid-flight). Error recovery is the CPU's responsibility via software reset (DMACR[2]).

---

## 8. Circular Mode

When `cfg_circular=1` and `run=1`, the frame-completion path reloads geometry from `cfg_*` and re-enters `ST_PREP_ADDR`:

```verilog
if (cfg_circular && run) begin
    line_addr       <= cfg_sa;
    cur_addr        <= cfg_sa;
    line_bytes_rem  <= cfg_hsize;
    lines_rem       <= cfg_vsize - 1;
    prep_in_valid   <= 1'b1;
end
```

`stat_ioc` still fires every frame in circular mode, providing a per-frame interrupt for the CPU.

Exiting circular mode: de-assert `run`. The engine completes the current frame, sees `!(cfg_circular && run)` at ST_UPDATE_LINE, and transitions to ST_IDLE.

---

## 9. Sub-Module Instances

### addr_prep_4kb (u_prep)

Computes safe burst length for the next AXI read, respecting 4KB boundaries.
- Input: `cur_addr`, `line_bytes_rem`
- Output: `prep_addr`, `prep_burst_len`, `prep_burst_size`, `prep_valid`
- Latency: 1 clock cycle

See [addr_prep_4kb.md](addr_prep_4kb.md) for full details.

### axi_stream_fifo (u_fifo)

Decouples the AXI read data bus from the stream output. The FIFO is written by the AXI R channel and read by the downstream AXI-Stream consumer.

```
Write side: m_axi_rdata → s_axis_tdata, fifo_wr_valid/last → s_axis_tvalid/tlast
Read side:  m_axis_tdata/tvalid/tlast/tready (exposed directly at top-level port)
Flush:      sw_reset → flush (clears FIFO on software reset)
```

See [axi_stream_fifo.md](axi_stream_fifo.md) for full details.

---

## 10. Effect on the Whole System

### Data Flow

`mm2s_engine` is the **source** of image data in the system. Its output (`m_axis_mm2s_*`) feeds directly into the downstream video pipeline (ISP, neural network accelerator, display controller, etc.). The `tlast` signal on that stream tells the downstream IP when a complete frame has arrived.

### Throughput Limiting Factors

1. **AXI interconnect latency**: AR-to-first-R-beat latency adds cycles at the start of each burst
2. **FIFO full / downstream stall**: if the stream consumer is slow, the FIFO fills, stalling the AXI read bus
3. **4KB split overhead**: a line crossing a 4KB boundary requires two bursts instead of one, adding ~2 cycles of overhead per boundary crossing

### Interaction with dmac_csr

- `stat_ioc` pulse → CDC synchronizer → IOC sticky bit → `irq` (notifies CPU that frame is done)
- `stat_halted` level → gates CPU writes to SA/HSIZE/VSIZE/STRIDE (config lock)
- `run` input: if CPU writes RS=0 while a transfer is active, the engine completes the current frame before stopping (run is checked at ST_UPDATE_LINE, not mid-transfer)

### Interaction with s2mm_engine

The two engines are independent. A common use case is loopback: MM2S reads from DDR → stream → processing → S2MM writes back to a different DDR region. They share the same `clk` and `rst_n` but have separate AXI master ports and separate FIFOs.

---

## 11. Update Log

| Date | Change |
|------|--------|
| 2026-06-05 | Initial implementation |
| 2026-06-17 | Reviewed: FSM, TLAST logic, backpressure, circular mode confirmed correct |
| 2026-06-21 | Updated to match RTL: TLAST now derived from `is_last_beat_of_frame` (lines_rem/line_bytes_rem), removed obsolete `total_bytes_rem` 32-bit counter + multiplier; documented `run` rising-edge start (`run && !run_d`); added FIFO_ADDR_WIDTH parameter |
| 2026-06-23 | Reset converted **async → synchronous** for both sequential blocks (FSM state + datapath): `always @(posedge clk)` with `if (!rst_n \|\| sw_reset)` inside. Required because `state` feeds the FIFO BRAM-control cone via the read handshake — async reset there violates DRC `REQP-1839`. `rst_n` is already clk-synchronized (proc_sys_reset) so behavior is unchanged. |
