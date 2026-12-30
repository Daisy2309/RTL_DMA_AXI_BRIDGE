# AXI DMA Bridge — Claude Code Project Guide

## Project Overview

Vivado FPGA project implementing a dual-channel AXI DMA IP for embedded edge image processing.
Target: Xilinx FPGA. Language: Verilog-2001.

Channels:
- **MM2S** (Memory-to-Stream): reads 2D frame from DDR → outputs AXI4-Stream
- **S2MM** (Stream-to-Memory): receives AXI4-Stream → writes 2D frame to DDR

## Directory Structure

```
DMA_MM_S_BRIGDE.srcs/
├── sources_1/new/          # RTL source files
│   ├── axi_dmac_top.v      # Top-level integration module
│   ├── dmac_csr.v          # AXI4-Lite CSR (Control/Status Registers)
│   ├── mm2s_engine.v       # MM2S DMA engine (FSM + AXI Read master)
│   ├── s2mm_engine.v       # S2MM DMA engine (FSM + AXI Write master)
│   ├── addr_prep_4kb.v     # 4KB boundary burst splitter
│   └── axi_stream_fifo.v   # AXI4-Stream FIFO (clock-domain buffer)
├── sim_1/new/              # Testbenches
│   ├── tb_axi_dmac_top.v   # Top-level integration testbench
│   ├── tb_dmac_csr.v       # CSR register map testbench
│   ├── tb_mm2s_engine.v    # MM2S engine testbench (5 TC, all PASS)
│   ├── tb_s2mm_engine.v    # S2MM engine testbench
│   └── tb_axi_stream_fifo.v
└── utils_1/imports/synth_1/
    └── axi_dmac_top.dcp    # Synthesized checkpoint (binary, do not edit)
```

## Key Design Parameters

| Parameter       | Default | Description                              |
|----------------|---------|------------------------------------------|
| ADDR_WIDTH     | 32      | AXI address width                        |
| DATA_WIDTH     | 32      | AXI data width (4 bytes/beat)            |
| MAX_BURST      | 256     | Max AXI burst length (AxLEN+1)           |
| FIFO_DEPTH     | 512     | Stream FIFO depth (beats)                |
| FIFO_ADDR_WIDTH| 9       | log2(FIFO_DEPTH); must equal log2(512)   |

## CSR Register Map

| Offset | Register      | Key Bits                                                        |
|--------|---------------|-----------------------------------------------------------------|
| 0x00   | MM2S_DMACR   | [0]=RS, [1]=CIRCULAR_EN, [2]=RESET, [12]=IOC_IRQ_EN, [14]=ERR_IRQ_EN |
| 0x04   | MM2S_DMASR   | [0]=HALTED, [1]=IDLE, [12]=IOC (W1C), [14]=DECERR (W1C), [15]=SLVERR (W1C) |
| 0x08   | MM2S_SA      | Source address (write-protected when running)                   |
| 0x0C   | MM2S_HSIZE   | Horizontal size in bytes                                        |
| 0x10   | MM2S_VSIZE   | Vertical size (number of lines)                                 |
| 0x14   | MM2S_STRIDE  | Memory stride in bytes between line starts                      |
| 0x30   | S2MM_DMACR   | Same layout as MM2S_DMACR                                       |
| 0x34   | S2MM_DMASR   | [16]=LENERR (W1C) added; bits [15:0] same as MM2S_DMASR        |
| 0x38   | S2MM_DA      | Destination address (write-protected when running)              |
| 0x3C   | S2MM_HSIZE   | Horizontal size in bytes                                        |
| 0x40   | S2MM_VSIZE   | Vertical size (number of lines)                                 |
| 0x44   | S2MM_STRIDE  | Memory stride in bytes between line starts                      |
| 0xF8   | DMAC_CAP     | RO: [15:8]=ADDR_WIDTH                                           |
| 0xFC   | DMAC_VER     | RO: 32'h2026_0100 (year/minor/patch)                            |

