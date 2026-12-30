`timescale 1ns / 1ps
//==============================================================================
// Testbench: tb_s2mm_engine
// DUT      : s2mm_engine (Stream-to-Memory DMA engine)
//
// Test Cases
//   TC1a - Truyen frame 2D, wready=1 hang ky (stat_ioc, nhanh/xac dinh)
//   TC1b - Truyen frame 2D, wready=$random   (stat_ioc, stress back-pressure)
//   TC2  - Early TLAST trong burst           (stat_lenerr)
//   TC3  - AXI DECERR response               (stat_decerr)
//   TC4  - Circular auto-restart             (stat_ioc x2)
//   TC5  - Software reset mid-transfer       (abort clean)
//==============================================================================

module tb_s2mm_engine;

    // -------------------------------------------------------------------------
    // Parameters
    // -------------------------------------------------------------------------
    parameter ADDR_WIDTH      = 32;
    parameter DATA_WIDTH      = 32;
    parameter MAX_BURST       = 256;
    parameter FIFO_DEPTH      = 512;
    parameter FIFO_ADDR_WIDTH = 9;
    parameter MAX_OUTSTANDING = 4;

    localparam BYTES_PER_BEAT = DATA_WIDTH / 8;
    localparam CLK_HALF       = 5;  // 10 ns / 100 MHz

    // -------------------------------------------------------------------------
    // Signals
    // -------------------------------------------------------------------------
    reg  clk;
    reg  rst_n;
    reg  clr_ioc;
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
    wire stat_lenerr;         // FIX: was missing from previous TB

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
    reg  [1:0]              m_axi_bresp;
    reg                     m_axi_bvalid;
    wire                    m_axi_bready;

    reg  [DATA_WIDTH-1:0] s_axis_tdata;
    reg                   s_axis_tvalid;
    reg                   s_axis_tlast;
    wire                  s_axis_tready;

    // TB-only control: makes the AXI slave return DECERR on every B response
    reg inject_decerr;
    // 0 = wready always-1 (functional/fast), 1 = $random (stress back-pressure)
    reg tb_wready_mode;

    // Loop variable at module scope (Verilog-2001: no mid-block declarations)
    integer j;

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------
    s2mm_engine #(
        .ADDR_WIDTH      (ADDR_WIDTH),
        .DATA_WIDTH      (DATA_WIDTH),
        .MAX_BURST       (MAX_BURST),
        .FIFO_DEPTH      (FIFO_DEPTH),
        .FIFO_ADDR_WIDTH (FIFO_ADDR_WIDTH),
        .MAX_OUTSTANDING (MAX_OUTSTANDING)
    ) DUT (
        .clk             (clk),
        .rst_n           (rst_n),
        .clr_ioc         (clr_ioc),
        .run             (run),
        .sw_reset        (sw_reset),
        .cfg_circular    (cfg_circular),
        .cfg_sa          (cfg_sa),
        .cfg_hsize       (cfg_hsize),
        .cfg_vsize       (cfg_vsize),
        .cfg_stride      (cfg_stride),
        .stat_halted     (stat_halted),
        .stat_idle       (stat_idle),
        .stat_ioc        (stat_ioc),
        .stat_decerr     (stat_decerr),
        .stat_slverr     (stat_slverr),
        .stat_lenerr     (stat_lenerr),  // FIX: connected
        .m_axi_awaddr    (m_axi_awaddr),
        .m_axi_awlen     (m_axi_awlen),
        .m_axi_awsize    (m_axi_awsize),
        .m_axi_awburst   (m_axi_awburst),
        .m_axi_awvalid   (m_axi_awvalid),
        .m_axi_awready   (m_axi_awready),
        .m_axi_wdata     (m_axi_wdata),
        .m_axi_wstrb     (m_axi_wstrb),
        .m_axi_wlast     (m_axi_wlast),
        .m_axi_wvalid    (m_axi_wvalid),
        .m_axi_wready    (m_axi_wready),
        .m_axi_bresp     (m_axi_bresp),
        .m_axi_bvalid    (m_axi_bvalid),
        .m_axi_bready    (m_axi_bready),
        .s_axis_tdata    (s_axis_tdata),
        .s_axis_tvalid   (s_axis_tvalid),
        .s_axis_tlast    (s_axis_tlast),
        .s_axis_tready   (s_axis_tready)
    );

    // -------------------------------------------------------------------------
    // Clock
    // -------------------------------------------------------------------------
    always #CLK_HALF clk = ~clk;

    // -------------------------------------------------------------------------
    // AXI4 Write Slave Model
    // -------------------------------------------------------------------------

    // AW channel: accept after a 3-cycle delay (realistic slave latency)
    reg [1:0] aw_delay;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            m_axi_awready <= 1'b0;
            aw_delay      <= 2'd0;
        end else begin
            if (m_axi_awvalid && !m_axi_awready) begin
                if (aw_delay == 2'd2) begin
                    m_axi_awready <= 1'b1;
                    aw_delay      <= 2'd0;
                end else
                    aw_delay <= aw_delay + 2'd1;
            end else begin
                m_axi_awready <= 1'b0;
                aw_delay      <= 2'd0;
            end
        end
    end

    // W channel: tb_wready_mode=0 → always-ready (TC1a), 1 → random (stress)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) m_axi_wready <= 1'b0;
        else        m_axi_wready <= tb_wready_mode ? ($random & 1) : 1'b1;
    end

    // B channel: delayed by 4 cycles after wlast; inject_decerr overrides bresp
    reg [7:0] pending_b;
    wire w_done  = m_axi_wvalid && m_axi_wready && m_axi_wlast;
    wire b_shake = m_axi_bvalid && m_axi_bready;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) pending_b <= 8'd0;
        else case ({w_done, b_shake})
            2'b10:   pending_b <= pending_b + 8'd1;
            2'b01:   pending_b <= pending_b - 8'd1;
            default: pending_b <= pending_b;
        endcase
    end

    reg [2:0] b_delay;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            m_axi_bvalid <= 1'b0;
            m_axi_bresp  <= 2'b00;
            b_delay      <= 3'd0;
        end else begin
            if (pending_b > 8'd0 && !m_axi_bvalid) begin
                if (b_delay == 3'd3) begin
                    m_axi_bvalid <= 1'b1;
                    // 2'b11 = DECERR, 2'b00 = OKAY
                    m_axi_bresp  <= inject_decerr ? 2'b11 : 2'b00;
                    b_delay      <= 3'd0;
                end else
                    b_delay <= b_delay + 3'd1;
            end else if (b_shake)
                m_axi_bvalid <= 1'b0;
        end
    end

    // -------------------------------------------------------------------------
    // Stream helper tasks
    // -------------------------------------------------------------------------

    // Send a complete frame (hsize bytes × vsize lines) with TLAST on last beat
    task send_frame;
        input [15:0] hsize;
        input [15:0] vsize;
        integer total_beats;
        integer k;
        begin
            total_beats = (hsize * vsize) / BYTES_PER_BEAT;
            $display("[%0t] [STREAM] Bat dau truyen frame %0dx%0d B (%0d beats).",
                     $time, hsize, vsize, total_beats);
            for (k = 0; k < total_beats; k = k + 1) begin
                s_axis_tvalid = 1'b1;
                s_axis_tdata  = k + 1;
                s_axis_tlast  = (k == total_beats - 1) ? 1'b1 : 1'b0;
                @(posedge clk);
                while (!s_axis_tready) @(posedge clk);
            end
            s_axis_tvalid = 1'b0;
            s_axis_tlast  = 1'b0;
            s_axis_tdata  = {DATA_WIDTH{1'b0}};
            $display("[%0t] [STREAM] Hoan thanh truyen frame.", $time);
        end
    endtask

    // Send n_beats with TLAST on the last one — simulates early frame termination
    task send_early_tlast;
        input integer n_beats;
        integer k;
        begin
            $display("[%0t] [STREAM] Co tinh truyen chi %0d beats (early TLAST).",
                     $time, n_beats);
            for (k = 0; k < n_beats; k = k + 1) begin
                s_axis_tvalid = 1'b1;
                s_axis_tdata  = 32'hDEAD_BEEF;
                s_axis_tlast  = (k == n_beats - 1) ? 1'b1 : 1'b0;
                @(posedge clk);
                while (!s_axis_tready) @(posedge clk);
            end
            s_axis_tvalid = 1'b0;
            s_axis_tlast  = 1'b0;
            s_axis_tdata  = {DATA_WIDTH{1'b0}};
        end
    endtask

    // -------------------------------------------------------------------------
    // Wait tasks — each has a cycle limit; $fatal if timed out.
    // Pattern from CLAUDE.md: for-loop + disable + @posedge, never bare while.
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

    task wait_lenerr;
        input integer max_cycles;
        integer k;
        begin
            for (k = 0; k < max_cycles; k = k + 1) begin
                if (stat_lenerr) disable wait_lenerr;
                @(posedge clk);
            end
            $fatal(1, "[%0t] TIMEOUT: stat_lenerr khong nhan duoc trong %0d cycles",
                   $time, max_cycles);
        end
    endtask

    task wait_decerr;
        input integer max_cycles;
        integer k;
        begin
            for (k = 0; k < max_cycles; k = k + 1) begin
                if (stat_decerr) disable wait_decerr;
                @(posedge clk);
            end
            $fatal(1, "[%0t] TIMEOUT: stat_decerr khong nhan duoc trong %0d cycles",
                   $time, max_cycles);
        end
    endtask

    // Wait until engine is fully stopped (halted AND idle both high)
    task wait_halted;
        input integer max_cycles;
        integer k;
        begin
            for (k = 0; k < max_cycles; k = k + 1) begin
                if (stat_halted && stat_idle) disable wait_halted;
                @(posedge clk);
            end
            $fatal(1, "[%0t] TIMEOUT: engine khong HALTED+IDLE trong %0d cycles",
                   $time, max_cycles);
        end
    endtask

    // Assert sw_reset for one cycle then verify engine reached IDLE/HALTED
    task do_sw_reset;
        begin
            @(negedge clk);
            sw_reset = 1'b1;
            @(negedge clk);
            sw_reset = 1'b0;
            wait_halted(20);
        end
    endtask

    // -------------------------------------------------------------------------
    // Stimulus
    // -------------------------------------------------------------------------
    initial begin
        // --- Initialise all inputs ---
        clk           = 1'b0;
        rst_n         = 1'b0;
        clr_ioc        = 1'b0;
        run            = 1'b0;
        sw_reset       = 1'b0;
        cfg_circular   = 1'b0;
        inject_decerr  = 1'b0;
        tb_wready_mode = 1'b1; // default: random back-pressure for TC1b..TC5
        cfg_sa         = 32'h0;
        cfg_hsize      = 16'd0;
        cfg_vsize      = 16'd0;
        cfg_stride     = 16'd0;
        s_axis_tdata  = {DATA_WIDTH{1'b0}};
        s_axis_tvalid = 1'b0;
        s_axis_tlast  = 1'b0;

        repeat(5) @(posedge clk);
        rst_n = 1'b1;
        repeat(3) @(posedge clk);
        $display("[%0t] --- Reset hoan thanh ---", $time);

        // =====================================================================
        // TC1a: Truyen frame 2D binh thuong, wready=1 (xac dinh / nhanh)
        //       cfg: hsize=64B, vsize=4 -> 64 beats (4 bursts x 16)
        //       wready luon = 1 -> IOC den trong ~70 cycles sau run.
        //       Muc dich: kiem tra correctness khong bi anh huong boi back-pressure.
        // =====================================================================
        $display("\n[%0t] >>> TC1a: Frame 2D binh thuong (wready=1, xac dinh) <<<", $time);
        cfg_sa         = 32'h1000_0000;
        cfg_hsize      = 16'd64;
        cfg_vsize      = 16'd4;
        cfg_stride     = 16'd128;
        tb_wready_mode = 1'b0; // always-ready

        @(negedge clk);
        run = 1'b1;
        @(posedge clk);
        send_frame(16'd64, 16'd4);
        wait_ioc(500);

        if (stat_decerr || stat_slverr || stat_lenerr)
            $fatal(1, "[%0t] TC1a FAIL: co bit loi khong mong muon", $time);
        $display("[%0t] [PASS] TC1a: stat_ioc nhan duoc nhanh (wready=1).", $time);

        run = 1'b0;
        do_sw_reset;
        repeat(3) @(posedge clk);

        // =====================================================================
        // TC1b: Truyen frame 2D, wready=$random (stress back-pressure)
        //       Cung cfg nhu TC1a nhung W-channel co 50% stall moi cycle.
        //       IOC den ~100 cycles SAU khi send_frame hoan thanh (expected).
        //       Muc dich: kiem tra engine xu ly dung voi AXI bus cham.
        // =====================================================================
        $display("\n[%0t] >>> TC1b: Frame 2D voi AXI back-pressure ($random wready) <<<", $time);
        cfg_sa         = 32'h1000_0000;
        cfg_hsize      = 16'd64;
        cfg_vsize      = 16'd4;
        cfg_stride     = 16'd128;
        tb_wready_mode = 1'b1; // random back-pressure

        @(negedge clk);
        run = 1'b1;
        @(posedge clk);
        send_frame(16'd64, 16'd4);
        wait_ioc(3000);

        if (stat_decerr || stat_slverr || stat_lenerr)
            $fatal(1, "[%0t] TC1b FAIL: co bit loi khong mong muon", $time);
        $display("[%0t] [PASS] TC1b: stat_ioc nhan duoc voi back-pressure, khong co loi.", $time);

        run = 1'b0;
        do_sw_reset;
        repeat(3) @(posedge clk);

        // =====================================================================
        // TC2: Early TLAST -> stat_lenerr
        //      cfg: hsize=32B, vsize=4 -> engine cho 4 dong (128B = 32 beats)
        //      Chi truyen 8 beats (=1 dong) voi TLAST som.
        //      8 beats = dung 1 burst (32B/4B=8) nen FIFO co du de khoi dong
        //      burst, TLAST trong ST_WRITE_DATA se phat hien som -> stat_lenerr
        // =====================================================================
        $display("\n[%0t] >>> TC2: Early TLAST -> stat_lenerr <<<", $time);
        cfg_sa    = 32'h1000_0000;
        cfg_hsize = 16'd32;
        cfg_vsize = 16'd4;
        cfg_stride= 16'd128;

        @(negedge clk);
        run = 1'b1;
        @(posedge clk);
        // 8 beats = exactly 1 burst worth; TLAST on beat 7 while engine
        // expects 4 lines total -> detected in ST_WRITE_DATA as early TLAST
        send_early_tlast(8);
        wait_lenerr(2000);  // FIX: was polling stat_decerr (wrong)

        $display("[%0t] [PASS] TC2: stat_lenerr nhan duoc (Early TLAST).", $time);

        run = 1'b0;
        do_sw_reset;
        repeat(3) @(posedge clk);

        // =====================================================================
        // TC3: AXI Write Error Response -> stat_decerr
        //      cfg: hsize=64B, vsize=1 -> 16 beats (1 burst)
        //      Slave tra ve DECERR tren B-channel -> engine ghi stat_decerr
        // =====================================================================
        $display("\n[%0t] >>> TC3: AXI Write Error Response -> stat_decerr <<<", $time);
        cfg_sa    = 32'h2000_0000;
        cfg_hsize = 16'd64;
        cfg_vsize = 16'd1;
        cfg_stride= 16'd64;
        inject_decerr = 1'b1;

        @(negedge clk);
        run = 1'b1;
        @(posedge clk);
        send_frame(16'd64, 16'd1);
        wait_decerr(2000);

        $display("[%0t] [PASS] TC3: stat_decerr nhan duoc tu AXI DECERR response.", $time);

        inject_decerr = 1'b0;
        run           = 1'b0;
        do_sw_reset;
        repeat(3) @(posedge clk);

        // =====================================================================
        // TC4: Circular auto-restart - 2 frames lien tiep
        //      cfg: hsize=32B, vsize=2 -> 16 beats/frame (2 bursts x 8)
        //      sau frame 1: engine tu dong restart, doi truyen frame 2
        //      Tat run sau khi frame 2 xong -> engine ve IDLE
        // =====================================================================
        $display("\n[%0t] >>> TC4: Circular Mode - 2 frames lien tiep <<<", $time);
        cfg_sa       = 32'h1000_0000;
        cfg_hsize    = 16'd32;
        cfg_vsize    = 16'd2;
        cfg_stride   = 16'd64;
        cfg_circular = 1'b1;

        @(negedge clk);
        run = 1'b1;
        @(posedge clk);

        send_frame(16'd32, 16'd2);  // Frame 1
        wait_ioc(2000);
        $display("[%0t] [INFO] TC4: Frame 1 hoan thanh (stat_ioc #1).", $time);

        send_frame(16'd32, 16'd2);  // Frame 2 (engine da tu dong restart)
        wait_ioc(2000);
        $display("[%0t] [INFO] TC4: Frame 2 hoan thanh (stat_ioc #2).", $time);

        cfg_circular = 1'b0;
        run          = 1'b0;
        do_sw_reset;
        $display("[%0t] [PASS] TC4: Circular mode 2 frames thanh cong.", $time);
        repeat(3) @(posedge clk);

        // =====================================================================
        // TC5: Software reset mid-transfer
        //      cfg: hsize=64B, vsize=8 -> 128 beats tong
        //      Chi nap 10 beats (khong co TLAST) roi sw_reset
        //      Mong doi: engine ve IDLE/HALTED ngay lap tuc
        // =====================================================================
        $display("\n[%0t] >>> TC5: Software Reset mid-transfer <<<", $time);
        cfg_sa    = 32'h3000_0000;
        cfg_hsize = 16'd64;
        cfg_vsize = 16'd8;
        cfg_stride= 16'd128;

        @(negedge clk);
        run = 1'b1;
        @(posedge clk);

        // Nap 10 beats vao FIFO (engine dang o ST_WAIT_FIFO cho du 16 beats)
        for (j = 0; j < 10; j = j + 1) begin
            s_axis_tvalid = 1'b1;
            s_axis_tdata  = j + 1;
            s_axis_tlast  = 1'b0;
            @(posedge clk);
            while (!s_axis_tready) @(posedge clk);
        end
        s_axis_tvalid = 1'b0;
        s_axis_tdata  = {DATA_WIDTH{1'b0}};

        // Abort
        run = 1'b0;
        do_sw_reset;
        $display("[%0t] [PASS] TC5: sw_reset abort thanh cong, engine IDLE/HALTED.", $time);

        // =====================================================================
        repeat(10) @(posedge clk);
        $display("\n[%0t] --- TAT CA 6 TEST CASES DA PASS ---", $time);
        $finish;
    end

endmodule
