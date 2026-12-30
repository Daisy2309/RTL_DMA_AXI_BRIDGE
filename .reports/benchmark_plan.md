# Runtime Benchmark Plan — AXI DMA Bridge vs Xilinx IP (Verification Phase 2)

**Goal:** stream a fixed dataset (5-minute FullHD 1920×1080 @30 FPS video) through the
custom AXI DMA bridge, measure performance, and compare against Xilinx **AXI VDMA**
and **AXI DMA**. For an academic thesis evaluation chapter.

**This is Verification Phase 2.** Phase 1 (functional) is DONE: 5 testbenches pass, post-route
timing/DRC/methodology clean (see `CLAUDE.md` → Verification Status). Phase 2 proves the design is
*worth it*: fast enough for real-time FullHD and competitive with commercial IP.

**Locked decisions (2026-06-24):**
- Reference pixel format **32 bpp** (4 B/pixel = 1 pixel/beat, clean map to `DATA_WIDTH=32`).
  16 bpp / 24 bpp kept as planned variants (update if time permits).
- Run **both tiers sequentially**: Tier A (RTL sim) → Tier B (hardware).
- Compare against **both** AXI VDMA and AXI DMA.

This document is **self-contained and execution-ready** — every phase lists concrete steps, code
skeletons, exact addresses, and a *checkpoint* (how to know the step succeeded before moving on).

---

## ⚠️ PREREQUISITES & HARD DEPENDENCIES (resolve before committing to a tier)
1
These are the things that, if unresolved, **break the plan mid-way**. Check them off first.

| # | Dependency | Needed by | Status / action |
|---|------------|-----------|-----------------|
| D1 | **Physical board confirmed** — exact part + DDR config. ZedBoard = `xc7z020-clg484-1`, 512 MB DDR3. If a different board (Zybo-Z7/PYNQ-Z2), update part, DDR base/size, HP width everywhere. | **All of Tier B (P2,P3)** | ☐ confirm board in hand. **If no board → run Tier A only**, take VDMA/AXI-DMA numbers from datasheets, and state H2/H3 as sim-bounded. |
| D2 | **Re-synthesize current RTL** — the `.dcp` in `utils_1/` is STALE (pre-circular, pre-sync-reset). The baseline `14.3%/7.5%/115 MHz/1.4 W` quoted below is from the old dcp. | §3 baseline, §6c custom-IP column | ☐ re-run synth+impl on current RTL @100 MHz, same part as competitors, before filling any table. |
| D3 | **Xilinx IP licenses** — AXI VDMA + AXI DMA are licensed (usually free in Vivado, verify present). Vitis BSP needs `xaxivdma` / `xaxidma` drivers. | P3 | ☐ verify license + driver availability. |
| D4 | **Full RTL file list for xvlog** — `tb_axi_dmac_bench.v` needs ALL sources compiled: `axi_dmac_top.v dmac_csr.v mm2s_engine.v s2mm_engine.v addr_prep_4kb.v axi_stream_fifo.v dmac_pulse_cdc.v`. | P1 | ☐ use explicit list, not a placeholder. |
| D5 | **Tool version pin** — Phase-1 ran xsim 2025.1. Use the SAME Vivado/Vitis 2025.1 for VDMA/AXI-DMA so IP versions match. | P1–P3 | ☐ pin 2025.1. |

> **Gate:** P1 (Tier A) only needs D4. P2 needs D1. P3 needs D1+D2+D3. Do not start P2/P3 with open gates.

---

## STATE TRACKER (update as you go — lets work resume after any interruption)

| Item | Status | Artifact |
|------|--------|----------|
| Phase 1 functional verification | ✅ DONE | 5 TBs pass, impl clean |
| P1 — Tier A benchmark TB | ✅ DONE | `sim_1/new/tb_axi_dmac_bench.v` (4/4 K-runs PASS) |
| P1 — `frame.hex` generator | ✅ DONE | `tools/gen_frame_hex.py` |
| P1 — per-frame measurement + extrapolation | ✅ DONE | `.reports/bench_tierA.txt` (R²=1.0; N-sweep) |
| P2 — bench bitstream + XSA | ☐ | from `bd_axi_dmac_bench.tcl` |
| P2 — Vitis firmware | ☐ | `sw/bench_main.c` |
| P2 — sustained 5-min run | ☐ | `reports/bench_tierB.txt` |
| P3 — VDMA block design | ☐ | `tcl/bd_vdma_bench.tcl` (to create) |
| P3 — AXI DMA block design | ☐ | `tcl/bd_axidma_bench.tcl` (to create) |
| P3 — comparison table filled | ☐ | thesis ch.5 |

