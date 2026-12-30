`timescale 1ns / 1ps
//==============================================================================
// Testbench DEMO: tb_dmac_csr_demo
// DUT           : dmac_csr (AXI4-Lite Control/Status Registers)
//
// MUC DICH: sinh waveform DON GIAN, sach, de chup hinh dua vao bao cao.
//   - Chi minh hoa handshake AXI4-Lite: ghi vai thanh ghi cau hinh MM2S
//     (SA, HSIZE, VSIZE, STRIDE, DMACR) roi doc lai DMASR / SA / VERSION.
//   - KHONG inject loi, KHONG stress test -> bus rat gon, de doc tren wave.
//
// Tin hieu chinh nen keo len wave de chup:
//   s_axi_awaddr/awvalid/awready, s_axi_wdata/wvalid/wready,
//   s_axi_bvalid/bresp, s_axi_araddr/arvalid/arready,
//   s_axi_rdata/rvalid/rresp, va mm2s_run / mm2s_sa / mm2s_hsize.
//==============================================================================

module tb_dmac_csr_demo;

    // -------------------------------------------------------------------------
    // Parameters
    // -------------------------------------------------------------------------
    parameter  ADDR_WIDTH = 32;
    localparam CLK_HALF   = 5;   // 10 ns / 100 MHz

    // -------------------------------------------------------------------------
    // Clock / reset
    // -------------------------------------------------------------------------
    reg clk;
    reg rst_n;

    // -------------------------------------------------------------------------
    // AXI4-Lite signals
    // -------------------------------------------------------------------------
    reg  [31:0] s_axi_awaddr;
    reg         s_axi_awvalid;
    wire        s_axi_awready;
    reg  [31:0] s_axi_wdata;
    reg  [3:0]  s_axi_wstrb;
    reg         s_axi_wvalid;
    wire        s_axi_wready;
    wire [1:0]  s_axi_bresp;
    wire        s_axi_bvalid;
    reg         s_axi_bready;
    reg  [31:0] s_axi_araddr;
    reg         s_axi_arvalid;
    wire        s_axi_arready;
    wire [31:0] s_axi_rdata;
    wire [1:0]  s_axi_rresp;
    wire        s_axi_rvalid;
    reg         s_axi_rready;

    // -------------------------------------------------------------------------
    // MM2S register outputs (quan sat)
    // -------------------------------------------------------------------------
    wire        mm2s_run;
    wire        mm2s_reset;
    wire        mm2s_circular;
    wire        mm2s_ioc_irq_en;
    wire        mm2s_err_irq_en;
    wire [ADDR_WIDTH-1:0] mm2s_sa;
    wire [15:0] mm2s_hsize;
    wire [15:0] mm2s_vsize;
    wire [15:0] mm2s_stride;
    wire        mm2s_irq_out;

    // -------------------------------------------------------------------------
    // S2MM register outputs (quan sat)
    // -------------------------------------------------------------------------
    wire        s2mm_run;
    wire        s2mm_reset;
    wire        s2mm_circular;
    wire        s2mm_ioc_irq_en;
    wire        s2mm_err_irq_en;
    wire [ADDR_WIDTH-1:0] s2mm_da;
    wire [15:0] s2mm_hsize;
    wire [15:0] s2mm_vsize;
    wire [15:0] s2mm_stride;
    wire        s2mm_irq_out;

    // -------------------------------------------------------------------------
    // Status inputs (giu co dinh: engine bao HALTED+IDLE de moi lenh ghi
    // cau hinh deu tra ve OKAY -> waveform khong co response loi).
    // -------------------------------------------------------------------------
    localparam ST_HALTED = 1'b1;
    localparam ST_IDLE   = 1'b1;

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------
    dmac_csr #(
        .ADDR_WIDTH (ADDR_WIDTH)
    ) DUT (
        .clk             (clk),
        .rst_n           (rst_n),
        .clk_dma         (clk),          // single-clock design

        .s_axi_awaddr    (s_axi_awaddr),
        .s_axi_awvalid   (s_axi_awvalid),
        .s_axi_awready   (s_axi_awready),
        .s_axi_wdata     (s_axi_wdata),
        .s_axi_wstrb     (s_axi_wstrb),
        .s_axi_wvalid    (s_axi_wvalid),
        .s_axi_wready    (s_axi_wready),
        .s_axi_bresp     (s_axi_bresp),
        .s_axi_bvalid    (s_axi_bvalid),
        .s_axi_bready    (s_axi_bready),
        .s_axi_araddr    (s_axi_araddr),
        .s_axi_arvalid   (s_axi_arvalid),
        .s_axi_arready   (s_axi_arready),
        .s_axi_rdata     (s_axi_rdata),
        .s_axi_rresp     (s_axi_rresp),
        .s_axi_rvalid    (s_axi_rvalid),
        .s_axi_rready    (s_axi_rready),

        .mm2s_run        (mm2s_run),
        .mm2s_reset      (mm2s_reset),
        .mm2s_circular   (mm2s_circular),
        .mm2s_ioc_irq_en (mm2s_ioc_irq_en),
        .mm2s_err_irq_en (mm2s_err_irq_en),
        .mm2s_sa         (mm2s_sa),
        .mm2s_hsize      (mm2s_hsize),
        .mm2s_vsize      (mm2s_vsize),
        .mm2s_stride     (mm2s_stride),
        .mm2s_halted     (ST_HALTED),
        .mm2s_idle       (ST_IDLE),
        .mm2s_ioc_set    (1'b0),
        .mm2s_decerr_set (1'b0),
        .mm2s_slverr_set (1'b0),
        .mm2s_irq_out    (mm2s_irq_out),

        .s2mm_run        (s2mm_run),
        .s2mm_reset      (s2mm_reset),
        .s2mm_circular   (s2mm_circular),
        .s2mm_ioc_irq_en (s2mm_ioc_irq_en),
        .s2mm_err_irq_en (s2mm_err_irq_en),
        .s2mm_da         (s2mm_da),
        .s2mm_hsize      (s2mm_hsize),
        .s2mm_vsize      (s2mm_vsize),
        .s2mm_stride     (s2mm_stride),
        .s2mm_halted     (ST_HALTED),
        .s2mm_idle       (ST_IDLE),
        .s2mm_ioc_set    (1'b0),
        .s2mm_decerr_set (1'b0),
        .s2mm_slverr_set (1'b0),
        .s2mm_lenerr_set (1'b0),
        .s2mm_irq_out    (s2mm_irq_out)
    );

    // -------------------------------------------------------------------------
    // Clock
    // -------------------------------------------------------------------------
    always #CLK_HALF clk = ~clk;

    // -------------------------------------------------------------------------
    // AXI4-Lite tasks (chuan du an, khong 'automatic')
    // -------------------------------------------------------------------------
    task axi_lite_write;
        input [31:0] addr;
        input [31:0] data;
        begin
            @(posedge clk);
            s_axi_awaddr  = addr; s_axi_awvalid = 1'b1;
            s_axi_wdata   = data; s_axi_wstrb   = 4'hF; s_axi_wvalid = 1'b1;
            @(posedge clk);
            while (!s_axi_awready) @(posedge clk);
            while (!s_axi_wready)  @(posedge clk);
            s_axi_awvalid = 1'b0; s_axi_wvalid = 1'b0;
            while (!s_axi_bvalid)  @(posedge clk);
            s_axi_bready = 1'b1; @(posedge clk); s_axi_bready = 1'b0;
        end
    endtask

    task axi_lite_read;
        input  [31:0] addr;
        output [31:0] data;
        begin
            @(posedge clk);
            s_axi_araddr = addr; s_axi_arvalid = 1'b1;
            while (!s_axi_arready) @(posedge clk);
            s_axi_arvalid = 1'b0;
            while (!s_axi_rvalid)  @(posedge clk);
            data = s_axi_rdata;
            s_axi_rready = 1'b1; @(posedge clk); s_axi_rready = 1'b0;
        end
    endtask

    // -------------------------------------------------------------------------
    // Stimulus
    // -------------------------------------------------------------------------
    reg [31:0] rd;

    initial begin
        clk           = 1'b0;
        rst_n         = 1'b0;
        s_axi_awaddr  = 32'h0; s_axi_awvalid = 1'b0;
        s_axi_wdata   = 32'h0; s_axi_wstrb   = 4'h0; s_axi_wvalid = 1'b0;
        s_axi_bready  = 1'b0;
        s_axi_araddr  = 32'h0; s_axi_arvalid = 1'b0; s_axi_rready = 1'b0;

        repeat (5) @(posedge clk);
        rst_n = 1'b1;
        repeat (3) @(posedge clk);
        $display("[%0t] --- Reset xong: bat dau ghi cau hinh MM2S ---", $time);

        // --- Ghi cau hinh MM2S (moi lenh 1 giao dich AXI-Lite gon) ---
        axi_lite_write(32'h0000_0008, 32'h1000_0000); // MM2S_SA     = 0x10000000
        axi_lite_write(32'h0000_000C, 32'h0000_0010); // MM2S_HSIZE  = 16 byte
        axi_lite_write(32'h0000_0010, 32'h0000_0002); // MM2S_VSIZE  = 2 dong
        axi_lite_write(32'h0000_0014, 32'h0000_0010); // MM2S_STRIDE = 16 byte
        axi_lite_write(32'h0000_0000, 32'h0000_1001); // MM2S_DMACR  = RS + IOC_IRQ_EN
        $display("[%0t] --- Da ghi xong, doc lai vai thanh ghi ---", $time);

        // --- Doc lai (minh hoa kenh AR/R) ---
        axi_lite_read(32'h0000_0004, rd);
        $display("[%0t] READ MM2S_DMASR = 0x%08h", $time, rd);
        axi_lite_read(32'h0000_0008, rd);
        $display("[%0t] READ MM2S_SA    = 0x%08h", $time, rd);
        axi_lite_read(32'h0000_00FC, rd);
        $display("[%0t] READ DMAC_VER   = 0x%08h", $time, rd);

        repeat (10) @(posedge clk);
        $display("[%0t] --- DEMO CSR hoan tat ---", $time);
        $finish;
    end

    // -------------------------------------------------------------------------
    // Watchdog
    // -------------------------------------------------------------------------
    initial begin
        #1_000_000;
        $fatal(1, "[%0t] WATCHDOG: mo phong vuot 1 ms (co the treo)", $time);
    end

endmodule
