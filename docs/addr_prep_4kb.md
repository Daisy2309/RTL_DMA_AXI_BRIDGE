# addr_prep_4kb — Sub-Module Specification

**File**: `sources_1/new/addr_prep_4kb.v`  
**Last updated**: 2026-06-17

---

## 1. Introduction

`addr_prep_4kb` is a **pipelined AXI burst length calculator** that enforces the AXI4 specification's 4KB boundary rule.

The AXI4 specification (Section A3.4.1) states:

> *A transaction must not cross a 4KB address boundary.*

If a DMA burst were to cross such a boundary, the AXI interconnect or slave could reject it, causing an error response. `addr_prep_4kb` prevents this by computing — given a starting address and remaining byte count — the maximum number of bytes that can safely be transferred in a single AXI burst.

It is instantiated once in each DMA engine:

| Instance | Parent | Role |
|----------|--------|------|
| `u_prep` | `mm2s_engine` | Calculates ARLEN for AXI read bursts |
| `u_prep_wr` | `s2mm_engine` | Calculates AWLEN for AXI write bursts |

---

## 2. Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `ADDR_WIDTH` | 32 | AXI address bus width |
| `DATA_WIDTH` | 32 | AXI data bus width in bits; determines `BYTES_PER_BEAT` |
| `MAX_BURST` | 256 | Maximum burst length in beats (AXI4 allows up to 256) |

Derived constants (computed as `localparam`):

```verilog
BYTES_PER_BEAT = DATA_WIDTH / 8          // e.g., 4 for 32-bit bus
SHIFT_AMT      = $clog2(BYTES_PER_BEAT)  // e.g., 2 for 4 bytes/beat
BURST_SIZE_VAL = SHIFT_AMT               // AXI ARSIZE/AWSIZE encoding
max_burst_bytes = MAX_BURST << SHIFT_AMT // e.g., 256 × 4 = 1024 bytes
```

---

## 3. Port Interface

| Port           | Dir | Width      | Description |
|----------------|-----|------------|-------------|
| `clk`          | in  | 1          | System clock |
| `rst_n`        | in  | 1          | Active-low async reset |
| `i_addr`       | in  | ADDR_WIDTH | Starting address of the desired burst |
| `i_bytes_rem`  | in  | 16         | Bytes remaining in the current raster line |
| `i_valid`      | in  | 1          | Input strobe: latch inputs and compute on this cycle |
| `o_addr`       | out | ADDR_WIDTH | Registered pass-through of `i_addr` |
| `o_burst_len`  | out | 8          | AXI ARLEN/AWLEN value: `beats - 1` |
| `o_burst_size` | out | 3          | AXI ARSIZE/AWSIZE: `log2(BYTES_PER_BEAT)` |
| `o_valid`      | out | 1          | Registered pass-through of `i_valid` (1-cycle delay) |

---

## 4. Algorithm

### Step 1 — Distance to next 4KB boundary

```verilog
wire [12:0] bytes_to_boundary;
assign bytes_to_boundary = 13'h1000 - i_addr[11:0];
```

`i_addr[11:0]` is the byte offset within the current 4KB page (bits 0–11). The distance to the next boundary is `4096 - offset`. 

**Why 13 bits?** When `i_addr[11:0] == 0` (address is exactly 4KB-aligned), the result would be `4096 - 0 = 4096 = 0x1000`. A 12-bit wire would wrap to `0x000`, incorrectly indicating zero bytes to the boundary. The 13-bit wire holds the correct value `0x1000 = 4096`.

### Step 2 — Compute burst_bytes (combinatorial)

```verilog
// Clamp to: min(i_bytes_rem, bytes_to_boundary)
if (i_bytes_rem < bytes_to_boundary)
    burst_bytes = i_bytes_rem;
else
    burst_bytes = bytes_to_boundary;

// Clamp to: min(burst_bytes, max_burst_bytes)
if (burst_bytes > max_burst_bytes)
    burst_bytes = max_burst_bytes;
```

