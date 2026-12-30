# 3.7 4KB Address Computation Block — addr_prep_4kb

## 3.7.1 Overview and Motivation

The `addr_prep_4kb` module resolves a fundamental AXI4 constraint: **a burst must not cross a 4KB boundary** (4096 bytes, meaning bits [11:0] of the address must not overflow from `0xFFF` to `0x000` within a single burst).

**Position in the system**: Instantiated inside both `mm2s_engine` and `s2mm_engine`, computing the valid `ARLEN`/`AWLEN` before every burst.

**RTL file**: `sources_1/new/addr_prep_4kb.v`

---

## 3.7.2 Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `ADDR_WIDTH` | 32 | AXI address width |
| `DATA_WIDTH` | 32 | Data width (determines bytes/beat) |
| `MAX_BURST` | 16 | Maximum number of beats allowed in one burst |

**Derived constants** (computed internally in RTL):
```verilog
localparam BYTES_PER_BEAT = DATA_WIDTH / 8;  // = 4 (for DATA_WIDTH=32)
localparam SHIFT_AMT      = $clog2(BYTES_PER_BEAT);  // = 2 (log2(4))
```

---

## 3.7.3 Interface

| Signal | Direction | Width | Description |
|--------|-----------|-------|-------------|
| `clk` | Input | 1 | Clock |
| `rst_n` | Input | 1 | Asynchronous active-low reset |
| `i_addr` | Input | `ADDR_WIDTH` | Burst start address |
| `i_bytes_rem` | Input | 16 | Bytes remaining in the current row |
| `i_valid` | Input | 1 | Computation request (1-cycle strobe) |
| `o_addr` | Output | `ADDR_WIDTH` | Pass-through address (= i_addr, delayed 1 cycle) |
| `o_burst_len` | Output | 8 | ARLEN/AWLEN (0-based: 0=1beat, 15=16beats) |
| `o_burst_size` | Output | 3 | ARSIZE/AWSIZE (= `SHIFT_AMT`) |
| `o_valid` | Output | 1 | Result ready (1 cycle after i_valid) |

---

## 3.7.4 Triple-Clamp Algorithm

### Step 1: Compute bytes to the next 4KB boundary

```verilog
// Use 13-bit to avoid overflow when addr[11:0] = 0 (exactly on a 4KB boundary)
wire [12:0] bytes_to_boundary = 13'd4096 - {1'b0, i_addr[11:0]};
```

Examples:
- `i_addr[11:0] = 0xFF0` → `bytes_to_boundary = 4096 - 4080 = 16` (4 beats)
- `i_addr[11:0] = 0x000` → `bytes_to_boundary = 4096 - 0 = 4096` (1024 beats)

### Step 2: Apply three simultaneous constraints

The burst length must satisfy **all three** conditions:

```
burst_bytes ≤ i_bytes_rem                   [Clamp 1: do not exceed remaining bytes]
burst_bytes ≤ bytes_to_boundary             [Clamp 2: do not cross 4KB boundary]
burst_bytes ≤ MAX_BURST × BYTES_PER_BEAT    [Clamp 3: do not exceed MAX_BURST]
```

RTL implements this as a chain of MIN operations:

```verilog
// Clamp 1 vs Clamp 2: take min(bytes_rem, bytes_to_boundary)
wire [13:0] clamp_rem_boundary = (i_bytes_rem < bytes_to_boundary)
                                  ? {2'b0, i_bytes_rem}
                                  : {1'b0, bytes_to_boundary};

// Clamp result against MAX_BURST × BYTES_PER_BEAT:
wire [13:0] max_burst_bytes = MAX_BURST * BYTES_PER_BEAT;  // = 64
wire [13:0] burst_bytes = (clamp_rem_boundary < max_burst_bytes)
                           ? clamp_rem_boundary
                           : max_burst_bytes;
```

### Step 3: Convert bytes → ARLEN

```verilog
// Divide by BYTES_PER_BEAT using bit shift (avoids a hardware divider):
wire [7:0] burst_beats = burst_bytes[13:SHIFT_AMT];  // = burst_bytes >> 2

// Convert to 0-based ARLEN:
o_burst_len = burst_beats - 1;
```

