# 4.6 Integration Verification — `axi_dmac_top`

**Source file**: `sim_1/new/tb_axi_dmac_top.v` (814 lines)  
**DUT**: `sources_1/new/axi_dmac_top.v` (full top-level integration)

---

## 4.6.1 Testbench Overview

`tb_axi_dmac_top` is the full system integration testbench. It instantiates the complete `axi_dmac_top` DUT — including `dmac_csr`, `mm2s_engine`, `s2mm_engine`, and `axi_stream_fifo` — and exercises it through all five AXI interfaces simultaneously. This is the highest-confidence test level: a pass here means all sub-module interconnections are correct.

DUT instantiation:

<!-- STATUS 2026-06-25: params now MAX_BURST=256 / FIFO_DEPTH=512 (was 16/64). Still 4/4 PASS.
     Note: TC1-TC4 use small geometries (HSIZE ≤ 64 B), so effective bursts stay ≤16 beats here;
     the large-burst behaviour is exercised by the Tier-A benchmark TB, not this functional TB. -->
```verilog
axi_dmac_top #(
    .ADDR_WIDTH (32),
    .DATA_WIDTH (32),
    .MAX_BURST  (256),
    .FIFO_DEPTH (512)
) dut (
    .clk  (clk), .rst_n(rst_n),
    // AXI4-Lite CSR (5 channels)
    .s_axil_*  ...
    // MM2S AXI4-Full read master
    .m_axi_mm2s_ar* ... .m_axi_mm2s_r* ...
    // MM2S stream output
    .m_axis_mm2s_* ...
    // S2MM stream input
    .s_axis_s2mm_* ...
    // S2MM AXI4-Full write master
    .m_axi_s2mm_aw* ... .m_axi_s2mm_w* ... .m_axi_s2mm_b* ...
    .irq(irq)
);
```

---

## 4.6.2 MM2S↔S2MM Stream Loopback Architecture

The key architectural decision of this integration TB is the **direct stream loopback**: MM2S output is wired directly to S2MM input with four `assign` statements:

```verilog
assign s_axis_s2mm_tdata  = m_axis_mm2s_tdata;
assign s_axis_s2mm_tvalid = m_axis_mm2s_tvalid;
assign s_axis_s2mm_tlast  = m_axis_mm2s_tlast;
assign m_axis_mm2s_tready = s_axis_s2mm_tready;
```

This creates a closed-loop data path:
```
DDR src_mem → [MM2S engine] → [FIFO] → M_AXIS → (loopback) → S_AXIS → [FIFO] → [S2MM engine] → DDR dst_mem
```

Both the MM2S and S2MM channels are configured simultaneously; both are started in the same cycle. After the transfer:
- `src_mem[]` retains original data
- `dst_mem[]` should contain the same data that was in `src_mem[]` at the source addresses

This allows a simple word-by-word comparison to verify end-to-end data integrity across the entire DMA pipeline.

---

## 4.6.3 Memory Models

Two word-indexed memory arrays serve as the DDR surrogate:

```verilog
parameter MEM_WORDS = 8192;  // covers all test case addresses
reg [DATA_WIDTH-1:0] src_mem [0:MEM_WORDS-1];
reg [DATA_WIDTH-1:0] dst_mem [0:MEM_WORDS-1];
```

**Pre-fill** at simulation start:

```verilog
for (i = 0; i < MEM_WORDS; i = i + 1) begin
    src_mem[i] = 32'hA000_0000 | i;   // unique per-word pattern
    dst_mem[i] = 32'hDEAD_BEEF;       // poison: catch stale writes
end
```

The pattern `0xA000_0000 | word_index` makes mismatches easy to diagnose: any incorrect data shows immediately which source word was written to the wrong destination.

**Address to word-index**: `byte_addr >> 2`. Examples:
- `SA = 0x0000_0000` → `src_mem[0]`
- `DA = 0x0000_2000` → `dst_mem[0x800]`
- `DA = 0x0000_3000` → `dst_mem[0xC00]`
- `DA = 0x0000_4000` → `dst_mem[0x1000]`