## Architecture Notes

- **Single clock domain**: all modules share `clk`. The `clk_dma` port in `dmac_csr` is tied to `clk` in `axi_dmac_top` (single-clock design, CDC infrastructure present but unused).
- **stat_* are one-shot pulses**: all `stat_ioc/decerr/slverr/lenerr` outputs from engines default `<= 1'b0` every cycle. The CSR uses toggle-based CDC to capture them as sticky W1C bits.
- **4KB boundary**: `addr_prep_4kb` computes burst length to never cross a 4KB page boundary, required by AXI4 spec.
- **2D addressing**: STRIDE allows non-contiguous frame rows in DDR (e.g., stride=1024 for 640-wide image in a 1024-stride frame buffer).

## Circular / Auto-restart Mode

Enabled by `CIRCULAR_EN` = DMACR[1]. When set:
- Engine reloads `cfg_sa`, `cfg_hsize`, `cfg_vsize` at frame completion without stopping
- FSM stays in `ST_PREP_ADDR` instead of going to `ST_IDLE`
- `stat_ioc` still pulses every frame (CPU gets interrupt per frame)
- `run` must stay asserted; de-asserting `run` exits circular mode at next frame boundary

## Coding Conventions

- Verilog-2001 (`always @(*)` not `always_comb`, no SystemVerilog)
- All module parameters in `#()` at top
- `localparam` for state encodings
- **Reset is mixed by design (see note below)**. Default convention is async reset:
  `always @(posedge clk or negedge rst_n)`. EXCEPTION: registers in the BRAM
  write/read-enable/address cone use **synchronous reset** (`always @(posedge clk)`
  with `if (!rst_n ...)` inside) — required to avoid DRC `REQP-1839`.
- Combinatorial FSM in separate `always @(*)`
- No `$display` in RTL; testbenches use Vietnamese display messages (preserve them)

### Reset strategy (mixed async/sync)

`rst_n` is delivered active-low from `proc_sys_reset` (already synchronized to `clk`
and held many cycles), so async and sync reset are behaviorally equivalent here.

- **Synchronous reset** (`always @(posedge clk)`, reset tested inside): every register
  that lands in the combinational cone driving a BRAM (RAMB36) control pin —
  address, write-enable (`WEBWE`), read-enable (`ENARDEN`). This is mandatory to
  clear DRC `REQP-1839` (RAMB36 async control check) and follows 7-series BRAM
  best practice. Affected blocks: all of `mm2s_engine.v` and `s2mm_engine.v`, and
  the pointer/`bram_out_valid` block in `axi_stream_fifo.v`. The FIFO BRAM write is
  also **not** gated by `flush` (`if (write_en)`, not `if (write_en && !flush)`),
  since `flush` traces to an async-reset CSR bit; `flush` still clears the pointers,
  so data written during flush is don't-care.
- **Asynchronous reset** (`always @(posedge clk or negedge rst_n)`): everything
  outside the BRAM-control cone — `dmac_csr.v`, `addr_prep_4kb.v`, and the
  `packet_count`/`sticky_*` status blocks in `axi_stream_fifo.v`.

When adding a new module/FIFO, apply the same rule: sync reset only where registers
reach BRAM control, async reset elsewhere.

## Known Issues / TODO

- `BUG-5` (`s2mm_engine` `clr_ioc` tied to `1'b0`) remains as a low-priority API cleanup item; synthesis can optimize it out.
- `s2mm_engine` comparison `fifo_occupancy >= {7'd0, required_beats}` produces a 16-bit RHS where 10-bit would suffice; functionally correct but width-mismatch style issue. Fix: `{1'b0, required_beats}`.
- `addr_prep_4kb` uses `beats[7:0] - 1` truncation (not `beats[8:0] - 1`) — accidentally correct for MAX_BURST=256 due to unsigned wrap. Consider adding explicit 9-bit intermediate for clarity.
- `axi_stream_fifo` ALMOST_FULL_THRESH=240, ALMOST_EMPTY_THRESH=16 defaults not updated for DEPTH=512; thresholds are unused in engine control paths today.
- `sim_1/new/tb_axi_stream_fifo.v` and `sim_1/imports/new/tb_axi_stream_fifo.v` diverge (minor: imports version has extra `repeat(3)` guard in TC4 and Vietnamese comments). Vivado compiles the `imports/` copy.
- No TB test case exercises a full 256-beat burst (would need `cfg_hsize >= 1024B` on an aligned address).