### Step 4: Pipeline register (1 cycle latency)

```verilog
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        o_valid      <= 1'b0;
        o_addr       <= 0;
        o_burst_len  <= 0;
        o_burst_size <= 0;
    end else begin
        o_valid      <= i_valid;          // Delay 1 cycle
        o_addr       <= i_addr;           // Pass-through, delayed 1 cycle
        o_burst_len  <= burst_beats - 1;  // 0-based result
        o_burst_size <= SHIFT_AMT[2:0];   // = 3'b010 (4 bytes)
    end
end
```

---

## 3.7.5 Numerical Examples

Assume `DATA_WIDTH=32`, `MAX_BURST=16`:

| `i_addr` | `addr[11:0]` | `bytes_to_4KB` | `i_bytes_rem` | `burst_bytes` | `burst_beats` | `ARLEN` |
|---------|-------------|----------------|--------------|--------------|--------------|---------|
| `0x10000000` | `0x000` | 4096 | 2560 | MIN(2560, 4096, 64) = **64** | 16 | **15** |
| `0x10000040` | `0x040` | 4032 | 2496 | MIN(2496, 4032, 64) = **64** | 16 | **15** |
| `0x10000FF0` | `0xFF0` | 16   | 2560 | MIN(2560, 16, 64) = **16** | 4  | **3** |
| `0x10001000` | `0x000` | 4096 | 2544 | MIN(2544, 4096, 64) = **64** | 16 | **15** |
| `0x10000010` | `0x010` | 4080 | 12   | MIN(12, 4080, 64) = **12** | 3  | **2** |

---

## 3.7.6 Burst Split Example at a 4KB Boundary

```
Configuration: SA=0x00000FC0, HSIZE=256 bytes, DATA_WIDTH=32

Row 0:
  Burst 1:
    i_addr = 0x00000FC0, addr[11:0]=0xFC0
    bytes_to_4KB = 4096 - 3008 = 1088 → clamped to min(256, 1088, 64) = 64
    ARLEN = 15, covers 16 beats × 4 = 64 bytes [0xFC0..0xFFF]
    
  Burst 2:
    i_addr = 0x00001000 (past 4KB boundary — OK because it is a new burst)
    addr[11:0] = 0x000
    bytes_to_4KB = 4096, bytes_rem = 192
    burst_bytes = min(192, 4096, 64) = 64
    ARLEN = 15 [0x1000..0x103F]
    
  Burst 3:
    i_addr = 0x00001040
    bytes_rem = 128 → 64 → ARLEN = 15 [0x1040..0x107F]
    
  Burst 4:
    i_addr = 0x00001080
    bytes_rem = 64 → ARLEN = 15 [0x1080..0x10BF]
    → Row complete (256 bytes / 4 bursts)
```

---

## 3.7.7 Integration with Engines

```
Engine (mm2s/s2mm)          addr_prep_4kb
      │                           │
      │── i_addr = cur_addr ─────►│
      │── i_bytes_rem ────────────►│
      │── i_valid = 1 ────────────►│
      │                           │── (1 cycle later) ──►
      │◄── o_valid ───────────────│
      │◄── o_burst_len ───────────│
      │◄── o_addr ────────────────│

Engine in ST_PREP_ADDR: initiates computation
                    ↓ (1 cycle later)
Engine in ST_ISSUE_ADDR: receives o_burst_len → uses it as ARLEN/AWLEN
```

The one-cycle latency is handled naturally by the engine FSM: the `ST_PREP_ADDR` state waits for `prep_valid` before transitioning to `ST_ISSUE_ADDR`.

---

## 3.7.8 Synthesis Optimization

**Bit-shift instead of division**: With `DATA_WIDTH=32` (a power of 2), the division `burst_bytes / 4` is replaced by `burst_bytes >> 2`, avoiding the synthesis of a hardware divider. Vivado recognizes this pattern and maps it to simple wire connections with zero LUT cost.

**No state machine**: The module is a pure pipeline register — all logic is combinatorial, registered at the output. The critical path is short, making it easy to meet tight timing constraints.