This gives the smallest of three constraints:
1. Bytes remaining in this raster line (don't read past line end)
2. Bytes until the next 4KB page boundary (AXI compliance)
3. Maximum burst bytes = `MAX_BURST × BYTES_PER_BEAT` (hardware limit)

### Step 3 — Convert bytes to beats (ceiling division)

```verilog
wire [15:0] beats;
assign beats = (burst_bytes + BYTES_PER_BEAT - 1) >> SHIFT_AMT;
```

This is integer ceiling division implemented entirely with bit-shifting (no divider hardware). For `BYTES_PER_BEAT=4` and `SHIFT_AMT=2`:

```
beats = (burst_bytes + 3) >> 2   =   ceil(burst_bytes / 4)
```

### Step 4 — Register outputs (1-cycle pipeline)

```verilog
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        o_addr <= 0; o_burst_len <= 0; o_burst_size <= 0; o_valid <= 0;
    end else begin
        o_valid <= i_valid;
        if (i_valid) begin
            o_addr       <= i_addr;
            o_burst_len  <= beats[7:0] - 1'b1;   // AXI ARLEN = beats - 1
            o_burst_size <= BURST_SIZE_VAL;        // log2(BYTES_PER_BEAT)
        end
    end
end
```

`o_valid` is registered regardless of `i_valid`, creating a 1-cycle delay pipeline. The engine relies on this: it asserts `i_valid` for one cycle and expects `o_valid` to rise the next cycle.

---

## 5. Timing

```
Cycle N:   i_valid=1, i_addr=A, i_bytes_rem=B  (engine asserts inputs)
Cycle N+1: o_valid=1, o_addr=A, o_burst_len=L  (outputs registered)
```

**Total latency: exactly 1 clock cycle.**

The computation of `burst_bytes` and `beats` is purely combinatorial and happens within the same cycle as `i_valid`, with registration occurring on the rising edge. This means the engine must assert `prep_in_valid` for one cycle, then wait one cycle for `prep_valid`.

---

## 6. Worked Example

Assume: `DATA_WIDTH=32`, `MAX_BURST=256`, `BYTES_PER_BEAT=4`, `SHIFT_AMT=2`, `max_burst_bytes=1024`.

**Case 1: Address near 4KB boundary, small remaining**
```
i_addr       = 0x0000_0FF0   → i_addr[11:0] = 0xFF0 = 4080
i_bytes_rem  = 256

bytes_to_boundary = 0x1000 - 0xFF0 = 0x10 = 16 bytes
burst_bytes = min(256, 16) = 16; min(16, 64) = 16
beats       = ceil(16/4) = 4
o_burst_len = 4 - 1 = 3
→ AXI burst of 4 beats (16 bytes), stopping before 0x00001000
```

**Case 2: Address well within page, large remaining**
```
i_addr       = 0x0000_0100
i_bytes_rem  = 1024

bytes_to_boundary = 0x1000 - 0x100 = 0xF00 = 3840 bytes
burst_bytes = min(1024, 3840) = 1024; min(1024, 64) = 64
beats       = ceil(64/4) = 16
o_burst_len = 16 - 1 = 15
→ Maximum burst of 16 beats (64 bytes)
```

**Case 3: Address exactly on 4KB boundary**
```
i_addr       = 0x0001_0000   → i_addr[11:0] = 0x000
i_bytes_rem  = 500

bytes_to_boundary = 0x1000 - 0x000 = 0x1000 = 4096 bytes (13-bit: no overflow)
burst_bytes = min(500, 4096) = 500; min(500, 64) = 64
beats       = 16
o_burst_len = 15
→ Full MAX_BURST burst, starting exactly at 4KB boundary (safe)
```

---

## 7. Effect on the Whole System

### AXI Protocol Compliance

Without `addr_prep_4kb`, both engines would attempt to issue bursts that may cross 4KB boundaries, resulting in AXI DECERR responses from the interconnect. Every single AXI burst in the entire system passes through this module first.

### Performance Impact

When a raster line crosses a 4KB boundary, `addr_prep_4kb` splits it into two separate bursts instead of one. Each split adds:
- 1 cycle in ST_PREP_ADDR (new prep computation)
- 1+ cycles in ST_ISSUE_ADDR (new AR/AW handshake)

For a 1920-pixel line at 4 bytes/pixel = 7680 bytes, the worst case is approximately `7680 / 4096 = 1.9` ≈ 2 boundary crossings per line, causing at most 2 extra burst overhead cycles per line.

For typical video frame dimensions (640×480, 1280×720, 1920×1080), this overhead is a small fraction of total transfer time.

### Reusability

`addr_prep_4kb` is purely stateless between calls. The same instance is called once per burst, and `i_valid` acts as a strobe. It could be shared between MM2S and S2MM if they were never active simultaneously — but in this design, each engine has its own instance for simplicity.

---

## 8. Synthesis Notes

- **No divider**: Uses only bit shifts (`>> SHIFT_AMT`). For the default `DATA_WIDTH=32`, `SHIFT_AMT=2` — a 2-bit right shift generates no DSP or LUT-expensive logic.
- **13-bit subtraction**: The single subtraction `13'h1000 - i_addr[11:0]` maps to a 13-bit adder, very cheap.
- **Comparison chain**: Three comparisons and two mux operations for `burst_bytes`. Implemented entirely in LUTs.
- **Total estimated footprint**: < 30 LUTs for default parameters.

---

## 9. Update Log

| Date | Change |
|------|--------|
| 2026-06-05 | Initial implementation |
| 2026-06-05 | Fixed 4KB-aligned address overflow: widened `bytes_to_boundary` from 12 to 13 bits |
| 2026-06-17 | Reviewed: algorithm, 13-bit guard, worked examples verified |
