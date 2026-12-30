# 2.2 AMBA AXI Protocol Fundamentals

## 2.2.1 Overview of AMBA and AXI

AMBA (Advanced Microcontroller Bus Architecture) is an on-chip bus standard developed by ARM, widely used in SoC (System-on-Chip) designs and FPGAs. AXI (Advanced eXtensible Interface), defined in AMBA 3 and extended in AMBA 4, is the highest-performance protocol in the AMBA family, designed for high-bandwidth, low-latency interconnects between masters and slaves.

This design simultaneously uses three AXI variants:

| Variant | Usage |
|---------|-------|
| **AXI4-Full** | DMA master reads/writes DDR (M_AXI_MM2S, M_AXI_S2MM) |
| **AXI4-Lite** | CPU accesses control registers (S_AXI_LITE) |
| **AXI4-Stream** | Pipeline data transfer to/from processing IP (M_AXIS_MM2S, S_AXIS_S2MM) |

---

## 2.2.2 AXI4-Full

### Five Independent Channels

AXI4-Full uses a separate-channel model between address and data, enabling pipelining and increased throughput:

```
Master                          Slave
  │──── Write Address (AW) ────►│   awaddr, awlen, awsize, awburst, awvalid, awready
  │──── Write Data    (W)  ────►│   wdata, wstrb, wlast, wvalid, wready
  │◄─── Write Response(B)  ─────│   bresp, bvalid, bready
  │──── Read  Address (AR) ────►│   araddr, arlen, arsize, arburst, arvalid, arready
  │◄─── Read  Data    (R)  ─────│   rdata, rresp, rlast, rvalid, rready
```

### Valid/Ready Handshake

Every AXI channel uses a `valid`/`ready` signal pair for synchronization:
- **Sender** asserts `valid` when data is valid and ready to be sent
- **Receiver** asserts `ready` when it can accept data
- **A transfer occurs** at the rising clock edge when both signals are simultaneously high

```
     CLK  ──┐  ┌──┐  ┌──┐  ┌──┐  ┌──
            └──┘  └──┘  └──┘  └──┘
    VALID  ────────────────────
    READY  ────────┐     ┌────────
                   └─────┘
                   │     │
                  T1    T2   ← Transfers occur at T1 and T2
```

**Key rule**: A master must not de-assert `valid` once asserted, until `ready` is received. The slave may hold `ready` low to apply backpressure.

### Burst Transfer

AXI4-Full supports burst transfers — multiple data beats per address transaction:

| Signal | Meaning |
|--------|---------|
| `ARLEN[7:0]` | Number of beats = ARLEN + 1 (0 = 1 beat, 15 = 16 beats) |
| `ARSIZE[2:0]` | Beat size: `3'b010` = 4 bytes (32-bit) |
| `ARBURST[1:0]` | Burst type: `2'b01` = INCR (incrementing address) |
| `RLAST` | Last beat of a read burst |
| `WLAST` | Last beat of a write burst |

In this design, `ARSIZE = AWSIZE = 3'b010` (fixed 4 bytes/beat) and `ARBURST = AWBURST = 2'b01` (INCR).

### Response Codes (RESP)

| Code | Name | Meaning |
|------|------|---------|
| `2'b00` | OKAY | Transaction successful |
| `2'b01` | EXOKAY | Exclusive access successful (not used) |
| `2'b10` | SLVERR | Slave Error — slave reports an internal error |
| `2'b11` | DECERR | Decode Error — invalid address |

The design detects `SLVERR` and `DECERR` and reports them to the CPU via status registers.

---

## 2.2.3 AXI4-Lite

AXI4-Lite is a simplified subset of AXI4-Full, intended for low-bandwidth configuration/control connections (such as CSR registers):

| Feature | AXI4-Full | AXI4-Lite |
|---------|-----------|-----------|
| Burst | Supported (ARLEN > 0) | Not supported (always 1 beat) |
| ARLEN/ARSIZE | Present | Not needed |
| Byte strobe | Yes | Yes |
| Use case | DDR, SRAM | CSR, registers |

The channel structure is identical to AXI4-Full but each transaction is limited to a single beat. The CSR module (`dmac_csr`) in this design is an AXI4-Lite slave.

---

## 2.2.4 AXI4-Stream

AXI4-Stream is a unidirectional protocol for continuous data streaming with no concept of addresses:

```
Producer (Master)              Consumer (Slave)
   │──── TDATA  ────────────►│   Data
   │──── TVALID ────────────►│   Valid
   │◄─── TREADY ─────────────│   Backpressure
   │──── TLAST  ────────────►│   End of packet
   │──── TKEEP  ────────────►│   Byte enable (optional)
```

| Signal | Meaning |
|--------|---------|
| `TDATA` | Data payload |
| `TVALID` | Producer has valid data |
| `TREADY` | Consumer is ready to receive |
| `TLAST` | Last beat of a packet/frame |
| `TKEEP` | Which byte lanes are valid in this beat |

**Handshake**: A transfer occurs when `TVALID && TREADY` are both high in the same clock cycle.

**TLAST** plays a critical role in DMA design: the S2MM engine uses `TLAST` to detect end-of-data from the upstream source. If `TLAST` arrives before `HSIZE × VSIZE` bytes have been received, the engine reports a `LENERR` error.

---

## 2.2.5 Comparison of Three AXI Variants

| Criterion | AXI4-Full | AXI4-Lite | AXI4-Stream |
|-----------|-----------|-----------|-------------|
| Number of channels | 5 (AW/W/B/AR/R) | 5 | 1 |
| Address | Yes | Yes | No |
| Burst | Supported | No | N/A (continuous) |
| Backpressure | Yes (valid/ready) | Yes | Yes (TREADY) |
| Use case | Memory, high-BW | CSR, registers | Data pipeline |
| In this design | M_AXI_MM2S/S2MM | S_AXI_LITE | M/S_AXIS_MM2S/S2MM |

---

## 2.2.6 The 4KB Boundary Constraint

The AXI4 specification mandates that **a burst must not cross a 4KB boundary** (4096 bytes). This simplifies the interconnect design since each burst only needs to reference at most one page in the physical address map.

Example of a violation:
```
Start address: 0x00000FF0
Burst: 16 beats × 4 bytes = 64 bytes
End address:   0x0000102F  ← Crosses 0x1000 (4KB boundary)!
                              → Violates AXI4 specification
```

To comply with this constraint, the design includes the `addr_prep_4kb` module, which automatically computes the maximum valid burst length before each transaction. The algorithm is described in detail in the addr_prep_4kb section of Chapter 3.