## Verification Status (xsim 2025.1, 2026-06-26, MAX_BURST=256 / FIFO_DEPTH=512)

- `tb_axi_dmac_top` **4/4 PASS** (MAX_BURST=256, FIFO_DEPTH=512, full system end-to-end `verify_mem`)
- `tb_mm2s_engine` **5/5 PASS**, `tb_s2mm_engine` **5/5 PASS**, `tb_dmac_csr` **PASS**
- `tb_axi_stream_fifo` fixed: `pop` task uses negedge-safe FWFT protocol; `burst_read` uses handshake counter + `!fifo_empty` guard for exact-full boundary. TC1–TC7 expected PASS.
- All posedge-driving races in unit TBs fixed by driving stimulus on `@(negedge clk)`. Synchronous-reset BRAM cone fully validated.

## Simulation

Run testbenches in Vivado Simulator (xsim). No Makefile/script — launch via Vivado GUI or `vivado -mode batch -source tcl/<script>.tcl`.

## Testbench Conventions

All testbenches follow this pattern — replicate exactly when writing new ones:

```verilog
// AXI-Lite task pair (always declare both)
task axi_lite_write;
    input [31:0] addr, data;
    // drive AW + W simultaneously, wait bresp
endtask

task axi_lite_read;
    input  [31:0] addr;
    output [31:0] data;
    // drive AR, capture rdata
endtask

// IRQ wait with timeout (NEVER use bare `while` without a cycle limit)
task wait_irq;
    input integer max_cycles;
    integer i;
    begin
        for (i = 0; i < max_cycles; i = i + 1) begin
            if (irq) disable wait_irq;
            @(posedge clk);
        end
        $fatal(1, "[%0t] TIMEOUT: IRQ not received within %0d cycles", $time, max_cycles);
    end
endtask
```

- `$display("[%0t] CATEGORY: message", $time)` — timestamped output
- `$fatal(1, "...")` — assertion failure, stops simulation with exit code 1
- `$finish` — clean end after all test cases pass
- Display messages can be Vietnamese or English (preserve existing language per file)
- Variables declared at top of `initial` block (Verilog-2001: no mid-block `integer` declarations)
- **Drive edge-detected inputs (`run`, `sw_reset`) on `@(negedge clk)`, never `@(posedge clk)`.** The engines start on `run && !run_d`; changing `run` at the posedge races with the engine sampling it, drops the rising edge, and the engine stays stuck in `ST_IDLE` forever (silent — every `stat_*` times out). `tb_axi_dmac_top` avoids this by driving `run` through the CSR (AXI-Lite) so it comes out of a register; unit TBs that drive `run` directly MUST use negedge.

## IP Repository

Custom IP is packaged into `../ip_repo/axi_dmac_top_1.0/`. After RTL changes:
1. Run `source tcl/package_axi_dmac_ip.tcl` in Vivado Tcl Console
2. Script expects exactly 5 AXI interfaces inferred: S_AXI_LITE, M_AXI_MM2S, M_AXI_S2MM, M_AXIS_MM2S, S_AXIS_S2MM
3. IP GUI parameters in `ip_repo/axi_dmac_top_1.0/xgui/axi_dmac_top_v1_0.tcl` (4 params: ADDR_WIDTH, DATA_WIDTH, FIFO_DEPTH, MAX_BURST)