> **Resume rule:** before any work session, read this tracker + the relevant phase section.
> Each sub-step is independent; finish + checkpoint one before starting the next.

---

## 0. Hypotheses being verified (the point of this phase)

Every metric below maps to one of these claims:

- **H1 — Dynamic correctness:** the system carries a continuous video stream intact
  (CRC of output frames == input) under realistic, sustained operation — not just on small TCs.
- **H2 — Real-time:** the system achieves ≥ 30 FPS FullHD (per-frame time ≤ 33.33 ms),
  sufficient for edge image processing.
- **H3 — Efficiency:** for the same task, the custom IP is **lighter in resource/power** while
  **matching the throughput** of AXI VDMA / AXI DMA.

A result that *disproves* a hypothesis is still a strong thesis result if the limit and its cause
are quantified (e.g., "real-time fails at 32 bpp because AXI efficiency caps at X%; passes at 16 bpp").

---

## 1. Dataset characterization

FullHD 1920×1080, 30 FPS, 5 min = 300 s → **9,000 frames**. Frame period budget = **33.33 ms**.

| Format | B/px | Bytes/frame | Beats/frame (32b) | BW 1-way | Ideal read @100MHz | 5-min total (1-way) | Real-time @FullHD30 |
|--------|------|-------------|-------------------|----------|--------------------|---------------------|---------------------|
| **32 bpp** (ref) | 4 | 8,294,400 | 2,073,600 | **248.8 MB/s** | 20.74 ms (62% budget) | 74.6 GB | Feasible if AXI eff ≥ ~62% |
| 16 bpp | 2 | 4,147,200 | 1,036,800 | 124.4 MB/s | 10.37 ms (31%) | 37.3 GB | Comfortable (just HSIZE=3840) |
| 24 bpp | 3 | 6,220,800 | 1,555,200 | 186.6 MB/s | 15.55 ms (47%) | 56.0 GB | Awkward 32-bit alignment/stride |

> **Note on formats:** the DMA is **byte-agnostic** — it moves raw bytes by HSIZE/STRIDE, always 4 B/beat.
> 16/24 bpp do **NOT** require any pack/unpack logic inside the DMA; they just change HSIZE (16 bpp →
> HSIZE=3840). Any pixel packing belongs to an *external* image-processing pipeline, out of scope here.

Design peak BW = 100 MHz × 4 B = **400 MB/s** per master. CSR limits OK: HSIZE=1920×4=7680 B ≤ 65535,
VSIZE=1080 ≤ 65535. **Combined load = read + write running concurrently = 248.8 + 248.8 ≈ 497.6 MB/s
through the shared PS DDR controller.** ZedBoard DDR3 16-bit @533 MHz ≈ 1–1.3 GB/s effective, but with
refresh + HP0/HP1 arbitration the realistic ceiling is lower — **DDR contention, not PL, is the expected
bottleneck for H2.** This is the number to watch.

> **Per-frame register values (32 bpp):** HSIZE = 7680 (0x1E00), VSIZE = 1080 (0x438),
> STRIDE = 7680 (contiguous) or padded if frame rows are aligned. SA/DA = frame buffer base in DDR.

---

## 2. ⚠️ Why a 2-tier strategy (sim cannot run 5 minutes)

1 frame = 2.07 M cycles. xsim runs ~10⁴–10⁵ cycles/s wall-clock ⟶ ~minutes–1 h **per frame**; 9000 frames
is infeasible (weeks + huge `.wdb`). Steady-state throughput is independent of frame count, so:

- **Tier A (RTL sim):** measure **cycles/frame, AXI efficiency, latency** on a *reduced* frame,
  then **extrapolate** to a full frame and to 5 min. Proves H1 (CRC) bit-exact.
- **Tier B (hardware):** the **real 5-minute sustained run** on ZedBoard, PS-timer measured — the
  absolute numbers that go in the comparison (H2, H3).

