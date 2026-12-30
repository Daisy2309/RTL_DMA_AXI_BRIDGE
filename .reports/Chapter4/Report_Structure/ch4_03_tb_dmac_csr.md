# 4.3 Verification of `dmac_csr`

**Source file**: `sim_1/new/tb_dmac_csr.v` (428 lines)  
**DUT**: `sources_1/new/dmac_csr.v`  
**Status (xsim 2025.1)**: **PASS**. Fix applied: `axi_lite_read` drives `AR` on `@(negedge clk)` —
`arready` is combinational, so driving `arvalid` at the posedge raced with it. CSR is unaffected by the
MAX_BURST/FIFO changes.

---

## 4.3.1 Testbench Overview

`tb_dmac_csr` verifies the Control/Status Register block in isolation. It exercises:
- All 14 registers in the register map via AXI4-Lite transactions
- CDC pulse synchronizer path from engine domain (`clk_dma`) to bus domain (`clk`)
- W1C interrupt clearing mechanism
- Write-protection SLVERR response on locked registers

DUT instantiation:

```verilog
dmac_csr #(
    .ADDR_WIDTH(32)
) u_dut (
    .clk             (clk),          // 100 MHz, AXI bus domain
    .clk_dma         (clk_dma),      // ~142 MHz, DMA engine domain
    .rst_n           (rst_n),
    // AXI4-Lite slave (s_axi_* ports) ...
    // MM2S engine interface (mm2s_halted, mm2s_ioc_set, mm2s_irq_out, ...) ...
    // S2MM engine interface (s2mm_halted, s2mm_lenerr_set, s2mm_irq_out, ...) ...
);
```

Engine status inputs (`mm2s_ioc_set`, `s2mm_decerr_set`, etc.) are driven directly by the testbench as `reg` signals, allowing the TB to inject pulses without needing the full DMA engine.

---

## 4.3.2 Dual-Clock Setup and CDC Path

A key design goal of the CSR module is capturing one-shot `stat_*` pulses from the DMA engine domain and making them visible as sticky bits in the bus-domain register. The testbench uses two independent clocks to exercise this path:

```verilog
parameter CLK_PERIOD     = 10;  // 100 MHz — AXI bus / CSR domain
parameter CLK_DMA_PERIOD =  7;  // ~142 MHz — engine domain (7/10 non-integer ratio)

always #(CLK_PERIOD/2)     clk     = ~clk;
always #(CLK_DMA_PERIOD/2) clk_dma = ~clk_dma;
```

The non-integer ratio (7 ns vs 10 ns) means the clocks have no fixed phase relationship — this stresses the CDC synchronizer with metastability-prone edge alignments similar to a real silicon implementation.

**CDC path** (refer to §3.4 of Chapter 3):
1. Engine asserts `mm2s_ioc_set` for 1 cycle on `clk_dma`
2. Toggle FF in `dmac_csr` toggles on `clk_dma`
3. 3-stage synchronizer (`(* ASYNC_REG *)`) resolves the toggle to `clk` domain
4. XOR of `sync[2]` and `sync[1]` re-creates a 1-cycle pulse in `clk` domain
5. Pulse sets the sticky `IOC` bit in `MM2S_DMASR[12]`
6. `irq_out` asserts if `IOC_IRQ_EN` bit is set in `MM2S_DMACR[12]`

The minimum observable latency is 3 `clk` cycles ≈ 30 ns. The testbench waits `repeat(5) @(posedge clk)` after asserting a CDC pulse to guarantee the synchronized pulse has propagated.

### AXI4-Lite Write Task

The `axi_write` task in `tb_dmac_csr` adds a `bresp_out` return value:

```verilog
task axi_write(input [31:0] addr, input [31:0] data, input [3:0] strb, output [1:0] bresp_out);
```

It drives AW and W channels in a `fork/join` (allowing simultaneous acceptance by the CSR), then waits for the B response. This variant is used in TC5 to check for SLVERR.

---

## 4.3.3 Test Case 1 — MM2S Register Configuration

**Objective**: Write a realistic 1080p frame configuration to all four MM2S channel registers and verify read-back matches.

**Stimulus**:

