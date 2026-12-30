# 3.9 Data Flow Report

This document describes the **complete path of data and control signals** through the DMA system, from a CPU command to the moment data appears at its destination. Each flow is presented in chronological order.

---

## 3.9.1 MM2S Flow — Memory to Stream

### Overview

```
CPU ──[AXI-Lite]──► dmac_csr ──[cfg]──► mm2s_engine ──[AXI Read]──► DDR
                                                    └──[FIFO]──► M_AXIS_MM2S ──► IP
```

### Detailed Event Sequence

#### Phase 1: CPU Configuration (via S_AXI_LITE)

```
[T=0] CPU write MM2S_SA    = 0x10000000  → cfg_sa    = 0x10000000
[T=1] CPU write MM2S_HSIZE = 2560        → cfg_hsize = 2560
[T=2] CPU write MM2S_VSIZE = 480         → cfg_vsize = 480
[T=3] CPU write MM2S_STRIDE= 4096        → cfg_stride= 4096
[T=4] CPU write MM2S_DMACR = 0x00001001  → RS=1, IOC_IRQ_EN=1

      AXI-Lite handshake: awvalid+wvalid → slv_reg_wren → B response OKAY
      dmac_csr drives: mm2s_run=1, mm2s_sa=0x10000000, mm2s_hsize=2560 ...
```

#### Phase 2: Engine Start

```
[T=5]  mm2s_engine: run=1, run_d=0 → rising edge detected
       FSM: ST_IDLE → ST_PREP_ADDR
       Load into registers:
         line_addr      ← cfg_sa    = 0x10000000
         cur_addr       ← cfg_sa    = 0x10000000
         line_bytes_rem ← cfg_hsize = 2560
         lines_rem      ← cfg_vsize - 1 = 479
       stat_idle ← 0, stat_halted ← 0

[T=6]  ST_PREP_ADDR: assert i_valid=1 to addr_prep_4kb
         i_addr      = 0x10000000 (addr[11:0]=0x000)
         i_bytes_rem = 2560
       
[T=7]  addr_prep_4kb computes (1 cycle):
         bytes_to_4KB   = 4096 - 0x000 = 4096
         burst_bytes    = MIN(2560, 4096, 64) = 64
         burst_beats    = 64 / 4 = 16
         ARLEN          = 15
       o_valid=1, o_burst_len=15, o_addr=0x10000000
       
[T=7]  FSM: ST_PREP_ADDR → ST_ISSUE_ADDR (prep_valid received)
```

#### Phase 3: AXI Read Transaction

```
[T=8]  ST_ISSUE_ADDR:
         m_axi_araddr  ← 0x10000000
         m_axi_arlen   ← 15  (16 beats)
         m_axi_arsize  ← 3'b010  (4 bytes)
         m_axi_arburst ← 2'b01   (INCR)
         m_axi_arvalid ← 1

[T=9]  DDR slave: m_axi_arready=1 → AR handshake complete
         m_axi_arvalid ← 0
         FSM: ST_ISSUE_ADDR → ST_READ_DATA

[T=10..T=25]  ST_READ_DATA: DDR returns 16 beats of data
         Per beat (rvalid && rready):
           fifo_wr_data  = m_axi_rdata
           fifo_wr_valid = 1
           cur_addr     += 4
           line_bytes_rem -= 4
         Last beat (rlast=1):
           FSM → ST_CHECK_LINE

[T=26]  ST_CHECK_LINE:
         line_bytes_rem = 2560 - 64 = 2496 > 0
         FSM → ST_PREP_ADDR  (next burst in same row)

[... Repeat 39 more bursts = 40 bursts × 64 bytes = 2560 bytes/row ...]

[T=?]  line_bytes_rem = 0 → ST_UPDATE_LINE
         line_addr += cfg_stride (= 4096)
         cur_addr   = line_addr (= 0x10001000)
         line_bytes_rem ← 2560
         lines_rem  -= 1 (= 478)
         FSM → ST_PREP_ADDR  (next row)

[... Repeat for 479 more rows ...]
```

#### Phase 4: FIFO → Stream Output