**Division of trust:** Tier A → correctness + efficiency + latency (cycle-exact, but DDR is modeled).
Tier B → absolute throughput/FPS/power (real DDR, real bus). Never quote Tier-A MB/s as absolute.

> ⚠️ **Tier-A DDR model is an upper bound.** The simple "open-latency-N then 1 beat/cycle" slave (§A3)
> ignores DDR refresh (~7.8 µs cadence), bank/row conflicts, read/write turnaround, and **HP0(read)/
> HP1(write) arbitration** in the shared PS DDR controller. So Tier-A AXI efficiency ≈ ideal and is a
> *ceiling*; the real penalty (combined ~497.6 MB/s contending) only shows up in Tier B. Quote Tier-A
> efficiency as "PL-side, DDR-ideal"; let Tier B + APM (§B4) measure the true contended throughput.

---

## 3. Metrics, formulas, and precise definitions

| Group | Metric | Formula / source | Proves |
|-------|--------|------------------|--------|
| Throughput | MB/s, achieved FPS | `frame_bytes / frame_time` ; `1 / frame_time` | H2, H3 |
| Real-time | Pass/Fail, margin | `frame_time ≤ 33.33 ms ?` ; `33.33 / frame_time` | H2 |
| Latency | first-beat, frame-complete | cycles run→AR→R→stream→AW→W→IOC | H2, H3 |
| AXI efficiency | useful beats / bus cycles | counters (sim) / APM (HW) | H3 |
| Outstanding depth | max in-flight AW (S2MM MAX_OUTSTANDING=4) | counter on aw/b handshakes (sim) | H3 |
| FIFO high-water | max occupancy of stream FIFO (DEPTH=64) | peak of `fifo_occupancy` (sim) | H3 (proves FIFO not bottleneck) |
| Re-arm overhead | CPU cycles stop→halted→cfg→start per frame | `XTime` around re-arm (HW) | H2 (counts against budget) |
| Resource | LUT/FF/BRAM/DSP | `report_utilization` | H3 |
| Fmax | from WNS | `report_timing_summary` | H3 |
| Power | total / PL, **energy/frame (mJ)** | `report_power` (+SAIF); `P_PL × frame_time` | H3 |
| SG setup cost | CPU time to build 1080 descriptors (AXI-DMA only) | `XTime` around descriptor build | H3 (custom-IP advantage) |
| Correctness | CRC/checksum out==in | compare dst vs src | H1 |

**Precise definitions (use these consistently in the thesis):**
- `frame_time` = wall time (HW) or `cycles × 10 ns` (sim) from MM2S `RS=1` to MM2S `IOC` (read side),
  and separately to S2MM `IOC` (write side). Report the **slower** (it bounds throughput).
- `AXI read efficiency` = `R_beats / (cycle@last_R − cycle@first_AR + 1)`. Ideal = 1.0.
- `AXI write efficiency` = `W_beats / (cycle@last_W − cycle@first_AW + 1)`.
- `achieved_FPS` = `1 / max(mm2s_frame_time, s2mm_frame_time)`.
- `dropped_frames` (HW sustained) = count of frames whose `frame_time > 33.33 ms`.

**Custom-IP baseline (⚠️ from STALE dcp — must refresh, see D2):** LUT 14.3%, FF 7.5%, BRAM 10,
DSP 0, Fmax ≈115 MHz, power ≈1.4 W (PS-dominated; PL ≈0.1 W), `tb_axi_dmac_top` 4/4 functional PASS.
These numbers came from the pre-circular/pre-sync-reset checkpoint. **Re-synthesize the current RTL at
100 MHz on the SAME part as the competitors and re-measure before putting them in the comparison table.**

---

## 4. Tier A — Self-checking RTL benchmark TB

Create `sim_1/new/tb_axi_dmac_bench.v` by copying `tb_axi_dmac_top.v` (reuse src_mem/dst_mem/AXI slave
models/verify_mem) and adding the items below. Keep `tb_axi_dmac_top.v` intact as the functional TB.

### A1. Real data in
Offline: `ffmpeg -i video.mp4 -vf scale=1920:1080 -pix_fmt rgba -frames:v 1 frame.raw`
then `tools/gen_frame_hex.py`:
```python
# frame.raw = 1920*1080*4 bytes RGBA  ->  one 32-bit word per pixel, little-endian
import sys
raw = open('frame.raw','rb').read()
with open('frame.hex','w') as f:
    for i in range(0, len(raw), 4):
        w = raw[i] | (raw[i+1]<<8) | (raw[i+2]<<16) | (raw[i+3]<<24)
        f.write('%08x\n' % w)
```
In the TB: `$readmemh("frame.hex", src_mem);` (size src_mem to the *reduced* frame, see A4).

