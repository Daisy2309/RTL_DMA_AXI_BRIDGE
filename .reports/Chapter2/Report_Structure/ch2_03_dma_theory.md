# 2.3 DMA Controller Theory

## 2.3.1 What is DMA and Why is it Needed

DMA (Direct Memory Access) is a mechanism that allows a dedicated peripheral or controller to transfer data directly between memory and I/O devices without CPU intervention. The CPU only needs to configure the parameters and receive an interrupt upon completion.

**Comparison of two data transfer methods:**

```
PIO Method (CPU-driven):
  CPU: reads each word from Memory → stores in register → writes to Peripheral
  Cost: N × (load + store) cycles → CPU 100% occupied during transfer

DMA Method:
  CPU: configures DMA (address, size) → issues start command → continues other work
  DMA: autonomously transfers N words of data over the bus
  CPU: receives interrupt when done → processes result
```

**Benefits in FPGA image processing applications:**
- An HD frame (1920×1080, 32-bit) = ~8 MB/frame
- At 30 fps → ~240 MB/s continuous bandwidth
- CPU cannot handle this via PIO; DMA offloads the entire transfer

---

## 2.3.2 DMA Classification

### Simple DMA (used in this design)

Transfers a contiguous block of data from a source address to a destination address. Parameters:
- Source/destination address
- Transfer size (bytes)
- CPU reconfigures after each frame

### Scatter-Gather DMA

Uses a descriptor table in memory. Each descriptor specifies a non-contiguous data segment. Suitable for fragmented data transfers but more complex.

This design uses **Simple DMA** because:
- Image frames in DDR are stored contiguously or with a fixed stride
- The 2D structure (HSIZE/VSIZE/STRIDE) is sufficient to describe any standard frame buffer
- Lower complexity, appropriate for a graduation thesis

---

## 2.3.3 2D DMA and Image Frame Addressing

### The 2D DMA Concept

In most image processing systems, data stored in DDR is not always laid out as perfectly sequential pixels. Frame buffers typically have a **stride** — the byte distance from the start of one row to the start of the next — that is larger than the actual image width.

```
DDR Memory Layout (stride > hsize):
┌─────────────────────────────────────┐ ← address 0x0000_0000
│ [Row 0: HSIZE bytes] [padding bytes]│ } stride bytes
├─────────────────────────────────────┤ ← 0x0000_0000 + stride
│ [Row 1: HSIZE bytes] [padding bytes]│ } stride bytes
├─────────────────────────────────────┤
│ ...                                 │
├─────────────────────────────────────┤
│ [Row VSIZE-1: HSIZE bytes] [pad]   │
└─────────────────────────────────────┘

Example: 640×480 image, stride = 4096 bytes:
  HSIZE  = 640 × 4 = 2560 bytes (32-bit/pixel)
  VSIZE  = 480 rows
  STRIDE = 4096 bytes (1536 bytes padding per row)
  Useful data  = 2560 × 480 = 1.2 MB
  Memory footprint = 4096 × 480 = 1.87 MB
```

### Three Core Parameters

| Parameter | Register | Meaning |
|-----------|----------|---------|
| **HSIZE** | MM2S_HSIZE / S2MM_HSIZE | Useful bytes per row |
| **VSIZE** | MM2S_VSIZE / S2MM_VSIZE | Number of rows per frame |
| **STRIDE** | MM2S_STRIDE / S2MM_STRIDE | Bytes from the start of row N to the start of row N+1 |

When `STRIDE == HSIZE`: the frame buffer is contiguous in memory (no padding).  
When `STRIDE > HSIZE`: the frame buffer has padding — the DMA automatically skips the padding region.

### 2D Addressing Formula

```
Start address of row i:
  line_addr[i] = base_addr + i × STRIDE

Address of byte j in row i:
  addr[i][j] = base_addr + i × STRIDE + j

Total useful data:
  total = HSIZE × VSIZE bytes
```

---

## 2.3.4 MM2S and S2MM Channels

### MM2S (Memory-to-Stream)

