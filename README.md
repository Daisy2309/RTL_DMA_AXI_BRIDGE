# RTL_DMA_AXI_BRIDGE — Source Files

RTL source files for the AXI DMA Bridge IP. All files are Verilog-2001.

| File | Module | Description |
|------|--------|-------------|
| `axi_dmac_top.v` | `axi_dmac_top` | Top-level integration: wires CSR, MM2S engine, S2MM engine; drives `irq` |
| `dmac_csr.v` | `dmac_csr`, `dmac_pulse_cdc` | AXI4-Lite register bank (14 registers), W1C sticky bits, 7× CDC pulse synchronizers |
| `mm2s_engine.v` | `mm2s_engine` | Memory-to-Stream DMA engine: 6-state FSM, AXI4 Read master, output FIFO |
| `s2mm_engine.v` | `s2mm_engine` | Stream-to-Memory DMA engine: 8-state FSM, AXI4 Write master, input FIFO |
| `addr_prep_4kb.v` | `addr_prep_4kb` | 1-cycle pipelined burst length calculator; enforces AXI 4KB boundary rule |
| `axi_stream_fifo.v` | `axi_stream_fifo` | AXI4-Stream synchronous FIFO with BRAM inference, pipeline register output |

For full design documentation see `DESIGN_SPEC.md` in the project root.