### A2. Instrumentation (add to the TB, module scope)
```verilog
// --- performance counters (TB-only) ---
integer t_run, t_first_ar, t_first_r, t_first_stream, t_first_aw, t_ioc;
integer t_lastR, t_lastW;               // latched on every R/W handshake = last beat time
integer mm2s_rbeats, s2mm_wbeats;
integer read_span, write_span;          // cycles first_AR..last_R / first_AW..last_W
reg     bench_active;
integer cyc;                             // free-running cycle counter
always @(posedge clk) cyc <= (!rst_n) ? 0 : cyc + 1;

// mark events (examples — adapt signal names to tb_axi_dmac_top)
always @(posedge clk) begin
  if (m_axi_mm2s_arvalid && m_axi_mm2s_arready && t_first_ar==0) t_first_ar <= cyc;
  if (m_axi_mm2s_rvalid  && m_axi_mm2s_rready)  mm2s_rbeats <= mm2s_rbeats + 1;
  if (m_axi_s2mm_wvalid  && m_axi_s2mm_wready)  s2mm_wbeats <= s2mm_wbeats + 1;
  if (s_axis_s2mm_tvalid && s_axis_s2mm_tready && t_first_stream==0) t_first_stream <= cyc;
  // last_R / last_W: latch cyc on EVERY R/W handshake; the final value = last beat time.
  if (m_axi_mm2s_rvalid && m_axi_mm2s_rready) t_lastR <= cyc;
  if (m_axi_s2mm_wvalid && m_axi_s2mm_wready) t_lastW <= cyc;
end
// ⚠️ IOC IS A 1-CYCLE PULSE, and DMASR[12] is sticky only after a 2-cycle CDC.
//    DO NOT poll DMASR[12] over AXI-Lite for the cycle-exact mark — the AXI-Lite read
//    transaction latency would corrupt the measurement. Use a HIERARCHICAL REFERENCE to
//    the engine's one-shot pulse (cycle-exact, zero-overhead):
always @(posedge clk) begin
  if (dut.u_s2mm.stat_ioc && t_ioc==0) t_ioc <= cyc;   // S2MM frame complete (write side)
  // (read-side frame complete: latch on dut.u_mm2s.stat_ioc, or use t_lastR above)
end
// On run rising edge (drive via CSR, immune to race): reset all counters, t_run=cyc.
// On t_ioc set: print the report below.
// NOTE: confirm the instance path `dut.u_s2mm` / `dut.u_mm2s` against axi_dmac_top.v instantiation names.
```
**End-of-run report** (`$display`):
```
cycles/frame (read)  = t_lastR - t_run
cycles/frame (write) = t_ioc   - t_run
read efficiency  = mm2s_rbeats / (t_lastR - t_first_ar + 1)
write efficiency = s2mm_wbeats / (t_lastW - t_first_aw + 1)
latency: run->AR=%0d  AR->firstR=%0d  ->firstStream=%0d  ->firstAW=%0d  ->IOC=%0d
extrapolated MB/s = beats_per_frame*4 / (cycles/frame * 10ns)
extrapolated FPS  = 1 / (cycles/frame * 10ns)
```

### A3. Realistic DDR slave model
Replace the fixed/random-latency MM2S read and S2MM write slaves with: AR→first-R **open latency of
N cycles** (parameter, sweep N∈{8,12,16,20}) then **1 beat/cycle** burst; AW→first-W similar; B after
a few cycles. Document N as the modeled DDR row-open latency; HW (Tier B) gives the true value.

