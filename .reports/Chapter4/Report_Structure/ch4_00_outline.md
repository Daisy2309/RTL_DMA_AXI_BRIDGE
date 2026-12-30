# Chapter 4: Verification and Implementation — Outline

## 4.1 Simulation Environment

4.1.1 Tool and Methodology  
4.1.2 Testbench Architecture (DUT + BFM)  
4.1.3 Common Verification Infrastructure  
4.1.4 Running Simulations

---

## 4.2 Verification of `axi_stream_fifo`

4.2.1 Testbench Overview  
4.2.2 Test Case 1 — Basic Push/Pop  
4.2.3 Test Case 2 — Fill to Capacity  
4.2.4 Test Case 3 — Drain to Empty  
4.2.5 Test Case 4 — TLAST Propagation  
4.2.6 Test Case 5 — Back-pressure  
4.2.7 Test Case 6 — Flush  
4.2.8 Test Case 7 — Overflow Detection  
4.2.9 Simulation Results Summary

---

## 4.3 Verification of `dmac_csr`

4.3.1 Testbench Overview  
4.3.2 Dual-Clock Setup and CDC Path  
4.3.3 Test Case 1 — MM2S Register Configuration  
4.3.4 Test Case 2 — IOC Interrupt via CDC  
4.3.5 Test Case 3 — W1C Interrupt Clear  
4.3.6 Test Case 4 — S2MM Error Interrupts (DECERR, LENERR)  
4.3.7 Test Case 5 — Hardware Security Lock (Write Protection)  
4.3.8 Simulation Results Summary

---

## 4.4 Verification of `s2mm_engine`  *(6 test cases)*

4.4.1 Testbench Overview  
4.4.2 AXI4 Slave BFM Design (AW 3-cycle delay; W selectable back-pressure via `tb_wready_mode`)  
4.4.3 Test Cases 1a and 1b — Normal 2D Frame Transfer (deterministic / random wready)  
4.4.4 Test Case 2 — Early TLAST → `stat_lenerr`  
4.4.5 Test Case 3 — AXI Write Error → `stat_decerr`  
4.4.6 Test Case 4 — Circular Auto-restart (2 Frames)  
4.4.7 Test Case 5 — Software Reset Mid-Transfer  
4.4.8 FSM State Trace Analysis  
4.4.9 Simulation Results Summary (6/6 PASS)

---

## 4.5 Verification of `mm2s_engine`  *(6 test cases)*

4.5.1 Testbench Design (Modeled on `tb_s2mm_engine`; negedge `run` driving)  
4.5.2 AXI4 Read Slave BFM (counter-based, `enable_4kb_check`) + Stream Sink/Scoreboard  
4.5.3 Test Case 1 — Normal 2D Frame Read  
4.5.4 Test Case 2 — AXI DECERR → `stat_decerr`  
4.5.5 Test Case 3 — AXI SLVERR → `stat_slverr`  
4.5.6 Test Case 4 — Circular Auto-restart  
4.5.7 Test Case 5 — Software Reset Mid-Transfer  
4.5.8 Test Case 6 — 4KB Page-Boundary Burst Split  
4.5.9 FSM State Trace Analysis  
4.5.10 Simulation Results Summary (all 6 PASS)

---

## 4.6 Integration Verification — `axi_dmac_top`

4.6.1 Testbench Overview  
4.6.2 MM2S↔S2MM Stream Loopback Architecture  
4.6.3 Memory Models (`src_mem`, `dst_mem`)  
4.6.4 Test Case 1 — Basic Contiguous 2D Transfer  
4.6.5 Test Case 2 — Non-Contiguous Stride Transfer  
4.6.6 Test Case 3 — Single-Line Burst (VSIZE = 1)  
4.6.7 Test Case 4 — Halt, Reset, and Restart  
4.6.8 Bus Monitor and Watchdog  
4.6.9 Integration Test Results Summary

---

## 4.7 Synthesis

4.7.1 Target Device and Tool  
4.7.2 Resource Utilization  
4.7.3 Timing Analysis  
4.7.4 Synthesis Warnings  
4.7.5 Achievable Data Bandwidth  

---

## 4.8 Implementation and IP Packaging

4.8.1 IO Constraints (ZedBoard)  
4.8.2 Place and Route Results  
4.8.3 Power Estimation  
4.8.4 IP Packaging Steps  
4.8.5 IP Interface Summary  
4.8.6 IP Integrator Block Design