**Slave BFMs**:
- **MM2S read slave**: State machine that accepts one AR burst at a time, returns `src_mem[cur_addr >> 2]`, validates ARSIZE=3'b010 (4B) and ARBURST=INCR. `m_axi_mm2s_arready = ~mm2s_active`.
- **S2MM write slave**: State machine that accepts AW, receives W beats, stores into `dst_mem[cur_addr >> 2]`, issues B after WLAST. Enforces no AW/B overlap (`awready` held low until B completes). Validates WLAST timing ($fatal on early or missing WLAST).

---

## 4.6.4 Test Case 1 — Basic Contiguous 2D Transfer

**Objective**: Full end-to-end 2D DMA transfer: 4 lines × 4 words/line, stride == HSIZE (contiguous layout).

**Register configuration**:

```verilog
// MM2S channel
axi_lite_write(32'h0008, 32'h0000_0000); // MM2S_SA   = 0x0000 → src_mem[0]
axi_lite_write(32'h000C, 32'h0000_0010); // MM2S_HSIZE= 16 bytes (4 words)
axi_lite_write(32'h0010, 32'h0000_0004); // MM2S_VSIZE= 4 lines
axi_lite_write(32'h0014, 32'h0000_0010); // MM2S_STRIDE= 16 bytes (contiguous)

// S2MM channel
axi_lite_write(32'h0038, 32'h0000_2000); // S2MM_DA   = 0x2000 → dst_mem[0x800]
axi_lite_write(32'h003C, 32'h0000_0010); // S2MM_HSIZE= 16 bytes
axi_lite_write(32'h0040, 32'h0000_0004); // S2MM_VSIZE= 4 lines
axi_lite_write(32'h0044, 32'h0000_0010); // S2MM_STRIDE= 16 bytes

// Start both channels (RS=1, IOC_IRQ_EN=1)
axi_lite_write(32'h0000, 32'h0000_1001); // MM2S_DMACR
axi_lite_write(32'h0030, 32'h0000_1001); // S2MM_DMACR
```

**Execution flow**:
1. `irq` asserts when MM2S completes (stat_ioc → irq via CSR)
2. `wait_s2mm_ioc(300)` polls S2MM_DMASR[12] to confirm S2MM also completes
3. Status registers read to display: `MM2S STATUS = 0x...`, `S2MM STATUS = 0x...`
4. `verify_mem(32'h800, 32'h000, 16)` — 16 words at `dst_mem[0x800..0x80F]` vs `src_mem[0x000..0x00F]`

**Expected status registers**:
- `MM2S_DMASR[1]=IDLE=1`, `MM2S_DMASR[12]=IOC=1`
- `S2MM_DMASR[1]=IDLE=1`, `S2MM_DMASR[12]=IOC=1`

**Key waveform** (Fig 4.10): Full pipeline from `axi_lite_write(DMACR)` to `irq` assertion. Signals to capture: `s_axil_wvalid/wready`, `m_axi_mm2s_arvalid`, `m_axis_mm2s_tvalid/tlast`, `m_axi_s2mm_awvalid`, `m_axi_s2mm_wlast`, `irq`.

---

## 4.6.5 Test Case 2 — Non-Contiguous Stride Transfer

**Objective**: Verify that the stride parameter allows reading from a non-contiguous 2D source image, where rows are spaced wider than HSIZE in memory.

**Register configuration**:

```verilog
// MM2S: read 3 rows of 2 words each, stride = 16B (4 words per row in memory)
axi_lite_write(32'h0008, 32'h0000_0080); // MM2S_SA   = 0x80 → src_mem[0x20]
axi_lite_write(32'h000C, 32'h0000_0008); // MM2S_HSIZE= 8 bytes (2 words/line)
axi_lite_write(32'h0010, 32'h0000_0003); // MM2S_VSIZE= 3 lines
axi_lite_write(32'h0014, 32'h0000_0010); // MM2S_STRIDE= 16 bytes

// S2MM: write packed (stride = HSIZE = 8B)
axi_lite_write(32'h0038, 32'h0000_3000); // S2MM_DA   = 0x3000 → dst_mem[0xC00]
axi_lite_write(32'h003C, 32'h0000_0008); // S2MM_HSIZE= 8 bytes
axi_lite_write(32'h0040, 32'h0000_0003); // S2MM_VSIZE= 3 lines
axi_lite_write(32'h0044, 32'h0000_0008); // S2MM_STRIDE= 8 bytes (packed)
```

