`timescale 1ns / 1ps
//==============================================================================
// Module: s2mm_engine (Fully Fixed & Optimized)
//
// Description: Stream-to-Memory DMA engine. Receives pixel data from an
//    AXI4-Stream slave interface and writes it into DDR memory via AXI4-Full
//    master interface using 2D addressing (HSIZE/VSIZE/STRIDE).
//
// Refined Fixes:
//    - Fixed compiler syntax error: Removed m_axi_wlast assignment from always block.
//    - Fixed AXI4 Protocol Violation (WLAST): Removed m_axi_wready dependency to prevent deadlock.
//    - Fixed AXI4 Protocol Violation (WVALID Leak): Ensured WVALID drops properly at burst end.
//    - Optimized Hardware: Eliminated 16x16 multiplier and 32-bit total_bytes_rem counter.
//==============================================================================

module s2mm_engine #(
    parameter ADDR_WIDTH       = 32,
    parameter DATA_WIDTH       = 32,
    parameter MAX_BURST        = 256,
    parameter FIFO_DEPTH       = 512,
    parameter FIFO_ADDR_WIDTH  = 9, // must equal log2(FIFO_DEPTH); FIFO_DEPTH > MAX_BURST required
    parameter MAX_OUTSTANDING  = 4
) (
    input  wire clk,
    input  wire rst_n,
    input  wire clr_ioc,

    // CSR interface
    input  wire                  run,
    input  wire                  sw_reset,
    input  wire                  cfg_circular, // Auto-restart next frame from cfg_sa on completion
    input  wire [ADDR_WIDTH-1:0] cfg_sa,
    input  wire [15:0]           cfg_hsize,
    input  wire [15:0]           cfg_vsize,
    input  wire [15:0]           cfg_stride,

    // Status to CSR
    output reg                   stat_halted,
    output reg                   stat_idle,
    output reg                   stat_ioc,
    output reg                   stat_decerr,
    output reg                   stat_slverr,
    output reg                   stat_lenerr,

    // AXI4-Full Master - Write channels
    output reg  [ADDR_WIDTH-1:0] m_axi_awaddr,
    output reg  [7:0]            m_axi_awlen,
    output reg  [2:0]            m_axi_awsize,
    output reg  [1:0]            m_axi_awburst,
    output reg                   m_axi_awvalid,
    input  wire                  m_axi_awready,
    
    output wire [DATA_WIDTH-1:0] m_axi_wdata,
    output wire [DATA_WIDTH/8-1:0] m_axi_wstrb,
    output wire                  m_axi_wlast,   
    output reg                   m_axi_wvalid,
    input  wire                  m_axi_wready,
    
    input  wire [1:0]            m_axi_bresp,
    input  wire                  m_axi_bvalid,
    output reg                   m_axi_bready,

    // AXI4-Stream Slave Input
    input  wire [DATA_WIDTH-1:0] s_axis_tdata,
    input  wire                  s_axis_tvalid,
    input  wire                  s_axis_tlast,
    output wire                  s_axis_tready
);

    // Local parameters
    localparam BYTES_PER_BEAT = DATA_WIDTH / 8;
    localparam AXI_RESP_OKAY   = 2'b00;
    localparam AXI_RESP_EXOKAY = 2'b01;
    localparam AXI_RESP_SLVERR = 2'b10;
    localparam AXI_RESP_DECERR = 2'b11;

    // FSM state encoding
    localparam [2:0]
        ST_IDLE        = 3'd0,
        ST_PREP_ADDR   = 3'd1,
        ST_WAIT_FIFO   = 3'd2,
        ST_ISSUE_ADDR  = 3'd3,
        ST_WRITE_DATA  = 3'd4,
        ST_WAIT_B      = 3'd5,
        ST_CHECK_LINE  = 3'd6,
        ST_UPDATE_LINE = 3'd7;

    reg [2:0] state, next_state;

    // Internal counters and address registers
    reg [ADDR_WIDTH-1:0] line_addr;
    reg [ADDR_WIDTH-1:0] cur_addr;
    reg [15:0]           line_bytes_rem;
    reg [15:0]           lines_rem;
    reg                  run_d;          // Delayed run for rising-edge start detect

    // Sub-module connections
    wire [ADDR_WIDTH-1:0] prep_addr;
    wire [7:0]            prep_burst_len;
    wire [2:0]            prep_burst_size;
    wire                  prep_valid;
    reg                   prep_in_valid;

    addr_prep_4kb #(
        .ADDR_WIDTH (ADDR_WIDTH),
        .DATA_WIDTH (DATA_WIDTH),
        .MAX_BURST  (MAX_BURST)
    ) u_prep_wr (
        .clk          (clk),
        .rst_n        (rst_n),
        .i_addr       (cur_addr),
        .i_bytes_rem  (line_bytes_rem),
        .i_valid      (prep_in_valid),
        .o_addr       (prep_addr),
        .o_burst_len  (prep_burst_len),
        .o_burst_size (prep_burst_size),
        .o_valid      (prep_valid)
    );

    // FIFO connections
    wire                      fifo_wr_ready;
    wire                      fifo_rd_valid;
    wire [DATA_WIDTH-1:0]     fifo_rd_data;
    wire                      fifo_rd_last;
    wire [BYTES_PER_BEAT-1:0] fifo_rd_keep;
    wire [FIFO_ADDR_WIDTH:0]  fifo_occupancy;
    wire                      fifo_rd_ready;

    assign fifo_rd_ready = (state == ST_WRITE_DATA) && m_axi_wvalid && m_axi_wready;

    axi_stream_fifo #(
        .DATA_WIDTH (DATA_WIDTH),
        .DEPTH      (FIFO_DEPTH),
        .ADDR_WIDTH (FIFO_ADDR_WIDTH)
    ) u_fifo (
        .clk            (clk),
        .rst_n          (rst_n),
        .flush          (sw_reset),
        .s_axis_tdata   (s_axis_tdata),
        .s_axis_tkeep   ({BYTES_PER_BEAT{1'b1}}),
        .s_axis_tvalid  (s_axis_tvalid),
        .s_axis_tready  (fifo_wr_ready),
        .s_axis_tlast   (s_axis_tlast),
        .s_axis_tuser   (1'b0),
        .s_axis_tid     (1'b0),
        .s_axis_tdest   (1'b0),
        .m_axis_tdata   (fifo_rd_data),
        .m_axis_tkeep   (fifo_rd_keep),
        .m_axis_tvalid  (fifo_rd_valid),
        .m_axis_tready  (fifo_rd_ready),
        .m_axis_tlast   (fifo_rd_last),
        .m_axis_tuser   (),
        .m_axis_tid     (),
        .m_axis_tdest   (),
        .fifo_occupancy (fifo_occupancy)
    );

    assign s_axis_tready = fifo_wr_ready;
    assign m_axi_wdata   = fifo_rd_data;
    assign m_axi_wstrb   = fifo_rd_keep;

    // Burst tracking
    reg [8:0] burst_beats_left;    
    reg       write_burst_active;

    assign m_axi_wlast = write_burst_active && (burst_beats_left == 9'd1) && m_axi_wvalid;

    wire [8:0] required_beats;
    assign required_beats = {1'b0, prep_burst_len} + 9'd1;

    // Outstanding burst counter
    wire aw_accepted;
    wire b_accepted;
    assign aw_accepted = m_axi_awvalid && m_axi_awready;
    assign b_accepted  = m_axi_bvalid  && m_axi_bready;

    reg [7:0] outstanding_cnt;

    // Sync reset (co y, khac quy uoc async): cac reg engine nam trong cone to
    // hop lai chan dieu khien BRAM cua u_fifo qua handshake (fifo_rd_ready =
    // state & m_axi_wvalid & m_axi_wready). Async se vi pham DRC REQP-1839.
    // rst_n da dong bo voi clk (proc_sys_reset) -> hanh vi tuong duong.
    always @(posedge clk) begin
        if (!rst_n || sw_reset) begin
            outstanding_cnt <= 8'h0;
        end else begin
            case ({aw_accepted, b_accepted})
                2'b10:   outstanding_cnt <= outstanding_cnt + 8'd1;
                // Guard against underflow: a stray/late B response (e.g. a burst
                // from before sw_reset that lands after the counter was cleared)
                // must not wrap 0 -> 0xFF, which would trap the FSM in ST_WAIT_B
                // forever (outstanding_cnt >= MAX_OUTSTANDING stays true).
                2'b01:   outstanding_cnt <= (outstanding_cnt > 8'h0) ? outstanding_cnt - 8'd1 : 8'h0;
                default: outstanding_cnt <= outstanding_cnt;
            endcase
        end
    end

    // WVALID logic
    wire wvalid_set;
    wire wvalid_clear;
    assign wvalid_set   = (state == ST_WRITE_DATA) && fifo_rd_valid && write_burst_active && !m_axi_wvalid;
    assign wvalid_clear = m_axi_wvalid && m_axi_wready;

    always @(posedge clk) begin   // sync reset - xem ghi chu o khoi outstanding_cnt
        if (!rst_n || sw_reset) begin
            m_axi_wvalid <= 1'b0;
        end else begin
            if (wvalid_set) begin
                m_axi_wvalid <= 1'b1;
            end else if (wvalid_clear) begin
                if ((burst_beats_left == 9'd1) || !fifo_rd_valid || (state != ST_WRITE_DATA))
                    m_axi_wvalid <= 1'b0;
            end else if (state != ST_WRITE_DATA) begin
                m_axi_wvalid <= 1'b0;
            end
        end
    end

    // FSM Sequential
    always @(posedge clk) begin   // sync reset - xem ghi chu o khoi outstanding_cnt
        if (!rst_n || sw_reset)
            state <= ST_IDLE;
        else
            state <= next_state;
    end

    // FSM Combinatorial (Sử dụng always @(*) của Verilog-2000)
    always @(*) begin
        next_state = state;
        case (state)
            ST_IDLE:
                // Reject a frame with zero geometry: cfg_vsize-1 would underflow
                // to 0xFFFF and cfg_hsize=0 would drive a bogus 256-beat burst.
                if (run && !run_d && (cfg_hsize != 16'h0) && (cfg_vsize != 16'h0))
                    next_state = ST_PREP_ADDR;
            ST_PREP_ADDR:
                if (prep_valid) next_state = ST_WAIT_FIFO;
            ST_WAIT_FIFO:
                if (fifo_occupancy >= {7'd0, required_beats}) next_state = ST_ISSUE_ADDR;
            ST_ISSUE_ADDR:
                if (m_axi_awvalid && m_axi_awready) next_state = ST_WRITE_DATA;
            ST_WRITE_DATA:
                if (!write_burst_active) begin
                    if (outstanding_cnt >= MAX_OUTSTANDING)
                        next_state = ST_WAIT_B;
                    else
                        next_state = ST_CHECK_LINE;
                end
            ST_WAIT_B:
                if (outstanding_cnt < MAX_OUTSTANDING) next_state = ST_CHECK_LINE;
            ST_CHECK_LINE:
                if (line_bytes_rem == 16'h0)
                    next_state = ST_UPDATE_LINE;
                else
                    next_state = ST_PREP_ADDR;
            ST_UPDATE_LINE:
                if (lines_rem == 16'h0)
                    next_state = (cfg_circular && run) ? ST_PREP_ADDR : ST_IDLE;
                else
                    next_state = ST_PREP_ADDR;
            default: next_state = ST_IDLE;
        endcase
    end

    // FSM Datapath
    always @(posedge clk) begin   // sync reset - xem ghi chu o khoi outstanding_cnt
        if (!rst_n || sw_reset) begin
            line_addr          <= 0;
            cur_addr           <= 0;
            line_bytes_rem     <= 16'h0;
            lines_rem          <= 16'h0;
            m_axi_awaddr       <= 0;
            m_axi_awlen        <= 8'h0;
            m_axi_awsize       <= 3'b010;
            m_axi_awburst      <= 2'b01;   
            m_axi_awvalid      <= 1'b0;
            prep_in_valid      <= 1'b0;
            burst_beats_left   <= 9'h0;
            write_burst_active <= 1'b0;
            m_axi_bready       <= 1'b1;   
            stat_halted        <= 1'b1;
            stat_idle          <= 1'b1;
            stat_ioc           <= 1'b0;
            stat_decerr        <= 1'b0;
            stat_slverr        <= 1'b0;
            stat_lenerr        <= 1'b0;
            run_d              <= 1'b0;
        end else begin
            prep_in_valid <= 1'b0;

            // Track run for rising-edge frame trigger (one frame per run assertion)
            run_d <= run;
            // All stat_* are one-shot pulses (see dmac_csr.v "Pulse: (clk_dma domain)"
            // comments) consumed by an edge-triggered CDC toggle synchronizer; they
            // must default low every cycle, not stay asserted as a level.
            stat_ioc    <= 1'b0;
            stat_decerr <= 1'b0;
            stat_slverr <= 1'b0;
            stat_lenerr <= 1'b0;

            if (b_accepted) begin
                if (m_axi_bresp == AXI_RESP_DECERR) stat_decerr <= 1'b1;
                if (m_axi_bresp == AXI_RESP_SLVERR) stat_slverr <= 1'b1;
            end

            if (clr_ioc) begin
                stat_ioc    <= 1'b0;
                stat_decerr <= 1'b0;
                stat_slverr <= 1'b0;
                stat_lenerr <= 1'b0;
            end

            case (state)
                ST_IDLE: begin
                    stat_halted        <= ~run;
                    stat_idle          <= 1'b1;
                    m_axi_awvalid      <= 1'b0;
                    write_burst_active <= 1'b0;

                    // Launch a frame only on the rising edge of run so a
                    // non-circular transfer runs exactly once per run assertion.
                    // Zero geometry is rejected (see next_state guard) to avoid
                    // vsize-1 underflow and a zero-length burst.
                    if (run && !run_d && (cfg_hsize != 16'h0) && (cfg_vsize != 16'h0)) begin
                        line_addr       <= cfg_sa;
                        cur_addr        <= cfg_sa;
                        line_bytes_rem  <= cfg_hsize;
                        lines_rem       <= cfg_vsize - 16'd1;
                        stat_idle       <= 1'b0;
                        stat_halted     <= 1'b0;
                        prep_in_valid   <= 1'b1;  
                    end
                end

                ST_PREP_ADDR: begin
                    prep_in_valid <= 1'b1;
                end

                ST_WAIT_FIFO: begin
                    // Waiting
                end

                ST_ISSUE_ADDR: begin
                    if (!m_axi_awvalid) begin
                        m_axi_awaddr  <= prep_addr;
                        m_axi_awlen   <= prep_burst_len;
                        m_axi_awsize  <= prep_burst_size;
                        m_axi_awvalid <= 1'b1;
                    end

                    if (aw_accepted) begin
                        m_axi_awvalid      <= 1'b0;
                        burst_beats_left   <= {1'b0, prep_burst_len} + 9'd1;
                        write_burst_active <= 1'b1;
                    end
                end

                ST_WRITE_DATA: begin
                    if (fifo_rd_ready) begin
                        cur_addr <= cur_addr + BYTES_PER_BEAT;

                        if (line_bytes_rem >= BYTES_PER_BEAT)
                            line_bytes_rem <= line_bytes_rem - BYTES_PER_BEAT;
                        else
                            line_bytes_rem <= 16'h0;

                        if (burst_beats_left > 9'd0)
                            burst_beats_left <= burst_beats_left - 9'd1;
                        if (burst_beats_left == 9'd1)
                            write_burst_active <= 1'b0;

                        if (fifo_rd_last && !((lines_rem == 16'h0) && (line_bytes_rem <= BYTES_PER_BEAT)))
                            stat_lenerr <= 1'b1; // AXI-Stream tlast arrived before HSIZE/VSIZE consumed
                    end
                end

                ST_CHECK_LINE: begin
                    if (line_bytes_rem > 16'h0)
                        prep_in_valid <= 1'b1;
                end

                ST_UPDATE_LINE: begin
                    line_addr      <= line_addr + cfg_stride;
                    cur_addr       <= line_addr + cfg_stride;
                    line_bytes_rem <= cfg_hsize;

                    if (lines_rem > 16'h0) begin
                        lines_rem     <= lines_rem - 16'd1;
                        prep_in_valid <= 1'b1;
                    end else begin
                        stat_ioc <= 1'b1;
                        if (cfg_circular && run) begin
                            // Auto-restart: reload geometry and begin the next frame
                            line_addr      <= cfg_sa;
                            cur_addr       <= cfg_sa;
                            line_bytes_rem <= cfg_hsize;
                            lines_rem      <= cfg_vsize - 16'd1;
                            prep_in_valid  <= 1'b1;
                        end else begin
                            stat_idle   <= 1'b1;
                            stat_halted <= ~run;
                        end
                    end
                end
            endcase
        end
    end

endmodule