```verilog
axi_write(32'h08, 32'hA000_1000, 4'hF, bresp);   // MM2S_SA   = 0xA000_1000
axi_write(32'h0C, 32'h0000_0780, 4'hF, bresp);   // MM2S_HSIZE = 1920 bytes (1920px × 1B, Y-plane)
axi_write(32'h10, 32'h0000_0438, 4'hF, bresp);   // MM2S_VSIZE = 1080 lines
axi_write(32'h14, 32'h0000_2000, 4'hF, bresp);   // MM2S_STRIDE = 8192 bytes (8KB stride)
```

This represents a 1920×1080 grayscale image stored at address `0xA000_1000` in a DDR frame buffer with an 8KB row stride.

**Read-back verification**:

```verilog
axi_read(32'h08, read_data);
if (read_data !== 32'hA000_1000)
    $fatal(1, "[%0t] Mismatch MM2S_SA!", $time);
axi_read(32'h0C, read_data);
if (read_data[15:0] !== 16'h0780)
    $fatal(1, "[%0t] Mismatch MM2S_HSIZE!", $time);
```

**Expected**: All read-back values match written values exactly. `bresp = 2'b00` (OKAY) on all writes (engine is halted = initial state).

---

## 4.3.4 Test Case 2 — IOC Interrupt via CDC Path

**Objective**: Verify the full CDC path from engine pulse to interrupt pin.

**Stimulus**:

```verilog
// 1. Enable IOC interrupt and start engine (run=1, IOC_IRQ_EN=1)
axi_write(32'h00, 32'h0000_1001, 4'h3, bresp);   // MM2S_DMACR: RS=1, IOC_IRQ_EN=1

// 2. Simulate engine transition to running
mm2s_idle   = 1'b0;
mm2s_halted = 1'b0;

// 3. Assert stat_ioc for 1 cycle on clk_dma domain
@(posedge clk_dma);
mm2s_ioc_set = 1'b1;
@(posedge clk_dma);
mm2s_ioc_set = 1'b0;

// 4. Wait for CDC synchronization (minimum 3 clk cycles)
repeat(5) @(posedge clk);
```

**Expected behavior**:
- `mm2s_irq_out = 1` after CDC latency
- `MM2S_DMASR[12]` (IOC sticky bit) = 1 (verified by read-back)

**Pass assertion**:
```verilog
if (mm2s_irq_out !== 1'b1)
    $fatal(1, "[%0t] [FAIL] MM2S Interrupt not triggered after CDC wait.", $time);
$display("[%0t] [SUCCESS] MM2S Interrupt Triggered.", $time);
```

**Key waveform** (Fig 4.4): Shows `clk_dma` toggle FF output, the 3-stage sync chain on `clk`, the XOR pulse at stage 3, and the resulting `MM2S_DMASR[12]` and `mm2s_irq_out` assertions.

---

## 4.3.5 Test Case 3 — W1C Interrupt Clear

**Objective**: Verify CPU can clear the IOC sticky bit by writing a 1 to it (Write-1-to-Clear).

**Stimulus** (immediately after TC2):

```verilog
// Clear IOC bit: DMASR[12]=1 → write 1 to bit 12 = 0x1000
// Use strb=4'h2 to target only bits [15:8]
axi_write(32'h04, 32'h0000_1000, 4'h2, bresp);
```

The byte strobe `4'h2` selects byte lane 1 (bits [15:8]), which covers bit 12 (IOC).

**Expected behavior**:
- `MM2S_DMASR[12]` clears to 0
- `mm2s_irq_out` de-asserts to 0
- Set-wins race: if a new IOC pulse arrives simultaneously with the W1C write, the pulse wins and IRQ stays asserted

**Pass assertion**:
```verilog
#10;  // one extra cycle for clear to propagate
if (mm2s_irq_out !== 1'b0)
    $fatal(1, "[%0t] [FAIL] W1C failed to clear MM2S Interrupt.", $time);
$display("[%0t] [SUCCESS] MM2S Interrupt Cleared using W1C.", $time);
```

---

## 4.3.6 Test Case 4 — S2MM Error Interrupts (DECERR and LENERR)

**Objective**: Verify both S2MM error interrupt paths: DECERR (AXI decode error) and LENERR (stream length mismatch), each going through the CDC path and responding to W1C clear.

### Sub-test 4a: DECERR

