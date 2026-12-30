`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 06/05/2026 10:26:36 PM
// Design Name: 
// Module Name: axi_dmac_top
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

module axi_dmac_top #(
    parameter ADDR_WIDTH      = 32,
    parameter DATA_WIDTH      = 32,
    parameter MAX_BURST       = 256,
    parameter FIFO_DEPTH      = 512,
    parameter FIFO_ADDR_WIDTH = 9  // must equal log2(FIFO_DEPTH); FIFO_DEPTH > MAX_BURST required
)(
    input wire clk,
    input wire rst_n,

    //----------------------------------------------------------
    // AXI-Lite CSR Interface
    //----------------------------------------------------------
    input  wire [31:0] s_axil_awaddr,
    input  wire        s_axil_awvalid,
    output wire        s_axil_awready,

    input  wire [31:0] s_axil_wdata,
    input  wire [3:0]  s_axil_wstrb,
    input  wire        s_axil_wvalid,
    output wire        s_axil_wready,

    output wire [1:0]  s_axil_bresp,
    output wire        s_axil_bvalid,
    input  wire        s_axil_bready,

    input  wire [31:0] s_axil_araddr,
    input  wire        s_axil_arvalid,
    output wire        s_axil_arready,

    output wire [31:0] s_axil_rdata,
    output wire [1:0]  s_axil_rresp,
    output wire        s_axil_rvalid,
    input  wire        s_axil_rready,

    //----------------------------------------------------------
    // MM2S AXI Master Read
    //----------------------------------------------------------

    output wire [ADDR_WIDTH-1:0] m_axi_mm2s_araddr,
    output wire [7:0]            m_axi_mm2s_arlen,
    output wire [2:0]            m_axi_mm2s_arsize,
    output wire [1:0]            m_axi_mm2s_arburst,
    output wire                  m_axi_mm2s_arvalid,
    input  wire                  m_axi_mm2s_arready,

    input  wire [DATA_WIDTH-1:0] m_axi_mm2s_rdata,
    input  wire [1:0]            m_axi_mm2s_rresp,
    input  wire                  m_axi_mm2s_rlast,
    input  wire                  m_axi_mm2s_rvalid,
    output wire                  m_axi_mm2s_rready,

    //----------------------------------------------------------
    // MM2S AXI Stream Output
    //----------------------------------------------------------

    output wire [DATA_WIDTH-1:0] m_axis_mm2s_tdata,
    output wire                  m_axis_mm2s_tvalid,
    output wire                  m_axis_mm2s_tlast,
    input  wire                  m_axis_mm2s_tready,

    //----------------------------------------------------------
    // S2MM AXI Stream Input
    //----------------------------------------------------------

    input  wire [DATA_WIDTH-1:0] s_axis_s2mm_tdata,
    input  wire                  s_axis_s2mm_tvalid,
    input  wire                  s_axis_s2mm_tlast,
    output wire                  s_axis_s2mm_tready,

    //----------------------------------------------------------
    // S2MM AXI Master Write
    //----------------------------------------------------------

    output wire [ADDR_WIDTH-1:0] m_axi_s2mm_awaddr,
    output wire [7:0]            m_axi_s2mm_awlen,
    output wire [2:0]            m_axi_s2mm_awsize,
    output wire [1:0]            m_axi_s2mm_awburst,
    output wire                  m_axi_s2mm_awvalid,
    input  wire                  m_axi_s2mm_awready,

    output wire [DATA_WIDTH-1:0] m_axi_s2mm_wdata,
    output wire [DATA_WIDTH/8-1:0] m_axi_s2mm_wstrb,
    output wire                  m_axi_s2mm_wvalid,
    output wire                  m_axi_s2mm_wlast,
    input  wire                  m_axi_s2mm_wready,

    input  wire [1:0]            m_axi_s2mm_bresp,
    input  wire                  m_axi_s2mm_bvalid,
    output wire                  m_axi_s2mm_bready,

    //----------------------------------------------------------
    // Interrupt
    //----------------------------------------------------------

    output wire irq
);


    //----------------------------------------------------------
    // CSR Signals
    //----------------------------------------------------------
    wire run_mm2s;
    wire run_s2mm;

    wire mm2s_reset;
    wire s2mm_reset;

    wire mm2s_circular;
    wire s2mm_circular;
    
    wire [31:0] mm2s_sa;
    wire [31:0] s2mm_da;
    
    wire [15:0] mm2s_hsize;
    wire [15:0] mm2s_vsize;
    wire [15:0] mm2s_stride;
    wire [15:0] s2mm_hsize;
    wire [15:0] s2mm_vsize;
    wire [15:0] s2mm_stride;

    wire mm2s_irq_out;
    wire s2mm_irq_out;

    //----------------------------------------------------------
    // Status Signals
    //----------------------------------------------------------
    wire mm2s_idle;
    wire mm2s_halted;
    wire mm2s_ioc;
    wire mm2s_decerr;
    wire mm2s_slverr;
    
    wire s2mm_idle;
    wire s2mm_halted;
    wire s2mm_ioc;
    wire s2mm_decerr;
    wire s2mm_slverr;
    wire s2mm_lenerr;
    
    //----------------------------------------------------------
    // CSR Instance
    //----------------------------------------------------------
    dmac_csr u_csr (
        .clk(clk),
        .rst_n(rst_n),
        .clk_dma(clk), // Single-clock design: cfg/datapath share one clock domain

        .mm2s_run(run_mm2s),
        .s2mm_run(run_s2mm),

        .mm2s_reset(mm2s_reset),
        .s2mm_reset(s2mm_reset),

        .mm2s_circular(mm2s_circular),
        .s2mm_circular(s2mm_circular),

        .mm2s_ioc_irq_en(),
        .mm2s_err_irq_en(),
        .s2mm_ioc_irq_en(),
        .s2mm_err_irq_en(),

        .mm2s_sa(mm2s_sa),
        .mm2s_hsize(mm2s_hsize),
        .mm2s_vsize(mm2s_vsize),
        .mm2s_stride(mm2s_stride),

        .s2mm_da(s2mm_da),
        .s2mm_hsize(s2mm_hsize),
        .s2mm_vsize(s2mm_vsize),
        .s2mm_stride(s2mm_stride),

        .mm2s_idle(mm2s_idle),
        .mm2s_halted(mm2s_halted),
        .mm2s_ioc_set(mm2s_ioc),
        .mm2s_decerr_set(mm2s_decerr),
        .mm2s_slverr_set(mm2s_slverr),

        .s2mm_idle(s2mm_idle),
        .s2mm_halted(s2mm_halted),
        .s2mm_ioc_set(s2mm_ioc),
        .s2mm_decerr_set(s2mm_decerr),
        .s2mm_slverr_set(s2mm_slverr),
        .s2mm_lenerr_set(s2mm_lenerr),

        .mm2s_irq_out(mm2s_irq_out),
        .s2mm_irq_out(s2mm_irq_out),

        .s_axi_awaddr(s_axil_awaddr),
        .s_axi_awvalid(s_axil_awvalid),
        .s_axi_awready(s_axil_awready),

        .s_axi_wdata(s_axil_wdata),
        .s_axi_wstrb(s_axil_wstrb),
        .s_axi_wvalid(s_axil_wvalid),
        .s_axi_wready(s_axil_wready),

        .s_axi_bresp(s_axil_bresp),
        .s_axi_bvalid(s_axil_bvalid),
        .s_axi_bready(s_axil_bready),

        .s_axi_araddr(s_axil_araddr),
        .s_axi_arvalid(s_axil_arvalid),
        .s_axi_arready(s_axil_arready),

        .s_axi_rdata(s_axil_rdata),
        .s_axi_rresp(s_axil_rresp),
        .s_axi_rvalid(s_axil_rvalid),
        .s_axi_rready(s_axil_rready)
    );   

    //----------------------------------------------------------
    // MM2S Instance
    //----------------------------------------------------------
    mm2s_engine #(
        .ADDR_WIDTH     (ADDR_WIDTH),
        .DATA_WIDTH     (DATA_WIDTH),
        .MAX_BURST      (MAX_BURST),
        .FIFO_DEPTH     (FIFO_DEPTH),
        .FIFO_ADDR_WIDTH(FIFO_ADDR_WIDTH)
    )
    u_mm2s (
        .clk(clk),
        .rst_n(rst_n),

        .run(run_mm2s),
        .sw_reset(mm2s_reset),
        .cfg_circular(mm2s_circular),

        .cfg_sa(mm2s_sa),
        .cfg_hsize(mm2s_hsize),
        .cfg_vsize(mm2s_vsize),
        .cfg_stride(mm2s_stride),
    
        .stat_idle(mm2s_idle),
        .stat_halted(mm2s_halted),
        .stat_ioc(mm2s_ioc),
        .stat_decerr(mm2s_decerr),
        .stat_slverr(mm2s_slverr),
    
        // AXI Read
        .m_axi_araddr (m_axi_mm2s_araddr),
        .m_axi_arlen  (m_axi_mm2s_arlen),
        .m_axi_arsize (m_axi_mm2s_arsize),
        .m_axi_arburst(m_axi_mm2s_arburst),
        .m_axi_arvalid(m_axi_mm2s_arvalid),
        .m_axi_arready(m_axi_mm2s_arready),
    
        .m_axi_rdata (m_axi_mm2s_rdata),
        .m_axi_rresp (m_axi_mm2s_rresp),
        .m_axi_rlast (m_axi_mm2s_rlast),
        .m_axi_rvalid(m_axi_mm2s_rvalid),
        .m_axi_rready(m_axi_mm2s_rready),
    
        // Stream
        .m_axis_tdata (m_axis_mm2s_tdata),
        .m_axis_tvalid(m_axis_mm2s_tvalid),
        .m_axis_tlast (m_axis_mm2s_tlast),
        .m_axis_tready(m_axis_mm2s_tready)
    );
    
    //----------------------------------------------------------
    // S2MM Instance
    //----------------------------------------------------------
    s2mm_engine #(
        .ADDR_WIDTH     (ADDR_WIDTH),
        .DATA_WIDTH     (DATA_WIDTH),
        .MAX_BURST      (MAX_BURST),
        .FIFO_DEPTH     (FIFO_DEPTH),
        .FIFO_ADDR_WIDTH(FIFO_ADDR_WIDTH)
    )
    u_s2mm (
        .clk(clk),
        .rst_n(rst_n),
        .clr_ioc(1'b0), // stat_* are self-clearing one-shot pulses; no external ack needed

        .run(run_s2mm),
        .sw_reset(s2mm_reset),
        .cfg_circular(s2mm_circular),

        .cfg_sa(s2mm_da),
        .cfg_hsize(s2mm_hsize),
        .cfg_vsize(s2mm_vsize),
        .cfg_stride(s2mm_stride),

        .stat_idle(s2mm_idle),
        .stat_halted(s2mm_halted),
        .stat_ioc(s2mm_ioc),
        .stat_decerr(s2mm_decerr),
        .stat_slverr(s2mm_slverr),
        .stat_lenerr(s2mm_lenerr),

        // AXIS input
        .s_axis_tdata (s_axis_s2mm_tdata),
        .s_axis_tvalid(s_axis_s2mm_tvalid),
        .s_axis_tlast (s_axis_s2mm_tlast),
        .s_axis_tready(s_axis_s2mm_tready),

        // AXI write
        .m_axi_awaddr (m_axi_s2mm_awaddr),
        .m_axi_awlen  (m_axi_s2mm_awlen),
        .m_axi_awsize (m_axi_s2mm_awsize),
        .m_axi_awburst(m_axi_s2mm_awburst),
        .m_axi_awvalid(m_axi_s2mm_awvalid),
        .m_axi_awready(m_axi_s2mm_awready),

        .m_axi_wdata  (m_axi_s2mm_wdata),
        .m_axi_wstrb  (m_axi_s2mm_wstrb),
    	.m_axi_wlast  (m_axi_s2mm_wlast),
        .m_axi_wvalid (m_axi_s2mm_wvalid),

        .m_axi_wready (m_axi_s2mm_wready),

        .m_axi_bresp  (m_axi_s2mm_bresp),
        .m_axi_bvalid (m_axi_s2mm_bvalid),
        .m_axi_bready (m_axi_s2mm_bready)
    );
    
    assign irq = mm2s_irq_out | s2mm_irq_out;

endmodule