### A4. Reduced-frame extrapolation (rigorous, ≥4-point regression)
Run the SAME geometry but with K lines instead of 1080. **Critical: keep HSIZE = 7680 (full width)
and the real SA base — only reduce VSIZE = K.** This keeps the 4KB-split count per line, the FIFO
fill/drain pattern, and burst sequencing IDENTICAL to the real frame; otherwise the per-line cost is
not representative. Sweep **K ∈ {8, 16, 32, 64}** (≥4 points), measure `cycles(K)`, then least-squares
linear fit:
```
cycles(K) = overhead + K * cycles_per_line     (regress slope & intercept over all K)
cycles_full_frame = overhead + 1080 * cycles_per_line
```
This separates one-time setup (intercept) from steady-state per-line cost (slope) — far more defensible
than a single ratio. **Report R² (must be ≥ 0.999); if non-linear, the model is wrong** (e.g. FIFO
depth too small to reach steady state, or split-count varies with address — investigate before
extrapolating). Sanity: predicted cycles(64) vs measured(64) error < 1%.

### A5. Correctness (H1)
After the transfer, compare `dst_mem[i] == src_mem[i]` for the whole reduced frame (existing
`verify_mem` pattern) and additionally compute a 32-bit checksum/CRC of both regions and assert equal.

**Checkpoint A:** TB prints `cycles/frame, read/write efficiency, latency, extrapolated MB/s & FPS`,
and CRC PASS. Save to `reports/bench_tierA.txt`. Run for DDR-latency sweep N to get a sensitivity curve.

**Deliverable A:** per-frame cycle/efficiency/latency table (× N), extrapolated FPS, correctness PASS.

---

## 5. Tier B — Hardware runtime (Vitis bare-metal, ZedBoard)

Topology = `tcl/bd_axi_dmac_bench.tcl`: DMA `M_AXI_MM2S`→HP0, `M_AXI_S2MM`→HP1, stream loopback
`M_AXIS_MM2S`→`S_AXIS_S2MM`, `irq`→IRQ_F2P, CSR on GP0 @ `0x43C0_0000`.

### B1. Build
```
source tcl/bd_axi_dmac_bench.tcl   ; # build design_1
# Disable constrs_1/axi_dmac_top.xdc (BD flow); set design_1_wrapper top
# Run Synthesis -> Implementation -> Generate Bitstream
# File -> Export Hardware (include bitstream) -> .xsa
```
**Checkpoint B1:** bitstream generated, timing met (WNS>0), `.xsa` exported.

### B2. Firmware skeleton (`sw/bench_main.c`)
Register map (base `0x43C0_0000`):
```c
#define CSR        0x43C00000u
#define MM2S_DMACR (CSR+0x00)  // [0]=RS [1]=CIRC [2]=RESET [12]=IOC_IE [14]=ERR_IE
#define MM2S_DMASR (CSR+0x04)  // [0]=HALTED [1]=IDLE [12]=IOC(W1C) [14]=DECERR [15]=SLVERR
#define MM2S_SA    (CSR+0x08)
#define MM2S_HSIZE (CSR+0x0C)
#define MM2S_VSIZE (CSR+0x10)
#define MM2S_STRIDE(CSR+0x14)
#define S2MM_DMACR (CSR+0x30)
#define S2MM_DMASR (CSR+0x34)  // +[16]=LENERR
#define S2MM_DA    (CSR+0x38)
#define S2MM_HSIZE (CSR+0x3C)
#define S2MM_VSIZE (CSR+0x40)
#define S2MM_STRIDE(CSR+0x44)

#define SRC_RING   0x10000000u   // DDR; a few frames cycling
#define DST_RING   0x18000000u
#define HSZ 7680u                // 1920*4
#define VSZ 1080u

// ⚠️ HP ports are NOT cache-coherent. Either:
//   (a) mark SRC/DST as non-cacheable in the MMU table (Xil_SetTlbAttributes), OR
//   (b) flush/invalidate PER FRAME inside the loop:
//       Xil_DCacheFlushRange(sa, FRAME_BYTES) before RS=1 (push input to DDR),
//       Xil_DCacheInvalidateRange(da, FRAME_BYTES) after IOC (before CRC read).
//   Align SRC_RING/DST_RING slots to 64 B so range ops don't touch neighbours.
#define DMASR_CLR  0x0001D000u   // W1C: bit16 LENERR + bit15 SLVERR + bit14 DECERR + bit12 IOC
                                 //   (full 32-bit write; bit16 needs wstrb[2] — Xil_Out32 sets all 4)

// ⚠️ CONFIG REGISTERS ARE WRITE-LOCKED WHILE THE ENGINE RUNS.
//   dmac_csr returns SLVERR and ignores writes to SA/DA/HSIZE/VSIZE/STRIDE unless the engine
//   is HALTED (DMASR[0]=1). So you CANNOT re-point SA/DA on the fly with RS held high.
//   Per-frame re-arm MUST be: clear RS -> spin until DMASR[0]==1 -> write cfg -> set RS=1.
void cfg_frame(u32 sa, u32 da){   // call ONLY when both engines are halted
  Xil_Out32(MM2S_SA,sa);  Xil_Out32(MM2S_HSIZE,HSZ); Xil_Out32(MM2S_VSIZE,VSZ); Xil_Out32(MM2S_STRIDE,HSZ);
  Xil_Out32(S2MM_DA,da);  Xil_Out32(S2MM_HSIZE,HSZ); Xil_Out32(S2MM_VSIZE,VSZ); Xil_Out32(S2MM_STRIDE,HSZ);
}
static inline void wait_halted(u32 dmasr){ while((Xil_In32(dmasr) & 0x1u)==0){} }
void run_one_frame(u32 sa, u32 da){
  // precondition: both engines halted (DMASR[0]==1)
  cfg_frame(sa, da);
  Xil_Out32(S2MM_DMACR, 0x1001u);          // RS=1, IOC_IE (arm sink first)
  Xil_Out32(MM2S_DMACR, 0x1001u);          // RS=1, IOC_IE (then source)
  while((Xil_In32(S2MM_DMASR) & (1u<<12))==0){}   // wait S2MM IOC (or use IRQ)
  Xil_Out32(S2MM_DMASR, DMASR_CLR);        // W1C clear
  Xil_Out32(MM2S_DMASR, DMASR_CLR);
  Xil_Out32(MM2S_DMACR, 0x0000u);          // clear RS -> engine returns to IDLE/HALTED
  Xil_Out32(S2MM_DMACR, 0x0000u);
  wait_halted(MM2S_DMASR); wait_halted(S2MM_DMASR);  // ready to re-arm next frame
}
```
Measurement: `XTime_GetTime(&t0); ... XTime_GetTime(&t1);` (PS global timer, COUNTS_PER_SECOND).

