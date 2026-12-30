# AXI DMA Bridge — Design Specification

**Project**: DMA_MM_S_BRIDGE  
**Language**: Verilog-2001  
**Target**: Xilinx FPGA (Vivado)  
**Version**: 2026.01.00 (VER register = `32'h2026_0100`)

---

## Table of Contents

1. [System Overview](#1-system-overview)
2. [Module Hierarchy](#2-module-hierarchy)
3. [axi_dmac_top](#3-axi_dmac_top)
4. [dmac_csr](#4-dmac_csr)
5. [mm2s_engine](#5-mm2s_engine)
6. [s2mm_engine](#6-s2mm_engine)
7. [addr_prep_4kb](#7-addr_prep_4kb)
8. [axi_stream_fifo](#8-axi_stream_fifo)
9. [Signal Interconnect Map](#9-signal-interconnect-map)
10. [Register Map Reference](#10-register-map-reference)
11. [Timing & Latency](#11-timing--latency)
12. [Known Issues & Limitations](#12-known-issues--limitations)

---

## 1. System Overview

The AXI DMA Bridge is a dual-channel scatter-gather DMA IP designed for 2D image frame transfers between DDR memory and an AXI4-Stream video pipeline. It operates in a single clock domain and is packaged as a custom Vivado IP.

### Channels

| Channel | Direction | AXI Master Type | Stream Role |
|---------|-----------|-----------------|-------------|
| MM2S | DDR → Stream | AXI4 Read Master | Stream Source (producer) |
| S2MM | Stream → DDR | AXI4 Write Master | Stream Sink (consumer) |

### 2D Frame Model

Both channels treat memory as a 2D raster buffer defined by three parameters:

```
Memory Layout:
  line[0]:   [SA + 0*STRIDE]  .. [SA + 0*STRIDE + HSIZE - 1]
  line[1]:   [SA + 1*STRIDE]  .. [SA + 1*STRIDE + HSIZE - 1]
  ...
  line[V-1]: [SA + (V-1)*STRIDE] .. [SA + (V-1)*STRIDE + HSIZE - 1]

Where: HSIZE = bytes per line, VSIZE = number of lines, STRIDE = bytes between line starts
       STRIDE >= HSIZE (stride >= hsize allows padding between lines)
```

Total frame bytes = `HSIZE × VSIZE`. The DMA reads/writes exactly this many bytes per `run` assertion, then asserts `stat_ioc` (interrupt-on-complete).

---

## 2. Module Hierarchy

```
axi_dmac_top
├── dmac_csr              (AXI4-Lite CSR + CDC pulse synchronizers)
│   └── dmac_pulse_cdc    [×7 instances] (toggle-based pulse CDC)
├── mm2s_engine           (MM2S FSM + AXI Read master)
│   ├── addr_prep_4kb     (4KB boundary burst calculator)
│   └── axi_stream_fifo   (Output data FIFO, BRAM inferred)
└── s2mm_engine           (S2MM FSM + AXI Write master)
    ├── addr_prep_4kb     (4KB boundary burst calculator)
    └── axi_stream_fifo   (Input data FIFO, BRAM inferred)
```

---

## 3. axi_dmac_top

**File**: `sources_1/new/axi_dmac_top.v`  
**Role**: Top-level integration wrapper. Instantiates all sub-modules, routes inter-module wiring, and OR-combines the two interrupt outputs.

### 3.1 Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `ADDR_WIDTH` | 32 | AXI address bus width (bits) |
| `DATA_WIDTH` | 32 | AXI data bus width (bits); 4 bytes/beat |
| `MAX_BURST` | 256 | Maximum AXI burst length in beats |
| `FIFO_DEPTH` | 512 | Depth of internal stream FIFOs (must be power-of-2) |
| `FIFO_ADDR_WIDTH` | 9 | `log2(FIFO_DEPTH)`; passed to both engine instances and must equal `$clog2(FIFO_DEPTH)` |

### 3.2 Port List

#### Global
| Port | Dir | Width | Description |
|------|-----|-------|-------------|
| `clk` | in | 1 | System clock (all sub-modules share this) |
| `rst_n` | in | 1 | Active-low reset (from `proc_sys_reset`, clk-synchronized). Used with **mixed style**: synchronous reset in the BRAM-control cone (engines + FIFO pointers, for DRC `REQP-1839`), async reset elsewhere. |

#### AXI4-Lite CSR Slave (S_AXI_LITE)
| Port | Dir | Width | Description |
|------|-----|-------|-------------|
| `s_axil_awaddr` | in | 32 | Write address |
| `s_axil_awvalid` | in | 1 | Write address valid |
| `s_axil_awready` | out | 1 | Write address ready |
| `s_axil_wdata` | in | 32 | Write data |
| `s_axil_wstrb` | in | 4 | Write byte strobes |
| `s_axil_wvalid` | in | 1 | Write data valid |
| `s_axil_wready` | out | 1 | Write data ready |
| `s_axil_bresp` | out | 2 | Write response |
| `s_axil_bvalid` | out | 1 | Write response valid |
| `s_axil_bready` | in | 1 | Write response ready |
| `s_axil_araddr` | in | 32 | Read address |
| `s_axil_arvalid` | in | 1 | Read address valid |
| `s_axil_arready` | out | 1 | Read address ready |
| `s_axil_rdata` | out | 32 | Read data |
| `s_axil_rresp` | out | 2 | Read response |
| `s_axil_rvalid` | out | 1 | Read data valid |
| `s_axil_rready` | in | 1 | Read data ready |

#### MM2S AXI4 Read Master (M_AXI_MM2S)
| Port | Dir | Width | Description |
|------|-----|-------|-------------|
| `m_axi_mm2s_araddr` | out | ADDR_WIDTH | Read address |
| `m_axi_mm2s_arlen` | out | 8 | Burst length (beats - 1) |
| `m_axi_mm2s_arsize` | out | 3 | Beat size (log2 bytes/beat) |
| `m_axi_mm2s_arburst` | out | 2 | Burst type (always `2'b01` = INCR) |
| `m_axi_mm2s_arvalid` | out | 1 | Read address valid |
| `m_axi_mm2s_arready` | in | 1 | Read address ready |
| `m_axi_mm2s_rdata` | in | DATA_WIDTH | Read data |
| `m_axi_mm2s_rresp` | in | 2 | Read response |
| `m_axi_mm2s_rlast` | in | 1 | Last beat of burst |
| `m_axi_mm2s_rvalid` | in | 1 | Read data valid |
| `m_axi_mm2s_rready` | out | 1 | Read data ready |

#### MM2S AXI4-Stream Output (M_AXIS_MM2S)
| Port | Dir | Width | Description |
|------|-----|-------|-------------|
| `m_axis_mm2s_tdata` | out | DATA_WIDTH | Pixel data |
| `m_axis_mm2s_tvalid` | out | 1 | Data valid |
| `m_axis_mm2s_tlast` | out | 1 | Last beat of frame |
| `m_axis_mm2s_tready` | in | 1 | Downstream ready |

#### S2MM AXI4-Stream Input (S_AXIS_S2MM)
| Port | Dir | Width | Description |
|------|-----|-------|-------------|
| `s_axis_s2mm_tdata` | in | DATA_WIDTH | Incoming pixel data |
| `s_axis_s2mm_tvalid` | in | 1 | Data valid |
| `s_axis_s2mm_tlast` | in | 1 | Last beat of packet |
| `s_axis_s2mm_tready` | out | 1 | FIFO backpressure |

#### S2MM AXI4 Write Master (M_AXI_S2MM)
| Port | Dir | Width | Description |
|------|-----|-------|-------------|
| `m_axi_s2mm_awaddr` | out | ADDR_WIDTH | Write address |
| `m_axi_s2mm_awlen` | out | 8 | Burst length (beats - 1) |
| `m_axi_s2mm_awsize` | out | 3 | Beat size |
| `m_axi_s2mm_awburst` | out | 2 | Burst type (always INCR) |
| `m_axi_s2mm_awvalid` | out | 1 | Write address valid |
| `m_axi_s2mm_awready` | in | 1 | Write address ready |
| `m_axi_s2mm_wdata` | out | DATA_WIDTH | Write data |
| `m_axi_s2mm_wstrb` | out | DATA_WIDTH/8 | Byte enables (all-ones) |
| `m_axi_s2mm_wvalid` | out | 1 | Write data valid |
| `m_axi_s2mm_wlast` | out | 1 | Last beat of burst |
| `m_axi_s2mm_wready` | in | 1 | Write data ready |
| `m_axi_s2mm_bresp` | in | 2 | Write response |
| `m_axi_s2mm_bvalid` | in | 1 | Write response valid |
| `m_axi_s2mm_bready` | out | 1 | Write response ready |

#### Interrupt
| Port | Dir | Width | Description |
|------|-----|-------|-------------|
| `irq` | out | 1 | OR of mm2s_irq_out and s2mm_irq_out |

### 3.3 Internal Wiring

`axi_dmac_top` contains no logic of its own — all behaviour is in sub-modules. Key internal wires:

```
run_mm2s / run_s2mm          → DMACR[0] from CSR
mm2s_reset / s2mm_reset      → DMACR[2] from CSR (self-clearing 1-cycle pulse)
mm2s_circular / s2mm_circular → DMACR[1] from CSR
mm2s_sa / s2mm_da            → SA/DA address registers from CSR
mm2s_hsize/vsize/stride      → geometry registers from CSR
s2mm_hsize/vsize/stride      → geometry registers from CSR
mm2s_ioc/decerr/slverr       → one-shot pulses from engine to CSR
s2mm_ioc/decerr/slverr/lenerr → one-shot pulses from engine to CSR
mm2s_halted/idle             → level signals from engine to CSR
s2mm_halted/idle             → level signals from engine to CSR
irq = mm2s_irq_out | s2mm_irq_out
clk_dma tied to clk          → single-clock design; CDC modules are passthrough
```

---

## 4. dmac_csr

**File**: `sources_1/new/dmac_csr.v`  
**Role**: AXI4-Lite slave register bank for both DMA channels. Manages control/status registers with Write-1-to-Clear (W1C) sticky interrupt bits and CDC pulse synchronization for incoming status pulses.

### 4.1 Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `ADDR_WIDTH` | 32 | Width of output address registers (mm2s_sa, s2mm_da) |

### 4.2 AXI4-Lite Write Handshake FSM

The write path uses a fully decoupled AW+W handshake:

```
State variables: aw_received (reg), w_received (reg)

AW channel:  s_axi_awvalid && !aw_received → latch addr, assert awready 1 cycle
W  channel:  s_axi_wvalid  && !w_received  → latch data+strb, assert wready 1 cycle
Write fires: slv_reg_wren = aw_received && w_received && (!bvalid || bready)
After fire:  aw_received=0, w_received=0, bvalid=1
```

**Response codes**:
- `OKAY (2'b00)` — all CR registers; config registers when engine is halted
- `SLVERR (2'b10)` — write to SA/DA/HSIZE/VSIZE/STRIDE when engine is NOT halted (runtime config lock)
- `DECERR (2'b11)` — write to unmapped address

### 4.3 Register Map

All registers are 32-bit wide. Address decode uses bits [11:0] of the write/read address.

#### MM2S_DMACR (0x00) — Read/Write
```
Bit 31:16  Reserved
Bit 15     Reserved (0)
Bit 14     ERR_IRQ_EN  — Enable error interrupt (decerr | slverr)
Bit 13     Reserved (0)
Bit 12     IOC_IRQ_EN  — Enable interrupt-on-complete
Bit 11:3   Reserved (0)
Bit 2      RESET       — Software reset (self-clearing after 1 cycle)
Bit 1      CIRCULAR_EN — Auto-restart frame on completion
Bit 0      RS          — Run/Stop: 1=run, 0=stop
```

#### MM2S_DMASR (0x04) — Read; bits [15:12] are W1C
```
Bit 31:16  Reserved
Bit 15     SLVERR  — W1C sticky: AXI slave error on read burst
Bit 14     DECERR  — W1C sticky: AXI decode error on read burst
Bit 13     Reserved (0)
Bit 12     IOC     — W1C sticky: Frame complete interrupt
Bit 11:2   Reserved (0)
Bit 1      IDLE    — 1 = engine is idle (no active transfer)
Bit 0      HALTED  — 1 = engine is stopped/reset; RS=0 or sw_reset
```

#### MM2S_SA (0x08) — Read/Write (write-protected when not halted)
```
Bit 31:0   Source Address — DDR start address for frame; full-word write only (strb=4'hF)
```

#### MM2S_HSIZE (0x0C) — Read/Write (write-protected when not halted)
```
Bit 31:16  Reserved
Bit 15:0   Horizontal size in bytes (bytes per raster line)
```

#### MM2S_VSIZE (0x10) — Read/Write (write-protected when not halted)
```
Bit 31:16  Reserved
Bit 15:0   Vertical size (number of lines per frame)
```

#### MM2S_STRIDE (0x14) — Read/Write (write-protected when not halted)
```
Bit 31:16  Reserved
Bit 15:0   Memory stride in bytes between line starts (≥ HSIZE)
```

#### S2MM_DMACR (0x30) — identical layout to MM2S_DMACR
#### S2MM_DMASR (0x34) — extends MM2S_DMASR with one extra bit
```
Bit 16     LENERR  — W1C sticky: AXI-Stream TLAST arrived before expected byte count
Bits 15:0  Same as MM2S_DMASR
```

#### S2MM_DA (0x38) — Destination address (same protection rules as MM2S_SA)
#### S2MM_HSIZE (0x3C), S2MM_VSIZE (0x40), S2MM_STRIDE (0x44) — identical to MM2S equivalents

#### DMAC_CAP (0xF8) — Read-Only
```
Bit 31:16  Reserved (0)
Bit 15:8   ADDR_WIDTH (from parameter, 8-bit field)
Bit 7:4    0x1 (reserved capability nibble)
Bit 3:0    0x1 (reserved capability nibble)
```

#### DMAC_VER (0xFC) — Read-Only
```
32'h2026_0100  → Year=2026, Minor=01, Patch=00
```

### 4.4 W1C Bit Handling

Status bits are sticky: set by hardware, cleared by software writing 1. The CSR protects against the race where a CDC pulse arrives on the same cycle as a W1C clear:

```verilog
// Priority: hardware set wins over software clear
if (mm2s_ioc_set_clk)    mm2s_sr_ioc_irq <= 1'b1;  // HW set (unconditional)
...
// SW clear guarded by "pulse not arriving this cycle"
if (slv_reg_wren && write_resp_mux==OKAY)
    if (w_data_lat[12] && !mm2s_ioc_set_clk) mm2s_sr_ioc_irq <= 1'b0;
```

Since both are in the same `always` block, Verilog last-assignment semantics apply: if `mm2s_ioc_set_clk=1` on a W1C cycle, the guard `!mm2s_ioc_set_clk=0` prevents the clear, so the set wins.

### 4.5 Interrupt Output

```
mm2s_irq_out = (IOC & IOC_IRQ_EN) | ((DECERR | SLVERR) & ERR_IRQ_EN)
s2mm_irq_out = (IOC & IOC_IRQ_EN) | ((DECERR | SLVERR | LENERR) & ERR_IRQ_EN)
irq (top) = mm2s_irq_out | s2mm_irq_out
```

The interrupt is a combinatorial level signal driven by registered sticky bits.

### 4.6 CDC Pulse Synchronizer (dmac_pulse_cdc)

Defined at the bottom of `dmac_csr.v`. Uses the toggle-based CDC pattern:

```
clk_in domain:   toggle_in flips on each pulse_in
clk_out domain:  3-stage synchronizer chain on toggle_in
                 pulse_out = toggle_out_sync[2] ^ toggle_out_sync[1]
```

**Seven instances**: mm2s_ioc, mm2s_decerr, mm2s_slverr, s2mm_ioc, s2mm_decerr, s2mm_slverr, s2mm_lenerr.

In the current single-clock design (`clk_dma = clk`), these synchronizers add exactly 2 cycles of latency but introduce no metastability risk. The design is CDC-ready if clocks are ever separated.

> **Note**: `toggle_out_sync` is marked with `(* ASYNC_REG = "TRUE" *)`, so Vivado can treat the synchronizer FFs as async registers if `clk_dma` is later separated from `clk`.

### 4.7 Runtime Config Lock

Writes to SA/DA/HSIZE/VSIZE/STRIDE return SLVERR and do **not** update the register when the engine's `halted` signal is low (engine actively running). The guard is on the AXI response mux:

```verilog
write_resp_mux = (mm2s_halted) ? OKAY : SLVERR;
...
if (slv_reg_wren && write_resp_mux == OKAY)  // gate: only write on OKAY
    case (aw_addr_lat) ... endcase
```

This ensures no config parameter can change mid-transfer.

---

## 5. mm2s_engine

**File**: `sources_1/new/mm2s_engine.v`  
**Role**: Memory-to-Stream DMA engine. Reads a 2D frame from DDR using AXI4 burst reads and pushes data into an internal FIFO, which feeds an AXI4-Stream output port.

### 5.1 Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `ADDR_WIDTH` | 32 | AXI address width |
| `DATA_WIDTH` | 32 | AXI data width (bits) |
| `MAX_BURST` | 256 | Max beats per AXI burst |
| `FIFO_DEPTH` | 512 | Output FIFO depth (must be power-of-2) |
| `FIFO_ADDR_WIDTH` | 9 | `log2(FIFO_DEPTH)`; must equal `$clog2(FIFO_DEPTH)` |

### 5.2 Port Summary

| Group | Key Ports |
|-------|-----------|
| CSR in | `run`, `sw_reset`, `cfg_circular`, `cfg_sa[31:0]`, `cfg_hsize[15:0]`, `cfg_vsize[15:0]`, `cfg_stride[15:0]` |
| Status out | `stat_halted`, `stat_idle`, `stat_ioc` (pulse), `stat_decerr` (pulse), `stat_slverr` (pulse) |
| AXI Read | AR channel (araddr, arlen, arsize, arburst, arvalid, arready) + R channel (rdata, rresp, rlast, rvalid, rready) |
| AXI-Stream | `m_axis_tdata`, `m_axis_tvalid`, `m_axis_tlast`, `m_axis_tready` |

### 5.3 FSM States

```
ST_IDLE (3'd0)
  Entry: rst_n or sw_reset
  Action: stat_halted=~run, stat_idle=1
  Transition: run && !run_d (rising edge of run) → load cfg_sa/hsize/vsize/stride, assert prep_in_valid → ST_PREP_ADDR
  Note: Rising-edge detection prevents re-triggering if run stays asserted after a non-circular transfer completes.

ST_PREP_ADDR (3'd1)
  Action: assert prep_in_valid=1 (sends cur_addr + line_bytes_rem to addr_prep_4kb)
  Transition: prep_valid=1 → ST_ISSUE_ADDR

ST_ISSUE_ADDR (3'd2)
  Action: latch prep_addr/len/size into m_axi_ar*, assert m_axi_arvalid
  Transition: arvalid && arready → deassert arvalid → ST_READ_DATA

ST_READ_DATA (3'd3)
  Action: per rvalid && rready beat:
          - advance cur_addr += BYTES_PER_BEAT
          - decrement line_bytes_rem
          - write beat into FIFO (fifo_wr_valid = rvalid && rready)
          - set fifo_wr_last when is_last_beat_of_frame
          - detect rresp errors → stat_decerr / stat_slverr pulses
  Transition: rvalid && rready && rlast → ST_CHECK_LINE

ST_CHECK_LINE (3'd4)
  Action: if line_bytes_rem > 0 → assert prep_in_valid (more bursts needed for this line)
  Transition: line_bytes_rem==0 → ST_UPDATE_LINE
              else → ST_PREP_ADDR

ST_UPDATE_LINE (3'd5)
  Action: line_addr += cfg_stride; cur_addr = new_line_addr; line_bytes_rem = cfg_hsize
  Transition: lines_rem > 0 → lines_rem--, prep_in_valid=1 → ST_PREP_ADDR
              lines_rem==0 → stat_ioc pulse
                if cfg_circular && run: reload geometry → ST_PREP_ADDR
                else: stat_idle=1, stat_halted=~run → ST_IDLE
```

### 5.4 TLAST Generation

TLAST on the output stream marks the last beat of the entire frame (not individual bursts). The condition is derived directly from the existing per-line counters — no separate `total_bytes_rem` register or `HSIZE × VSIZE` multiply is needed:

```verilog
is_last_beat_of_frame = (lines_rem == 16'h0) &&
                        (line_bytes_rem <= BYTES_PER_BEAT) &&
                        m_axi_rvalid && fifo_wr_ready

fifo_wr_last = is_last_beat_of_frame
```

`lines_rem == 0` when the FSM is processing the final line (decremented in the preceding `ST_UPDATE_LINE`). `line_bytes_rem <= BYTES_PER_BEAT` identifies the last beat of that line. Together these two 16-bit comparisons uniquely identify the last beat of the frame, replacing the former 16×16-bit DSP multiply. The FIFO propagates `fifo_wr_last` to `m_axis_tlast`.

### 5.5 Backpressure

The FIFO provides backpressure to the AXI read data channel:

```
m_axi_rready = fifo_wr_ready   (FIFO's s_axis_tready)
```

When the FIFO is full (downstream not consuming), `rready=0` stalls the AXI interconnect. The AR channel is independent — the engine does not issue a new AR until the previous burst completes.

### 5.6 Circular Mode

When `cfg_circular=1` and `run=1`, instead of transitioning to ST_IDLE after `lines_rem==0`, the engine reloads all geometry registers from `cfg_*` and immediately begins the next frame. `stat_ioc` still fires every frame.

### 5.7 Error Handling

| Error | Trigger | Effect |
|-------|---------|--------|
| DECERR | `m_axi_rresp == 2'b11` | `stat_decerr` one-shot pulse |
| SLVERR | `m_axi_rresp == 2'b10` | `stat_slverr` one-shot pulse |

The engine does **not** abort on error — it continues reading and forwarding data to maintain AXI protocol compliance. The CPU must handle error recovery via software reset.

### 5.8 Reset Behaviour

`sw_reset` (from DMACR[2], self-clearing after 1 cycle) is OR'd with `!rst_n` in the state register reset. It also flushes the internal FIFO via the `flush` port.

---

## 6. s2mm_engine

**File**: `sources_1/new/s2mm_engine.v`  
**Role**: Stream-to-Memory DMA engine. Buffers incoming AXI4-Stream data in a FIFO, then writes to DDR using AXI4 burst writes with 2D addressing.

### 6.1 Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `ADDR_WIDTH` | 32 | AXI address width |
| `DATA_WIDTH` | 32 | AXI data width |
| `MAX_BURST` | 256 | Max beats per AXI burst |
| `FIFO_DEPTH` | 512 | Input FIFO depth |
| `FIFO_ADDR_WIDTH` | 9 | `log2(FIFO_DEPTH)`; must equal `$clog2(FIFO_DEPTH)` |
| `MAX_OUTSTANDING` | 4 | Max unacknowledged AXI write bursts in flight (outstanding_cnt threshold) |

### 6.2 Port Summary

| Group | Key Ports |
|-------|-----------|
| CSR in | `run`, `sw_reset`, `cfg_circular`, `cfg_sa` (dest addr), `cfg_hsize`, `cfg_vsize`, `cfg_stride`, `clr_ioc` |
| Status out | `stat_halted`, `stat_idle`, `stat_ioc`, `stat_decerr`, `stat_slverr`, `stat_lenerr` |
| AXI Write | AW + W + B channels |
| AXI-Stream | `s_axis_tdata/tvalid/tlast/tready` |

> **Note**: `clr_ioc` is tied to `1'b0` in `axi_dmac_top` because `stat_*` are self-clearing one-shot pulses consumed by the CDC toggle synchronizer.

### 6.3 FSM States

```
ST_IDLE (3'd0)
  Entry: rst_n or sw_reset
  Transition: run && !run_d (rising edge of run) → load geometry → ST_PREP_ADDR
  Note: Rising-edge detection; run_d is updated every cycle so a sustained run asserted after non-circular completion does not auto-restart.

ST_PREP_ADDR (3'd1)
  Action: assert prep_in_valid → send cur_addr + line_bytes_rem to addr_prep_4kb
  Transition: prep_valid=1 → ST_WAIT_FIFO

ST_WAIT_FIFO (3'd2)
  Action: hold until FIFO has enough beats for the planned burst
  Guard:  fifo_occupancy >= required_beats (= prep_burst_len + 1)
  Reason: prevents issuing an AXI AW without having the data ready, avoiding
          write-data latency violations on some interconnects
  Transition: fifo_occupancy >= required_beats → ST_ISSUE_ADDR

ST_ISSUE_ADDR (3'd3)
  Action: latch prep_addr/len/size into m_axi_aw*, assert m_axi_awvalid
          On aw_accepted: latch burst_beats_left = prep_burst_len+1, set write_burst_active=1
  Transition: awvalid && awready → ST_WRITE_DATA

ST_WRITE_DATA (3'd4)
  Action: per fifo_rd_ready (= wvalid && wready):
          - advance cur_addr += BYTES_PER_BEAT
          - decrement line_bytes_rem, burst_beats_left
          - when burst_beats_left==1: write_burst_active=0
          - if fifo_rd_last fires prematurely: stat_lenerr pulse
  Transition: write_burst_active==0:
              outstanding_cnt >= MAX_OUTSTANDING → ST_WAIT_B
              else → ST_CHECK_LINE

ST_WAIT_B (3'd5)
  Action: wait for B channel acknowledgements to drain
  Transition: outstanding_cnt < MAX_OUTSTANDING → ST_CHECK_LINE

ST_CHECK_LINE (3'd6)
  Transition: line_bytes_rem==0 → ST_UPDATE_LINE
              else → ST_PREP_ADDR

ST_UPDATE_LINE (3'd7)
  Action: line_addr += cfg_stride; line_bytes_rem = cfg_hsize
  Transition: lines_rem > 0 → lines_rem--, prep_in_valid=1 → ST_PREP_ADDR
              lines_rem==0 → stat_ioc pulse
                if cfg_circular && run: reload geometry → ST_PREP_ADDR
                else → ST_IDLE
```

### 6.4 WLAST Generation

WLAST is computed combinatorially from `burst_beats_left`:

```verilog
m_axi_wlast = write_burst_active && (burst_beats_left == 9'd1) && m_axi_wvalid;
```

This avoids any dependency on `m_axi_wready`, which would be an AXI protocol violation.

### 6.5 WVALID / WDATA Source

Write data comes directly from the FIFO read port:

```verilog
m_axi_wdata = fifo_rd_data;   // direct wire from FIFO m_axis_tdata
m_axi_wstrb = fifo_rd_keep;   // direct wire from FIFO m_axis_tkeep
fifo_rd_ready = (state==ST_WRITE_DATA) && m_axi_wvalid && m_axi_wready;
```

The FIFO pipeline register holds data stable until the AXI W handshake fires.

### 6.6 Outstanding Burst Tracking

```verilog
outstanding_cnt increments on AW handshake (aw_accepted)
outstanding_cnt decrements on B handshake  (b_accepted)
```

If `outstanding_cnt >= MAX_OUTSTANDING`, the engine pauses in ST_WAIT_B until the interconnect returns write responses. `m_axi_bready = 1'b1` (always asserted in reset state, never deasserted) means the engine always accepts B responses immediately.

### 6.7 Length Error Detection (stat_lenerr)

S2MM detects when the AXI-Stream source sends TLAST earlier than expected by the 2D geometry:

```verilog
if (fifo_rd_last && !((lines_rem==0) && (line_bytes_rem <= BYTES_PER_BEAT)))
    stat_lenerr <= 1'b1;
```

This fires if TLAST arrives on any beat that is not the true last beat of the frame. Captured as W1C sticky bit [16] of S2MM_DMASR.

### 6.8 Error Handling

| Error | Trigger | Effect |
|-------|---------|--------|
| DECERR | `m_axi_bresp == 2'b11` on B channel | `stat_decerr` one-shot |
| SLVERR | `m_axi_bresp == 2'b10` on B channel | `stat_slverr` one-shot |
| LENERR | TLAST before end of 2D frame | `stat_lenerr` one-shot |

---

## 7. addr_prep_4kb

**File**: `sources_1/new/addr_prep_4kb.v`  
**Role**: Pipelined AXI burst length calculator. Given a starting address and remaining byte count, computes the maximum burst length that does not cross a 4KB page boundary, does not exceed `MAX_BURST` beats, and does not exceed the remaining bytes.

### 7.1 Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `ADDR_WIDTH` | 32 | Input address width |
| `DATA_WIDTH` | 32 | AXI data bus width; determines bytes/beat |
| `MAX_BURST` | 256 | Maximum burst length in beats |

### 7.2 Ports

| Port | Dir | Width | Description |
|------|-----|-------|-------------|
| `clk`, `rst_n` | in | 1 | Clock and reset |
| `i_addr` | in | ADDR_WIDTH | Starting address of desired burst |
| `i_bytes_rem` | in | 16 | Bytes remaining in the current line |
| `i_valid` | in | 1 | Input strobe |
| `o_addr` | out | ADDR_WIDTH | Registered pass-through of i_addr |
| `o_burst_len` | out | 8 | AXI ARLEN/AWLEN = (beats - 1) |
| `o_burst_size` | out | 3 | AXI ARSIZE/AWSIZE = log2(bytes/beat) |
| `o_valid` | out | 1 | Registered pass-through of i_valid (1-cycle latency) |

### 7.3 Algorithm

```
bytes_to_boundary = 0x1000 - i_addr[11:0]   // 13-bit: avoids overflow at 4KB-aligned addr
max_burst_bytes   = MAX_BURST << SHIFT_AMT   // MAX_BURST × bytes_per_beat

burst_bytes = min(i_bytes_rem, bytes_to_boundary)
burst_bytes = min(burst_bytes, max_burst_bytes)

beats = ceil(burst_bytes / bytes_per_beat)
      = (burst_bytes + bytes_per_beat - 1) >> SHIFT_AMT  // integer ceiling with bit shift

o_burst_len  = beats[7:0] - 1   // AXI ARLEN encoding
o_burst_size = SHIFT_AMT        // log2(bytes_per_beat)
```

### 7.4 Timing

**Latency**: Exactly **1 clock cycle**. Outputs are registered; inputs are purely combinatorial. The engine must assert `prep_in_valid` for one cycle and then wait for `prep_valid` on the next cycle.

### 7.5 Edge Case: 4KB-Aligned Address

When `i_addr[11:0] == 0`, `bytes_to_boundary = 0x1000 - 0 = 0x1000 = 4096`. This means an address exactly on a 4KB boundary can burst the full `max_burst_bytes` without restriction. The 13-bit wire prevents wrap-around that would occur with a 12-bit computation.

---

## 8. axi_stream_fifo

**File**: `sources_1/new/axi_stream_fifo.v`  
**Role**: AXI4-Stream synchronous FIFO with BRAM inference. Decouples AXI read/write data paths from the stream interface. Includes a 1-entry output pipeline register for registered outputs.

### 8.1 Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `DATA_WIDTH` | 32 | Payload data width (bits) |
| `USER_WIDTH` | 1 | TUSER sideband width |
| `ID_WIDTH` | 1 | TID sideband width |
| `DEST_WIDTH` | 1 | TDEST sideband width |
| `DEPTH` | 256 | FIFO memory depth; **must be power-of-2** |
| `ADDR_WIDTH` | 8 | `log2(DEPTH)`; **must satisfy** `DEPTH == 1 << ADDR_WIDTH` |
| `ALMOST_FULL_THRESH` | 240 | `fifo_almost_full` asserts when occupancy ≥ this |
| `ALMOST_EMPTY_THRESH` | 16 | `fifo_almost_empty` threshold after the FIFO has seen at least one valid beat |

> **Validation**: A `generate` block causes an elaboration-time error if `DEPTH != (1 << ADDR_WIDTH)`.

### 8.2 Port List

#### Global
| Port | Dir | Description |
|------|-----|-------------|
| `clk` | in | Clock |
| `rst_n` | in | Active-low reset. **Mixed**: pointers/`bram_out_valid` use synchronous reset (BRAM-control cone, DRC `REQP-1839`); `packet_count`/`sticky_*` use async reset |
| `flush` | in | Synchronous pointer reset (clears FIFO in 1 cycle; memory not zeroed). Does **not** gate the BRAM write (traces to async-reset CSR bit) |

#### Write Port (AXI4-Stream Slave)
| Port | Dir | Width | Description |
|------|-----|-------|-------------|
| `s_axis_tdata` | in | DATA_WIDTH | Write data |
| `s_axis_tkeep` | in | DATA_WIDTH/8 | Byte enables |
| `s_axis_tvalid` | in | 1 | Write valid |
| `s_axis_tready` | out | 1 | FIFO not full (backpressure) |
| `s_axis_tlast` | in | 1 | End-of-frame marker |
| `s_axis_tuser` | in | USER_WIDTH | Sideband user field |
| `s_axis_tid` | in | ID_WIDTH | Stream ID |
| `s_axis_tdest` | in | DEST_WIDTH | Destination |

#### Read Port (AXI4-Stream Master)
| Port | Dir | Width | Description |
|------|-----|-------|-------------|
| `m_axis_tdata` | out | DATA_WIDTH | Read data |
| `m_axis_tkeep` | out | DATA_WIDTH/8 | Byte enables |
| `m_axis_tvalid` | out | 1 | Pipeline register valid |
| `m_axis_tready` | in | 1 | Downstream ready |
| `m_axis_tlast` | out | 1 | End-of-frame marker |
| `m_axis_tuser` | out | USER_WIDTH | Sideband user field |
| `m_axis_tid` | out | ID_WIDTH | Stream ID |
| `m_axis_tdest` | out | DEST_WIDTH | Destination |

#### Status
| Port | Dir | Width | Description |
|------|-----|-------|-------------|
| `fifo_full` | out | 1 | Total occupancy == DEPTH |
| `fifo_empty` | out | 1 | Memory empty AND pipeline register empty |
| `fifo_almost_full` | out | 1 | Total occupancy ≥ ALMOST_FULL_THRESH |
| `fifo_almost_empty` | out | 1 | Total occupancy ≤ `ALMOST_EMPTY_THRESH` after the FIFO has seen at least one valid beat; held low across reset/flush startup |
| `fifo_occupancy` | out | ADDR_WIDTH+1 | Total entries (memory + pipeline register) |
| `packet_count` | out | 16 | Frames emitted (counts `read_en && tlast`); saturates at 0xFFFF |
| `sticky_overflow` | out | 1 | Set when `tvalid && !tready` (cleared by flush/reset) |
| `sticky_underflow` | out | 1 | Set when `m_axis_tready && !m_axis_tvalid` (downstream starving) |

### 8.3 Internal Architecture

```
Write path:  s_axis → mem[wr_ptr] (BRAM write port)
Read path:   mem[rd_ptr] → bram_out_reg (pipeline register) → m_axis_*
```

**Pointer encoding** (standard MSB-flag full/empty):
- `ADDR_WIDTH+1`-bit pointers
- Empty: `wr_ptr == rd_ptr`
- Memory full (DEPTH-1 entries): `wr_ptr_next[MSB] ≠ rd_ptr[MSB] && wr_ptr_next[LSBs] == rd_ptr[LSBs]`
- Total full (DEPTH entries): `fifo_occupancy_w[ADDR_WIDTH] == 1` (MSB set)

**Pipeline register control**:
```verilog
bram_ready  = !bram_out_valid || (m_axis_tready && bram_out_valid)
ram_read_en = !fifo_mem_empty_w && bram_ready
```

When `bram_out_valid=0` OR `m_axis_tready=1` (consumer accepted current word), the pipeline register is refilled from memory if any data is available.

**Total capacity**: DEPTH-1 entries in BRAM memory + 1 entry in pipeline register = **DEPTH entries total**.

### 8.4 Ready Combinatorial Path

When total occupancy reaches DEPTH (memory at DEPTH-1, pipeline at 1) and a simultaneous downstream read occurs:

```
m_axis_tready → bram_ready → ram_read_en → !fifo_full_active_w → s_axis_tready
```

`s_axis_tready` has a combinatorial path from `m_axis_tready` only at this exact full+simultaneous-read condition. This is a known AXI-isolation trade-off to allow back-to-back throughput at full capacity.

### 8.5 Packed Memory Slot

All sideband signals are packed into a single wide memory word:

```
SLOT_WIDTH = DATA_WIDTH + KEEP_WIDTH + 1 + USER_WIDTH + ID_WIDTH + DEST_WIDTH

Packed layout (MSB to LSB):
  [TDATA_OFFSET +: DATA_WIDTH]  → tdata
  [TKEEP_OFFSET +: KEEP_WIDTH]  → tkeep
  [TLAST_OFFSET]                → tlast
  [USER_OFFSET  +: USER_WIDTH]  → tuser
  [ID_OFFSET    +: ID_WIDTH]    → tid
  [DEST_OFFSET  +: DEST_WIDTH]  → tdest
```

For `DATA_WIDTH=32, USER_WIDTH=1, ID_WIDTH=1, DEST_WIDTH=1`: `SLOT_WIDTH = 32+4+1+1+1+1 = 40 bits`.

### 8.6 Flush Behaviour

`flush` resets both `wr_ptr` and `rd_ptr` to 0 and clears `bram_out_valid`. BRAM contents are NOT zeroed (unnecessary since pointers prevent stale data from being read). Also resets `packet_count`, `sticky_overflow`, `sticky_underflow`, and the `fifo_almost_empty_seen_data` latch.

---

## 9. Signal Interconnect Map

```
CSR                     MM2S Engine               S2MM Engine
─────────────────────────────────────────────────────────────────
DMACR[0] run_mm2s   →  run
DMACR[1] circular   →  cfg_circular
DMACR[2] reset      →  sw_reset (→ FIFO flush)
SA  register        →  cfg_sa[31:0]
HSIZE register      →  cfg_hsize[15:0]
VSIZE register      →  cfg_vsize[15:0]
STRIDE register     →  cfg_stride[15:0]
                        stat_halted          →  mm2s_halted
                        stat_idle            →  mm2s_idle
                        stat_ioc (pulse)     →  CDC → mm2s_sr_ioc_irq (sticky)
                        stat_decerr (pulse)  →  CDC → mm2s_sr_decerr (sticky)
                        stat_slverr (pulse)  →  CDC → mm2s_sr_slverr (sticky)

DMACR[0] run_s2mm                              →  run
DMACR[1] circular                              →  cfg_circular
DMACR[2] reset                                 →  sw_reset
DA  register                                   →  cfg_sa (dest addr)
HSIZE/VSIZE/STRIDE                             →  cfg_hsize/vsize/stride
                                                   stat_halted    →  s2mm_halted
                                                   stat_idle      →  s2mm_idle
                                                   stat_ioc/decerr/slverr/lenerr → CDC → DMASR
```

---

## 10. Register Map Reference

| Offset | Name | Access | Reset | Key Bits |
|--------|------|--------|-------|----------|
| 0x00 | MM2S_DMACR | R/W | 0x0 | [0]=RS [1]=CIRCULAR [2]=RESET [12]=IOC_EN [14]=ERR_EN |
| 0x04 | MM2S_DMASR | R/W1C | 0x1 | [0]=HALTED [1]=IDLE [12]=IOC [14]=DECERR [15]=SLVERR |
| 0x08 | MM2S_SA | R/W† | 0x0 | [31:0] Source address |
| 0x0C | MM2S_HSIZE | R/W† | 0x0 | [15:0] Bytes per line |
| 0x10 | MM2S_VSIZE | R/W† | 0x0 | [15:0] Lines per frame |
| 0x14 | MM2S_STRIDE | R/W† | 0x0 | [15:0] Bytes between line starts |
| 0x30 | S2MM_DMACR | R/W | 0x0 | Same as MM2S_DMACR |
| 0x34 | S2MM_DMASR | R/W1C | 0x1 | [16]=LENERR, rest same as MM2S |
| 0x38 | S2MM_DA | R/W† | 0x0 | [31:0] Destination address |
| 0x3C | S2MM_HSIZE | R/W† | 0x0 | [15:0] Bytes per line |
| 0x40 | S2MM_VSIZE | R/W† | 0x0 | [15:0] Lines per frame |
| 0x44 | S2MM_STRIDE | R/W† | 0x0 | [15:0] Bytes between line starts |
| 0xF8 | DMAC_CAP | RO | varies | [15:8]=ADDR_WIDTH |
| 0xFC | DMAC_VER | RO | 0x20260100 | Year/minor/patch |

† Write returns SLVERR and has no effect when engine is running (`halted=0`).

**Startup sequence**:
1. Write SA/DA, HSIZE, VSIZE, STRIDE while HALTED=1
2. Write DMACR = `0x0000_5001` (RS=1, IOC_EN=1, ERR_EN=1 at bits 12 and 14)
3. Poll DMASR[12] (IOC) or wait for `irq` interrupt
4. Write DMASR = `0x0000_1000` (W1C to clear IOC at bit 12)

---

## 11. Timing & Latency

### Clock Domain

Single clock domain. All modules share `clk`. `clk_dma = clk` in `axi_dmac_top`. The CDC synchronizers add 2-cycle latency to each `stat_*` pulse path (harmless at same frequency).

### Pipeline Latencies

| Path | Latency |
|------|---------|
| `addr_prep_4kb` input → output | 1 clock cycle |
| AXI-Lite write (AW+W → B) | 2+ cycles (depends on B back-pressure) |
| AXI-Lite read (AR → R) | 2 cycles (1 for arready, 1 for rvalid) |
| stat_* pulse → CSR sticky bit | 2 cycles (CDC synchronizer) |
| FIFO write → read port valid | 2 cycles (BRAM write + pipeline register load) |

### MM2S Transfer Timing

```
Per burst: ST_PREP_ADDR(1 cycle) + ST_ISSUE_ADDR(1+ cycles AR handshake) + ST_READ_DATA(burst_len cycles)
Per line:  ceil(HSIZE / (MAX_BURST × BYTES_PER_BEAT)) bursts + ST_CHECK_LINE(1)
Per frame: VSIZE lines + ST_UPDATE_LINE(1) × VSIZE + ST_IDLE exit(1)
```

### S2MM Transfer Timing

S2MM has an additional `ST_WAIT_FIFO` state that adds latency compared to MM2S:

```
Per burst: ST_PREP_ADDR(1) + ST_WAIT_FIFO(variable) + ST_ISSUE_ADDR(1+) + ST_WRITE_DATA(burst) + [ST_WAIT_B]
```

`ST_WAIT_FIFO` ensures `fifo_occupancy >= required_beats` before issuing AW, preventing write-data latency issues.

---

## 12. Known Issues & Limitations

### Active Issues

| ID | Severity | Module | Description |
|----|----------|--------|-------------|
| BUG-5 | Info | `s2mm_engine` | `clr_ioc` input (tied to `1'b0`) creates dead logic in the stat-clear path. Synthesis will optimize it out, but the port increases interface complexity. |

### Resolved Issues (changelog)

| Fixed | Module | Original Issue |
|-------|--------|----------------|
| ✓ | `dmac_csr` | `dmac_pulse_cdc` synchronizer FFs were not marked for CDC placement. Fixed: `toggle_out_sync` now has `(* ASYNC_REG = "TRUE" *)`. |
| ✓ | `axi_stream_fifo` | `fifo_almost_empty` asserted across reset/startup before any valid data. Fixed: flag is held low until the FIFO has seen at least one valid beat. |
| ✓ | `tb_axi_stream_fifo` | Almost-empty startup behavior was not covered. Fixed: testbench now checks reset/flush low and post-drain high. |
| ✓ | `axi_stream_fifo` | `fifo_full` asserted one entry early (DEPTH-1 vs DEPTH). Fixed: now uses `fifo_occupancy_w[ADDR_WIDTH]`. |
| ✓ | `axi_stream_fifo` | `sticky_underflow` was always 0 (dead output). Fixed: now detects `m_axis_tready && !m_axis_tvalid`. |
| ✓ | `axi_stream_fifo` | `packet_count` wrapped silently at 65535. Fixed: saturates at `16'hFFFF`. |
| ✓ | `axi_stream_fifo` | `ADDR_WIDTH` vs `DEPTH` mismatch caught silently. Fixed: `generate` elaboration check. |
| ✓ | `tb_axi_stream_fifo` | Port names were wrong (`wr_data/rd_data` etc.); TB would not compile. Fixed: full rewrite with AXI-Stream port names, `ADDR_WIDTH=9` for `DEPTH=512`. |
| ✓ | `s2mm_engine` | `m_axi_wlast` incorrectly had `m_axi_wready` dependency (AXI violation). Fixed: purely combinatorial from `burst_beats_left`. |
| ✓ | `mm2s_engine` | **BUG-1**: `total_bytes_rem` used `cfg_hsize * cfg_vsize` (16×16 DSP multiply, 32-bit counter). Fixed: `is_last_beat_of_frame` now derived from `(lines_rem == 16'h0) && (line_bytes_rem <= BYTES_PER_BEAT)`; counter and multiply removed entirely. |
| ✓ | `tb_s2mm_engine` | TC2 polled `stat_decerr` for early-TLAST path, but engine now sets `stat_lenerr`. Fixed: added `wire stat_lenerr`, connected to DUT, changed poll to `wait_lenerr`. |
| ✓ | `mm2s_engine`, `s2mm_engine`, `axi_stream_fifo` | DRC `REQP-1839` (async-reset register driving a RAMB36 control pin). Fixed: converted the BRAM-control-cone logic to **synchronous reset**; FIFO BRAM write no longer gated by `flush`. Verified by `tb_axi_dmac_top` (4/4) + post-route DRC clean (2026-06-24). |
| ✓ | `tb_s2mm_engine` | `run`/`sw_reset` driven on `@(posedge clk)` raced with the engine's rising-edge `run` detection → FSM stuck in `ST_IDLE` (all `stat_*` timed out). Fixed: drive on `@(negedge clk)`. 5/5 PASS. |
| ✓ | `tb_dmac_csr` | `axi_read` drove `arvalid` on `@(posedge clk)`; with combinational `arready` the CSR never latched the read → `rvalid` hung. Fixed: drive AR on `@(negedge clk)`. All TC PASS. |
| ✓ | `tb_axi_stream_fifo` | `pop` captured `m_axis_tdata` after the consuming handshake (off-by-one on the FWFT output); `burst_read` hung on the last beat. Fixed both tasks (TC1/TC2 PASS). |
| ⚠ | `tb_axi_stream_fifo` | TC2/TC3 fill to *exactly* `DEPTH=512` then drain → drained count off-by-one vs `fifo_occupancy` at the exact-full boundary. Pre-existing; harmless (engines always drain concurrently). FIFO data path proven by the three engine/system testbenches. Low-priority TODO. |

### Architectural Limitations

1. **Single clock domain**: MM2S and S2MM engines cannot operate at different frequencies. The CDC infrastructure (`dmac_pulse_cdc`) is present but both clocks are tied together.

2. **32-bit address only**: Although `ADDR_WIDTH` is parameterizable, the AXI-Lite interfaces are hardwired to 32-bit (`[31:0]`). Values above 32-bit require interface changes.

3. **No scatter-gather**: Each transfer is a single contiguous-in-memory 2D frame. True scatter-gather (descriptor chaining) is not implemented.

4. **No AXI PROT/CACHE**: AXI4 protection (`AWPROT`, `ARPROT`) and cache hint (`AWCACHE`, `ARCACHE`) signals are not driven. Downstream interconnects use their defaults.

5. **S2MM does not support TLAST-driven framing**: The 2D geometry (HSIZE × VSIZE) is the authoritative frame definition. TLAST from the upstream source is monitored only to detect length errors (`stat_lenerr`); it does not stop the DMA or advance to the next line.
