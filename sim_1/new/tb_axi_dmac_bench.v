`timescale 1ns / 1ps
// =============================================================================
//  tb_axi_dmac_bench.v  -  Tier-A RTL benchmark testbench for axi_dmac_top
//
//  Verification Phase 2 / Tier A (see .reports/benchmark_plan.md).
//  Goal: measure cycles/frame, AXI read/write efficiency, and latency on a
//  REDUCED frame (K lines, full HSIZE=7680), then linearly extrapolate to a
//  full 1080-line FullHD frame. Proves H1 (correctness) bit-exact.
//
//  Key methodology points (from the reviewed plan):
//   - Keep HSIZE = 7680 (full 1920-px width); reduce ONLY VSIZE = K so the
//     4KB-split / FIFO fill-drain / burst code path is identical to a real frame.
//   - Sweep K in {8,16,32,64} (>=4 points) -> least-squares fit
//       cycles(K) = overhead + K * cycles_per_line ; report R^2 (must be >=0.999).
//   - IOC is a 1-CYCLE pulse and DMASR[12] is sticky only after a 2-cycle CDC,
//     so mark frame-complete via HIERARCHICAL REF dut.u_s2mm.stat_ioc (cycle-exact),
//     NOT by polling DMASR over AXI-Lite.
//   - DDR slave = open-latency-N then 1 beat/cycle (DDR_OPEN_LAT). This is an
//     UPPER BOUND: it omits refresh + HP0/HP1 contention. Tier-B measures the real
//     contended throughput. Never quote Tier-A MB/s as absolute.
//
//  Reuses the slave models / AXI-Lite tasks from tb_axi_dmac_top.v.
//  Run from a working dir where it can write reports/bench_tierA.txt.
// =============================================================================

module tb_axi_dmac_bench;

    // -------------------------------------------------------------------------
    // Parameters
    // -------------------------------------------------------------------------
    localparam ADDR_WIDTH = 32;
    localparam DATA_WIDTH = 32;
    localparam MAX_BURST       = 256;
    localparam FIFO_DEPTH      = 512;
    localparam FIFO_ADDR_WIDTH = 9;

    // Geometry of the REAL frame we extrapolate to (32 bpp FullHD)
    localparam HSIZE_B    = 16'd7680;   // 1920 px * 4 B  (full width, kept constant!)
    localparam STRIDE_B   = 16'd7680;   // contiguous
    localparam FULL_VSIZE = 1080;       // extrapolation target (lines)
    localparam WORDS_LINE = 1920;       // HSIZE_B/4

    // DDR model: AR/AW -> first beat open latency (cycles), then 1 beat/cycle.
    // Override per run for the N-sensitivity sweep:
    //   xelab work.tb_axi_dmac_bench -generic_top "DDR_OPEN_LAT=0" ...
    // N=0 = ideal back-to-back (optimistic bracket); larger N = unhidden DDR latency.
    parameter integer DDR_OPEN_LAT = 8;

    // Reduced-frame sweep points (lines). 4 points for a defensible linear fit.
    localparam integer NRUN = 4;
    // K = {8,16,32,64}; biggest = 64 lines * 1920 = 122880 words.
    localparam MEM_WORDS = 131072;      // >= 64*1920

    localparam CLK_HALF  = 5;           // 10 ns clock period

    // -------------------------------------------------------------------------
    // Clock / reset
    // -------------------------------------------------------------------------
    reg clk         = 1'b0;
    reg rst_n       = 1'b0;
    reg slave_reset = 1'b0;             // sync reset for slave models (pulsed in cleanup)
    always #CLK_HALF clk = ~clk;

    // -------------------------------------------------------------------------
    // AXI4-Lite CSR signals
    // -------------------------------------------------------------------------
    reg  [31:0] s_axil_awaddr;  reg s_axil_awvalid;  wire s_axil_awready;
    reg  [31:0] s_axil_wdata;   reg [3:0] s_axil_wstrb; reg s_axil_wvalid; wire s_axil_wready;
    wire [1:0]  s_axil_bresp;   wire s_axil_bvalid;  reg s_axil_bready;
    reg  [31:0] s_axil_araddr;  reg s_axil_arvalid;  wire s_axil_arready;
    wire [31:0] s_axil_rdata;   wire [1:0] s_axil_rresp; wire s_axil_rvalid; reg s_axil_rready;

    // -------------------------------------------------------------------------
    // MM2S AXI4-Full read master
    // -------------------------------------------------------------------------
    wire [ADDR_WIDTH-1:0] m_axi_mm2s_araddr;
    wire [7:0]            m_axi_mm2s_arlen;
    wire [2:0]            m_axi_mm2s_arsize;
    wire [1:0]            m_axi_mm2s_arburst;
    wire                  m_axi_mm2s_arvalid;
    wire                  m_axi_mm2s_arready;
    wire [DATA_WIDTH-1:0] m_axi_mm2s_rdata;
    wire [1:0]            m_axi_mm2s_rresp;
    wire                  m_axi_mm2s_rlast;
    wire                  m_axi_mm2s_rvalid;
    wire                  m_axi_mm2s_rready;

    // -------------------------------------------------------------------------
    // AXI-Stream (loopback MM2S -> S2MM)
    // -------------------------------------------------------------------------
    wire [DATA_WIDTH-1:0] m_axis_mm2s_tdata;
    wire                  m_axis_mm2s_tvalid;
    wire                  m_axis_mm2s_tlast;
    wire                  m_axis_mm2s_tready;
    wire [DATA_WIDTH-1:0] s_axis_s2mm_tdata;
    wire                  s_axis_s2mm_tvalid;
    wire                  s_axis_s2mm_tlast;
    wire                  s_axis_s2mm_tready;

    assign s_axis_s2mm_tdata  = m_axis_mm2s_tdata;
    assign s_axis_s2mm_tvalid = m_axis_mm2s_tvalid;
    assign s_axis_s2mm_tlast  = m_axis_mm2s_tlast;
    assign m_axis_mm2s_tready = s_axis_s2mm_tready;

    // -------------------------------------------------------------------------
    // S2MM AXI4-Full write master
    // -------------------------------------------------------------------------
    wire [ADDR_WIDTH-1:0] m_axi_s2mm_awaddr;
    wire [7:0]            m_axi_s2mm_awlen;
    wire [2:0]            m_axi_s2mm_awsize;
    wire [1:0]            m_axi_s2mm_awburst;
    wire                  m_axi_s2mm_awvalid;
    wire                  m_axi_s2mm_awready;
    wire [DATA_WIDTH-1:0] m_axi_s2mm_wdata;
    wire                  m_axi_s2mm_wvalid;
    wire                  m_axi_s2mm_wlast;
    wire                  m_axi_s2mm_wready;
    wire [1:0]            m_axi_s2mm_bresp;
    wire                  m_axi_s2mm_bvalid;
    wire                  m_axi_s2mm_bready;

    wire irq;

    // -------------------------------------------------------------------------
    // Memory models
    // -------------------------------------------------------------------------
    reg [DATA_WIDTH-1:0] src_mem [0:MEM_WORDS-1];
    reg [DATA_WIDTH-1:0] dst_mem [0:MEM_WORDS-1];

    // =========================================================================
    // DUT
    // =========================================================================
    axi_dmac_top #(
        .ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH),
        .MAX_BURST(MAX_BURST),   .FIFO_DEPTH(FIFO_DEPTH),
        .FIFO_ADDR_WIDTH(FIFO_ADDR_WIDTH)
    ) dut (
        .clk(clk), .rst_n(rst_n),
        .s_axil_awaddr(s_axil_awaddr), .s_axil_awvalid(s_axil_awvalid), .s_axil_awready(s_axil_awready),
        .s_axil_wdata(s_axil_wdata),   .s_axil_wstrb(s_axil_wstrb), .s_axil_wvalid(s_axil_wvalid), .s_axil_wready(s_axil_wready),
        .s_axil_bresp(s_axil_bresp),   .s_axil_bvalid(s_axil_bvalid), .s_axil_bready(s_axil_bready),
        .s_axil_araddr(s_axil_araddr), .s_axil_arvalid(s_axil_arvalid), .s_axil_arready(s_axil_arready),
        .s_axil_rdata(s_axil_rdata),   .s_axil_rresp(s_axil_rresp), .s_axil_rvalid(s_axil_rvalid), .s_axil_rready(s_axil_rready),
        .m_axi_mm2s_araddr(m_axi_mm2s_araddr), .m_axi_mm2s_arlen(m_axi_mm2s_arlen), .m_axi_mm2s_arsize(m_axi_mm2s_arsize),
        .m_axi_mm2s_arburst(m_axi_mm2s_arburst), .m_axi_mm2s_arvalid(m_axi_mm2s_arvalid), .m_axi_mm2s_arready(m_axi_mm2s_arready),
        .m_axi_mm2s_rdata(m_axi_mm2s_rdata), .m_axi_mm2s_rresp(m_axi_mm2s_rresp), .m_axi_mm2s_rlast(m_axi_mm2s_rlast),
        .m_axi_mm2s_rvalid(m_axi_mm2s_rvalid), .m_axi_mm2s_rready(m_axi_mm2s_rready),
        .m_axis_mm2s_tdata(m_axis_mm2s_tdata), .m_axis_mm2s_tvalid(m_axis_mm2s_tvalid),
        .m_axis_mm2s_tlast(m_axis_mm2s_tlast), .m_axis_mm2s_tready(m_axis_mm2s_tready),
        .s_axis_s2mm_tdata(s_axis_s2mm_tdata), .s_axis_s2mm_tvalid(s_axis_s2mm_tvalid),
        .s_axis_s2mm_tlast(s_axis_s2mm_tlast), .s_axis_s2mm_tready(s_axis_s2mm_tready),
        .m_axi_s2mm_awaddr(m_axi_s2mm_awaddr), .m_axi_s2mm_awlen(m_axi_s2mm_awlen), .m_axi_s2mm_awsize(m_axi_s2mm_awsize),
        .m_axi_s2mm_awburst(m_axi_s2mm_awburst), .m_axi_s2mm_awvalid(m_axi_s2mm_awvalid), .m_axi_s2mm_awready(m_axi_s2mm_awready),
        .m_axi_s2mm_wdata(m_axi_s2mm_wdata), .m_axi_s2mm_wvalid(m_axi_s2mm_wvalid), .m_axi_s2mm_wlast(m_axi_s2mm_wlast),
        .m_axi_s2mm_wready(m_axi_s2mm_wready), .m_axi_s2mm_bresp(m_axi_s2mm_bresp), .m_axi_s2mm_bvalid(m_axi_s2mm_bvalid),
        .m_axi_s2mm_bready(m_axi_s2mm_bready), .irq(irq)
    );

    // =========================================================================
    // MM2S read slave model  -  open latency DDR_OPEN_LAT, then 1 beat/cycle
    // =========================================================================
    reg [7:0]            mm2s_rem;
    reg                  mm2s_active;
    reg [7:0]            mm2s_lat;
    reg                  mm2s_rvalid_r, mm2s_rlast_r;
    reg [DATA_WIDTH-1:0] mm2s_rdata_r;
    reg [ADDR_WIDTH-1:0] mm2s_cur_addr;

    assign m_axi_mm2s_arready = ~mm2s_active;
    assign m_axi_mm2s_rvalid  =  mm2s_rvalid_r;
    assign m_axi_mm2s_rlast   =  mm2s_rlast_r;
    assign m_axi_mm2s_rdata   =  mm2s_rdata_r;
    assign m_axi_mm2s_rresp   =  2'b00;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || slave_reset) begin
            mm2s_active <= 1'b0; mm2s_rem <= 8'd0; mm2s_lat <= 8'd0;
            mm2s_rvalid_r <= 1'b0; mm2s_rlast_r <= 1'b0;
            mm2s_rdata_r <= {DATA_WIDTH{1'b0}}; mm2s_cur_addr <= {ADDR_WIDTH{1'b0}};
        end else begin
            if (!mm2s_active && m_axi_mm2s_arvalid) begin
                if (m_axi_mm2s_arsize != 3'b010) begin
                    $display("[%0t] ERROR: Unsupported ARSIZE=%0d", $time, m_axi_mm2s_arsize); $fatal; end
                if (m_axi_mm2s_arburst != 2'b01) begin
                    $display("[%0t] ERROR: Unsupported ARBURST=%0d", $time, m_axi_mm2s_arburst); $fatal; end
                mm2s_active   <= 1'b1;
                mm2s_cur_addr <= m_axi_mm2s_araddr;
                mm2s_rem      <= m_axi_mm2s_arlen;
                mm2s_lat      <= DDR_OPEN_LAT[7:0];
            end
            if (mm2s_active) begin
                if (mm2s_lat != 8'd0) begin
                    mm2s_lat <= mm2s_lat - 8'd1;           // DDR row-open latency
                end else if (!mm2s_rvalid_r) begin
                    mm2s_rvalid_r <= 1'b1;
                    mm2s_rdata_r  <= src_mem[mm2s_cur_addr >> 2];
                    mm2s_rlast_r  <= (mm2s_rem == 8'd0);
                end else if (m_axi_mm2s_rready) begin
                    if (mm2s_rem == 8'd0) begin
                        mm2s_active <= 1'b0; mm2s_rvalid_r <= 1'b0; mm2s_rlast_r <= 1'b0;
                    end else begin
                        mm2s_rem      <= mm2s_rem - 8'd1;
                        mm2s_cur_addr <= mm2s_cur_addr + 4;
                        mm2s_rdata_r  <= src_mem[(mm2s_cur_addr + 4) >> 2];
                        mm2s_rlast_r  <= (mm2s_rem == 8'd1);
                    end
                end
            end
        end
    end

    // =========================================================================
    // S2MM write slave model  -  open latency DDR_OPEN_LAT, then 1 beat/cycle
    // =========================================================================
    reg [7:0]            s2mm_rem;
    reg                  s2mm_w_active;
    reg [7:0]            s2mm_lat;
    reg                  s2mm_awready_r, s2mm_wready_r, s2mm_bvalid_r;
    reg [ADDR_WIDTH-1:0] s2mm_cur_addr;

    assign m_axi_s2mm_awready = s2mm_awready_r;
    assign m_axi_s2mm_wready  = s2mm_wready_r;
    assign m_axi_s2mm_bvalid  = s2mm_bvalid_r;
    assign m_axi_s2mm_bresp   = 2'b00;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || slave_reset) begin
            s2mm_awready_r <= 1'b1; s2mm_wready_r <= 1'b0; s2mm_bvalid_r <= 1'b0;
            s2mm_w_active <= 1'b0; s2mm_rem <= 8'd0; s2mm_lat <= 8'd0;
            s2mm_cur_addr <= {ADDR_WIDTH{1'b0}};
        end else begin
            if (s2mm_awready_r && m_axi_s2mm_awvalid) begin
                if (m_axi_s2mm_awsize != 3'b010) begin
                    $display("[%0t] ERROR: Unsupported AWSIZE=%0d", $time, m_axi_s2mm_awsize); $fatal; end
                if (m_axi_s2mm_awburst != 2'b01) begin
                    $display("[%0t] ERROR: Unsupported AWBURST=%0d", $time, m_axi_s2mm_awburst); $fatal; end
                s2mm_awready_r <= 1'b0; s2mm_wready_r <= 1'b0; s2mm_w_active <= 1'b1;
                s2mm_cur_addr  <= m_axi_s2mm_awaddr;
                s2mm_rem       <= m_axi_s2mm_awlen;
                s2mm_lat       <= DDR_OPEN_LAT[7:0];   // DDR_OPEN_LAT must be >= 1
            end
            if (s2mm_w_active) begin
                if (s2mm_lat != 8'd0) begin
                    s2mm_lat <= s2mm_lat - 8'd1;
                    if (s2mm_lat == 8'd1) s2mm_wready_r <= 1'b1;  // ready when latency elapses
                end else if (s2mm_wready_r && m_axi_s2mm_wvalid) begin
                    if ((s2mm_rem == 0) && !m_axi_s2mm_wlast) begin
                        $display("[%0t] ERROR: Missing WLAST", $time); $fatal; end
                    if ((s2mm_rem != 0) && m_axi_s2mm_wlast) begin
                        $display("[%0t] ERROR: Early WLAST", $time); $fatal; end
                    dst_mem[s2mm_cur_addr >> 2] <= m_axi_s2mm_wdata;
                    s2mm_cur_addr               <= s2mm_cur_addr + 4;
                    if (m_axi_s2mm_wlast) begin
                        s2mm_w_active <= 1'b0; s2mm_wready_r <= 1'b0; s2mm_bvalid_r <= 1'b1;
                    end else begin
                        s2mm_rem <= s2mm_rem - 1;
                    end
                end
            end
            if (s2mm_bvalid_r && m_axi_s2mm_bready) begin
                s2mm_bvalid_r  <= 1'b0; s2mm_awready_r <= 1'b1;
            end
        end
    end

    // =========================================================================
    // AXI4-Lite tasks (edge-aligned, glitch-free)  -- from tb_axi_dmac_top
    // =========================================================================
    task automatic axi_lite_write;
        input [31:0] addr; input [31:0] data;
        begin
            @(negedge clk);
            s_axil_awaddr=addr; s_axil_awvalid=1'b1;
            s_axil_wdata=data;  s_axil_wstrb=4'hF; s_axil_wvalid=1'b1; s_axil_bready=1'b1;
            fork
                begin: aw_wait @(posedge clk); while(!s_axil_awready) @(posedge clk); @(negedge clk); s_axil_awvalid=1'b0; end
                begin: w_wait  @(posedge clk); while(!s_axil_wready)  @(posedge clk); @(negedge clk); s_axil_wvalid=1'b0;  end
            join
            @(posedge clk); while(!s_axil_bvalid) @(posedge clk);
            @(negedge clk); s_axil_bready=1'b0; @(posedge clk);
        end
    endtask

    task automatic axi_lite_read;
        input [31:0] addr; output [31:0] rdata;
        begin
            @(negedge clk);
            s_axil_araddr=addr; s_axil_arvalid=1'b1; s_axil_rready=1'b1;
            @(posedge clk); while(!s_axil_arready) @(posedge clk);
            @(negedge clk); s_axil_arvalid=1'b0;
            @(posedge clk); while(!s_axil_rvalid) @(posedge clk);
            rdata=s_axil_rdata;
            @(negedge clk); s_axil_rready=1'b0; @(posedge clk);
        end
    endtask

    // Software reset both channels + flush slave models (between runs)
    task automatic sw_reset_dma;
        begin
            axi_lite_write(32'h0000_0000, 32'h0000_0004); // MM2S sw_reset
            axi_lite_write(32'h0000_0030, 32'h0000_0004); // S2MM sw_reset
            repeat(4) @(posedge clk);
            slave_reset = 1'b1; @(posedge clk); slave_reset = 1'b0;
            axi_lite_write(32'h0000_0000, 32'h0000_0000); // clear sw_reset, run=0
            axi_lite_write(32'h0000_0030, 32'h0000_0000);
            axi_lite_write(32'h0000_0004, 32'h0000_D000); // MM2S DMASR W1C clear
            axi_lite_write(32'h0000_0034, 32'h0001_D000); // S2MM DMASR W1C clear
        end
    endtask

    // =========================================================================
    // Instrumentation  -  free-running cycle counter + event marks
    //   All marks gated by `measuring`; reset per run by start_run().
    //   IOC is captured via HIERARCHICAL REF to the engine's 1-cycle pulse.
    // =========================================================================
    integer cyc;
    reg     measuring;
    reg     bench_done;
    integer t_run, t_first_ar, t_first_aw, t_first_stream, t_lastR, t_lastW, t_ioc;
    integer mm2s_rbeats, s2mm_wbeats;

    always @(posedge clk) cyc <= (!rst_n) ? 0 : cyc + 1;

    always @(posedge clk) begin
        if (measuring) begin
            // run start: first cycle either engine's internal run is asserted
            if ((dut.run_mm2s || dut.run_s2mm) && t_run == 0) t_run <= cyc;
            // read side
            if (m_axi_mm2s_arvalid && m_axi_mm2s_arready && t_first_ar == 0) t_first_ar <= cyc;
            if (m_axi_mm2s_rvalid  && m_axi_mm2s_rready) begin
                mm2s_rbeats <= mm2s_rbeats + 1; t_lastR <= cyc;
            end
            // stream
            if (s_axis_s2mm_tvalid && s_axis_s2mm_tready && t_first_stream == 0) t_first_stream <= cyc;
            // write side
            if (m_axi_s2mm_awvalid && m_axi_s2mm_awready && t_first_aw == 0) t_first_aw <= cyc;
            if (m_axi_s2mm_wvalid  && m_axi_s2mm_wready) begin
                s2mm_wbeats <= s2mm_wbeats + 1; t_lastW <= cyc;
            end
            // frame complete: S2MM IOC one-shot pulse (cycle-exact, hierarchical)
            if (dut.u_s2mm.stat_ioc && t_ioc == 0) begin
                t_ioc <= cyc; bench_done <= 1'b1;
            end
        end
    end

    // =========================================================================
    // Per-run result storage + helpers
    // =========================================================================
    integer kval     [0:NRUN-1];
    integer cyc_frame[0:NRUN-1];   // t_ioc - t_run
    integer rbeats_a [0:NRUN-1];
    integer wbeats_a [0:NRUN-1];
    integer rspan_a  [0:NRUN-1];   // t_lastR - t_first_ar + 1
    integer wspan_a  [0:NRUN-1];   // t_lastW - t_first_aw + 1
    integer lat_ar_a [0:NRUN-1];   // t_first_ar - t_run
    integer lat_str_a[0:NRUN-1];   // t_first_stream - t_run
    real    reff_a   [0:NRUN-1];
    real    weff_a   [0:NRUN-1];

    // 32-bit checksum over [0 .. nwords-1]
    function [31:0] checksum;
        input is_dst; input integer nwords;
        integer i; reg [31:0] acc;
        begin
            acc = 32'h0;
            for (i = 0; i < nwords; i = i + 1)
                acc = acc ^ (is_dst ? dst_mem[i] : src_mem[i]) ^ {acc[30:0], acc[31]};
            checksum = acc;
        end
    endfunction

    // Run one reduced-frame transfer of K lines (full HSIZE), measure + verify.
    task automatic run_bench;
        input integer K;
        input integer idx;
        integer nwords, i, mism;
        reg [31:0] cs_src, cs_dst;
        begin
            // clean slate
            sw_reset_dma;
            for (i = 0; i < K*WORDS_LINE; i = i + 1) dst_mem[i] = 32'hDEAD_BEEF;

            // program geometry: SA=0, DA=0, full HSIZE, VSIZE=K, contiguous stride
            axi_lite_write(32'h0000_0008, 32'h0000_0000);            // MM2S_SA
            axi_lite_write(32'h0000_000C, {16'h0, HSIZE_B});         // MM2S_HSIZE
            axi_lite_write(32'h0000_0010, K[15:0]);                  // MM2S_VSIZE
            axi_lite_write(32'h0000_0014, {16'h0, STRIDE_B});        // MM2S_STRIDE
            axi_lite_write(32'h0000_0038, 32'h0000_0000);            // S2MM_DA
            axi_lite_write(32'h0000_003C, {16'h0, HSIZE_B});         // S2MM_HSIZE
            axi_lite_write(32'h0000_0040, K[15:0]);                  // S2MM_VSIZE
            axi_lite_write(32'h0000_0044, {16'h0, STRIDE_B});        // S2MM_STRIDE

            // arm counters
            @(negedge clk);
            t_run=0; t_first_ar=0; t_first_aw=0; t_first_stream=0;
            t_lastR=0; t_lastW=0; t_ioc=0; mm2s_rbeats=0; s2mm_wbeats=0;
            bench_done=0; measuring=1'b1;

            // start both channels (run=1, IOC_irq_en=1)
            axi_lite_write(32'h0000_0030, 32'h0000_1001);  // S2MM run (arm sink first)
            axi_lite_write(32'h0000_0000, 32'h0000_1001);  // MM2S run

            // wait frame complete (cycle-exact IOC capture sets bench_done)
            wait (bench_done);
            @(posedge clk);
            measuring = 1'b0;

            // store results
            nwords           = K*WORDS_LINE;
            kval[idx]        = K;
            cyc_frame[idx]   = t_ioc - t_run;
            rbeats_a[idx]    = mm2s_rbeats;
            wbeats_a[idx]    = s2mm_wbeats;
            rspan_a[idx]     = t_lastR - t_first_ar + 1;
            wspan_a[idx]     = t_lastW - t_first_aw + 1;
            lat_ar_a[idx]    = t_first_ar - t_run;
            lat_str_a[idx]   = t_first_stream - t_run;
            reff_a[idx]      = (rspan_a[idx] > 0) ? (mm2s_rbeats*1.0)/rspan_a[idx] : 0.0;
            weff_a[idx]      = (wspan_a[idx] > 0) ? (s2mm_wbeats*1.0)/wspan_a[idx] : 0.0;

            // correctness (H1): dst == src for the whole reduced frame + checksum
            mism = 0;
            for (i = 0; i < nwords; i = i + 1)
                if (dst_mem[i] !== src_mem[i]) mism = mism + 1;
            cs_src = checksum(1'b0, nwords);
            cs_dst = checksum(1'b1, nwords);

            $display("\n[%0t] ---- RUN %0d : K=%0d lines (full HSIZE=%0d B) ----",
                     $time, idx, K, HSIZE_B);
            $display("  beats: read=%0d write=%0d (expect %0d)", mm2s_rbeats, s2mm_wbeats, nwords);
            $display("  cycles/frame (run->IOC) = %0d", cyc_frame[idx]);
            $display("  read  eff = %0d/%0d = %0.4f", mm2s_rbeats, rspan_a[idx], reff_a[idx]);
            $display("  write eff = %0d/%0d = %0.4f", s2mm_wbeats, wspan_a[idx], weff_a[idx]);
            $display("  latency: run->AR=%0d  run->firstStream=%0d", lat_ar_a[idx], lat_str_a[idx]);
            $display("  CRC src=%08h dst=%08h  mismatches=%0d", cs_src, cs_dst, mism);
            if (mism != 0 || cs_src !== cs_dst)
                $fatal(1, "[%0t] CORRECTNESS FAIL (K=%0d): %0d mismatches", $time, K, mism);
            if (mm2s_rbeats != nwords || s2mm_wbeats != nwords)
                $fatal(1, "[%0t] BEAT COUNT MISMATCH (K=%0d)", $time, K);
            $display("  -> RUN %0d PASS", idx);
        end
    endtask

    // =========================================================================
    // Main stimulus
    // =========================================================================
    integer i, r, fh;
    // regression accumulators
    real n, sumK, sumC, sumKC, sumKK, slope, intercept, meanC, ss_res, ss_tot, pred, r2;
    real cyc_full, ftime_ns, mbps, fps, bytes_frame;

    initial begin
        // counter pattern (geometry-only metrics don't need real pixels; CRC still valid).
        // For real-pixel runs: generate frame.hex (tools/gen_frame_hex.py) and uncomment below.
        for (i = 0; i < MEM_WORDS; i = i + 1) begin
            src_mem[i] = 32'hC0DE_0000 ^ i;
            dst_mem[i] = 32'hDEAD_BEEF;
        end
        // $readmemh("frame.hex", src_mem);

        s_axil_awaddr=0; s_axil_awvalid=0; s_axil_wdata=0; s_axil_wstrb=0; s_axil_wvalid=0;
        s_axil_bready=0; s_axil_araddr=0; s_axil_arvalid=0; s_axil_rready=0;
        measuring=0; bench_done=0;

        rst_n=1'b0; repeat(5) @(posedge clk); @(negedge clk); rst_n=1'b1; repeat(5) @(posedge clk);

        $display("\n[%0t] ===== Tier-A benchmark: DDR_OPEN_LAT=%0d, HSIZE=%0d B, sweep K={8,16,32,64} =====",
                 $time, DDR_OPEN_LAT, HSIZE_B);

        run_bench(8,  0);
        run_bench(16, 1);
        run_bench(32, 2);
        run_bench(64, 3);

        // ---------------- least-squares linear fit cycles(K)=intercept+slope*K --------
        n=NRUN; sumK=0; sumC=0; sumKC=0; sumKK=0;
        for (r=0; r<NRUN; r=r+1) begin
            sumK  = sumK  + kval[r];
            sumC  = sumC  + cyc_frame[r];
            sumKC = sumKC + kval[r]*cyc_frame[r];
            sumKK = sumKK + kval[r]*kval[r];
        end
        slope     = (n*sumKC - sumK*sumC) / (n*sumKK - sumK*sumK);
        intercept = (sumC - slope*sumK) / n;
        meanC = sumC/n; ss_res=0; ss_tot=0;
        for (r=0; r<NRUN; r=r+1) begin
            pred   = intercept + slope*kval[r];
            ss_res = ss_res + (cyc_frame[r]-pred)*(cyc_frame[r]-pred);
            ss_tot = ss_tot + (cyc_frame[r]-meanC)*(cyc_frame[r]-meanC);
        end
        r2 = (ss_tot > 0.0) ? (1.0 - ss_res/ss_tot) : 1.0;

        // ---------------- extrapolate to full 1080-line frame -------------------------
        cyc_full    = intercept + slope*FULL_VSIZE;
        ftime_ns    = cyc_full * 10.0;                 // 10 ns/cycle @100 MHz
        bytes_frame = WORDS_LINE*4.0*FULL_VSIZE;       // 8,294,400 B
        mbps        = bytes_frame*1000.0 / ftime_ns;   // decimal MB/s
        fps         = 1.0e9 / ftime_ns;

        $display("\n[%0t] ================= EXTRAPOLATION (Tier-A, DDR-ideal) =================", $time);
        $display("  fit: cycles(K) = %0.2f + %0.3f * K     R^2 = %0.6f", intercept, slope, r2);
        $display("  per-line cycles (slope)     = %0.3f", slope);
        $display("  one-time overhead (intercept)= %0.2f", intercept);
        $display("  cycles/frame @1080 lines    = %0.1f", cyc_full);
        $display("  frame time  @100 MHz        = %0.4f ms", ftime_ns/1.0e6);
        $display("  EXTRAPOLATED throughput     = %0.1f MB/s   (DDR-ideal ceiling)", mbps);
        $display("  EXTRAPOLATED FPS            = %0.2f", fps);
        $display("  real-time @FullHD30 budget  = 33.33 ms  -> %s",
                 (ftime_ns/1.0e6 <= 33.33) ? "PASS (margin)" : "FAIL");
        if (r2 < 0.999)
            $display("  ** WARNING: R^2 < 0.999 -> model non-linear, investigate before trusting!");

        // ---------------- write report file -------------------------------------------
        fh = $fopen("reports/bench_tierA.txt", "w");
        if (fh) begin
            $fdisplay(fh, "# Tier-A RTL benchmark  (axi_dmac_top, Verilog sim)");
            $fdisplay(fh, "# DDR_OPEN_LAT=%0d cycles, HSIZE=%0d B, clock=100 MHz (10 ns)", DDR_OPEN_LAT, HSIZE_B);
            $fdisplay(fh, "# NOTE: DDR modeled as open-latency-N then 1 beat/cycle = UPPER BOUND");
            $fdisplay(fh, "#       (omits refresh + HP0/HP1 contention). Absolute MB/s from Tier B only.");
            $fdisplay(fh, "");
            $fdisplay(fh, "K_lines  cycles_frame  rbeats  wbeats  read_eff  write_eff  run2AR  run2stream");
            for (r=0; r<NRUN; r=r+1)
                $fdisplay(fh, "%7d  %12d  %6d  %6d  %8.4f  %9.4f  %6d  %10d",
                          kval[r], cyc_frame[r], rbeats_a[r], wbeats_a[r],
                          reff_a[r], weff_a[r], lat_ar_a[r], lat_str_a[r]);
            $fdisplay(fh, "");
            $fdisplay(fh, "fit cycles(K) = %0.3f + %0.4f*K   R^2=%0.6f", intercept, slope, r2);
            $fdisplay(fh, "extrapolated @1080 lines: %0.1f cycles = %0.4f ms", cyc_full, ftime_ns/1.0e6);
            $fdisplay(fh, "extrapolated throughput  : %0.1f MB/s (DDR-ideal)", mbps);
            $fdisplay(fh, "extrapolated FPS         : %0.2f", fps);
            $fdisplay(fh, "real-time @FullHD30 (<=33.33 ms): %s", (ftime_ns/1.0e6 <= 33.33) ? "PASS" : "FAIL");
            $fclose(fh);
            $display("\n  report written: reports/bench_tierA.txt");
        end else begin
            $display("\n  (could not open reports/bench_tierA.txt - check working dir)");
        end

        $display("\n[%0t] ===== Tier-A benchmark COMPLETE =====\n", $time);
        $finish;
    end

    // Watchdog: 64 full-width lines * 4 runs is heavy; allow plenty of sim time.
    initial begin
        #200_000_000;
        $display("[%0t] WATCHDOG: simulation exceeded 200 ms", $time);
        $fatal(1, "Watchdog timeout");
    end

endmodule