```verilog
axi_write(32'h38, 32'hB000_2000, 4'hF, bresp);    // S2MM_DA
axi_write(32'h30, 32'h0000_4001, 4'h3, bresp);    // S2MM_DMACR: RS=1, ERR_IRQ_EN=1

s2mm_halted = 1'b0; s2mm_idle = 1'b0;

@(posedge clk_dma);
s2mm_decerr_set = 1'b1;
@(posedge clk_dma);
s2mm_decerr_set = 1'b0;
repeat(5) @(posedge clk);

// Check IRQ asserted; read S2MM_DMASR to confirm DECERR bit
// W1C: write 0x4000 (bit 14) with strb=4'h2
axi_write(32'h34, 32'h0000_4000, 4'h2, bresp);
```

### Sub-test 4b: LENERR

```verilog
@(posedge clk_dma);
s2mm_lenerr_set = 1'b1;
@(posedge clk_dma);
s2mm_lenerr_set = 1'b0;
repeat(5) @(posedge clk);

// LENERR is bit 16 of S2MM_DMASR — clear with strb=4'h4 (byte 2)
axi_write(32'h34, 32'h0001_0000, 4'h4, bresp);
```

**Expected behavior**:
- After DECERR pulse: `s2mm_irq_out = 1`, `S2MM_DMASR[14] = 1`; after W1C: both clear
- After LENERR pulse: `s2mm_irq_out = 1`, `S2MM_DMASR[16] = 1`; after W1C: both clear

This confirms the byte-addressed W1C mechanism handles multi-byte status registers correctly.

---

## 4.3.7 Test Case 5 — Hardware Security Lock

**Objective**: Verify that writing to protected configuration registers (SA, HSIZE, VSIZE, STRIDE) while the engine is running returns SLVERR and does not modify the register.

**Context**: MM2S engine is still in running state (`mm2s_halted = 0`) from TC2/TC3.

**Stimulus**:
```verilog
// Attempt to overwrite MM2S_SA while engine is not halted
axi_write(32'h08, 32'hDEAD_BEEF, 4'hF, bresp);

// Check BRESP
if (bresp !== 2'b10)
    $fatal(1, "[%0t] [FAIL] Hardware Lock Failed. BRESP=2'b%b", $time, bresp);
$display("[%0t] [SUCCESS] Hardware Lock Working! SLVERR returned.", $time);

// Verify register was not overwritten
axi_read(32'h08, read_data);
if (read_data !== 32'hA000_1000)   // original value from TC1
    $fatal(1, "[%0t] [FAIL] Data corruption!", $time);
```

**Expected behavior**:
- `s_axi_bresp = 2'b10` (SLVERR) on the B channel response
- `MM2S_SA` register retains its previous value `0xA000_1000`

**Key waveform** (Fig 4.5): Shows AXI4-Lite write transaction with SLVERR returned on `s_axi_bresp`; the register value read-back matches the pre-write value.

---

## 4.3.8 Simulation Results Summary

The testbench ends with:

```
=== Simulation Finished Successfully ===
```

**Table 4.3 — `tb_dmac_csr` test case summary**

| TC# | Name | Mechanism Verified | Pass Condition |
|-----|------|--------------------|---------------|
| TC1 | MM2S Register Config | AXI4-Lite R/W, register storage | Read-back exact match for SA/HSIZE/VSIZE/STRIDE |
| TC2 | MM2S IOC Interrupt | CDC toggle sync → sticky bit → IRQ | `mm2s_irq_out=1` within 5 clk cycles of pulse |
| TC3 | W1C Clear | Write-1-to-Clear sticky bit | `mm2s_irq_out=0` after W1C write |
| TC4 | S2MM DECERR + LENERR | CDC path for error bits; byte-addressed W1C | Both error bits set then cleared correctly |
| TC5 | HW Security Lock | Write-protect on running engine | `BRESP=SLVERR`; register data unchanged |

All 5 test cases **PASS** (verified in xsim 2025.1, 2026-06-24).

**Pre-existing testbench fix.** The `axi_read` task originally drove `s_axi_arvalid`
on `@(posedge clk)`. Because the CSR's `s_axi_arready` is combinational (asserts
whenever the read channel is idle), the task's `while(!s_axi_arready)` exited
immediately even though the CSR had not yet sampled `arvalid=1` at a clock edge;
the task then de-asserted `arvalid`, so the CSR never latched the read and
`s_axi_rvalid` never came (read hung). Fixed by driving the AR phase on
`@(negedge clk)` so `arvalid` is stable before the CSR samples it at the posedge.
The write path was unaffected (it holds `awvalid`/`wvalid` in a `fork` until
`awready`/`wready`). The CSR RTL is unchanged and also reads/writes correctly in
`tb_axi_dmac_top`.