### B3. Sustained 5-min test
Loop 9000 frames over the ring. **`run_one_frame()` already does the mandatory stop→wait-halted→cfg→
start re-arm each frame** (config lock makes on-the-fly SA re-pointing impossible — see B2). Advance
`sa`/`da` to the next ring slot each iteration for true per-frame data instead of replaying one frame.

> ⚠️ **The re-arm sequence has real cost and counts against the 33.33 ms budget.** Each frame pays:
> ~10 AXI-Lite cfg writes + 2 RS writes + 2 W1C clears + halt spin. Measure it explicitly (separate
> `XTime` around the re-arm vs the DMA transfer) so the thesis reports DMA time and CPU-overhead time
> distinctly — and so H2 (real-time) accounts for it. If re-arm overhead threatens the budget, the
> fallback is **CIRCULAR_EN (DMACR[1])** over a fixed ring (no per-frame re-arm, engine auto-reloads),
> trading true per-frame addressing for lower overhead — decide and document which mode the numbers use.

Record per-frame `frame_time`; accumulate:
```
total_time, avg_throughput = total_bytes/total_time, achieved_FPS = 9000/total_time,
dropped = count(frame_time > 33.33ms), jitter = stddev(frame_time)
```
Drop the **first frame** (cache/DDR warm-up) from statistics.

### B4. (Optional) AXI Performance Monitor
Insert Xilinx **APM** IP on the HP0/HP1 paths to read exact byte counts + active-cycle counts →
real bus/DDR utilization, independent of PS-timer overhead.

### B5. Correctness (H1 on HW)
CRC each output frame (DST ring) vs its input (SRC ring); count mismatches (must be 0).

**Checkpoint B:** firmware runs, IOC observed, CRC PASS on HW, sustained loop prints throughput/FPS/
dropped/jitter. Save to `reports/bench_tierB.txt`.

**Deliverable B:** real sustained MB/s, achieved FPS, dropped-frame count, bus utilization, board power.

---

## 6. Comparison with Xilinx IP — controlled-variable methodology (core of H3)

To compare *fairly*, hold EVERY variable constant and change only the DMA IP:

