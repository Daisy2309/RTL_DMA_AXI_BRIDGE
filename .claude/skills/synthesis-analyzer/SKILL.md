---
name: synthesis-analyzer
description: >
  Đọc Vivado synthesis/implementation reports (.rpt), phân tích timing (WNS/TNS/WHS),
  utilization (LUT/FF/BRAM/DSP), critical paths, và DRC violations. So sánh với
  design targets (100 MHz). Báo cáo pass/fail, top critical paths, và gợi ý RTL fix
  cụ thể nếu timing fail. Dùng sau mỗi lần chạy synthesis hoặc implementation.
allowed-tools: Read, Grep, Glob, Bash, PowerShell
---

> **Skill chỉ-đọc (analysis-only).** Không sửa RTL hay report — chỉ đọc `.rpt`, phân
> tích, và đề xuất fix bằng văn bản. `allowed-tools` đã giới hạn không có Edit/Write.

# Skill: Synthesis & Implementation Analyzer

## Đường dẫn reports

Vivado project: `d:\LVTN_DMA\DMA_MM_S_BRIGDE\DMA_MM_S_BRIGDE.xpr`

Reports nằm tại (relative to project dir `d:\LVTN_DMA\DMA_MM_S_BRIGDE\`):

```
DMA_MM_S_BRIGDE.runs/
├── synth_1/
│   ├── axi_dmac_top_utilization_synth.rpt   ← utilization sau synthesis
│   ├── axi_dmac_top_timing_summary.rpt       ← timing summary synthesis
│   └── axi_dmac_top.dcp                      ← checkpoint
└── impl_1/
    ├── axi_dmac_top_timing_summary.rpt       ← timing summary sau P&R (authoritative)
    ├── axi_dmac_top_utilization_placed.rpt   ← utilization sau placement
    ├── axi_dmac_top_power.rpt                ← power estimate
    └── axi_dmac_top_drc.rpt                  ← DRC violations
```

Incremental synth checkpoint: `utils_1/imports/synth_1/axi_dmac_top.dcp`

## Quy trình

### Bước 1 — Tìm reports

Reports nằm NGOÀI working dir (cwd là `...\.srcs`, reports ở `...\DMA_MM_S_BRIGDE.runs`).
Dùng Glob với path tuyệt đối:

```
Glob  pattern="**/*.rpt"  path="d:/LVTN_DMA/DMA_MM_S_BRIGDE/DMA_MM_S_BRIGDE.runs"
```

Hoặc PowerShell nếu cần timestamp để biết report nào mới nhất:

```powershell
Get-ChildItem "d:\LVTN_DMA\DMA_MM_S_BRIGDE\DMA_MM_S_BRIGDE.runs" -Recurse -Filter "*.rpt" |
    Select-Object FullName, LastWriteTime | Sort-Object LastWriteTime -Descending
```

Nếu không tìm thấy `impl_1/` → chỉ có synthesis results, ghi chú rõ trong báo cáo.

### Bước 2 — Phân tích Timing

Đọc `impl_1/axi_dmac_top_timing_summary.rpt` (hoặc `synth_1/` nếu chưa impl).

Tìm và báo cáo:

| Metric | Target | Actual | Status |
|--------|--------|--------|--------|
| Clock period | 10.000 ns (100 MHz) | — | — |
| WNS (Worst Negative Slack) | ≥ 0 ns | — | PASS/FAIL |
| TNS (Total Negative Slack) | 0 ns | — | PASS/FAIL |
| WHS (Worst Hold Slack) | ≥ 0 ns | — | PASS/FAIL |
| WPWS (Worst Pulse Width Slack) | ≥ 0 ns | — | PASS/FAIL |

**Nếu timing FAIL (WNS < 0):**
- Liệt kê top 5 critical paths (From → To, slack, path type)
- Xác định path thuộc module nào (FSM, datapath, CSR, FIFO)
- Gợi ý RTL fix cụ thể:
  - Register pipeline stage nếu combinatorial path quá dài
  - Retime register nếu FSM one-hot
  - Reduce fanout nếu clock enable có fanout lớn
  - Thêm register stage vào addr_prep_4kb nếu path qua burst calc

### Bước 3 — Phân tích Utilization

Đọc `impl_1/axi_dmac_top_utilization_placed.rpt` (hoặc `synth_1/utilization_synth.rpt`).

Báo cáo bảng:

| Resource | Used | Available (xc7z020) | % |
|----------|------|---------------------|---|
| LUT | — | 53,200 | — |
| FF (Register) | — | 106,400 | — |
| BRAM 36K | — | 140 | — |
| DSP48 | — | 220 | — |
| IO | — | 200 | — |

Cảnh báo nếu bất kỳ resource nào > 80%.

### Bước 4 — Kiểm tra DRC

Đọc `impl_1/axi_dmac_top_drc.rpt` nếu có.
- List các CRITICAL violations (nếu có)
- WARNING về CDC nếu thiết kế có clock domain crossing
- Bỏ qua INFO-level

### Bước 5 — Kiểm tra Power (tuỳ chọn)

Đọc `impl_1/axi_dmac_top_power.rpt`:
- Total on-chip power (W)
- Dynamic vs static breakdown
- Top power consumers

### Bước 6 — Báo cáo tổng hợp

Format báo cáo cuối:

```
=== SYNTHESIS/IMPLEMENTATION REPORT ===
Run date: <từ file timestamp>
Target: xc7z020clg484-1 @ 100 MHz

TIMING: [PASS/FAIL]
  WNS = X.XXX ns | TNS = X.XXX ns | WHS = X.XXX ns

UTILIZATION:
  LUT: XXX/53200 (X%)  |  FF: XXX/106400 (X%)
  BRAM: X/140 (X%)     |  DSP: X/220 (X%)

DRC: X critical / Y warning

[Nếu FAIL] CRITICAL PATHS:
  1. <module/path> slack = -X.XXX ns → [gợi ý fix]
  ...

RECOMMENDATION: [next step]
```

## Design Targets cho LVTN

- **Clock:** 100 MHz (sys_clk, period = 10 ns)
- **Device:** Xilinx xc7z020clg484-1 (ZedBoard / ZC702)
- **Timing budget:** WNS ≥ 0.5 ns (margin cho variation)
- **LUT utilization:** < 30% (IP core, phải còn chỗ cho PS + peripherals)
- **BRAM:** 0 (thiết kế dùng distributed RAM / SRL cho FIFO)

## RTL Fix Patterns thường gặp

| Vấn đề | Fix |
|--------|-----|
| Long combo path qua FSM next_state | Thêm pipeline register, tách thành 2 stage |
| High fanout trên `run` / `sw_reset` | Replicate register hoặc dùng `(* DONT_TOUCH *)` |
| Timing path qua `addr_prep_4kb` burst calc | Pipeline phép tính boundary check |
| Setup violation cross-module | Thêm register cut point tại module boundary |
| Hold violation | Thường do tool fix được; check nếu > 10 violations |
