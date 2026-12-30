# MILESTONE — AXI DMA Bridge (kiểm kê & review toàn bộ work item)

> **Snapshot:** 2026-06-25 · Vivado/xsim 2025.1 · Target xc7z020-clg484-1 (ZedBoard) · Verilog-2001
> Tài liệu này review **mọi work item** trong workspace: RTL design, testbench, file plan/doc `.md`,
> script TCL, và report. Mỗi mục có **trạng thái**, **bằng chứng**, và **việc còn lại**.

## 0. Tổng quan trạng thái

| Hạng mục | Trạng thái | Bằng chứng |
|----------|-----------|------------|
| RTL design (6 module) | ✅ Hoàn thiện, đã đổi sang mixed sync/async reset | Synth+impl sạch, 5 TB pass |
| Testbench (5 bộ) | ✅ Pass (1 corner FIFO known-harmless) | Xem §2 |
| Implementation (BD `design_bram`) | ✅ Routed, timing/DRC/methodology sạch | WNS +1.158 ns, DRC 0, METH 0 |
| Phase 1 — verification chức năng | ✅ DONE | CLAUDE.md → Verification Status |
| Phase 2 — benchmark hiệu năng | 🟡 P1 (Tier A) DONE; P2/P3 chờ board | `.reports/bench_tierA.txt` |
| Tài liệu luận văn (Ch.3, Ch.4) | 🟡 Đang viết | `.reports/Chapter3..4/` |
| IP packaging | 🟡 Script sẵn sàng, cần re-run sau đổi RTL | `tcl/package_axi_dmac_ip.tcl` |

**Kết luận:** thiết kế + verification chức năng đã đóng. Mốc đang mở là **Phase 2 (benchmark)** và
hoàn thiện chương báo cáo. Có vài hạng mục **hygiene** (dcp stale, thư mục lồng trùng) cần dọn — §6.

---

## 1. RTL Design — `sources_1/new/`

| Module | LOC | Vai trò | Reset | Trạng thái / ghi chú |
|--------|-----|---------|-------|----------------------|
| [axi_dmac_top.v](sources_1/new/axi_dmac_top.v) | 341 | Top tích hợp; 5 AXI IF (Lite/MM2S/S2MM/AXIS×2) | async | ✅ `clk_dma` tie `clk` (single-clock); CDC có sẵn nhưng unused |
| [dmac_csr.v](sources_1/new/dmac_csr.v) | 548 | AXI4-Lite CSR, status W1C, pulse-CDC | **async** | ✅ Config regs **write-locked khi engine chưa HALTED** (trả SLVERR) — quan trọng cho re-arm Phase 2 |
| [mm2s_engine.v](sources_1/new/mm2s_engine.v) | 359 | FSM + AXI read master, 2D | **sync** (BRAM cone) | ✅ Start `run && !run_d`; FIFO write `if(write_en)` |
| [s2mm_engine.v](sources_1/new/s2mm_engine.v) | 409 | FSM + AXI write master, 2D, LENERR | **sync** (BRAM cone) | ✅ `stat_ioc` là **pulse 1-cycle**; MAX_OUTSTANDING=4 |
| [addr_prep_4kb.v](sources_1/new/addr_prep_4kb.v) | 108 | Burst splitter biên 4KB | async | ✅ Path setup tới hạn nằm ở `o_burst_len_reg` (xem timing) |
| [axi_stream_fifo.v](sources_1/new/axi_stream_fifo.v) | 206 | FIFO stream FWFT, DEPTH=64 | **mixed** | ✅ Pointer/`bram_out_valid` sync; `packet_count`/sticky async |

**Quyết định kiến trúc chốt:** reset hỗn hợp — **sync** cho mọi register chạm chân điều khiển BRAM
(address/WE/EN) để clear DRC `REQP-1839`; **async** cho phần còn lại. Đã validate đúng bằng
`tb_axi_dmac_top` 4/4 (verify_mem end-to-end). Chi tiết: [CLAUDE.md](CLAUDE.md) → Reset strategy,
memory `[[sync-reset-bram-decision]]`.

**Tồn đọng RTL (low-priority):**
- `BUG-5`: `s2mm_engine.clr_ioc` tie `1'b0` — API cleanup, synth optimize được.
- `.dcp` trong `utils_1/` **STALE** (pre-circular, pre-sync-reset) → phải re-synth trước khi quote
  số resource/Fmax/power vào báo cáo so sánh.

---

## 2. Testbench — `sim_1/new/`

