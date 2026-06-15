`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 06/07/2026 03:45:28 PM
// Design Name: 
// Module Name: tb_dmac_csr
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

//=============================================================================
// Module: tb_dmac_csr
// Description: Control and Status Register (CSR) block with AXI4-Lite slave
//   interface. Implements the full register map for both MM2S and S2MM
//   channels including interrupt management (W1C sticky bits).
//
// Register Map:
//   0x00  MM2S_DMACR  - MM2S Control Register
//   0x04  MM2S_DMASR  - MM2S Status Register
//   0x08  MM2S_SA     - MM2S Source Address
//   0x0C  MM2S_HSIZE  - MM2S Horizontal Size (bytes per line)
//   0x10  MM2S_VSIZE  - MM2S Vertical Size (lines per frame)
//   0x14  MM2S_STRIDE - MM2S Memory Stride (bytes between lines)
//   0x30  S2MM_DMACR  - S2MM Control Register
//   0x34  S2MM_DMASR  - S2MM Status Register
//   0x38  S2MM_DA     - S2MM Destination Address
//   0x3C  S2MM_HSIZE  - S2MM Horizontal Size
//   0x40  S2MM_VSIZE  - S2MM Vertical Size
//   0x44  S2MM_STRIDE - S2MM Stride
//=============================================================================
module tb_dmac_csr;

    //----------------------------------------------------------------------
    // Parameters & Signals
    //----------------------------------------------------------------------
    parameter ADDR_WIDTH = 32;
    parameter CLK_PERIOD = 10; // 100 MHz

    reg                    clk;
    reg                    rst_n;

    // AXI4-Lite Interface Signals
    reg  [31:0]            s_axi_awaddr;
    reg                    s_axi_awvalid;
    wire                   s_axi_awready;
    reg  [31:0]            s_axi_wdata;
    reg  [3:0]             s_axi_wstrb;
    reg                    s_axi_wvalid;
    wire                   s_axi_wready;
    wire [1:0]             s_axi_bresp;
    wire                   s_axi_bvalid;
    reg                    s_axi_bready;
    reg  [31:0]            s_axi_araddr;
    reg                    s_axi_arvalid;
    wire                   s_axi_arready;
    wire [31:0]            s_axi_rdata;
    wire [1:0]             s_axi_rresp;
    wire                   s_axi_rvalid;
    reg                    s_axi_rready;

    // MM2S Interface Signals
    wire                   mm2s_run;
    wire                   mm2s_reset;
    wire                   mm2s_ioc_irq_en;
    wire                   mm2s_err_irq_en;
    wire [ADDR_WIDTH-1:0]  mm2s_sa;
    wire [15:0]            mm2s_hsize;
    wire [15:0]            mm2s_vsize;
    wire [15:0]            mm2s_stride;
    reg                    mm2s_halted;
    reg                    mm2s_idle;
    reg                    mm2s_ioc_set;
    reg                    mm2s_decerr_set;
    reg                    mm2s_slverr_set;
    wire                   mm2s_irq_out;

    // S2MM Interface Signals
    wire                   s2mm_run;
    wire                   s2mm_reset;
    wire                   s2mm_ioc_irq_en;
    wire                   s2mm_err_irq_en;
    wire [ADDR_WIDTH-1:0]  s2mm_da;
    wire [15:0]            s2mm_hsize;
    wire [15:0]            s2mm_vsize;
    wire [15:0]            s2mm_stride;
    reg                    s2mm_halted;
    reg                    s2mm_idle;
    reg                    s2mm_ioc_set;
    reg                    s2mm_decerr_set;
    reg                    s2mm_slverr_set;
    reg                    s2mm_lenerr_set;
    wire                   s2mm_irq_out;

    //----------------------------------------------------------------------
    // Device Under Test (DUT) Instance
    //----------------------------------------------------------------------
    dmac_csr #(
        .ADDR_WIDTH(ADDR_WIDTH)
    ) u_dut (
        .clk             (clk),
        .rst_n           (rst_n),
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
        .mm2s_ioc_irq_en (mm2s_ioc_irq_en),
        .mm2s_err_irq_en (mm2s_err_irq_en),
        .mm2s_sa         (mm2s_sa),
        .mm2s_hsize      (mm2s_hsize),
        .mm2s_vsize      (mm2s_vsize),
        .mm2s_stride     (mm2s_stride),
        .mm2s_halted     (mm2s_halted),
        .mm2s_idle       (mm2s_idle),
        .mm2s_ioc_set    (mm2s_ioc_set),
        .mm2s_decerr_set (mm2s_decerr_set),
        .mm2s_slverr_set (mm2s_slverr_set),
        .mm2s_irq_out    (mm2s_irq_out),
        .s2mm_run        (s2mm_run),
        .s2mm_reset      (s2mm_reset),
        .s2mm_ioc_irq_en (s2mm_ioc_irq_en),
        .s2mm_err_irq_en (s2mm_err_irq_en),
        .s2mm_da         (s2mm_da),
        .s2mm_hsize      (s2mm_hsize),
        .s2mm_vsize      (s2mm_vsize),
        .s2mm_stride     (s2mm_stride),
        .s2mm_halted     (s2mm_halted),
        .s2mm_idle       (s2mm_idle),
        .s2mm_ioc_set    (s2mm_ioc_set),
        .s2mm_decerr_set (s2mm_decerr_set),
        .s2mm_slverr_set (s2mm_slverr_set),
        .s2mm_lenerr_set (s2mm_lenerr_set),
        .s2mm_irq_out    (s2mm_irq_out)
    );

    //----------------------------------------------------------------------
    // Clock Generation
    //----------------------------------------------------------------------
    always #(CLK_PERIOD/2) clk = ~clk;

    //----------------------------------------------------------------------
    // Tasks for AXI4-Lite Transactions
    //----------------------------------------------------------------------
    
    // Task thực hiện chu kỳ Ghi (Write) vào thanh ghi
    task axi_write(input [31:0] addr, input [31:0] data, input [3:0] strb);
    begin
        @ (posedge clk);
        s_axi_awaddr  = addr;
        s_axi_awvalid = 1'b1;
        s_axi_wdata   = data;
        s_axi_wstrb   = strb;
        s_axi_wvalid  = 1'b1;
        s_axi_bready  = 1'b1;

        // Đợi phản hồi sẵn sàng từ module (awready và wready)
        fork
            begin
                while (!s_axi_awready) @(posedge clk);
                s_axi_awvalid = 1'b0;
            end
            begin
                while (!s_axi_wready) @(posedge clk);
                s_axi_wvalid = 1'b0;
            end
        join

        // Chờ kênh phản hồi Write Response hoàn thành
        while (!s_axi_bvalid) @(posedge clk);
        s_axi_bready = 1'b0;
        @ (posedge clk);
        $display("[AXI WRITE] Addr: 0x%h, Data: 0x%h", addr, data);
    end
    endtask

    // Task thực hiện chu kỳ Đọc (Read) từ thanh ghi
    task axi_read(input [31:0] addr, output [31:0] data);
    begin
        @ (posedge clk);
        s_axi_araddr  = addr;
        s_axi_arvalid = 1'b1;
        s_axi_rready  = 1'b1;

        while (!s_axi_arready) @(posedge clk);
        s_axi_arvalid = 1'b0;

        while (!s_axi_rvalid) @(posedge clk);
        data = s_axi_rdata;
        s_axi_rready  = 1'b0;
        @ (posedge clk);
        $display("[AXI READ]  Addr: 0x%h, Data: 0x%h", addr, data);
    end
    endtask

    //----------------------------------------------------------------------
    // Main Stimulus Initial Block
    //----------------------------------------------------------------------
    reg [31:0] read_data;

    initial begin
        // Khởi tạo trạng thái ban đầu của hệ thống
        clk             = 1'b0;
        rst_n           = 1'b0;
        s_axi_awaddr    = 32'h0;
        s_axi_awvalid   = 1'b0;
        s_axi_wdata     = 32'h0;
        s_axi_wstrb     = 4'h0;
        s_axi_wvalid    = 1'b0;
        s_axi_bready    = 1'b0;
        s_axi_araddr    = 32'h0;
        s_axi_arvalid   = 1'b0;
        s_axi_rready    = 1'b0;

        mm2s_halted     = 1'b1;
        mm2s_idle       = 1'b1;
        mm2s_ioc_set    = 1'b0;
        mm2s_decerr_set = 1'b0;
        mm2s_slverr_set = 1'b0;

        s2mm_halted     = 1'b1;
        s2mm_idle       = 1'b1;
        s2mm_ioc_set    = 1'b0;
        s2mm_decerr_set = 1'b0;
        s2mm_slverr_set = 1'b0;
        s2mm_lenerr_set = 1'b0;

        // Giải phóng mạch Reset sau 5 chu kỳ xung nhịp
        repeat (5) @(posedge clk);
        rst_n = 1'b1;
        $display("--- System Reset Released ---");

        //------------------------------------------------------------------
        // TESTCASE 1: Ghi và Đọc các thanh ghi cấu hình MM2S (MM2S Config)
        //------------------------------------------------------------------
        $display("\n=== Testcase 1: Config MM2S Channels ===");
        axi_write(32'h08, 32'hA000_1000, 4'hF); // MM2S_SA (Source Address)
        axi_write(32'h0C, 32'h0000_0780, 4'hF); // MM2S_HSIZE (1920 bytes)
        axi_write(32'h10, 32'h0000_0438, 4'hF); // MM2S_VSIZE (1080 lines)
        axi_write(32'h14, 32'h0000_2000, 4'hF); // MM2S_STRIDE (8192 stride)

        // Kiểm tra xem dữ liệu đọc ra có khớp hay không
        axi_read(32'h08, read_data);
        if (read_data !== 32'hA000_1000) $error("Mismatch MM2S_SA!");
        axi_read(32'h0C, read_data);
        if (read_data[15:0] !== 16'h0000_0780) $error("Mismatch MM2S_HSIZE!");

        //------------------------------------------------------------------
        // TESTCASE 2: Kích hoạt Kênh MM2S & Giả lập Ngắt Frame Complete (IOC)
        //------------------------------------------------------------------
        $display("\n=== Testcase 2: Start MM2S and Trigger IOC Interrupt ===");
        // Cấu hình điều khiển: Ghi bit Run/Stop (bit 0 = 1) và bật IOC_IrqEn (bit 12 = 1) -> Ghi vào 0x00
        // Sử dụng byte strobe để cập nhật chính xác byte 0 và byte 1
        axi_write(32'h00, 32'h0000_1001, 4'h3); 
        
        #20;
        mm2s_idle   = 1'b0;
        mm2s_halted = 1'b0;

        // Giả lập xung báo kết thúc truyền 1 Frame từ phần cứng (Engine)
        @ (posedge clk);
        mm2s_ioc_set = 1'b1;
        @ (posedge clk);
        mm2s_ioc_set = 1'b0;

        // Kiểm tra đường tín hiệu ngắt đầu ra tổng irq_out của MM2S lên mức cao
        #10;
        if (mm2s_irq_out == 1'b1) 
            $display("[SUCCESS] MM2S Interrupt Triggered Perfectly.");
        else 
            $error("[FAIL] MM2S Interrupt Failed to Trigger.");

        // Đọc thanh ghi trạng thái MM2S_DMASR (0x04) xem bit IOC_irq (bit 12) có lên 1 không
        axi_read(32'h04, read_data);

        //------------------------------------------------------------------
        // TESTCASE 3: Kiểm tra tính năng W1C (Write 1 to Clear) cờ ngắt
        //------------------------------------------------------------------
        $display("\n=== Testcase 3: Clear Interrupt using W1C ===");
        // Ghi giá trị 1 vào bit 12 tại địa chỉ 0x04 để clear cờ ngắt IOC
        axi_write(32'h04, 32'h0000_1000, 4'h2); // wstrb[1] tương ứng byte 1 [15:8]

        #10;
        if (mm2s_irq_out == 1'b0) 
            $display("[SUCCESS] MM2S Interrupt Cleared using W1C.");
        else 
            $error("[FAIL] W1C failed to clear MM2S Interrupt.");

        //------------------------------------------------------------------
        // TESTCASE 4: Cấu hình và giả lập báo lỗi cho kênh S2MM
        //------------------------------------------------------------------
        $display("\n=== Testcase 4: Config S2MM Channels & Simulate Error ===");
        axi_write(32'h38, 32'hB000_2000, 4'hF); // S2MM_DA (Destination Address)
        
        // Bật S2MM_run (bit 0) và S2MM_err_irqen (bit 14) -> Ghi vào 0x30
        axi_write(32'h30, 32'h0000_4001, 4'h3);

        #20;
        s2mm_idle   = 1'b0;
        s2mm_halted = 1'b0;

        // Giả lập lỗi Decode Error phát ra từ lõi S2MM Engine
        @ (posedge clk);
        s2mm_decerr_set = 1'b1;
        @ (posedge clk);
        s2mm_decerr_set = 1'b0;

        #10;
        if (s2mm_irq_out == 1'b1) 
            $display("[SUCCESS] S2MM Error Interrupt Asserted.");
        else 
            $error("[FAIL] S2MM Error Interrupt Failed.");

        // Đọc thanh ghi S2MM_DMASR (0x34) để kiểm tra trạng thái lỗi tổng hợp
        axi_read(32'h34, read_data);

        // Xóa cờ lỗi bằng W1C (Ghi 1 vào bit 14 decerr để xóa)
        axi_write(32'h34, 32'h0000_4000, 4'h2);
        
        #10;
        if (s2mm_irq_out == 1'b0)
            $display("[SUCCESS] S2MM Error Interrupt Cleared.");

        //------------------------------------------------------------------
        // Kết thúc Mô phỏng
        //------------------------------------------------------------------
        #100;
        $display("\n=== Simulation Finished Successfully ===");
        $finish;
    end

endmodule
