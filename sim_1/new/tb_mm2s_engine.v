`timescale 1ns / 1ps
//==============================================================================
// Testbench: tb_mm2s_engine
// DUT      : mm2s_engine (Memory-to-Stream DMA engine)
//
// Mo hinh kiem tra:
//   - AXI4 READ slave: chap nhan AR (1 burst/luot), phuc vu R bang mot bo dem
//     tang dan (rd_counter) -> sink kiem tra du lieu di qua dung thu tu & du so.
//   - AXI-Stream SINK: tieu thu m_axis voi back-pressure ngau nhien, doi chieu
//     du lieu (0,1,2,...), dem so beat, kiem tra TLAST dung o beat cuoi frame.
//
// Test Cases
//   TC1 - Truyen frame 2D lien tuc (stride=hsize)     -> stat_ioc, data dung
//   TC2 - AXI DECERR tren R-channel                   -> stat_decerr
//   TC3 - AXI SLVERR tren R-channel                   -> stat_slverr
//   TC4 - Circular auto-restart (2 frame lien tiep)    -> stat_ioc x2
//   TC5 - Software reset giua chung (abort sach)       -> IDLE/HALTED
//   TC6 - Burst tai bien 4KB (chung minh addr_prep_4kb) -> hai AR gon trong 1 trang
//
// Ghi chu: mm2s_engine + con tro FIFO da chuyen sang SYNC reset. TB cap reset
// keo dai trong khi clock dang chay nen reset dong bo co hieu luc binh thuong.
//==============================================================================

module tb_mm2s_engine;

    // -------------------------------------------------------------------------
    // Parameters
    // -------------------------------------------------------------------------
    parameter ADDR_WIDTH      = 32;
    parameter DATA_WIDTH      = 32;
    parameter MAX_BURST       = 256;
    parameter FIFO_DEPTH      = 512;
    parameter FIFO_ADDR_WIDTH = 9;

    localparam BYTES_PER_BEAT = DATA_WIDTH / 8;
    localparam CLK_HALF       = 5;  // 10 ns / 100 MHz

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

    // AXI4 read master (DUT drives AR + RREADY, TB slave drives R)
    wire [ADDR_WIDTH-1:0] m_axi_araddr;
    wire [7:0]            m_axi_arlen;
    wire [2:0]            m_axi_arsize;
    wire [1:0]            m_axi_arburst;
    wire                  m_axi_arvalid;
    wire                  m_axi_arready;
    reg  [DATA_WIDTH-1:0] m_axi_rdata;
    reg  [1:0]            m_axi_rresp;
    reg                   m_axi_rlast;
    reg                   m_axi_rvalid;
    wire                  m_axi_rready;

    // AXI-Stream master output (DUT drives, TB sink consumes)
    wire [DATA_WIDTH-1:0] m_axis_tdata;
    wire                  m_axis_tvalid;
    wire                  m_axis_tlast;
    reg                   m_axis_tready;

    // TB-only controls
    reg inject_decerr;    // slave returns DECERR (2'b11) on R beats
    reg inject_slverr;    // slave returns SLVERR (2'b10) on R beats
    reg sb_clear;         // 1-cycle pulse: reset slave counter + sink scoreboard
    reg check_data;       // 1 = sink doi chieu du lieu (tat khi loi/abort)
    reg enable_4kb_check; // 1 = slave $fatal neu AR burst vi pham bien 4KB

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
    // AXI4 Read Slave Model
    //   - Chap nhan AR ngay khi rai (arready = ~r_active)
    //   - Phuc vu (arlen+1) beat, du lieu = rd_counter tang dan moi beat
    //   - rresp theo inject_decerr / inject_slverr
    //   - Kiem tra ARSIZE = 010 (4B/beat) va ARBURST = 01 (INCR)
    // -------------------------------------------------------------------------
    reg        r_active;
    reg [7:0]  beats_left;   // beat con lai SAU beat hien tai
    reg [31:0] rd_counter;   // gia tri du lieu se phuc vu
    reg [31:0] chk_last;     // bien tam: byte cuoi cua burst hien tai

    wire [1:0] resp_sel = inject_decerr ? 2'b11 :
                          inject_slverr ? 2'b10 : 2'b00;

    assign m_axi_arready = ~r_active;

    always @(posedge clk) begin
        if (!rst_n || sb_clear) begin
            r_active   <= 1'b0;
            beats_left <= 8'd0;
            m_axi_rvalid <= 1'b0;
            m_axi_rlast  <= 1'b0;
            m_axi_rdata  <= {DATA_WIDTH{1'b0}};
            m_axi_rresp  <= 2'b00;
            rd_counter   <= 32'd0;
        end else begin
            // --- Chap nhan burst moi ---
            if (!r_active && m_axi_arvalid) begin
                if (m_axi_arsize !== 3'b010)
                    $fatal(1, "[%0t] MM2S slave: ARSIZE=%0d (mong doi 010)", $time, m_axi_arsize);
                if (m_axi_arburst !== 2'b01)
                    $fatal(1, "[%0t] MM2S slave: ARBURST=%0d (mong doi 01)", $time, m_axi_arburst);
                // Kiem tra AXI4: burst INCR khong duoc vi pham bien 4KB
                // last_byte = araddr + (arlen+1)*4 - 1
                chk_last = m_axi_araddr + ({24'd0, m_axi_arlen} << 2) + 32'd3;
                if (enable_4kb_check && (m_axi_araddr[31:12] !== chk_last[31:12]))
                    $fatal(1, "[%0t] 4KB VIOLATION: araddr=0x%h arlen=%0d last_byte=0x%h",
                           $time, m_axi_araddr, m_axi_arlen, chk_last);
                r_active   <= 1'b1;
                beats_left <= m_axi_arlen;
            end

            // --- Phuc vu R ---
            if (r_active) begin
                if (!m_axi_rvalid) begin
                    // preload beat dau / ke tiep
                    m_axi_rvalid <= 1'b1;
                    m_axi_rdata  <= rd_counter;
                    m_axi_rresp  <= resp_sel;
                    m_axi_rlast  <= (beats_left == 8'd0);
                end else if (m_axi_rready) begin
                    // beat duoc tieu thu
                    rd_counter <= rd_counter + 32'd1;
                    if (beats_left == 8'd0) begin
                        r_active     <= 1'b0;
                        m_axi_rvalid <= 1'b0;
                        m_axi_rlast  <= 1'b0;
                    end else begin
                        beats_left   <= beats_left - 8'd1;
                        m_axi_rdata  <= rd_counter + 32'd1;
                        m_axi_rresp  <= resp_sel;
                        m_axi_rlast  <= (beats_left == 8'd1);
                    end
                end
            end
        end
    end

    // -------------------------------------------------------------------------
    // AXI-Stream SINK
    //   - m_axis_tready: back-pressure ngau nhien
    //   - doi chieu du lieu (0,1,2,...) khi check_data=1, dem beat + tlast
    // -------------------------------------------------------------------------
    reg [31:0] exp_data;
    integer    rx_beats;
    integer    tlast_count;

    always @(posedge clk) begin
        if (!rst_n) m_axis_tready <= 1'b0;
        else        m_axis_tready <= $random & 1;
    end

    always @(posedge clk) begin
        if (!rst_n || sb_clear) begin
            exp_data    <= 32'd0;
            rx_beats    <= 0;
            tlast_count <= 0;
        end else if (m_axis_tvalid && m_axis_tready) begin
            if (check_data && (m_axis_tdata !== exp_data))
                $fatal(1, "[%0t] MM2S DATA MISMATCH beat %0d: got 0x%h exp 0x%h",
                       $time, rx_beats, m_axis_tdata, exp_data);
            exp_data    <= exp_data + 32'd1;
            rx_beats    <= rx_beats + 1;
            if (m_axis_tlast) tlast_count <= tlast_count + 1;
        end
    end

    // -------------------------------------------------------------------------
    // Wait tasks — moi vong lap co gioi han chu ky; $fatal neu timeout.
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

    task wait_slverr;
        input integer max_cycles;
        integer k;
        begin
            for (k = 0; k < max_cycles; k = k + 1) begin
                if (stat_slverr) disable wait_slverr;
                @(posedge clk);
            end
            $fatal(1, "[%0t] TIMEOUT: stat_slverr khong nhan duoc trong %0d cycles",
                   $time, max_cycles);
        end
    endtask

    // Doi engine dung han (halted AND idle)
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

    // Cho den khi sink da nhan du so TLAST (= so frame). Robust voi back-pressure:
    // stat_ioc co the bao xong som hon khi beat cuoi con dang drain khoi FIFO.
    task wait_tlast_count;
        input integer target;
        input integer max_cycles;
        integer k;
        begin
            for (k = 0; k < max_cycles; k = k + 1) begin
                if (tlast_count >= target) disable wait_tlast_count;
                @(posedge clk);
            end
            $fatal(1, "[%0t] TIMEOUT: tlast_count=%0d chua dat %0d trong %0d cycles",
                   $time, tlast_count, target, max_cycles);
        end
    endtask

    // Cho stat_ioc ha xuong 0 (de khong dem trung 1 xung cho lan cho ke tiep)
    task wait_ioc_low;
        input integer max_cycles;
        integer k;
        begin
            for (k = 0; k < max_cycles; k = k + 1) begin
                if (!stat_ioc) disable wait_ioc_low;
                @(posedge clk);
            end
            $fatal(1, "[%0t] TIMEOUT: stat_ioc khong ha xuong trong %0d cycles",
                   $time, max_cycles);
        end
    endtask

    // Cho den khi engine phat 1 AR handshake (dang doc memory)
    task wait_first_ar;
        input integer max_cycles;
        integer k;
        begin
            for (k = 0; k < max_cycles; k = k + 1) begin
                if (m_axi_arvalid && m_axi_arready) disable wait_first_ar;
                @(posedge clk);
            end
            $fatal(1, "[%0t] TIMEOUT: engine khong phat AR trong %0d cycles",
                   $time, max_cycles);
        end
    endtask

    // Assert sw_reset 1 chu ky roi xac nhan engine ve IDLE/HALTED
    task do_sw_reset;
        begin
            @(negedge clk);
            sw_reset = 1'b1;
            @(negedge clk);
            sw_reset = 1'b0;
            wait_halted(50);
        end
    endtask

    // Kiem tra so beat va so TLAST sau khi 1 hoac nhieu frame hoan tat
    task check_counts;
        input integer exp_beats;
        input integer exp_tlast;
        begin
            if (rx_beats !== exp_beats)
                $fatal(1, "[%0t] FAIL: rx_beats=%0d (mong doi %0d)",
                       $time, rx_beats, exp_beats);
            if (tlast_count !== exp_tlast)
                $fatal(1, "[%0t] FAIL: tlast_count=%0d (mong doi %0d)",
                       $time, tlast_count, exp_tlast);
        end
    endtask

    // Reset scoreboard (slave counter + sink) ve 0, dong bo 1 chu ky
    task clear_scoreboard;
        begin
            @(negedge clk);
            sb_clear = 1'b1;
            @(negedge clk);
            sb_clear = 1'b0;
        end
    endtask

    // -------------------------------------------------------------------------
    // Stimulus
    // -------------------------------------------------------------------------
    initial begin
        // --- Khoi tao ---
        clk              = 1'b0;
        rst_n            = 1'b0;
        run              = 1'b0;
        sw_reset         = 1'b0;
        cfg_circular     = 1'b0;
        inject_decerr    = 1'b0;
        inject_slverr    = 1'b0;
        sb_clear         = 1'b0;
        check_data       = 1'b1;
        enable_4kb_check = 1'b0;
        cfg_sa        = 32'h0;
        cfg_hsize     = 16'd0;
        cfg_vsize     = 16'd0;
        cfg_stride    = 16'd0;

        repeat(5) @(posedge clk);
        rst_n = 1'b1;
        repeat(3) @(posedge clk);
        $display("[%0t] --- Reset hoan thanh ---", $time);

        // LUU Y QUAN TRONG: luon drive 'run' (va sw_reset) tren @(negedge clk),
        // KHONG phai @(posedge clk). Engine phat hien canh len run bang
        // (run && !run_d); neu doi run ngay tai posedge se gay race delta-cycle
        // lam lo canh len -> engine khong bao gio khoi dong. Drive tren negedge
        // de tin hieu on dinh truoc khi engine lay mau o posedge.

        // =====================================================================
        // TC1: Frame 2D lien tuc  (hsize=64B, vsize=4, stride=64 -> 256B=64 beat)
        // =====================================================================
        $display("\n[%0t] >>> TC1: Frame 2D lien tuc (64 beats) <<<", $time);
        cfg_sa     = 32'h1000_0000;
        cfg_hsize  = 16'd64;
        cfg_vsize  = 16'd4;
        cfg_stride = 16'd64;
        check_data = 1'b1;

        clear_scoreboard;
        @(negedge clk);
        run = 1'b1;
        @(posedge clk);                 // canh len -> khoi dong frame
        wait_ioc(8000);

        if (stat_decerr || stat_slverr)
            $fatal(1, "[%0t] TC1 FAIL: co bit loi khong mong muon", $time);
        wait_tlast_count(1, 3000);  // cho stream drain het qua sink
        check_counts(64, 1);
        $display("[%0t] [PASS] TC1: stat_ioc, 64 beat dung thu tu, 1 TLAST.", $time);

        run = 1'b0;
        do_sw_reset;
        repeat(3) @(posedge clk);

        // =====================================================================
        // TC2: AXI DECERR tren R-channel  (hsize=64B, vsize=1 -> 16 beat)
        //      Engine khong abort tren loi -> ghi stat_decerr, van chay tiep.
        // =====================================================================
        $display("\n[%0t] >>> TC2: AXI DECERR -> stat_decerr <<<", $time);
        cfg_sa     = 32'h2000_0000;
        cfg_hsize  = 16'd64;
        cfg_vsize  = 16'd1;
        cfg_stride = 16'd64;
        check_data = 1'b0;          // du lieu khong quan trong khi co loi
        inject_decerr = 1'b1;

        clear_scoreboard;
        @(negedge clk);
        run = 1'b1;
        @(posedge clk);
        wait_decerr(4000);
        $display("[%0t] [PASS] TC2: stat_decerr nhan duoc tu R DECERR.", $time);

        inject_decerr = 1'b0;
        run           = 1'b0;
        do_sw_reset;
        repeat(3) @(posedge clk);

        // =====================================================================
        // TC3: AXI SLVERR tren R-channel  (hsize=64B, vsize=1 -> 16 beat)
        // =====================================================================
        $display("\n[%0t] >>> TC3: AXI SLVERR -> stat_slverr <<<", $time);
        cfg_sa     = 32'h2800_0000;
        cfg_hsize  = 16'd64;
        cfg_vsize  = 16'd1;
        cfg_stride = 16'd64;
        check_data = 1'b0;
        inject_slverr = 1'b1;

        clear_scoreboard;
        @(negedge clk);
        run = 1'b1;
        @(posedge clk);
        wait_slverr(4000);
        $display("[%0t] [PASS] TC3: stat_slverr nhan duoc tu R SLVERR.", $time);

        inject_slverr = 1'b0;
        run           = 1'b0;
        do_sw_reset;
        repeat(3) @(posedge clk);

        // =====================================================================
        // TC4: Circular - 2 frame lien tiep (hsize=32B, vsize=2 -> 16 beat/frame)
        // =====================================================================
        $display("\n[%0t] >>> TC4: Circular - 2 frame lien tiep <<<", $time);
        cfg_sa       = 32'h1000_0000;
        cfg_hsize    = 16'd32;
        cfg_vsize    = 16'd2;
        cfg_stride   = 16'd32;
        cfg_circular = 1'b1;
        check_data   = 1'b1;

        clear_scoreboard;
        @(negedge clk);
        run = 1'b1;
        @(posedge clk);

        wait_ioc(6000);                       // frame 1
        $display("[%0t] [INFO] TC4: Frame 1 xong (stat_ioc #1).", $time);
        wait_ioc_low(100);                    // cho xung ha de khong dem trung

        // Luc nay engine da commit frame 2 (quyet dinh restart dung run=1 tai
        // ranh gioi frame 1). Bo run de engine THOAT sau khi frame 2 xong,
        // tranh tu dong doc sang frame 3 lam sai so beat.
        run = 1'b0;

        wait_ioc(6000);                       // frame 2
        $display("[%0t] [INFO] TC4: Frame 2 xong (stat_ioc #2).", $time);

        wait_tlast_count(2, 3000);            // cho ca 2 frame drain het
        cfg_circular = 1'b0;
        repeat(5) @(posedge clk);
        check_counts(32, 2);                  // 2 frame x 16 beat, 2 TLAST
        do_sw_reset;
        $display("[%0t] [PASS] TC4: Circular 2 frame, 32 beat, 2 TLAST.", $time);
        repeat(3) @(posedge clk);

        // =====================================================================
        // TC5: Software reset giua chung
        //      Frame lon (hsize=64B, vsize=8 -> 128 beat). Sau khi engine bat
        //      dau doc (arvalid), assert sw_reset -> engine ve IDLE/HALTED.
        // =====================================================================
        $display("\n[%0t] >>> TC5: Software reset giua chung <<<", $time);
        cfg_sa     = 32'h3000_0000;
        cfg_hsize  = 16'd64;
        cfg_vsize  = 16'd8;
        cfg_stride = 16'd64;
        check_data = 1'b0;          // abort -> khong doi chieu du lieu

        clear_scoreboard;
        @(negedge clk);
        run = 1'b1;
        @(posedge clk);

        // Cho engine bat dau doc (phat AR) roi cho them vai beat truoc khi abort
        wait_first_ar(2000);
        repeat(5) @(posedge clk);

        // Abort giua chung
        run = 1'b0;
        do_sw_reset;
        $display("[%0t] [PASS] TC5: sw_reset abort thanh cong, engine IDLE/HALTED.", $time);

        // =====================================================================
        // TC6: Burst tai bien 4KB - chung minh addr_prep_4kb chia burst dung
        //      SA = 0x1000_0FF0 (16B truoc trang 4KB 0x1000_1000)
        //      hsize=32B (8 beat), vsize=1 -> bytes_to_boundary=16B=4 beat
        //      addr_prep_4kb phai phat: burst1(arlen=3, SA=0x1000_0FF0)
        //                            + burst2(arlen=3, SA=0x1000_1000)
        //      enable_4kb_check=1: slave $fatal ngay neu burst vi pham bien 4KB
        // =====================================================================
        $display("\n[%0t] >>> TC6: Burst tai bien 4KB (addr_prep_4kb) <<<", $time);
        cfg_sa           = 32'h1000_0FF0;
        cfg_hsize        = 16'd32;
        cfg_vsize        = 16'd1;
        cfg_stride       = 16'd32;
        check_data       = 1'b1;
        enable_4kb_check = 1'b1;

        clear_scoreboard;
        @(negedge clk);
        run = 1'b1;
        @(posedge clk);
        wait_ioc(2000);

        if (stat_decerr || stat_slverr)
            $fatal(1, "[%0t] TC6 FAIL: co bit loi khong mong muon", $time);
        wait_tlast_count(1, 1000);
        check_counts(8, 1);  // 8 beat, 1 TLAST
        $display("[%0t] [PASS] TC6: 8 beat qua bien 4KB (2 AR burst), stat_ioc, khong vi pham.", $time);

        enable_4kb_check = 1'b0;
        run = 1'b0;
        do_sw_reset;
        repeat(3) @(posedge clk);

        // =====================================================================
        repeat(10) @(posedge clk);
        $display("\n[%0t] --- TAT CA 6 TEST CASES DA PASS ---", $time);
        $finish;
    end

    // -------------------------------------------------------------------------
    // Watchdog: dung mo phong neu treo qua 5 ms
    // -------------------------------------------------------------------------
    initial begin
        #5_000_000;
        $fatal(1, "[%0t] WATCHDOG: mo phong vuot 5 ms (co the bi treo)", $time);
    end

endmodule