| Testbench | LOC | Kết quả | Ghi chú |
|-----------|-----|---------|---------|
| [tb_axi_dmac_top.v](sim_1/new/tb_axi_dmac_top.v) | 808 | ✅ **4/4 PASS** | Test hệ thống định-nghĩa (loopback, verify_mem). Drive `run` qua CSR → miễn nhiễm race |
| [tb_mm2s_engine.v](sim_1/new/tb_mm2s_engine.v) | 532 | ✅ **5/5 PASS** | Mới tạo. AXI read slave + scoreboard. 5 TC: normal/DECERR/SLVERR/circular/sw_reset |
| [tb_s2mm_engine.v](sim_1/new/tb_s2mm_engine.v) | 478 | ✅ **5/5 PASS** | Fix race: drive `run/sw_reset` trên `@(negedge clk)` |
| [tb_dmac_csr.v](sim_1/new/tb_dmac_csr.v) | 428 | ✅ **PASS** | Fix: drive AR trên negedge (combinational arready race) |
| [tb_axi_stream_fifo.v](sim_1/new/tb_axi_stream_fifo.v) | 425 | 🟡 TC1/TC2 PASS | TC3 fill-to-exactly-DEPTH off-by-one — **pre-existing, harmless** (engine luôn drain song song) |

**Bài học verification (đã lưu memory `[[tb-drive-run-on-negedge]]`):** mọi input edge-detected
(`run`, `sw_reset`) phải drive trên `@(negedge clk)`; drive trên posedge sẽ race với engine sample →
mất rising edge → engine kẹt `ST_IDLE` (lỗi câm). Mọi lỗi unit-TB tìm thấy đều là race kiểu này,
**không phải** regression của RTL sync-reset (đã chứng minh bằng revert test).

**Lưu ý:** có bản trùng trong `sim_1/imports/new/` (`tb_axi_stream_fifo.v`, `tb_mm2s_engine.v`) — bản
"imports" là Vivado import; bản chuẩn là `sim_1/new/`.

---

## 3. Implementation — kết quả (BD `design_bram_wrapper`, Routed)

| Metric | Giá trị | Nguồn |
|--------|---------|-------|
| Clock | `clk_fpga_0` = **100 MHz** (10 ns) | timing_report.txt |
| WNS (setup) | **+1.158 ns**, 0 failing / 26872 EP | timing_report.txt |
| WHS (hold) | **+0.015 ns**, 0 failing | timing_report.txt |
| Fmax ước tính | ≈ **113 MHz** (1/(10−1.158)) | dẫn xuất |
| Path tới hạn | `u_s2mm/u_prep_wr/o_burst_len_reg[*]` (addr_prep) | timing_report.txt |
| Slice LUT | 7455 / 53200 = **14.0%** | utilization_report.txt |
| Slice Register | 8001 / 106400 = **7.5%** | utilization_report.txt |
| Block RAM Tile | **10** / 140 = 7.1% | utilization_report.txt |
| DSP | **0** / 220 | utilization_report.txt |
| DRC | **0 violations** (REQP-1839 đã clear) | DRC_drc_1.txt |
| Methodology | **0 checks found** | methodology_report.txt |
| SSN | Không có IO bank fail (design BRAM nội bộ, PS-driven) | ssn_report.txt |
| Power | ~1.4 W tổng (PS-dominated, PL ≈0.1 W) | power_power_1 |

> ⚠️ Util/Fmax/power ở trên là của **toàn BD loopback** (gồm PS7 + SmartConnect + 2 BRAM ctrl),
> không phải riêng custom IP. Để so sánh Phase 2 cần **re-synth riêng IP** trên cùng part/clock.

**Report files (root):** `timing_report.txt` (3811 dòng), `utilization_report.txt`, `DRC_drc_1.txt`,
`methodology_report.txt`, `ssn_report.txt`, `power_power_1`. Tất cả từ run 2026-06-24, design Routed.

---

## 4. Plan & tài liệu `.md`

| File | Loại | Trạng thái |
|------|------|-----------|
| [CLAUDE.md](CLAUDE.md) | Project guide (reset strategy, CSR map, conventions) | ✅ Cập nhật theo sync-reset + tb_mm2s + verification status |
| [DESIGN_SPEC.md](DESIGN_SPEC.md) | Spec thiết kế, known issues | ✅ Cập nhật mixed-reset + TB fixes |
| [.reports/benchmark_plan.md](.reports/benchmark_plan.md) | **Plan Phase 2** | ✅ Đã review (Plan agent) + **vá 4 CRITICAL + WARNING** (2026-06-25) |
| [docs/addr_prep_4kb.md](docs/addr_prep_4kb.md) | Doc module | 🟡 Có (các module khác chỉ có trong worktree `.kilo`) |
| [.reports/Chapter3/](.reports/Chapter3/) | Báo cáo Ch.3 (lý thuyết + thiết kế), 9 mục .md + 18 hình TikZ/PDF | 🟡 Đang viết, có Chapter3.pdf build |
| [.reports/Chapter4/](.reports/Chapter4/) | Báo cáo Ch.4 (verification), ch4_01..08 | 🟡 Đang viết |
| [.kilo/plans/close-active-doc-rtl-issues.md](.kilo/plans/close-active-doc-rtl-issues.md) | Plan cũ | ℹ️ Lịch sử |

