# Chapter 4 Images

This folder holds all figures for Chapter 4 (Verification and Implementation).

> **2026-07-07**: `fig4-1_tb_architecture.drawio` was redrawn in the project
> figure style — black-and-white only, square boxes (`rounded=0`),
> straight/orthogonal connectors, no colours. The old colour version is backed
> up in `../../_backup_20260707/`. Re-export the PNG/PDF after editing (command
> in the table below); the same B/W style applies to all `figN-M_*.drawio`
> files in Chapter2/Chapter3 `Images/`.

## Expected Files

| Filename | Description | Source |
|----------|-------------|--------|
| `fig4-1_tb_architecture.{drawio,pdf,png}` | Testbench DUT+BFM topology diagram | ✅ **DONE** — **master = `fig4-1_tb_architecture.drawio`** (edit in draw.io). Re-export after editing: `"C:\Program Files\draw.io\draw.io.exe" --export --format pdf --crop --output fig4-1_tb_architecture.pdf fig4-1_tb_architecture.drawio` (and `--format png --scale 2` for the PNG). Chapter4.tex uses the `.pdf`. A TikZ alternate is kept as `fig4-1_tb_architecture_tikz.tex` (compiles to `*_tikz.pdf`, does **not** overwrite the canonical name). |
| `fig4-2_fifo_tc4_tlast.png` | FIFO TC4 — TLAST propagation waveform | xsim screenshot |
| `fig4-3_fifo_tc5_backpressure.png` | FIFO TC5 — backpressure stall waveform | xsim screenshot |
| `fig4-4_csr_tc2_cdc_ioc.png` | CSR TC2 — CDC toggle→sync→IOC bit | xsim screenshot |
| `fig4-5_csr_tc5_slverr.png` | CSR TC5 — SLVERR on B channel | xsim screenshot |
| `fig4-6_s2mm_tc1_fsm.png` | S2MM TC1 — FSM state trace (8 states) | xsim screenshot |
| `fig4-7_s2mm_tc4_circular.png` | S2MM TC4 — two consecutive stat_ioc pulses | xsim screenshot |
| `fig4-8_mm2s_tc1_fsm.png` | MM2S TC1 — FSM state trace (6 states) | xsim screenshot |
| `fig4-9_mm2s_tc2_stride.png` | MM2S TC2 — araddr stride stepping | xsim screenshot |
| `fig4-10_top_tc1_pipeline.png` | Integration TC1 — full pipeline config→irq | xsim screenshot |
| `fig4-11_top_tc2_stride.png` | Integration TC2 — stride address pattern | xsim screenshot |
| `fig4-12_utilization.png` | Resource utilization bar chart | draw.io / Vivado |
| `fig4-13_timing.png` | Timing summary — WNS/WHS | Vivado screenshot |
| `fig4-14_ip_integrator.png` | IP Integrator block design | Vivado screenshot |

## Waveform Capture Instructions

1. Run simulation in Vivado xsim
2. After simulation completes, open the **Wave** window
3. Select signals of interest (see per-TC signal lists in `ch4_0x_*.md`)
4. Use **View → Zoom Fit** to fit the relevant time window
5. Use **File → Save as PNG** (or Screenshot tool)
6. Name the file according to the table above

## Key Signals per Testbench

### tb_axi_stream_fifo
- `clk`, `s_axis_tvalid`, `s_axis_tready`, `s_axis_tlast`
- `m_axis_tvalid`, `m_axis_tready`, `m_axis_tdata`, `m_axis_tlast`
- `fifo_occupancy`, `fifo_full`, `fifo_empty`, `packet_count`

### tb_dmac_csr
- `clk`, `clk_dma`, `mm2s_ioc_set` (clk_dma domain)
- `s_axi_bresp`, `s_axi_bvalid` (B channel)
- `mm2s_irq_out`, `s2mm_irq_out`
- Internal: toggle FF, sync[0..2], XOR output (add via tcl: `add_wave /tb_dmac_csr/u_dut/*`)

### tb_s2mm_engine
- `clk`, `DUT/state` (FSM state register), `run`, `sw_reset`
- `m_axi_awaddr`, `m_axi_awvalid`, `m_axi_awready`
- `m_axi_wdata`, `m_axi_wvalid`, `m_axi_wlast`, `m_axi_wready`
- `m_axi_bvalid`, `m_axi_bresp`
- `stat_ioc`, `stat_lenerr`, `stat_decerr`, `stat_halted`

### tb_axi_dmac_top
- `clk`, `irq`
- `m_axi_mm2s_araddr`, `m_axi_mm2s_arvalid`, `m_axi_mm2s_arlen`
- `m_axis_mm2s_tvalid`, `m_axis_mm2s_tlast`
- `m_axi_s2mm_awaddr`, `m_axi_s2mm_awvalid`
- `m_axi_s2mm_wvalid`, `m_axi_s2mm_wlast`
- `s_axil_wdata`, `s_axil_wvalid`, `s_axil_bvalid`