---

## Figure List

| Figure | Description | Section | Source | Status |
|--------|-------------|---------|--------|--------|
| Fig 4.1 | Testbench architecture — DUT + BFM topology | 4.1 | draw.io | ✓ |
| Fig 4.2 | FIFO TC4 waveform — TLAST propagation across 2 frames | 4.2 | xsim | ✓ |
| Fig 4.3 | FIFO TC5 waveform — back-pressure (`m_axis_tready=0`) stall | 4.2 | xsim | ✓ |
| Fig 4.4 | CSR TC2 waveform — toggle FF → 3-stage sync → IOC bit | 4.3 | xsim | ✓ |
| Fig 4.5 | CSR TC5 waveform — SLVERR on B channel (write-protect) | 4.3 | xsim | ✓ |
| Fig 4.6 | S2MM TC1a FSM state trace — `ST_IDLE` → `ST_IDLE` (4 lines) | 4.4 | xsim | ✓ |
| Fig 4.7 | S2MM TC4 waveform — two consecutive `stat_ioc` pulses (circular) | 4.4 | xsim | ✓ |
| Fig 4.8 | MM2S TC1 FSM state trace — AR handshakes, RLAST, TLAST | 4.5 | xsim | ✓ |
| Fig 4.9 | MM2S TC3 stride test — `araddr` stepping by STRIDE (unit TB) | 4.5 | xsim | ⚠ recapture from tb_mm2s_engine |
| Fig 4.10 | Integration TC1 waveform — full pipeline config→AXI→stream→IRQ | 4.6 | xsim | ✓ |
| Fig 4.11 | Integration TC2 stride — `araddr` stepping at top level | 4.6 | xsim | ✓ |
| Fig 4.12 | Resource utilization — Vivado Implementation summary | 4.7 | Vivado | ✓ |
| Fig 4.13 | Timing summary — WNS / timing met banner | 4.7 | Vivado | ⚠ recapture zoomed |
| Fig 4.14 | IP Integrator block diagram — packaged IP + Zynq PS | 4.8 | Vivado | ✓ |
| Fig 4.15 | MM2S TC6 — two AR bursts split at 4KB page boundary | 4.5 | xsim | ⚠ pending capture |

---

## Table List  *(16 tables in Chapter4.tex as of 2026-06-26)*

| Table | Label | Description | Section |
|-------|-------|-------------|---------|
| Table 4.1 | `tab:bfm-roles` | Bus-functional-model roles | 4.1 |
| Table 4.2 | `tab:axi-coverage` | AXI interface protocol verification coverage | 4.1 |
| Table 4.3 | `tab:sim-params` | Simulation environment parameters | 4.1 |
| Table 4.4 | `tab:fifo-tc` | `tb_axi_stream_fifo` — 7 test cases, all PASS | 4.2 |
| Table 4.5 | `tab:csr-tc` | `tb_dmac_csr` — 5 test cases, all PASS | 4.3 |
| Table 4.6 | `tab:s2mm-tc` | `tb_s2mm_engine` — **6 test cases** (TC1a/TC1b+TC2–TC5), all PASS | 4.4 |
| Table 4.7 | `tab:mm2s-tc` | `tb_mm2s_engine` — **6 test cases** (TC1–TC6), all PASS | 4.5 |
| Table 4.8 | `tab:mm2s-fsm` | MM2S engine FSM state encoding | 4.5 |
| Table 4.9 | `tab:top-tc` | `tb_axi_dmac_top` — 4 integration test cases, all PASS | 4.6 |
| Table 4.10 | `tab:synth-target` | Synthesis / implementation target device & tool | 4.7 |
| Table 4.11 | `tab:utilisation` | Post-route resource utilization (design\_bram, MAX\_BURST=256) | 4.7 |
| Table 4.12 | `tab:timing` | Post-route timing closure summary | 4.7 |
| Table 4.13 | `tab:bandwidth` | Bandwidth vs. image-processing workloads | 4.7 |
| Table 4.14 | `tab:io-constraints` | IO constraint assignments (ZedBoard) | 4.8 |
| Table 4.15 | `tab:power` | Post-route power estimate (design\_bram, MAX\_BURST=256) | 4.8 |
| Table 4.16 | `tab:ip-interfaces` | AXI interfaces of the packaged IP | 4.8 |