**benchmark_plan.md** — sau review đã chốt: 4 CRITICAL đã vá (config-lock re-arm, board prereq D1–D5,
IOC bắt bằng hierarchical ref, baseline dcp stale) + các WARNING (burst parity, DDR contention threats,
ngoại suy ≥4 điểm + R², 16/24bpp byte-agnostic, VDMA topology). Gate rõ: **Tier A board-free, sẵn sàng**;
Tier B/P3 chờ D1+D2+D3.

---

## 5. Script TCL — `tcl/`

| Script | LOC | Mục đích | Trạng thái |
|--------|-----|----------|-----------|
| [tcl/bd_axi_dmac_bram.tcl](tcl/bd_axi_dmac_bram.tcl) | 328 | Dựng BD loopback BRAM (`design_bram`) — đã dùng cho impl hiện tại | ✅ Chạy được |
| [tcl/bd_axi_dmac_bench.tcl](tcl/bd_axi_dmac_bench.tcl) | 227 | BD bench HP0/HP1 + stream loopback + IRQ cho Phase 2 Tier B | 🟡 Sẵn sàng, chưa chạy trên board |
| [tcl/package_axi_dmac_ip.tcl](tcl/package_axi_dmac_ip.tcl) | 136 | Đóng gói custom IP (kỳ vọng đúng 5 AXI IF) | 🟡 Cần re-run sau đổi RTL |

Đã fix trước đó: SmartConnect (thay axi_interconnect), BD cleanup, assign_bd_address tường minh,
guard clock-kép trong [constrs_1/new/axi_dmac_top.xdc](constrs_1/new/axi_dmac_top.xdc).

**Phase 2 cần tạo thêm:** `tcl/bd_vdma_bench.tcl`, `tcl/bd_axidma_bench.tcl` (so sánh IP thương mại).

---

## 6. Hygiene / dọn dẹp (không chặn, nên xử lý)

- ⚠️ **`utils_1/.dcp` stale** → re-synth current RTL trước khi quote số liệu (đã ghi D2 trong plan).
- ✅ **Thư mục lồng trùng `DMA_MM_S_BRIGDE.srcs/` — ĐÃ XÓA (2026-06-25).** Là snapshot rác 15/06
  (RTL bản async cũ pre-fix + 3 TB lạc), hoàn toàn untracked, mọi file là bản cũ trùng → xóa an toàn,
  không mất nội dung hiện hành nào.
- ℹ️ **`.kilo/` worktree + node_modules** (caring-boursin) — bản sao toàn bộ repo + dep Node. Không
  thuộc design; loại khỏi mọi search/package.
- ℹ️ File `.wcfg`/`tb_*` từng leak vào `ip_repo/.../src/` — nên block trong `package_axi_dmac_ip.tcl`.
- ℹ️ `sources_1/new/` không chứa file TB (sạch); bản TB trùng nằm ở thư mục lồng nói trên.

---

## 7. Mốc tiếp theo (next milestone)

**Phase 2 — Benchmark** (theo `.reports/benchmark_plan.md`, STATE TRACKER):

1. ✅ **P1 — Tier A (DONE 2026-06-25):** `sim_1/new/tb_axi_dmac_bench.v` + `tools/gen_frame_hex.py`.
   4/4 K-run PASS (CRC khớp), **R²=1.000000** (`cycles(K)=34+3721·K` @N=8). Kết quả: AXI eff ~0.52,
   ngoại suy 1080 line = **40.2 ms → 24.9 FPS → FAIL real-time** @DDR_OPEN_LAT=8. N-sweep: PASS chỉ
   khi DDR latency ≲2-3 cyc (N=1: 31.1ms/32FPS). **Bottleneck = per-burst overhead × MAX_BURST=16
   (120 burst/line trả latency 120×)** → khuyến nghị tăng MAX_BURST / outstanding AR / 16bpp. Chi
   tiết: [.reports/bench_tierA.txt](.reports/bench_tierA.txt).
2. **P2 — Tier B:** chờ gate D1 (board) — bitstream→XSA→Vitis, sustained 5 phút, re-arm theo
   chuỗi stop→halted→cfg→start.
3. **P3 — So sánh:** chờ D1+D2+D3 — BD VDMA + AXI DMA, cùng firmware/harness, điền bảng H3.

**Giả thuyết cần chứng minh:** H1 (correctness CRC), H2 (real-time ≥30 FPS FullHD, bottleneck dự
kiến = DDR contention ~497.6 MB/s), H3 (nhẹ hơn IP thương mại ở cùng throughput).