```
Concurrently with AXI bursts, the FIFO continuously outputs data:

  FIFO push:  Each time rvalid&&rready → beat enters FIFO
  FIFO pop:   Each time m_axis_tready (downstream ready) → beat exits to stream

  Backpressure if FIFO full:  m_axi_rready=0 → DDR must wait
  Backpressure if FIFO empty: m_axis_tvalid=0 → downstream sees no data
```

#### Phase 5: Frame End and Interrupt

```
[T=last]  Last beat of the frame (row 479, last byte):
            fifo_wr_last = 1 → m_axis_tlast = 1 on stream
            
            FSM → ST_UPDATE_LINE:
              lines_rem = 0, !cfg_circular
              stat_ioc ← 1  (1-cycle pulse)
              FSM → ST_IDLE
              stat_idle ← 1

[CDC]  stat_ioc (clk domain, since clk_dma=clk) → dmac_pulse_cdc (toggle sync)
         → MM2S_DMASR[12] = 1  (IOC bit set)

[IRQ]  MM2S_DMASR[12]=1 && MM2S_DMACR[12]=1 (IOC_IRQ_EN)
         → mm2s_irq_out = 1
         → irq = mm2s_irq_out | s2mm_irq_out = 1
         → CPU ISR triggered

[CPU ISR]
  Read  MM2S_DMASR → sees IOC=1
  Write MM2S_DMASR = 0x00001000  (write 1 to bit 12 = W1C)
  → MM2S_DMASR[12] ← 0
  → irq ← 0
```

---

## 3.9.2 S2MM Flow — Stream to Memory

### Overview

```
IP ──► S_AXIS_S2MM ──► [FIFO] ──► s2mm_engine ──[AXI Write]──► DDR
CPU ──[AXI-Lite]──► dmac_csr ──[cfg]──► s2mm_engine
```

### Detailed Event Sequence

#### Phase 1: CPU Configuration

```
CPU write S2MM_DA    = 0x20000000
CPU write S2MM_HSIZE = 2560
CPU write S2MM_VSIZE = 480
CPU write S2MM_STRIDE= 4096
CPU write S2MM_DMACR = 0x00001001   (IOC_IRQ_EN=1, RS=1)
```

#### Phase 2: Engine Start + Incoming Stream Data

```
s2mm_engine: run rising → ST_PREP_ADDR
  line_addr = 0x20000000, cur_addr = 0x20000000
  line_bytes_rem = 2560, lines_rem = 479

Simultaneously: upstream IP begins sending stream:
  s_axis_tvalid=1, tdata=pixel_data
  FIFO: s_axis_tready=1 (FIFO not yet full) → push data
  fifo_occupancy increments

ST_PREP_ADDR → addr_prep_4kb (1 cycle) → ST_WAIT_FIFO
  required_beats = ARLEN + 1 = 16
```

#### Phase 3: Wait for FIFO to Accumulate Data

```
ST_WAIT_FIFO:
  Each cycle checks: fifo_occupancy >= 16?
  
  When fifo_occupancy >= 16:
    FSM → ST_ISSUE_ADDR
```

#### Phase 4: AXI Write Transaction

```
ST_ISSUE_ADDR:
  m_axi_awaddr  ← 0x20000000
  m_axi_awlen   ← 15
  m_axi_awsize  ← 3'b010
  m_axi_awburst ← 2'b01
  m_axi_awvalid ← 1

DDR slave: awready=1 → AW handshake
  outstanding_cnt ← 1
  FSM → ST_WRITE_DATA

ST_WRITE_DATA:
  Each cycle when FIFO has data and wready=1:
    m_axi_wdata  = fifo_rd_data
    m_axi_wvalid = 1
    fifo_rd_ready = 1  (pop FIFO)
    burst_beats_left -= 1
    cur_addr += 4
    line_bytes_rem -= 4
    
  m_axi_wlast = (burst_beats_left == 1) && wvalid  [COMBINATORIAL]
  
  Last beat (wlast & wready):
    write_burst_active ← 0
    outstanding_cnt currently = 1 (B not yet received)
    
    If outstanding_cnt < MAX_OUTSTANDING (4):
      FSM → ST_CHECK_LINE

[Concurrently] DDR slave processes write and returns B response:
  m_axi_bvalid=1, bresp=OKAY
  m_axi_bready=1 (always ready)
  → outstanding_cnt ← 0
```