| Held constant | Value |
|---------------|-------|
| FPGA part | xc7z020-clg484-1 |
| Clock | 100 MHz (same FCLK_CLK0) |
| Data path | PS HP0 (read) + HP1 (write), 32-bit |
| **Max burst length** | **16 beats** — set competitors to 16 too, or report both 16 and their default (256). Our IP is fixed at MAX_BURST=16; an unconstrained competitor burst would beat us on AR/AW overhead for non-architectural reasons. |
| Dataset & format | same video, 32 bpp |
| Measurement firmware | same timing/CRC harness (only the IP driver/register access differs) |
| Toolchain | Vivado/Vitis 2025.1, same flow & effort levels |

### 6a. AXI VDMA design (`tcl/bd_vdma_bench.tcl`)
- Closest analog: 2D video framebuffer DMA (read channel MM2S + write channel S2MM, line buffers).
- Configure: 1920 hsize, 1080 vsize, 32-bit stream, **loop MM2S→S2MM** (same mem→stream→mem as ours).
- Driver: `xaxivdma` bare-metal example as starting point. Measure with the same `XTime` harness.
- Note features it has that ours doesn't (genlock, multi-fb, gather) — and the resource cost of them.
- ⚠️ **Topology caveat (fairness):** VDMA is architecturally a *line-buffer + genlock* engine with
  independent read & write channels on a shared frame buffer, not a native stream-to-stream loopback.
  Forcing "mem→stream→mem" may need an intermediate DDR frame buffer, so the VDMA path is not 1:1 with
  our direct loopback. Record this architectural difference in §7 threats and interpret the comparison
  as "same task, different native topology", not "identical pipeline".

### 6b. AXI DMA design (`tcl/bd_axidma_bench.tcl`)
- Generic DMA; **2D needs Scatter-Gather** (one descriptor per line, or 2D via SG). Build SG descriptor
  rings in DDR. Loop MM2S→S2MM. Driver: `xaxidma` example.
- This exposes the SG-descriptor overhead vs our single-CSR 2D model — a key efficiency story.

### 6c. Comparison table (fill from P2 + 6a + 6b)

| Criterion | Custom IP | AXI VDMA | AXI DMA | Maps to |
|-----------|-----------|----------|---------|---------|
| LUT / FF / BRAM / DSP | 14.3% / 7.5% / 10 / 0 | ? | ? | H3 |
| Fmax (MHz) | ~115 | ? | ? | H3 |
| Sustained throughput (MB/s) | meas | meas | meas | H3 |
| Achieved FPS @FullHD | meas | meas | meas | H2,H3 |
| Latency / frame (µs) | meas | meas | meas | H3 |
| Power total / PL (W) | ~1.4 / ~0.1 | ? | ? | H3 |
| Real-time FullHD30 | Pass/Fail | | | H2 |
| 2D / stride / circular / max burst | ✓ / ✓ / ✓ / 16 | ✓ (+genlock) | SG for 2D | H3 |
| Programming model | single CSR | VDMA driver | DMA + SG descriptors | H3 |

---

## 7. Measurement validity & threats (makes the thesis claim defensible)

- **Repeatability:** run each configuration ≥ 5×; report mean ± stddev (PS-timer jitter, DDR refresh).
- **Sim ≠ absolute:** Tier A only for efficiency/latency/correctness; all absolute BW from Tier B (HW).
- **Warm-up:** discard frame 0 (cache/DDR warm-up) from sustained statistics.
- **Fair drivers:** use Xilinx's own `xaxivdma`/`xaxidma` examples so the competitor is not handicapped.
- **Same switching activity for power:** export SAIF from the same dataset for all three IPs → power
  `report_power` at confidence High (not default toggle rates).
- **DDR contention not in sim:** Tier A models DDR as near-ideal; it omits refresh (~7.8 µs cadence) and
  HP0/HP1 arbitration of the shared controller (~497.6 MB/s combined). Treat Tier-A efficiency as a
  ceiling; quantify the real penalty with Tier B + APM (§B4).
- **Re-arm / CPU overhead:** per-frame stop→halt→cfg→start (B2/B3) consumes CPU+AXI-Lite cycles that
  count against the frame budget. Measure and report it separately from DMA transfer time.
- **Burst-length parity:** our IP is fixed at burst 16; ensure competitors are constrained the same (or
  report both) so AR/AW-overhead differences are architectural, not a config artifact.
