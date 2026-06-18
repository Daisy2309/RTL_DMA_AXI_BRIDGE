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
    parameter CLK_PERIOD = 10;     // 100 MHz cho AXI Bus
    parameter CLK_DMA_PERIOD = 7;  // ~142 MHz cho DMA Engine (để test CDC)

    reg                    clk;
    reg                    clk_dma;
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
        .clk_dma         (clk_dma),  // Đã thêm clock DMA cho CDC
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
    always #(CLK_DMA_PERIOD/2) clk_dma = ~clk_dma;

    //----------------------------------------------------------------------
    // Tasks for AXI4-Lite Transactions
    //----------------------------------------------------------------------
    
    // Task Write - Đã bổ sung trả về mã bresp_out
    task axi_write(input [31:0] addr, input [31:0] data, input [3:0] strb, output [1:0] bresp_out);
        integer aw_to, w_to, b_to;
    begin
        @ (posedge clk);
        s_axi_awaddr  = addr;
        s_axi_awvalid = 1'b1;
        s_axi_wdata   = data;
        s_axi_wstrb   = strb;
        s_axi_wvalid  = 1'b1;
        s_axi_bready  = 1'b1;

        fork
            begin
                aw_to = 0;
                while (!s_axi_awready) begin
                    @(posedge clk);
                    aw_to = aw_to + 1;
                    if (aw_to > 1000)
                        $fatal(1, "[%0t] TIMEOUT: s_axi_awready stuck in axi_write", $time);
                end
                s_axi_awvalid = 1'b0;
            end
            begin
                w_to = 0;
                while (!s_axi_wready) begin
                    @(posedge clk);
                    w_to = w_to + 1;
                    if (w_to > 1000)
                        $fatal(1, "[%0t] TIMEOUT: s_axi_wready stuck in axi_write", $time);
                end
                s_axi_wvalid = 1'b0;
            end
        join

        b_to = 0;
        while (!s_axi_bvalid) begin
            @(posedge clk);
            b_to = b_to + 1;
            if (b_to > 1000)
                $fatal(1, "[%0t] TIMEOUT: s_axi_bvalid stuck in axi_write", $time);
        end
        bresp_out = s_axi_bresp;
        s_axi_bready = 1'b0;
        @ (posedge clk);

        if (bresp_out == 2'b00)
            $display("[%0t] [AXI WRITE OKAY] Addr: 0x%h, Data: 0x%h", $time, addr, data);
        else
            $display("[%0t] [AXI WRITE ERROR] Addr: 0x%h, Data: 0x%h, BRESP: 2'b%b", $time, addr, data, bresp_out);
    end
    endtask

    // Task Read - Giữ nguyên
    task axi_read(input [31:0] addr, output [31:0] data);
        integer ar_to, r_to;
    begin
        @ (posedge clk);
        s_axi_araddr  = addr;
        s_axi_arvalid = 1'b1;
        s_axi_rready  = 1'b1;

        ar_to = 0;
        while (!s_axi_arready) begin
            @(posedge clk);
            ar_to = ar_to + 1;
            if (ar_to > 1000)
                $fatal(1, "[%0t] TIMEOUT: s_axi_arready stuck in axi_read", $time);
        end
        s_axi_arvalid = 1'b0;

        r_to = 0;
        while (!s_axi_rvalid) begin
            @(posedge clk);
            r_to = r_to + 1;
            if (r_to > 1000)
                $fatal(1, "[%0t] TIMEOUT: s_axi_rvalid stuck in axi_read", $time);
        end
        data = s_axi_rdata;
        s_axi_rready  = 1'b0;
        @ (posedge clk);
        $display("[%0t] [AXI READ]  Addr: 0x%h, Data: 0x%h", $time, addr, data);
    end
    endtask

    //----------------------------------------------------------------------
    // Main Stimulus Initial Block
    //----------------------------------------------------------------------
    reg [31:0] read_data;
    reg [1:0]  bresp;

    initial begin
        // Khởi tạo trạng thái
        clk             = 1'b0;
        clk_dma         = 1'b0;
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

        // Reset system
        repeat (5) @(posedge clk);
        rst_n = 1'b1;
        $display("\n--- System Reset Released ---");

        //------------------------------------------------------------------
        // TESTCASE 1: Cấu hình kênh MM2S
        //------------------------------------------------------------------
        $display("\n=== Testcase 1: Config MM2S Channels ===");
        axi_write(32'h08, 32'hA000_1000, 4'hF, bresp); 
        axi_write(32'h0C, 32'h0000_0780, 4'hF, bresp); 
        axi_write(32'h10, 32'h0000_0438, 4'hF, bresp); 
        axi_write(32'h14, 32'h0000_2000, 4'hF, bresp); 

        axi_read(32'h08, read_data);
        if (read_data !== 32'hA000_1000)
            $fatal(1, "[%0t] Mismatch MM2S_SA! got=0x%h", $time, read_data);
        axi_read(32'h0C, read_data);
        if (read_data[15:0] !== 16'h0000_0780)
            $fatal(1, "[%0t] Mismatch MM2S_HSIZE! got=0x%h", $time, read_data[15:0]);

        //------------------------------------------------------------------
        // TESTCASE 2: Kích hoạt MM2S & Ngắt IOC (Có độ trễ CDC)
        //------------------------------------------------------------------
        $display("\n=== Testcase 2: Start MM2S and Trigger IOC Interrupt ===");
        axi_write(32'h00, 32'h0000_1001, 4'h3, bresp); 
        
        #20;
        mm2s_idle   = 1'b0;
        mm2s_halted = 1'b0;

        // Kích xung trên miền clk_dma
        @ (posedge clk_dma);
        mm2s_ioc_set = 1'b1;
        @ (posedge clk_dma);
        mm2s_ioc_set = 1'b0;

        // Chờ CDC đồng bộ hóa qua miền clk
        repeat (5) @(posedge clk);
        
        if (mm2s_irq_out !== 1'b1)
            $fatal(1, "[%0t] [FAIL] MM2S Interrupt not triggered after CDC wait.", $time);
        $display("[%0t] [SUCCESS] MM2S Interrupt Triggered.", $time);

        axi_read(32'h04, read_data);

        //------------------------------------------------------------------
        // TESTCASE 3: Xóa ngắt (W1C)
        //------------------------------------------------------------------
        $display("\n=== Testcase 3: Clear Interrupt using W1C ===");
        axi_write(32'h04, 32'h0000_1000, 4'h2, bresp); 

        #10;
        if (mm2s_irq_out !== 1'b0)
            $fatal(1, "[%0t] [FAIL] W1C failed to clear MM2S Interrupt.", $time);
        $display("[%0t] [SUCCESS] MM2S Interrupt Cleared using W1C.", $time);

        //------------------------------------------------------------------
        // TESTCASE 4: Cấu hình S2MM & Giả lập lỗi
        //------------------------------------------------------------------
        $display("\n=== Testcase 4: Config S2MM Channels & Simulate Error ===");
        axi_write(32'h38, 32'hB000_2000, 4'hF, bresp); 
        axi_write(32'h30, 32'h0000_4001, 4'h3, bresp);

        #20;
        s2mm_idle   = 1'b0;
        s2mm_halted = 1'b0;

        @ (posedge clk_dma);
        s2mm_decerr_set = 1'b1;
        @ (posedge clk_dma);
        s2mm_decerr_set = 1'b0;

        repeat (5) @(posedge clk);
        
        if (s2mm_irq_out !== 1'b1)
            $fatal(1, "[%0t] [FAIL] S2MM DECERR Interrupt not asserted.", $time);
        $display("[%0t] [SUCCESS] S2MM Error Interrupt Asserted.", $time);

        axi_read(32'h34, read_data);
        axi_write(32'h34, 32'h0000_4000, 4'h2, bresp);

        #10;
        if (s2mm_irq_out !== 1'b0)
            $fatal(1, "[%0t] [FAIL] S2MM DECERR Interrupt not cleared.", $time);
        $display("[%0t] [SUCCESS] S2MM Error Interrupt Cleared.", $time);

        // Test lenerr path: CDC -> sticky bit -> IRQ -> W1C
        @ (posedge clk_dma);
        s2mm_lenerr_set = 1'b1;
        @ (posedge clk_dma);
        s2mm_lenerr_set = 1'b0;
        repeat (5) @(posedge clk);
        if (s2mm_irq_out !== 1'b1)
            $fatal(1, "[%0t] [FAIL] S2MM LENERR Interrupt not asserted.", $time);
        $display("[%0t] [SUCCESS] S2MM LENERR Interrupt Asserted.", $time);
        // Clear lenerr via W1C: bit[16] of S2MM_DMASR, strb byte2 (4'h4)
        axi_write(32'h34, 32'h0001_0000, 4'h4, bresp);
        repeat(2) @(posedge clk);
        if (s2mm_irq_out !== 1'b0)
            $fatal(1, "[%0t] [FAIL] S2MM LENERR Interrupt not cleared.", $time);
        $display("[%0t] [SUCCESS] S2MM LENERR Interrupt Cleared.", $time);

        //------------------------------------------------------------------
        // TESTCASE 5: Kiểm tra Bảo mật cấu hình (Hardware Security Lock)
        //------------------------------------------------------------------
        $display("\n=== Testcase 5: Hardware Security Lock Test ===");
        // Ghi vào cấu hình MM2S khi engine đang chạy (halted == 0)
        axi_write(32'h08, 32'hDEAD_BEEF, 4'hF, bresp);

        if (bresp !== 2'b10)
            $fatal(1, "[%0t] [FAIL] Hardware Lock Failed. BRESP=2'b%b (expected 10)", $time, bresp);
        $display("[%0t] [SUCCESS] Hardware Lock Working! SLVERR returned.", $time);

        // Đọc lại để chắc chắn dữ liệu không bị ghi đè
        axi_read(32'h08, read_data);
        if (read_data !== 32'hA000_1000)
            $fatal(1, "[%0t] [FAIL] Data corruption! got=0x%h expected=0xA0001000", $time, read_data);
        $display("[%0t] [SUCCESS] Register data is secure, not overwritten.", $time);

        //------------------------------------------------------------------
        // Kết thúc
        //------------------------------------------------------------------
        #100;
        $display("\n=== Simulation Finished Successfully ===\n");
        $finish;
    end

endmodule