Data flow: reads from DDR → outputs on AXI4-Stream:
- **Source**: Input image frame in DDR (from camera, file, or pre-processed)
- **Destination**: Image processing IP (resize, filter, codec) receiving via M_AXIS_MM2S
- **AXI master**: Read master (uses AR/R channels only)

```
DDR ──[AXI Read]──► mm2s_engine ──[FIFO]──► M_AXIS_MM2S ──► Processing IP
```

### S2MM (Stream-to-Memory)

Data flow: receives from AXI4-Stream → writes to DDR:
- **Source**: Image processing IP outputs results via S_AXIS_S2MM
- **Destination**: Result frame buffer in DDR (for display or further processing)
- **AXI master**: Write master (uses AW/W/B channels)

```
Processing IP ──► S_AXIS_S2MM ──[FIFO]──► s2mm_engine ──[AXI Write]──► DDR
```

### Parallel Operation

The MM2S and S2MM channels operate **completely independently** and can run simultaneously. In an image processing pipeline:
1. MM2S reads frame N from DDR → sends to IP
2. IP processes frame N → returns results via S2MM
3. S2MM writes results of frame N to DDR
4. Meanwhile MM2S may have already started reading frame N+1 (circular mode)

---

## 2.3.5 Interrupt on Completion (IOC) and W1C

### Interrupt Mechanism

After the engine completes the transfer of a full frame, it asserts the one-cycle `stat_ioc` pulse (Interrupt on Completion). The CSR captures this pulse into a sticky bit in the status register (DMASR[12]), and if the corresponding enable bit is set (DMACR[12]), the `irq` signal is asserted to the CPU.

```
Frame done → stat_ioc pulse → DMASR[IOC]=1 → (if IOC_IRQ_EN=1) → irq=1 → CPU ISR
```

### W1C (Write-1-to-Clear)

The error and IOC bits in DMASR are **W1C** type: the CPU must write `1` to the bit to clear it. Writing `0` has no effect.

```
CPU ISR:
  1. Read DMASR                   → identify cause of interrupt
  2. Write 1 to the relevant bit  → clear the interrupt flag
  3. The irq signal automatically de-asserts
```

The design handles the race condition: if the engine simultaneously asserts a new `stat_ioc` pulse while the CPU is clearing the bit, the new pulse is **not lost** (set wins over clear).

---

## 2.3.6 Circular Mode (Auto-Restart)

### The Problem with Single-Shot Mode

In video streaming (30/60 fps), after each frame the CPU must:
1. Receive the IOC interrupt
2. Check status
3. Reconfigure the address (if needed)
4. Write DMACR[RS]=1 to start the next frame

This latency can cause frame drops at high frame rates.

### Circular Mode Solves the Problem

When `DMACR[CIRCULAR_EN]=1`:
- The engine **automatically** reloads the frame address and size upon completion
- It does not return to `ST_IDLE`; no CPU intervention is needed between frames
- `stat_ioc` still pulses every frame → the CPU still receives an interrupt to monitor progress
- Only requires `run` (DMACR[RS]) to remain asserted

```
Frame 1 done → stat_ioc → reload → Frame 2 starts immediately
             ↑___________________________________|
                        (bypasses IDLE)
```

To exit circular mode: the CPU writes `DMACR[RS]=0`. The engine completes the current frame and then halts at `ST_IDLE`.

---

## 2.3.7 Error Flags and Classification

| Flag | DMASR Bit | Cause | Channel |
|------|-----------|-------|---------|
| **IOC** | [12] | Frame completed normally | MM2S, S2MM |
| **DECERR** | [14] | AXI slave returned DECERR (invalid address) | MM2S, S2MM |
| **SLVERR** | [15] | AXI slave returned SLVERR (internal slave error) | MM2S, S2MM |
| **LENERR** | [16] | Stream tlast arrived too early (fewer bytes than HSIZE×VSIZE) | S2MM only |

All error flags are W1C and can generate an interrupt if `ERR_IRQ_EN` (DMACR[14]) is set.