- **VDMA topology mismatch:** VDMA (line-buffer/genlock, shared frame buffer) is not a native
  stream-loopback; the comparison is "same task, different native topology". Disclose it.
- **Same clock/part/HP width:** any difference must come from the IP, not the harness.
- **Disclose modeled-vs-measured:** explicitly label which numbers are simulated (Tier A) vs measured
  on silicon (Tier B).

---

## 8. Work breakdown, dependencies, rough effort

| Phase | Tasks | Output | Depends on | Est. |
|-------|-------|--------|-----------|------|
| **P1 — Tier A** | A1–A5: bench TB, frame.hex, counters, reduced-frame fit, CRC, DDR-N sweep | per-frame cycle/eff/latency + correctness | — (do now) | 2–4 d |
| **P2 — Tier B** | B1–B5: bitstream→XSA→Vitis→board→5-min sustained | real throughput/FPS/dropped/power | board + bitstream | 4–7 d |
| **P3 — Compare** | 6a VDMA BD, 6b AXI DMA BD, same firmware, fill table | comparison data (H3) | P2 done | 5–10 d |
| (opt) **P4** | repeat P1–P3 for 16 bpp / 24 bpp | format-sensitivity study | P1–P3 | 3–5 d |

Critical path: P1 → P2 → P3. P1 is board-free (start immediately). P3 reuses P2's firmware harness.

---

## 9. Deliverables → thesis chapter mapping

| Deliverable | Thesis section |
|-------------|----------------|
| `tb_axi_dmac_bench.v` + `reports/bench_tierA.txt` | 5.1 RTL-level measurement method & per-frame results |
| `sw/bench_main.c` + `reports/bench_tierB.txt` | 5.2 Hardware measurement & sustained results |
| `bd_vdma_bench.tcl`, `bd_axidma_bench.tcl` + table | 5.3 Comparison with commercial IP |
| §7 threats-to-validity | 5.4 Measurement reliability |
| H1/H2/H3 verdicts | 5.5 Evaluation & conclusions |

---

## 10. Expected results & interpretation

- **Real-time PASS @32bpp** → H2 holds → "sufficient for FullHD30 edge processing".
- **FAIL near the ~62% boundary** → still a strong result: identify the bottleneck (AXI eff / DDR / clock)
  and the threshold where it passes (e.g., 16 bpp, or a higher clock / wider HP). Recommend the fix.
- **Lower resource/power than VDMA at equal throughput** → H3 holds → "lightweight efficient 2D DMA".
- **AXI-DMA SG-descriptor overhead > our single-CSR 2D** → quantifies the programmability/efficiency
  advantage of the custom 2D addressing.

---

## 11. Reference cheat-sheet

- **CSR base (bench BD):** `0x43C0_0000`. Register map: see §5 B2 / `CLAUDE.md`.
- **DDR frame buffers (suggested):** SRC ring `0x1000_0000`, DST ring `0x1800_0000` (within 512 MB).
- **HP cache coherency:** flush SRC before start, invalidate DST after (or mark non-cacheable).
- **Sim build (Tier A)** — compile ALL sources (D4):
  `xvlog axi_dmac_top.v dmac_csr.v mm2s_engine.v s2mm_engine.v addr_prep_4kb.v axi_stream_fifo.v dmac_pulse_cdc.v tb_axi_dmac_bench.v`
  ` ; xelab work.tb_axi_dmac_bench -s b ; xsim b -runall`.
- **32 bpp regs:** HSIZE=STRIDE=7680 (0x1E00), VSIZE=1080 (0x438).

## 12. Open decisions / notes for resume
- Pixel format primary = 32 bpp; 16/24 bpp are P4 (time-permitting). 24 bpp needs alignment handling.
- Circular vs CPU-rearm for sustained: default **CPU-rearm over a ring** for true per-frame data (B3),
  via the mandatory stop→wait-halted→cfg→start sequence (config regs are write-locked while running).
  **Fallback to CIRCULAR_EN** if measured re-arm overhead threatens the 33.33 ms budget — document which
  mode produced the reported numbers.
- If `frame.hex` for a full reduced frame is large, store only K lines (matches A4).
- Keep `tb_axi_dmac_top.v` as the functional TB; benchmark lives in a separate `tb_axi_dmac_bench.v`.