#### Phase 5: Row and Frame Completion

```
ST_CHECK_LINE:
  line_bytes_rem > 0 → ST_PREP_ADDR (next burst)
  line_bytes_rem = 0 → ST_UPDATE_LINE

ST_UPDATE_LINE:
  line_addr += cfg_stride = 0x20001000
  cur_addr = line_addr
  line_bytes_rem = 2560
  lines_rem -= 1

[After 480 rows] lines_rem = 0:
  stat_ioc ← 1 (1-cycle pulse)
  → If !circular: ST_IDLE
  → If circular: reload and ST_PREP_ADDR

→ IRQ flow identical to MM2S
```

#### Phase 6: LENERR Detection (if applicable)

```
Error scenario: IP sends tlast after 1000 pixels instead of 2560×480:

In ST_WRITE_DATA, when fifo_rd_last=1:
  Check: is_last_expected = (lines_rem==0) && (line_bytes_rem <= 4)
  
  If fifo_rd_last=1 && !is_last_expected:
    stat_lenerr ← 1  (1-cycle pulse)
    → CDC → S2MM_DMASR[16] = 1
    → If ERR_IRQ_EN: irq = 1 → CPU ISR
```

---

## 3.9.3 Interrupt Flow (IRQ)

### From Engine to CPU

```
Step 1: Engine asserts stat_ioc pulse (1 cycle, clk domain)
            stat_ioc ──► dmac_pulse_cdc instance

Step 2: dmac_pulse_cdc (toggle synchronizer, 3-cycle latency)
            toggle_ff ← toggle_ff XOR stat_ioc
            sync[0] ← toggle_ff  (clk domain FF 1)
            sync[1] ← sync[0]    (clk domain FF 2)
            sync[2] ← sync[1]    (clk domain FF 3)
            ioc_pulse_sync = sync[2] XOR sync[1]  ← reconstructed pulse

Step 3: dmac_csr captures the pulse
            MM2S_DMASR[12] ← 1  (sticky, W1C)

Step 4: IRQ logic
            mm2s_irq_out = MM2S_DMASR[12] & MM2S_DMACR[12]
                         = 1 & 1 (if IOC_IRQ_EN=1)
                         = 1

Step 5: axi_dmac_top combines interrupts
            irq = mm2s_irq_out | s2mm_irq_out
            irq ─────────────────────────────────► CPU interrupt controller

Step 6: CPU ISR
            Read  MM2S_DMASR  → bit 12 = 1 (IOC)
            Write MM2S_DMASR  = 0x00001000  (W1C bit 12)
            MM2S_DMASR[12] ← 0
            mm2s_irq_out ← 0 → irq ← 0
```

### Interrupt Timeline

```
         Engine        CDC (3cyc)      CSR          IRQ          CPU
           │                │           │             │            │
stat_ioc ──┤               │           │             │            │
   ╔═══╗   │               │           │             │            │
   ║ 1 ║───┤               │           │             │            │
   ╚═══╝   │               │           │             │            │
           │ toggle        │           │             │            │
           │───────────────┤           │             │            │
           │               │ sync×3    │             │            │
           │               │───────────┤             │            │
           │               │           │ DMASR[12]=1 │            │
           │               │           │─────────────┤            │
           │               │           │             │ irq=1      │
           │               │           │             │────────────┤
           │               │           │             │            │ ISR
           │               │           │             │            │ W1C
           │               │           │ DMASR[12]=0 │            │
           │               │           │◄────────────┤            │
           │               │           │             │ irq=0      │
```

---

## 3.9.4 Register Write Protection Flow

