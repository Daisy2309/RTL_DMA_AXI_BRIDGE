# Plan: Close Active AXI DMA Documentation/RTL Issues

## Goal
Continue from `docs/README.md` and close the active issues it references, while keeping the project in Verilog-2001 and avoiding unrelated rewrites.

## Findings from Docs/README Review
- `docs/README.md` lists BUG-2, BUG-3, and BUG-4 as open.
- Current RTL already addresses BUG-4: `axi_dmac_top.v`, `mm2s_engine.v`, and `s2mm_engine.v` forward `FIFO_ADDR_WIDTH=6` for `FIFO_DEPTH=64`.
- `DESIGN_SPEC.md` is more current: BUG-1 and BUG-4 are marked resolved, while BUG-2, BUG-3, and S2MM `clr_ioc` cleanup remain active.

## Implementation Plan

### 1. Add CDC async-register attributes
- File: `sources_1/new/dmac_csr.v`
- Change: add `(* ASYNC_REG = "TRUE" *)` to `toggle_out_sync` inside `dmac_pulse_cdc`.
- Purpose: closes BUG-2 and makes the CDC synchronizer Vivado/CDC-clean when `clk_dma` is separated from `clk`.

### 2. Fix FIFO almost-empty startup behavior
- File: `sources_1/new/axi_stream_fifo.v`
- Add a reset/flush-cleared seen-data latch, for example `fifo_almost_empty_seen_data`.
- Set the latch after the first accepted write or first refilled pipeline entry.
- Drive `fifo_almost_empty` only when the FIFO has seen data and occupancy is `<= ALMOST_EMPTY_THRESH`.
- Purpose: closes BUG-3 by preventing `fifo_almost_empty` from asserting during reset and initial empty startup.

### 3. Update FIFO testbench coverage
- File: `sim_1/new/tb_axi_stream_fifo.v`
- Add/adjust checks that `fifo_almost_empty` is low immediately after reset/flush.
- Add a check that it becomes high after the first beat is written and then drained below the threshold.
- Keep existing full/empty/TLAST/backpressure/overflow tests intact.

### 4. Decide on S2MM `clr_ioc` cleanup
- Files likely affected: `sources_1/new/s2mm_engine.v`, `sources_1/new/axi_dmac_top.v`, `sim_1/new/tb_s2mm_engine.v`, docs.
- Option A: remove the dead `clr_ioc` port and all tied logic.
- Option B: leave it untouched because it is synthesis-optimized and not listed in `docs/README.md`.
- Recommended: defer unless the user explicitly wants API cleanup, because removing a module port is broader than the BUG-2/BUG-3 scope.

### 5. Reconcile documentation
- Files: `docs/README.md`, `docs/axi_stream_fifo.md`, `docs/dmac_csr.md`, `DESIGN_SPEC.md`, `CLAUDE.md`
- Mark BUG-2 and BUG-3 resolved after implementation.
- Update `docs/README.md` so BUG-4 no longer appears as open.
- Update `docs/axi_stream_fifo.md` to remove the stale ADDR_WIDTH/DEPTH warning and document the new almost-empty behavior.
- Update `docs/dmac_csr.md` future-work note after adding `ASYNC_REG`.
- Keep Vietnamese wording where already present unless the surrounding doc is English.

### 6. Validation
- Run Vivado/xsim if available:
  - `tb_axi_stream_fifo`
  - `tb_dmac_csr`
  - `tb_s2mm_engine`
  - `tb_axi_dmac_top`
- If Vivado is unavailable, at minimum perform a syntax/read-through pass and report that hardware simulation could not be executed.
- Re-run `tcl/package_axi_dmac_ip.tcl` only if RTL ports or parameters change; otherwise not required for this plan.

## Expected Final State
- BUG-2 fixed in RTL and docs.
- BUG-3 fixed in RTL, testbench, and docs.
- BUG-4 documented as already fixed/stale.
- No source changes for S2MM `clr_ioc` unless explicitly approved.
