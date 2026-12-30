`timescale 1ns / 1ps
//==============================================================================
// Testbench DEMO: tb_mm2s_demo
// DUT           : mm2s_engine (Memory-to-Stream DMA engine)
//
// MUC DICH: sinh waveform DON GIAN, sach, de chup hinh dua vao bao cao.
//   - Truyen DUNG 1 dong nho: HSIZE=16 byte (4 beat), VSIZE=1.
//   - AXI READ slave LUON san sang, du lieu tang dan 0,1,2,3 (khong loi).
//   - AXI-Stream SINK LUON san sang (tready=1) -> stream ra lien mach.
//   => Chi 1 burst AR + 4 beat R + 4 beat stream + TLAST. Rat gon tren wave.
//
// Tin hieu chinh nen keo len wave:
//   m_axi_araddr/arlen/arvalid/arready, m_axi_rdata/rvalid/rlast/rready,
//   m_axis_tdata/tvalid/tlast/tready, stat_ioc, stat_idle.
//==============================================================================

module tb_mm2s_demo;

    // -------------------------------------------------------------------------
    // Parameters
    // -------------------------------------------------------------------------
    parameter ADDR_WIDTH      = 32;
    parameter DATA_WIDTH      = 32;
    parameter MAX_BURST       = 256;
    parameter FIFO_DEPTH      = 512;
    parameter FIFO_ADDR_WIDTH = 9;
    localparam CLK_HALF       = 5;   // 10 ns / 100 MHz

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

    // AXI4 read master (DUT drive AR + RREADY, TB slave drive R)
    wire [ADDR_WIDTH-1:0] m_axi_araddr;
    wire [7:0]            m_axi_arlen;
    wire [2:0]            m_axi_arsize;
    wire [1:0]            m_axi_arburst;
    wire                  m_axi_arvalid;
    wire                  m_axi_arready;
    reg  [DATA_WIDTH-1:0] m_axi_rdata;
    wire [1:0]            m_axi_rresp;
    reg                   m_axi_rlast;
    reg                   m_axi_rvalid;
    wire                  m_axi_rready;

    // AXI-Stream master output (DUT drive, TB sink tieu thu)
    wire [DATA_WIDTH-1:0] m_axis_tdata;
    wire                  m_axis_tvalid;
    wire                  m_axis_tlast;
    reg                   m_axis_tready;

    assign m_axi_rresp = 2'b00; // slave luon tra OKAY (khong inject loi)

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------
    mm2s_engine #(
        .ADDR_WIDTH      (ADDR_WIDTH),
        .DATA_WIDTH      (DATA_WIDTH),
        .MAX_BURST       (MAX_BURST),
        .FIFO_DEPTH      (FIFO_DEPTH),
        .FIFO_ADDR_WIDTH (FIFO_ADDR_WIDTH)
    ) DUT (
        .clk           (clk),
        .rst_n         (rst_n),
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
        .m_axi_araddr  (m_axi_araddr),
        .m_axi_arlen   (m_axi_arlen),
        .m_axi_arsize  (m_axi_arsize),
        .m_axi_arburst (m_axi_arburst),
        .m_axi_arvalid (m_axi_arvalid),
        .m_axi_arready (m_axi_arready),
        .m_axi_rdata   (m_axi_rdata),
        .m_axi_rresp   (m_axi_rresp),
        .m_axi_rlast   (m_axi_rlast),
        .m_axi_rvalid  (m_axi_rvalid),
        .m_axi_rready  (m_axi_rready),
        .m_axis_tdata  (m_axis_tdata),
        .m_axis_tvalid (m_axis_tvalid),
        .m_axis_tlast  (m_axis_tlast),
        .m_axis_tready (m_axis_tready)
    );

    // -------------------------------------------------------------------------
    // Clock
    // -------------------------------------------------------------------------
    always #CLK_HALF clk = ~clk;

    // -------------------------------------------------------------------------
    // AXI4 READ slave DON GIAN
    //   - arready = ~r_active (chap nhan 1 burst/luot)
    //   - phuc vu (arlen+1) beat, du lieu = rd_counter tang dan (0,1,2,...)
    //   - LUON san sang, khong back-pressure, khong loi -> R lien mach
    // -------------------------------------------------------------------------
    reg        r_active;
    reg [7:0]  beats_left;
    reg [31:0] rd_counter;

    assign m_axi_arready = ~r_active;

    always @(posedge clk) begin
        if (!rst_n) begin
            r_active     <= 1'b0;
            beats_left   <= 8'd0;
            m_axi_rvalid <= 1'b0;
            m_axi_rlast  <= 1'b0;
            m_axi_rdata  <= {DATA_WIDTH{1'b0}};
            rd_counter   <= 32'd0;
        end else begin
            if (!r_active && m_axi_arvalid) begin
                r_active   <= 1'b1;
                beats_left <= m_axi_arlen;
            end

            if (r_active) begin
                if (!m_axi_rvalid) begin
                    m_axi_rvalid <= 1'b1;
                    m_axi_rdata  <= rd_counter;
                    m_axi_rlast  <= (beats_left == 8'd0);
                end else if (m_axi_rready) begin
                    rd_counter <= rd_counter + 32'd1;
                    if (beats_left == 8'd0) begin
                        r_active     <= 1'b0;
                        m_axi_rvalid <= 1'b0;
                        m_axi_rlast  <= 1'b0;
                    end else begin
                        beats_left   <= beats_left - 8'd1;
                        m_axi_rdata  <= rd_counter + 32'd1;
                        m_axi_rlast  <= (beats_left == 8'd1);
                    end
                end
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
        clk           = 1'b0;
        rst_n         = 1'b0;
        run           = 1'b0;
        sw_reset      = 1'b0;
        cfg_circular  = 1'b0;
        cfg_sa        = 32'h0;
        cfg_hsize     = 16'd0;
        cfg_vsize     = 16'd0;
        cfg_stride    = 16'd0;
        m_axis_tready = 1'b1;   // SINK luon san sang -> stream lien mach

        repeat (5) @(posedge clk);
        rst_n = 1'b1;
        repeat (3) @(posedge clk);
        $display("[%0t] --- Reset xong ---", $time);

        // Cau hinh: 1 dong 16 byte = 4 beat, 1 dong
        cfg_sa     = 32'h1000_0000;
        cfg_hsize  = 16'd16;
        cfg_vsize  = 16'd1;
        cfg_stride = 16'd16;

        // LUU Y: drive 'run' tren @(negedge clk) de khong lo canh len
        @(negedge clk);
        run = 1'b1;
        $display("[%0t] --- run=1: engine bat dau doc & phat stream ---", $time);

        wait_ioc(2000);
        $display("[%0t] --- MM2S: frame hoan tat (stat_ioc) ---", $time);

        @(negedge clk);
        run = 1'b0;
        repeat (10) @(posedge clk);
        $display("[%0t] --- DEMO MM2S hoan tat ---", $time);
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