```
Scenario: CPU attempts to write SA while MM2S is running (stat_halted=0)

CPU: awvalid=1, awaddr=0x08 (MM2S_SA), wvalid=1, wdata=0x30000000
     → aw_received=1, w_received=1 → slv_reg_wren=1

dmac_csr write response mux:
  addr=0x08 (MM2S_SA), mm2s_halted=0
  → write_resp = SLVERR (2'b10)
  → Data is NOT written to MM2S_SA register
  → bvalid=1, bresp=2'b10

CPU receives B response SLVERR:
  → Knows it must halt the engine first (write DMACR[RS]=0)
  → Waits for MM2S_DMASR[HALTED]=1
  → Retries the SA write
```

---

## 3.9.5 Circular Mode Flow

```
Configuration: DMACR[CIRCULAR_EN]=1, DMACR[RS]=1

Frame 0:
  FSM: IDLE → PREP_ADDR → ... → UPDATE_LINE (lines_rem=0)
  cfg_circular=1, run=1
  stat_ioc ← 1 (pulse)
  Reload: line_addr=cfg_sa, cur_addr=cfg_sa, line_bytes_rem=cfg_hsize, lines_rem=cfg_vsize-1
  FSM: UPDATE_LINE → PREP_ADDR  (bypasses IDLE)

Frame 1: (starts immediately, no delay)
  FSM: PREP_ADDR → ... → UPDATE_LINE (lines_rem=0)
  stat_ioc ← 1 (pulse) → CPU receives IRQ per frame
  Reload again → Frame 2 → ...

[CPU wants to stop]
  CPU write DMACR[RS]=0 → run=0
  Engine: After completing the current frame
          → UPDATE_LINE: cfg_circular=1 but run=0
          → FSM → ST_IDLE
          → stat_halted=1, stat_idle=1
```

---

## 3.9.6 4KB Boundary Split Flow

```
Scenario: SA=0x00000FC0, HSIZE=128, DATA_WIDTH=32

Row 0:
  cur_addr=0x00000FC0, line_bytes_rem=128
  
  addr_prep_4kb:
    addr[11:0]=0xFC0, bytes_to_4KB=64
    burst_bytes = MIN(128, 64, 64) = 64
    → ARLEN=15 (16 beats)
  
  Burst 1: AR: addr=0xFC0, len=15
           R:  reads 0xFC0..0xFFF (64 bytes = up to 4KB boundary)
               Does not cross 4KB ✓
           cur_addr=0x1000, line_bytes_rem=64
  
  addr_prep_4kb:
    addr[11:0]=0x000, bytes_to_4KB=4096
    burst_bytes = MIN(64, 4096, 64) = 64
    → ARLEN=15
  
  Burst 2: AR: addr=0x1000, len=15
           R:  reads 0x1000..0x103F (64 bytes)
               Entirely within page 0x1000..0x1FFF ✓
           cur_addr=0x1040, line_bytes_rem=0
  
  CHECK_LINE: line_bytes_rem=0 → UPDATE_LINE
```

---

## 3.9.7 Summary of Key Signal Paths

| Signal | From | To | Description |
|--------|------|----|-------------|
| `cfg_sa/da` | dmac_csr | mm2s/s2mm_engine | Source/destination address |
| `cfg_hsize/vsize/stride` | dmac_csr | mm2s/s2mm_engine | Frame geometry |
| `run` | dmac_csr | mm2s/s2mm_engine | Run command |
| `stat_ioc` | mm2s/s2mm_engine | dmac_csr (via CDC) | Frame completion pulse |
| `stat_halted` | mm2s/s2mm_engine | dmac_csr | Halted status |
| `mm2s_irq_out` | dmac_csr | axi_dmac_top | MM2S channel interrupt |
| `s2mm_irq_out` | dmac_csr | axi_dmac_top | S2MM channel interrupt |
| `irq` | axi_dmac_top | CPU | Combined interrupt signal |
| `prep_valid` | addr_prep_4kb | engine FSM | Burst computation result ready |
| `fifo_occupancy` | axi_stream_fifo | s2mm_engine | Number of beats in FIFO |
| `fifo_wr_ready` | axi_stream_fifo | mm2s_engine | Backpressure from FIFO |