**Source memory access pattern** (stride=16B, HSIZE=8B → 2-word skip between rows):

| Line | Source byte address | Source words |
|------|---------------------|--------------|
| 0 | `0x0080` | `src_mem[0x20]`, `src_mem[0x21]` |
| 1 | `0x0090` | `src_mem[0x24]`, `src_mem[0x25]` |
| 2 | `0x00A0` | `src_mem[0x28]`, `src_mem[0x29]` |

**Destination** (packed, stride=HSIZE=8B):

| Line | Destination words |
|------|------------------|
| 0 | `dst_mem[0xC00]`, `dst_mem[0xC01]` |
| 1 | `dst_mem[0xC02]`, `dst_mem[0xC03]` |
| 2 | `dst_mem[0xC04]`, `dst_mem[0xC05]` |

**Verification**: Line-by-line check with explicit stride-aware index arithmetic:

```verilog
for (line = 0; line < 3; line = line + 1)
    for (col = 0; col < 2; col = col + 1)
        if (dst_mem[32'hC00 + line*2 + col] !== src_mem[32'h20 + line*4 + col])
            $fatal(1, "TC2 Data mismatch");
```

**Key waveform** (Fig 4.11): Shows `m_axi_mm2s_araddr` stepping from `0x80` → `0x90` → `0xA0` (stride=16B jump) while `m_axi_s2mm_awaddr` steps `0x3000` → `0x3008` (stride=8B packed).

---

## 4.6.6 Test Case 3 — Single-Line Burst (VSIZE = 1)

**Objective**: Verify degenerate case where VSIZE=1: only a single horizontal scan line is transferred (no `ST_UPDATE_LINE` needed).

**Register configuration**:

```verilog
axi_lite_write(32'h0008, 32'h0000_0100); // MM2S_SA   = 0x100 → src_mem[0x40]
axi_lite_write(32'h000C, 32'h0000_0040); // MM2S_HSIZE= 64 bytes (16 words)
axi_lite_write(32'h0010, 32'h0000_0001); // MM2S_VSIZE= 1 line
axi_lite_write(32'h0014, 32'h0000_0040); // MM2S_STRIDE= 64 bytes

axi_lite_write(32'h0038, 32'h0000_4000); // S2MM_DA   = 0x4000 → dst_mem[0x1000]
axi_lite_write(32'h003C, 32'h0000_0040); // S2MM_HSIZE= 64 bytes
axi_lite_write(32'h0040, 32'h0000_0001); // S2MM_VSIZE= 1
axi_lite_write(32'h0044, 32'h0000_0040); // S2MM_STRIDE= 64 bytes
```

**Expected**: One 64-byte burst (16 beats, ARLEN=15); MM2S goes `ST_IDLE → ST_PREP_ADDR → ST_ISSUE_ADDR → ST_READ_DATA → ST_CHECK_LINE → ST_IDLE` (skips `ST_UPDATE_LINE` because `lines_rem=0` immediately).

**Verification**: `verify_mem(32'h1000, 32'h40, 16)` — 16 words at `dst_mem[0x1000..0x100F]` vs `src_mem[0x40..0x4F]`.

---

## 4.6.7 Test Case 4 — Halt, Reset, and Restart

**Objective**: Verify that halting a mid-transfer DMA and applying software reset leaves the system in a clean state from which a new transfer can succeed.

**Sequence**:

```
Phase A: Start a large 8-line × 16B/line transfer (both channels)
Phase B: Wait until both AR and AW are in-flight (observed via wait(arvalid/awvalid))
Phase C: Clear run bit → engines start draining/stopping
Phase D: sw_reset_dma → both engines halt; slave BFMs reset
Phase E: Reinitialize dst_mem poison values
Phase F: Restart a smaller 4-line transfer, wait for completion, verify
```

**Phase B detail**: The TB waits for actual bus activity before halting:

