# MAX_BURST Optimization — Justification & Quantitative Analysis

**Context:** Verification Phase 2 / Tier A found the custom DMA **fails real-time** FullHD30 @32 bpp
at a realistic DDR open latency (40.2 ms/frame @ N=8 → 24.9 FPS). This document justifies, with numbers
derived from the measured benchmark model, **why increasing `MAX_BURST` is the correct first
optimization** and predicts the result before re-simulation.

Source data: [bench_tierA.txt](bench_tierA.txt) · TB: `sim_1/new/tb_axi_dmac_bench.v` · xsim 2025.1.

---

## 1. The spec is theoretically achievable (so the gap is efficiency, not bandwidth)

Real-time budget = 33.33 ms/frame. Theoretical floor at 100% AXI efficiency (1 beat/cycle):

```
2,073,600 beats × 10 ns = 20.74 ms = 62% of budget
```

20.74 ms < 33.33 ms ⟹ **real-time @32 bpp is reachable in principle, with margin.** The design does
not lack raw bandwidth; it lacks **efficiency**. Required efficiency ≥ 62%; measured = **52%** (@N=8).
The gap is small.

---

## 2. Bottleneck decomposition (fitted to measured data, R²=1.000)

The benchmark established `cycles(K)=overhead + K·per_line`. Decomposing `per_line`:

```
per_line = beats + bursts × (fsm_overhead + N)
         = 1920  + 120    × (7           + N)        ← validates: N=8 → 3720 (measured 3721) ✓
```

| Term | Value | Meaning | Driven by |
|------|-------|---------|-----------|
| beats | 1920 | pure data beats/line (the floor) | DATA_WIDTH, HSIZE |
| bursts | **120** | bursts/line = 7680 B ÷ (MAX_BURST×4 B) | **MAX_BURST = 16** |
| fsm_overhead | ~7 | FSM/handshake cycles per burst | engine FSM |
| N | DDR open latency | paid **once per burst** | DDR / bus |

**Key insight:** the entire excess over the 1920-beat floor is `bursts × (7+N)`. With MAX_BURST=16,
each 7680-byte line is fragmented into **120 short bursts**, so the per-burst overhead and the DDR
open latency are each paid **120 times per line**. Cutting the burst count is the direct lever.

Budget per line = 33.33 ms ÷ 1080 = **3086 cycles**. Current = 3720 → over by 634. Only a modest
reduction is needed.

---

## 3. Prediction: MAX_BURST sweep (model, @N=8)

bursts(MAX_BURST=B) ≈ 1920 / B  →  per_line ≈ 1920 + (1920/B)·(7+N)

| MAX_BURST | bursts/line | per_line (N=8) | frame_time @1080 | eff | Real-time 30? |
|-----------|-------------|----------------|------------------|-----|---------------|
| 16 (now)  | 120         | 3720           | **40.2 ms**      | 52% | ❌ FAIL |
| 32        | 60          | 2820           | **30.5 ms**      | 68% | ✅ PASS (sát) |
| 64        | 30          | 2370           | **25.6 ms**      | 81% | ✅ PASS |
| 128       | 15          | 2145           | **23.2 ms**      | 90% | ✅ PASS |
| **256** (AXI max) | ~8  | ~2032          | **~21.9 ms**     | 95% | ✅ PASS, large margin |

> Approximation note: actual burst count is slightly higher than 1920/B because each 7680-byte line
> (> 4 KB) crosses 1–2 page boundaries, where `addr_prep_4kb` splits the burst. This adds a few
> bursts/line; the measured numbers (Section 5) supersede the model.

**Crossover:** real-time is met from **MAX_BURST = 32** upward. MAX_BURST=256 gives ~95% efficiency,
approaching the 20.74 ms floor.

---

## 4. Why this lever is cheap (no architectural change)

