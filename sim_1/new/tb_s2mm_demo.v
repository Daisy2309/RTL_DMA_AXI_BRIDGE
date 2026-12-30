`timescale 1ns / 1ps
//==============================================================================
// Testbench DEMO: tb_s2mm_demo
// DUT           : s2mm_engine (Stream-to-Memory DMA engine)
//
// MUC DICH: sinh waveform DON GIAN, sach, de chup hinh dua vao bao cao.
//   - Nhan DUNG 1 dong nho: HSIZE=16 byte (4 beat), VSIZE=1.
//   - AXI-Stream SOURCE bom 4 beat (0xA0..0xA3), TLAST o beat cuoi.
//   - AXI WRITE slave LUON san sang (awready/wready), tra B ngay -> W lien mach.
//   => Chi 1 burst AW + 4 beat W + WLAST + 1 B. Rat gon tren wave.
//
// Tin hieu chinh nen keo len wave:
//   s_axis_tdata/tvalid/tlast/tready,
//   m_axi_awaddr/awlen/awvalid/awready, m_axi_wdata/wvalid/wlast/wready,
//   m_axi_bvalid/bready, stat_ioc, stat_idle.
//==============================================================================

module tb_s2mm_demo;

    // -------------------------------------------------------------------------
    // Parameters
    // -------------------------------------------------------------------------
    parameter ADDR_WIDTH      = 32;
    parameter DATA_WIDTH      = 32;
    parameter MAX_BURST       = 256;
    parameter FIFO_DEPTH      = 512;
    parameter FIFO_ADDR_WIDTH = 9;
    localparam CLK_HALF       = 5;   // 10 ns / 100 MHz
    localparam TX_BEATS       = 4;   // so beat stream bom vao (= 16 byte)

    // -------------------------------------------------------------------------
    // Signals
    // -------------------------------------------------------------------------
    reg  clk;
    reg  rst_n;
    reg  run;
    reg  sw_reset;
    reg  cfg_circular;
    reg  [ADDR_WIDTH-1:0] cfg_sa;
    reg  [15:0]           cfg_hsize;
    reg  [15:0]           cfg_vsize;
    reg  [15:0]           cfg_stride;

    wire stat_halted;
    wire stat_idle;
    wire stat_ioc;
    wire stat_decerr;
    wire stat_slverr;
    wire stat_lenerr;

    // AXI4 write master (DUT drive AW/W, TB slave drive AWREADY/WREADY/B)
    wire [ADDR_WIDTH-1:0]   m_axi_awaddr;
    wire [7:0]              m_axi_awlen;
    wire [2:0]              m_axi_awsize;
    wire [1:0]              m_axi_awburst;
    wire                    m_axi_awvalid;
    reg                     m_axi_awready;
    wire [DATA_WIDTH-1:0]   m_axi_wdata;
    wire [DATA_WIDTH/8-1:0] m_axi_wstrb;
    wire                    m_axi_wlast;
    wire                    m_axi_wvalid;
    reg                     m_axi_wready;
    wire [1:0]              m_axi_bresp;
    reg                     m_axi_bvalid;
    wire                    m_axi_bready;

    // AXI-Stream slave input (TB source drive)
    reg  [DATA_WIDTH-1:0]   s_axis_tdata;
    reg                     s_axis_tvalid;
    reg                     s_axis_tlast;
    wire                    s_axis_tready;

    assign m_axi_bresp = 2'b00; // slave luon tra OKAY (khong inject loi)

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------
    s2mm_engine #(
        .ADDR_WIDTH      (ADDR_WIDTH),
        .DATA_WIDTH      (DATA_WIDTH),
        .MAX_BURST       (MAX_BURST),
        .FIFO_DEPTH      (FIFO_DEPTH),
        .FIFO_ADDR_WIDTH (FIFO_ADDR_WIDTH)
    ) DUT (
        .clk           (clk),
        .rst_n         (rst_n),
        .clr_ioc       (1'b0),
        .run           (run),
        .sw_reset      (sw_reset),
        .cfg_circular  (cfg_circular),
        .cfg_sa        (cfg_sa),
        .cfg_hsize     (cfg_hsize),
        .cfg_vsize     (cfg_vsize),
        .cfg_stride    (cfg_stride),
        .stat_halted   (stat_halted),
        .stat_idle     (stat_idle),
        .stat_ioc      (stat_ioc),
        .stat_decerr   (stat_decerr),
        .stat_slverr   (stat_slverr),
        .stat_lenerr   (stat_lenerr),
        .m_axi_awaddr  (m_axi_awaddr),
        .m_axi_awlen   (m_axi_awlen),
        .m_axi_awsize  (m_axi_awsize),
        .m_axi_awburst (m_axi_awburst),
        .m_axi_awvalid (m_axi_awvalid),
        .m_axi_awready (m_axi_awready),
        .m_axi_wdata   (m_axi_wdata),
        .m_axi_wstrb   (m_axi_wstrb),
        .m_axi_wlast   (m_axi_wlast),
        .m_axi_wvalid  (m_axi_wvalid),
        .m_axi_wready  (m_axi_wready),
        .m_axi_bresp   (m_axi_bresp),
        .m_axi_bvalid  (m_axi_bvalid),
        .m_axi_bready  (m_axi_bready),
        .s_axis_tdata  (s_axis_tdata),
        .s_axis_tvalid (s_axis_tvalid),
        .s_axis_tlast  (s_axis_tlast),
        .s_axis_tready (s_axis_tready)
    );

    // -------------------------------------------------------------------------
    // Clock
    // -------------------------------------------------------------------------
    always #CLK_HALF clk = ~clk;

    // -------------------------------------------------------------------------
    // AXI-Stream SOURCE DON GIAN
    //   - Khi stream_go=1: bom TX_BEATS beat (0xA0,0xA1,...), TLAST o beat cuoi.
    //   - Chi bom 1 lan (co 'sent' chan lap lai).
    // -------------------------------------------------------------------------
    reg [3:0] tx_idx;
    reg       tx_active;
    reg       sent;
    reg       stream_go;

    always @(posedge clk) begin
        if (!rst_n) begin
            s_axis_tvalid <= 1'b0;
            s_axis_tdata  <= {DATA_WIDTH{1'b0}};
            s_axis_tlast  <= 1'b0;
            tx_idx        <= 4'd0;
            tx_active     <= 1'b0;
            sent          <= 1'b0;
        end else begin
            if (stream_go && !tx_active && !sent) begin
                tx_active     <= 1'b1;
                sent          <= 1'b1;
                tx_idx        <= 4'd0;
                s_axis_tvalid <= 1'b1;
                s_axis_tdata  <= 32'h0000_00A0;
                s_axis_tlast  <= (TX_BEATS == 1);
            end else if (tx_active && s_axis_tvalid && s_axis_tready) begin
                if (tx_idx == TX_BEATS - 1) begin
                    s_axis_tvalid <= 1'b0;
                    s_axis_tlast  <= 1'b0;
                    tx_active     <= 1'b0;
                end else begin
                    tx_idx        <= tx_idx + 4'd1;
                    s_axis_tdata  <= 32'h0000_00A0 + tx_idx + 4'd1;
                    s_axis_tlast  <= (tx_idx == TX_BEATS - 2);
                end
            end
        end
    end

    // -------------------------------------------------------------------------
    // AXI4 WRITE slave DON GIAN
    //   - Chap nhan AW ngay, nhan (awlen+1) beat W, tra B khi WLAST.
    //   - Khong nhan AW moi cho den khi B duoc ack (khong chong lan burst).
    // -------------------------------------------------------------------------
    reg [7:0] w_rem;
    reg       w_active;

    always @(posedge clk) begin
        if (!rst_n) begin
            m_axi_awready <= 1'b1;
            m_axi_wready  <= 1'b0;
            m_axi_bvalid  <= 1'b0;
            w_active      <= 1'b0;
            w_rem         <= 8'd0;
        end else begin
            // AW handshake
            if (m_axi_awready && m_axi_awvalid) begin
                m_axi_awready <= 1'b0;
                m_axi_wready  <= 1'b1;
                w_active      <= 1'b1;
                w_rem         <= m_axi_awlen;
            end

            // W beat handshake
            if (w_active && m_axi_wready && m_axi_wvalid) begin
                if (m_axi_wlast) begin
                    w_active     <= 1'b0;
                    m_axi_wready <= 1'b0;
                    m_axi_bvalid <= 1'b1;
                end else begin
                    w_rem <= w_rem - 8'd1;
                end
            end

            // B handshake (bready do DUT drive)
            if (m_axi_bvalid && m_axi_bready) begin
                m_axi_bvalid  <= 1'b0;
                m_axi_awready <= 1'b1;
            end
        end
    end

    // -------------------------------------------------------------------------
    // Cho stat_ioc (co gioi han chu ky, $fatal neu timeout)
    // -------------------------------------------------------------------------
    task wait_ioc;
        input integer max_cycles;
        integer k;
        begin
            for (k = 0; k < max_cycles; k = k + 1) begin
                if (stat_ioc) disable wait_ioc;
                @(posedge clk);
            end
            $fatal(1, "[%0t] TIMEOUT: stat_ioc khong nhan duoc trong %0d cycles",
                   $time, max_cycles);
        end
    endtask

    // -------------------------------------------------------------------------
    // Stimulus
    // -------------------------------------------------------------------------
    initial begin
        clk          = 1'b0;
        rst_n        = 1'b0;
        run          = 1'b0;
        sw_reset     = 1'b0;
        cfg_circular = 1'b0;
        cfg_sa       = 32'h0;
        cfg_hsize    = 16'd0;
        cfg_vsize    = 16'd0;
        cfg_stride   = 16'd0;
        stream_go    = 1'b0;

        repeat (5) @(posedge clk);
        rst_n = 1'b1;
        repeat (3) @(posedge clk);
        $display("[%0t] --- Reset xong ---", $time);

        // Cau hinh: 1 dong 16 byte = 4 beat, 1 dong
        cfg_sa     = 32'h2000_0000;
        cfg_hsize  = 16'd16;
        cfg_vsize  = 16'd1;
        cfg_stride = 16'd16;

        // Drive 'run' tren negedge de khong lo canh len
        @(negedge clk);
        run = 1'b1;
        $display("[%0t] --- run=1: engine cho du lieu stream ---", $time);

        repeat (3) @(posedge clk);
        @(negedge clk);
        stream_go = 1'b1;   // bat dau bom 4 beat stream
        $display("[%0t] --- Bat dau bom AXI-Stream (4 beat) ---", $time);

        wait_ioc(3000);
        $display("[%0t] --- S2MM: frame ghi xong (stat_ioc) ---", $time);

        @(negedge clk);
        run = 1'b0;
        repeat (10) @(posedge clk);
        $display("[%0t] --- DEMO S2MM hoan tat ---", $time);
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