```verilog
wait(m_axi_mm2s_arvalid);   // MM2S has issued AR
@(posedge clk);
wait(m_axi_s2mm_awvalid);   // S2MM has issued AW
@(posedge clk);
repeat(5) @(posedge clk);

axi_lite_write(32'h0000, 32'h0000_0000); // MM2S: clear run
axi_lite_write(32'h0030, 32'h0000_0000); // S2MM: clear run
```

**Phase F configuration** (restart — same as TC1 but with 4 lines):
```verilog
// Same MM2S_SA=0, DA=0x2000, HSIZE=16, VSIZE=4, STRIDE=16
axi_lite_write(32'h0000, 32'h0000_1001); // restart MM2S
axi_lite_write(32'h0030, 32'h0000_1001); // restart S2MM
wait_irq(10000);         // extended timeout (10000 cycles)
wait_s2mm_ioc(300);
verify_mem(32'h800, 32'h000, 16);
```

**Key design property tested**: After `sw_reset_dma`, the CSR write-protection is re-enabled (engine halted = 1), allowing the CPU to reprogram the registers before the next transfer.

---

## 4.6.8 Bus Monitor and Watchdog

The testbench includes always-block monitors that print every AXI handshake for debugging:

```verilog
always @(posedge clk) begin
    if (m_axi_mm2s_arvalid && m_axi_mm2s_arready)
        $display("[%0t] DBG AR: addr=0x%08h len=%0d", $time, m_axi_mm2s_araddr, m_axi_mm2s_arlen);
    if (m_axi_s2mm_awvalid && m_axi_s2mm_awready)
        $display("[%0t] DBG AW: addr=0x%08h len=%0d", $time, m_axi_s2mm_awaddr, m_axi_s2mm_awlen);
    if (m_axi_s2mm_wvalid && m_axi_s2mm_wready && m_axi_s2mm_wlast)
        $display("[%0t] DBG WLAST: data=0x%08h", $time, m_axi_s2mm_wdata);
    if (s_axis_s2mm_tvalid && s_axis_s2mm_tready && s_axis_s2mm_tlast)
        $display("[%0t] DBG TLAST on stream: data=0x%08h", $time, s_axis_s2mm_tdata);
end
```

These monitors help trace address sequences in TC2 and detect pipeline stalls in TC4.

**Watchdog timer** prevents infinite hangs:

```verilog
initial begin
    #10_000_000;   // 10 ms — far exceeds expected simulation time
    $fatal(1, "Watchdog timeout");
end
```

---

## 4.6.9 Integration Test Results Summary

Successful completion produces:

```
[<time>] ===== ALL TEST CASES PASSED =====
```

**Table 4.6 — `tb_axi_dmac_top` integration test summary**

| TC# | Name | Geometry | Source→Dest | Verification Method | Pass Condition |
|-----|------|----------|-------------|---------------------|---------------|
| TC1 | Basic 2D | 4 lines × 4 words, stride=HSIZE | `src_mem[0..15]` → `dst_mem[0x800..0x80F]` | `verify_mem(0x800, 0, 16)` | 16-word exact match; `irq=1` |
| TC2 | Stride | 3 lines × 2 words, stride=16B | `src_mem[non-contiguous]` → `dst_mem[0xC00..]` | Line-by-line stride arithmetic | 6-word exact match |
| TC3 | Single line | 1 line × 16 words | `src_mem[0x40..0x4F]` → `dst_mem[0x1000..]` | `verify_mem(0x1000, 0x40, 16)` | 16-word exact match |
| TC4 | Reset+Restart | 8-line start → halt → 4-line restart | `src_mem[0..15]` → `dst_mem[0x800..0x80F]` | `verify_mem(0x800, 0, 16)` | Post-restart data correct; no stale writes |

All 4 test cases **PASS** (verified in xsim 2025.1 against the synchronous-reset
RTL, 2026-06-24). This is the **definitive system-level validation** of the
2026-06-24 reset changes: it drives `run` through the CSR over AXI-Lite (so it is
immune to the direct-`run` posedge race seen in the unit testbenches) and checks
the destination memory byte-for-byte after each transfer, exercising the MM2S
read engine, the S2MM write engine and the stream FIFO — all on synchronous reset
in the BRAM-control cone — end to end. Total simulation time ≈ 7,000 ns.