- `MAX_BURST` is **already parameterized up to 256** end-to-end: `o_burst_len` is the 8-bit AXI
  ARLEN/AWLEN ([addr_prep_4kb.v:50,103](../sources_1/new/addr_prep_4kb.v#L103)),
  `max_burst_bytes = MAX_BURST << SHIFT_AMT` ([addr_prep_4kb.v:66](../sources_1/new/addr_prep_4kb.v#L66)).
  **No RTL logic is rewritten.**
- The stream FIFO backpressures per beat (`m_axi_rready = … && fifo_wr_ready`,
  [mm2s_engine.v:173](../sources_1/new/mm2s_engine.v#L173)), so a burst longer than `FIFO_DEPTH=64`
  stalls mid-burst but **never deadlocks** — correctness is preserved. The DDR open latency is still
  paid only once per (now longer) burst, so the amortization holds even with the 64-deep FIFO.
- It is a **compile-time parameter**, not a runtime CSR → requires re-synth / re-impl / re-package +
  re-verify, but no redesign.
- 4 KB rule still honoured: at MAX_BURST=256, burst = 1024 B < 4096 B, so bursts only split when a
  line crosses a page boundary.

### ⚠️ HARD CONSTRAINT discovered by simulation: `FIFO_DEPTH > MAX_BURST`

First re-sim attempt (MAX_BURST=256, FIFO_DEPTH unchanged at 64) **deadlocked**. Root cause: S2MM
waits for a **whole burst** to be buffered before issuing AW
([s2mm_engine.v:239-240](../sources_1/new/s2mm_engine.v#L239)):
```verilog
ST_WAIT_FIFO: if (fifo_occupancy >= required_beats) next_state = ST_ISSUE_ADDR; // required_beats = burst_len+1
```
With `required_beats = 256` but `fifo_occupancy` capped at `FIFO_DEPTH = 64`, the condition is never
true → the FSM is trapped in `ST_WAIT_FIFO` forever. **This is NOT optional tuning — raising
`MAX_BURST` mandates `FIFO_DEPTH > MAX_BURST`** (use margin to avoid the exact-full boundary). Config
used: `FIFO_DEPTH = 512`, `FIFO_ADDR_WIDTH = 9`. Cost: each engine FIFO grows 64→512 deep (32-bit) →
~1 RAMB18 each (modest BRAM increase; quantify at re-synth, gate D2). Lighter alternative if BRAM is
tight: `MAX_BURST=64` + `FIFO_DEPTH=128` (still meets the spec, see §3).

---

## 5. Measured confirmation — MAX_BURST=256, FIFO_DEPTH=512 (xsim, 2026-06-25)

Re-simulated `tb_axi_dmac_bench.v` (DDR_OPEN_LAT=8). **All 4 K-runs PASS** (CRC match, beat counts
exact). Prediction confirmed almost exactly:

| Metric | Before (MAX_BURST=16) | After (MAX_BURST=256) | Predicted |
|--------|----------------------|----------------------|-----------|
| read efficiency | 0.52 | **0.9445** | ~0.95 |
| write efficiency | 0.52 | **0.9408** | ~0.95 |
| per_line (slope) | 3721 | **2041** | ~2032 |
| frame_time @1080 | 40.19 ms | **22.05 ms** | ~21.9 ms |
| achieved FPS | 24.88 | **45.36** | — |
| throughput (DDR-ideal) | 206 MB/s | **376 MB/s** | — |
| **real-time @FullHD30** | ❌ FAIL | ✅ **PASS (1.5× margin)** | PASS |

fit: `cycles(K) = 274 + 2041·K`, R² = 1.000000.

**Functional regression (same config):** `tb_axi_dmac_top` 4/4 PASS, `tb_mm2s_engine` 5/5 PASS,
`tb_s2mm_engine` 5/5 PASS — no regression from the parameter change.

**Result:** raising MAX_BURST 16→256 (with the mandated FIFO_DEPTH 64→512) takes the design from
**FAIL (40 ms) to PASS (22 ms)** at 32 bpp FullHD30, reaching 94% AXI efficiency — within 6% of the
20.74 ms theoretical floor. The spec is met by parameter change alone, no architectural redesign.

---

## 6. Synthesized cost — REAL post-implementation (design_bram, 2026-06-25)

Re-packaged IP + re-implemented on xc7z020-clg484-1 @100 MHz. Reports:
`timing_report_256.txt`, `utilization_report_burst256.txt`, `power_power_1_256`.

| Metric | MAX_BURST=16 (baseline) | MAX_BURST=256 / FIFO=512 | Δ |
|--------|-------------------------|--------------------------|---|
| WNS (setup) | +1.158 ns | **+0.156 ns** (MET) | −1.00 ns margin |
| Fmax | ~113 MHz | **~101.6 MHz** | −11 MHz |
| WHS (hold) | +0.015 ns | +0.018 ns | ok |
| Slice LUT | 7455 (14.01%) | **7546 (14.18%)** | +91 (+1.2%) |
| Slice Register | 8001 (7.52%) | **8050 (7.57%)** | +49 |
| Block RAM | 10 | **10** | **+0** (512-deep FIFO fits same RAMB36 tiles) |
| DSP | 0 | 0 | 0 |
| Power | ~1.4 W | **1.407 W** | ~0 |

**Cost is almost entirely timing margin, not area.** Area +1.2% LUT, **zero extra BRAM**, zero power.
The price is Fmax headroom: WNS dropped 1.158→0.156 ns (still meets 100 MHz, but margin now ~1.6%).
Critical path = the 4KB burst-length computation in `addr_prep`
(`u_mm2s/cur_addr_reg → u_mm2s/u_prep/o_burst_len_reg`, 9.659 ns) — wider burst arithmetic at
MAX_BURST=256 lengthens it. If more Fmax headroom is needed later, **pipeline `addr_prep`** to recover it.

> **DRC + methodology re-run on this config: 0 / 0** (`DRC_drc_1_256.txt`, `methodology_report_256.txt`,
> 2026-06-25) — REQP-1839 still clear, fully routed. Optimization fully validated.

## 7. Thesis takeaway

The design **fails real-time @32 bpp solely because `MAX_BURST=16`** fragments each line into 120
bursts, paying per-burst overhead and DDR latency 120×. The spec is **theoretically reachable**
(20.74 ms floor < 33.33 ms budget), and is met by **raising a single compile-time parameter**, with
no change to the architecture. This pinpoints both the exact bottleneck and the lowest-cost fix —
a strong, defensible evaluation result.
