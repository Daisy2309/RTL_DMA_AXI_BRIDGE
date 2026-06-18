`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 06/05/2026 09:57:08 PM
// Design Name: 
// Module Name: mm2s_engine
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
// Module: mm2s_engine
// Description: Memory-to-Stream DMA engine. Reads 2D image data from DDR
//   memory via AXI4-Full master interface and outputs pixel data as an
//   AXI4-Stream. Handles 4KB boundary splitting, STRIDE-based line addressing,
//   and generates interrupt on frame completion.
//
// FSM States:
//   IDLE        - Waiting for run command
//   PREP_ADDR   - Calculate burst length respecting 4KB boundary
//   ISSUE_ADDR  - Drive ARVALID, wait for ARREADY
//   READ_DATA   - Receive read data beats into output FIFO
//   CHECK_LINE  - Determine if line is complete
//   UPDATE_LINE - Advance to next line using STRIDE
//=============================================================================

module mm2s_engine #(
    parameter ADDR_WIDTH      = 32,
    parameter DATA_WIDTH      = 32,
    parameter MAX_BURST       = 16,
    parameter FIFO_DEPTH      = 64,
    parameter FIFO_ADDR_WIDTH = 6  // must equal log2(FIFO_DEPTH)
) (
    input  wire clk,
    input  wire rst_n,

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
    output reg                   stat_ioc,     // Pulse: frame done
    output reg                   stat_decerr,  // Pulse: decode error
    output reg                   stat_slverr,  // Pulse: slave error

    //----------------------------------------------------------------------
    // AXI4-Full Master - Read channels only
    //----------------------------------------------------------------------
    // AR channel
    output reg  [ADDR_WIDTH-1:0] m_axi_araddr,
    output reg  [7:0]            m_axi_arlen,
    output reg  [2:0]            m_axi_arsize,
    output reg  [1:0]            m_axi_arburst, // Always INCR = 2'b01
    output reg                   m_axi_arvalid,
    input  wire                  m_axi_arready,
    // R channel
    input  wire [DATA_WIDTH-1:0] m_axi_rdata,
    input  wire [1:0]            m_axi_rresp,
    input  wire                  m_axi_rlast,
    input  wire                  m_axi_rvalid,
    output wire                  m_axi_rready,

    //----------------------------------------------------------------------
    // AXI4-Stream Master Output
    //----------------------------------------------------------------------
    output wire [DATA_WIDTH-1:0] m_axis_tdata,
    output wire                  m_axis_tvalid,
    output wire                  m_axis_tlast,
    input  wire                  m_axis_tready
);

    localparam BYTES_PER_BEAT = DATA_WIDTH / 8;

    //----------------------------------------------------------------------
    // FSM state encoding
    //----------------------------------------------------------------------
    localparam [2:0]
        ST_IDLE        = 3'd0,
        ST_PREP_ADDR   = 3'd1,
        ST_ISSUE_ADDR  = 3'd2,
        ST_READ_DATA   = 3'd3,
        ST_CHECK_LINE  = 3'd4,
        ST_UPDATE_LINE = 3'd5;

    reg [2:0] state, next_state;

    //----------------------------------------------------------------------
    // Internal counters and address registers
    //----------------------------------------------------------------------
    reg [ADDR_WIDTH-1:0] line_addr;      // Base address of current line
    reg [ADDR_WIDTH-1:0] cur_addr;       // Current burst address within line
    reg [15:0]           line_bytes_rem; // Bytes remaining in current line
    reg [15:0]           lines_rem;      // Lines remaining in frame

    //----------------------------------------------------------------------
    // 4KB boundary prep pipeline
    //----------------------------------------------------------------------
    wire [ADDR_WIDTH-1:0] prep_addr;
    wire [7:0]            prep_burst_len;
    wire [2:0]            prep_burst_size;
    wire                  prep_valid;

    reg                   prep_in_valid;

    addr_prep_4kb #(
        .ADDR_WIDTH (ADDR_WIDTH),
        .DATA_WIDTH (DATA_WIDTH),
        .MAX_BURST  (MAX_BURST)
    ) u_prep (
        .clk           (clk),
        .rst_n         (rst_n),
        .i_addr        (cur_addr),
        .i_bytes_rem   (line_bytes_rem),
        .i_valid       (prep_in_valid),
        .o_addr        (prep_addr),
        .o_burst_len   (prep_burst_len),
        .o_burst_size  (prep_burst_size),
        .o_valid       (prep_valid)
    );

    //----------------------------------------------------------------------
    // Output FIFO (decouples read bus from stream output)
    //----------------------------------------------------------------------
    reg                  fifo_wr_valid;
    wire                 fifo_wr_ready;
    reg                  fifo_wr_last;
    reg [DATA_WIDTH-1:0] fifo_wr_data_r;

    axi_stream_fifo #(
        .DATA_WIDTH (DATA_WIDTH),
        .DEPTH      (FIFO_DEPTH),
        .ADDR_WIDTH (FIFO_ADDR_WIDTH)
    ) u_fifo (
        .clk        (clk),
        .rst_n      (rst_n),
        .flush      (sw_reset),

        // Write (s_axis) - from AXI R channel into FIFO
        .s_axis_tdata  (fifo_wr_data_r),
        .s_axis_tkeep  ({BYTES_PER_BEAT{1'b1}}),
        .s_axis_tvalid (fifo_wr_valid),
        .s_axis_tready (fifo_wr_ready),
        .s_axis_tlast  (fifo_wr_last),
        .s_axis_tuser  (1'b0),
        .s_axis_tid    (1'b0),
        .s_axis_tdest  (1'b0),

        // Read (m_axis) - to stream output
        .m_axis_tdata  (m_axis_tdata),
        .m_axis_tkeep  (),
        .m_axis_tvalid (m_axis_tvalid),
        .m_axis_tready (m_axis_tready),
        .m_axis_tlast  (m_axis_tlast),
        .m_axis_tuser  (),
        .m_axis_tid    (),
        .m_axis_tdest  ()
    );

    // AXI read data accepted when FIFO has space
    assign m_axi_rready = fifo_wr_ready;

    //----------------------------------------------------------------------
    // Last beat of frame: on final line, final beat of that line
    //----------------------------------------------------------------------
    wire is_last_beat_of_frame;
    assign is_last_beat_of_frame = (lines_rem == 16'h0) &&
                                   (line_bytes_rem <= BYTES_PER_BEAT) &&
                                   m_axi_rvalid && fifo_wr_ready;

    //----------------------------------------------------------------------
    // FSM - Sequential
    //----------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || sw_reset)
            state <= ST_IDLE;
        else
            state <= next_state;
    end

    //----------------------------------------------------------------------
    // FSM - Combinatorial next state
    //----------------------------------------------------------------------
    always @(*) begin
        next_state = state;
        case (state)
            ST_IDLE:
                if (run) next_state = ST_PREP_ADDR;

            ST_PREP_ADDR:
                if (prep_valid) next_state = ST_ISSUE_ADDR;

            ST_ISSUE_ADDR:
                if (m_axi_arvalid && m_axi_arready) next_state = ST_READ_DATA;

            ST_READ_DATA:
                if (m_axi_rvalid && m_axi_rready && m_axi_rlast)
                    next_state = ST_CHECK_LINE;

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

    //----------------------------------------------------------------------
    // FSM - Datapath
    //----------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || sw_reset) begin
            line_addr        <= {ADDR_WIDTH{1'b0}};
            cur_addr         <= {ADDR_WIDTH{1'b0}};
            line_bytes_rem   <= 16'h0;
            lines_rem        <= 16'h0;
            m_axi_araddr     <= {ADDR_WIDTH{1'b0}};
            m_axi_arlen      <= 8'h0;
            m_axi_arsize     <= 3'b010;
            m_axi_arburst    <= 2'b01; // INCR
            m_axi_arvalid    <= 1'b0;
            prep_in_valid    <= 1'b0;
            fifo_wr_valid    <= 1'b0;
            fifo_wr_last     <= 1'b0;
            fifo_wr_data_r   <= {DATA_WIDTH{1'b0}};
            stat_halted      <= 1'b1;
            stat_idle        <= 1'b1;
            stat_ioc         <= 1'b0;
            stat_decerr      <= 1'b0;
            stat_slverr      <= 1'b0;
        end else begin
            // Default pulse clears
            stat_ioc    <= 1'b0;
            stat_decerr <= 1'b0;
            stat_slverr <= 1'b0;
            prep_in_valid <= 1'b0;

            // FIFO write follows AXI R channel.
            // fifo_wr_data_r captures rdata at handshake time so it stays
            // aligned with the registered fifo_wr_valid one cycle later.
            fifo_wr_valid <= m_axi_rvalid && m_axi_rready;
            fifo_wr_last  <= is_last_beat_of_frame;
            if (m_axi_rvalid && m_axi_rready)
                fifo_wr_data_r <= m_axi_rdata;

            // Error detection
            if (m_axi_rvalid && m_axi_rready) begin
                if (m_axi_rresp == 2'b11) stat_decerr <= 1'b1;
                if (m_axi_rresp == 2'b10) stat_slverr <= 1'b1;
            end

            case (state)
                //----------------------------------------------------------
                ST_IDLE: begin
                    stat_halted     <= ~run;
                    stat_idle       <= 1'b1;
                    m_axi_arvalid   <= 1'b0;
                    if (run) begin
                        line_addr      <= cfg_sa;
                        cur_addr       <= cfg_sa;
                        line_bytes_rem <= cfg_hsize;
                        lines_rem      <= cfg_vsize - 1'b1;
                        stat_idle      <= 1'b0;
                        stat_halted     <= 1'b0;
                        prep_in_valid   <= 1'b1;
                    end
                end
                //----------------------------------------------------------
                ST_PREP_ADDR: begin
                    prep_in_valid <= 1'b1;
                end
                //----------------------------------------------------------
                ST_ISSUE_ADDR: begin
                    prep_in_valid <= 1'b0;
                    if (prep_valid && !m_axi_arvalid) begin
                        m_axi_araddr  <= prep_addr;
                        m_axi_arlen   <= prep_burst_len;
                        m_axi_arsize  <= prep_burst_size;
                        m_axi_arvalid <= 1'b1;
                    end
                    if (m_axi_arvalid && m_axi_arready)
                        m_axi_arvalid <= 1'b0;
                end
                //----------------------------------------------------------
                ST_READ_DATA: begin
                    if (m_axi_rvalid && m_axi_rready) begin
                        // Advance address and byte counters
                        cur_addr <= cur_addr + BYTES_PER_BEAT;
                        if (line_bytes_rem >= BYTES_PER_BEAT)
                            line_bytes_rem <= line_bytes_rem - BYTES_PER_BEAT;
                        else
                            line_bytes_rem <= 16'h0;
                    end
                end
                //----------------------------------------------------------
                ST_CHECK_LINE: begin
                    if (line_bytes_rem > 16'h0)
                        prep_in_valid <= 1'b1; // Continue same line
                end
                //----------------------------------------------------------
                ST_UPDATE_LINE: begin
                    line_addr      <= line_addr + cfg_stride;
                    cur_addr       <= line_addr + cfg_stride;
                    line_bytes_rem <= cfg_hsize;
                    if (lines_rem > 16'h0) begin
                        lines_rem     <= lines_rem - 1'b1;
                        prep_in_valid <= 1'b1;
                    end else begin
                        // Frame complete
                        stat_ioc <= 1'b1;
                        if (cfg_circular && run) begin
                            // Auto-restart: reload geometry and begin the next frame
                            line_addr      <= cfg_sa;
                            cur_addr       <= cfg_sa;
                            line_bytes_rem <= cfg_hsize;
                            lines_rem      <= cfg_vsize - 1'b1;
                            prep_in_valid  <= 1'b1;
                        end else begin
                            stat_idle     <= 1'b1;
                            stat_halted   <= ~run;
                            prep_in_valid <= 1'b0;
                        end
                    end
                end
            endcase
        end
    end

endmodule
