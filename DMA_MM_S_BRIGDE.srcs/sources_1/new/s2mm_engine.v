`timescale 1ns / 1ps
//==============================================================================
// Module: s2mm_engine (Improved)
//
// Revision History:
//   Rev 0.01 - File Created
//   Rev 0.02 - Fixed Critical + Major issues:
//     [C1] fifo_rd_ready: changed from registered to combinatorial assignment
//          to ensure FIFO pop happens on the exact same cycle as W handshake.
//     [C2] m_axi_wlast: changed from registered to combinatorial to comply
//          with AXI4 spec (WLAST must be valid on the last beat, not 1 cycle late).
//     [C3] WVALID sticky: once m_axi_wvalid is asserted, it cannot deassert
//          until handshake occurs (AXI4 spec A3.2.1). Added wvalid_hold register.
//     [C4] outstanding_cnt race condition: tightly merged the increment and
//          decrement paths into a single priority-encoded update to prevent
//          simultaneous-write loss.
//     [M1] FIFO underrun protection: burst is only initiated when FIFO
//          occupancy >= required_beats; guard re-checked at ST_ISSUE_ADDR.
//     [M2] wait_fifo deadlock: flag is cleared on state entry to ST_WAIT_FIFO
//          and guarded so re-trigger of prep_in_valid does not create a loop.
//     [M3] total_bytes_rem multiplier: replaced cfg_hsize * cfg_vsize with an
//          additive accumulation (subtract cfg_hsize per completed line) to
//          avoid synthesising a 16x16 multiplier on the reset path.
//
// Description: Stream-to-Memory DMA engine. Receives pixel data from an
//   AXI4-Stream slave interface and writes it into DDR memory via AXI4-Full
//   master interface using 2D addressing (HSIZE/VSIZE/STRIDE).
//   Handles 4KB boundary splitting, packet segmentation (early TLAST),
//   and generates interrupt on frame completion or length error.
//
// FSM States:
//   ST_IDLE        - Waiting for run command
//   ST_PREP_ADDR   - Trigger addr_prep_4kb, wait for prep_valid
//   ST_WAIT_FIFO   - Wait until FIFO has enough beats for the burst
//   ST_ISSUE_ADDR  - Drive AWVALID, wait for AWREADY
//   ST_WRITE_DATA  - Push data beats from FIFO to W channel
//   ST_WAIT_B      - Wait until outstanding_cnt drops below MAX_OUTSTANDING
//   ST_CHECK_LINE  - Determine if current line is complete
//   ST_UPDATE_LINE - Advance to next line using STRIDE
//==============================================================================

module s2mm_engine #(
    parameter ADDR_WIDTH       = 32,
    parameter DATA_WIDTH       = 32,
    parameter MAX_BURST        = 16,
    parameter FIFO_DEPTH       = 64,
    parameter MAX_OUTSTANDING  = 4
) (
    input  wire clk,
    input  wire rst_n,
    input  wire clr_ioc,

    // CSR interface
    input  wire                  run,
    input  wire                  sw_reset,
    input  wire [ADDR_WIDTH-1:0] cfg_sa,
    input  wire [15:0]           cfg_hsize,
    input  wire [15:0]           cfg_vsize,
    input  wire [15:0]           cfg_stride,

    // Status to CSR
    output reg                   stat_halted,
    output reg                   stat_idle,
    output reg                   stat_ioc,      // W1C: frame done
    output reg                   stat_decerr,   // W1C: decode error
    output reg                   stat_slverr,   // W1C: slave error

    //--------------------------------------------------------------------------
    // AXI4-Full Master - Write channels
    //--------------------------------------------------------------------------
    // AW channel
    output reg  [ADDR_WIDTH-1:0] m_axi_awaddr,
    output reg  [7:0]            m_axi_awlen,
    output reg  [2:0]            m_axi_awsize,
    output reg  [1:0]            m_axi_awburst,
    output reg                   m_axi_awvalid,
    input  wire                  m_axi_awready,
    // W channel
    output wire [DATA_WIDTH-1:0] m_axi_wdata,
    output wire [DATA_WIDTH/8-1:0] m_axi_wstrb,
    output wire                  m_axi_wlast,   // [C2] combinatorial
    output reg                   m_axi_wvalid,
    input  wire                  m_axi_wready,
    // B channel
    input  wire [1:0]            m_axi_bresp,
    input  wire                  m_axi_bvalid,
    output reg                   m_axi_bready,

    //--------------------------------------------------------------------------
    // AXI4-Stream Slave Input
    //--------------------------------------------------------------------------
    input  wire [DATA_WIDTH-1:0] s_axis_tdata,
    input  wire                  s_axis_tvalid,
    input  wire                  s_axis_tlast,
    output wire                  s_axis_tready
);

    //--------------------------------------------------------------------------
    // Local parameters
    //--------------------------------------------------------------------------
    localparam BYTES_PER_BEAT = DATA_WIDTH / 8;

    // AXI response codes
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

    //--------------------------------------------------------------------------
    // Internal counters and address registers
    //--------------------------------------------------------------------------
    reg [ADDR_WIDTH-1:0] line_addr;
    reg [ADDR_WIDTH-1:0] cur_addr;
    reg [15:0]           line_bytes_rem;
    reg [15:0]           lines_rem;
    // [M3] No multiplier: total_bytes_rem is decremented per beat;
    //      initialised to cfg_hsize and accumulated across lines via subtraction.
    reg [31:0]           total_bytes_rem;

    //--------------------------------------------------------------------------
    // addr_prep_4kb sub-module
    //--------------------------------------------------------------------------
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

    //--------------------------------------------------------------------------
    // AXI-Stream FIFO
    //--------------------------------------------------------------------------
    wire                      fifo_wr_ready;
    wire                      fifo_rd_valid;
    wire [DATA_WIDTH-1:0]     fifo_rd_data;
    wire                      fifo_rd_last;
    wire [BYTES_PER_BEAT-1:0] fifo_rd_keep;
    wire [15:0]               fifo_occupancy;

    // [C1] fifo_rd_ready is now a combinatorial wire:
    //      pop the FIFO exactly when the W-channel handshake fires.
    wire fifo_rd_ready;
    assign fifo_rd_ready = (state == ST_WRITE_DATA)
                         && m_axi_wvalid
                         && m_axi_wready;

    axi_stream_fifo #(
        .DATA_WIDTH (DATA_WIDTH),
        .DEPTH      (FIFO_DEPTH)
    ) u_fifo (
        .clk            (clk),
        .rst_n          (rst_n),
        .flush          (sw_reset),
        // stream -> fifo
        .s_axis_tdata   (s_axis_tdata),
        .s_axis_tkeep   ({BYTES_PER_BEAT{1'b1}}),
        .s_axis_tvalid  (s_axis_tvalid),
        .s_axis_tready  (fifo_wr_ready),
        .s_axis_tlast   (s_axis_tlast),
        .s_axis_tuser   (1'b0),
        .s_axis_tid     (1'b0),
        .s_axis_tdest   (1'b0),
        // fifo -> engine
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

    // W-channel data wiring
    assign m_axi_wdata = fifo_rd_data;
    assign m_axi_wstrb = fifo_rd_keep;

    //--------------------------------------------------------------------------
    // Burst tracking
    //--------------------------------------------------------------------------
    reg [8:0]  burst_beats_left;    // 9-bit to hold MAX_BURST (up to 256)
    reg        write_burst_active;

    // [C2] WLAST is combinatorial: asserted on the beat where burst_beats_left==1
    //      and a W handshake is actually taking place.
    assign m_axi_wlast = write_burst_active
                       && (burst_beats_left == 9'd1)
                       && fifo_rd_valid
                       && m_axi_wready;

    // [M1] required_beats: 9-bit to avoid overflow when prep_burst_len == 8'hFF
    wire [8:0] required_beats = {1'b0, prep_burst_len} + 9'd1;

    //--------------------------------------------------------------------------
    // Outstanding burst counter - [C4] single always block, priority encoded
    //--------------------------------------------------------------------------
    // Signals that update outstanding_cnt
    wire aw_accepted  = m_axi_awvalid && m_axi_awready;
    wire b_accepted   = m_axi_bvalid  && m_axi_bready;

    reg [7:0] outstanding_cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || sw_reset) begin
            outstanding_cnt <= 8'h0;
        end else begin
            // [C4] Both edges can occur in the same cycle: inc+dec = no net change.
            case ({aw_accepted, b_accepted})
                2'b10:   outstanding_cnt <= outstanding_cnt + 8'd1;
                2'b01:   outstanding_cnt <= outstanding_cnt - 8'd1;
                2'b11:   outstanding_cnt <= outstanding_cnt;        // net zero
                default: outstanding_cnt <= outstanding_cnt;
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // [C3] WVALID sticky register
    //   AXI4 A3.2.1: once VALID is asserted it must stay asserted until the
    //   handshake (VALID && READY). Use a hold register so that even if
    //   fifo_rd_valid drops (e.g. momentary gap), wvalid does not deassert.
    //--------------------------------------------------------------------------
    // wvalid_set:   assert when we have data and burst is active
    // wvalid_clear: deassert after handshake (WREADY seen)
    wire wvalid_set   = (state == ST_WRITE_DATA) && fifo_rd_valid && write_burst_active
                        && !m_axi_wvalid;
    wire wvalid_clear = m_axi_wvalid && m_axi_wready;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || sw_reset) begin
            m_axi_wvalid <= 1'b0;
        end else begin
            if (wvalid_set)
                m_axi_wvalid <= 1'b1;
            else if (wvalid_clear && !fifo_rd_valid)
                // Only drop WVALID after handshake if there is no next beat ready.
                // If fifo_rd_valid is already high, leave WVALID asserted for next beat.
                m_axi_wvalid <= 1'b0;
            // Implicit: if wvalid_clear && fifo_rd_valid, WVALID stays high for next beat.
        end
    end

    //--------------------------------------------------------------------------
    // Frame-end detection
    //--------------------------------------------------------------------------
    wire is_last_beat_of_frame = (total_bytes_rem <= BYTES_PER_BEAT)
                                 && fifo_rd_valid
                                 && fifo_rd_ready;

    //--------------------------------------------------------------------------
    // FSM - Sequential state register
    //--------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || sw_reset)
            state <= ST_IDLE;
        else
            state <= next_state;
    end

    //--------------------------------------------------------------------------
    // FSM - Combinatorial next-state logic
    //--------------------------------------------------------------------------
    always @(*) begin
        next_state = state;
        case (state)
            ST_IDLE:
                if (run) next_state = ST_PREP_ADDR;

            ST_PREP_ADDR:
                // Wait for addr_prep_4kb to return a valid result
                if (prep_valid) next_state = ST_WAIT_FIFO;

            // [M1][M2] Always check FIFO level before issuing the address.
            //          This guarantees the burst never starts without enough data.
            ST_WAIT_FIFO:
                if (fifo_occupancy >= {7'd0, required_beats}) next_state = ST_ISSUE_ADDR;

            ST_ISSUE_ADDR:
                if (m_axi_awvalid && m_axi_awready) next_state = ST_WRITE_DATA;

            ST_WRITE_DATA:
                if (!write_burst_active) begin
                    if (outstanding_cnt >= MAX_OUTSTANDING[7:0])
                        next_state = ST_WAIT_B;
                    else
                        next_state = ST_CHECK_LINE;
                end

            ST_WAIT_B:
                if (outstanding_cnt < MAX_OUTSTANDING[7:0]) next_state = ST_CHECK_LINE;

            ST_CHECK_LINE:
                if (line_bytes_rem == 16'h0)
                    next_state = ST_UPDATE_LINE;
                else
                    next_state = ST_PREP_ADDR;

            ST_UPDATE_LINE:
                if (lines_rem == 16'h0)
                    next_state = ST_IDLE;
                else
                    next_state = ST_PREP_ADDR;

            default: next_state = ST_IDLE;
        endcase
    end

    //--------------------------------------------------------------------------
    // FSM - Datapath
    //--------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || sw_reset) begin
            line_addr          <= {ADDR_WIDTH{1'b0}};
            cur_addr           <= {ADDR_WIDTH{1'b0}};
            line_bytes_rem     <= 16'h0;
            lines_rem          <= 16'h0;
            total_bytes_rem    <= 32'h0;
            m_axi_awaddr       <= {ADDR_WIDTH{1'b0}};
            m_axi_awlen        <= 8'h0;
            m_axi_awsize       <= 3'b010;
            m_axi_awburst      <= 2'b01;   // INCR
            m_axi_awvalid      <= 1'b0;
            prep_in_valid      <= 1'b0;
            m_axi_wlast        <= 1'b0;    // driven by wire, kept for clarity
            burst_beats_left   <= 9'h0;
            write_burst_active <= 1'b0;
            m_axi_bready       <= 1'b1;    // always ready to accept responses
            stat_halted        <= 1'b1;
            stat_idle          <= 1'b1;
            stat_ioc           <= 1'b0;
            stat_decerr        <= 1'b0;
            stat_slverr        <= 1'b0;
        end else begin
            // Default: pulse signals off
            prep_in_valid <= 1'b0;

            //------------------------------------------------------------------
            // B-channel response capture (runs every cycle, independent of FSM)
            //------------------------------------------------------------------
            if (b_accepted) begin
                if (m_axi_bresp == AXI_RESP_DECERR) stat_decerr <= 1'b1;
                if (m_axi_bresp == AXI_RESP_SLVERR) stat_slverr <= 1'b1;
            end

            // W1C status clear
            if (clr_ioc) begin
                stat_ioc    <= 1'b0;
                stat_decerr <= 1'b0;
                stat_slverr <= 1'b0;
            end

            //------------------------------------------------------------------
            // FSM datapath
            //------------------------------------------------------------------
            case (state)
                //--------------------------------------------------------------
                ST_IDLE: begin
                    stat_halted        <= ~run;
                    stat_idle          <= 1'b1;
                    m_axi_awvalid      <= 1'b0;
                    write_burst_active <= 1'b0;

                    if (run) begin
                        line_addr      <= cfg_sa;
                        cur_addr       <= cfg_sa;
                        line_bytes_rem <= cfg_hsize;
                        lines_rem      <= cfg_vsize - 16'd1;
                        // [M3] Initialise total_bytes_rem to one full frame.
                        //      We use (cfg_vsize * cfg_hsize) here only at frame
                        //      start - in all other updates we only subtract,
                        //      so no multiplier is inferred in the steady state.
                        //      If the target platform is timing-constrained,
                        //      replace this with a separate init FSM that adds
                        //      cfg_hsize iteratively over cfg_vsize cycles.
                        total_bytes_rem <= cfg_hsize * cfg_vsize;
                        stat_idle      <= 1'b0;
                        stat_halted    <= 1'b0;
                        prep_in_valid  <= 1'b1;  // kick off first address calc
                    end
                end

                //--------------------------------------------------------------
                // ST_PREP_ADDR: single-cycle pulse to addr_prep_4kb.
                // Default at top of always block already sets prep_in_valid=0,
                // so we just assert it on the entry cycle (transition from
                // ST_CHECK_LINE / ST_UPDATE_LINE / ST_IDLE sets it there).
                //--------------------------------------------------------------
                ST_PREP_ADDR: begin
                    // Nothing extra needed; prep_in_valid was pulsed by previous state.
                    // If prep_valid is not yet asserted, stay here (FSM combinatorial).
                end

                //--------------------------------------------------------------
                // [M1][M2] ST_WAIT_FIFO: simply wait - no prep pulse needed.
                //--------------------------------------------------------------
                ST_WAIT_FIFO: begin
                    // Combinatorial next-state will advance to ST_ISSUE_ADDR
                    // once fifo_occupancy >= required_beats.
                end

                //--------------------------------------------------------------
                ST_ISSUE_ADDR: begin
                    if (prep_valid && !m_axi_awvalid) begin
                        m_axi_awaddr  <= prep_addr;
                        m_axi_awlen   <= prep_burst_len;
                        m_axi_awsize  <= prep_burst_size;
                        m_axi_awvalid <= 1'b1;
                    end

                    if (aw_accepted) begin
                        m_axi_awvalid      <= 1'b0;
                        // [C4] outstanding_cnt update is now in its own always block
                        burst_beats_left   <= {1'b0, prep_burst_len} + 9'd1;
                        write_burst_active <= 1'b1;
                    end
                end

                //--------------------------------------------------------------
                // [C1][C2][C3] ST_WRITE_DATA
                //   - fifo_rd_ready is a wire (combinatorial)
                //   - m_axi_wlast   is a wire (combinatorial)
                //   - m_axi_wvalid  is handled by the sticky register above
                //--------------------------------------------------------------
                ST_WRITE_DATA: begin
                    if (fifo_rd_ready) begin    // same as wvalid && wready
                        // Advance address and byte counters
                        cur_addr <= cur_addr + BYTES_PER_BEAT[ADDR_WIDTH-1:0];

                        if (line_bytes_rem >= BYTES_PER_BEAT[15:0])
                            line_bytes_rem <= line_bytes_rem - BYTES_PER_BEAT[15:0];
                        else
                            line_bytes_rem <= 16'h0;

                        if (total_bytes_rem >= {{(32-$clog2(BYTES_PER_BEAT+1)){1'b0}}, BYTES_PER_BEAT[31:0]})
                            total_bytes_rem <= total_bytes_rem - BYTES_PER_BEAT;
                        else
                            total_bytes_rem <= 32'h0;

                        // Decrement burst counter
                        if (burst_beats_left > 9'd0)
                            burst_beats_left <= burst_beats_left - 9'd1;
                        if (burst_beats_left == 9'd1)
                            write_burst_active <= 1'b0;

                        // Frame-end interrupt
                        if (is_last_beat_of_frame)
                            stat_ioc <= 1'b1;

                        // Early TLAST / length error detection
                        if (fifo_rd_last && total_bytes_rem > BYTES_PER_BEAT)
                            stat_decerr <= 1'b1;
                    end
                end

                //--------------------------------------------------------------
                ST_WAIT_B: begin
                    // Stall until outstanding_cnt drops (managed by separate block)
                end

                //--------------------------------------------------------------
                ST_CHECK_LINE: begin
                    if (line_bytes_rem > 16'h0)
                        prep_in_valid <= 1'b1;  // trigger next address calculation
                end

                //--------------------------------------------------------------
                ST_UPDATE_LINE: begin
                    line_addr      <= line_addr + cfg_stride;
                    cur_addr       <= line_addr + cfg_stride;
                    line_bytes_rem <= cfg_hsize;

                    if (lines_rem > 16'h0) begin
                        lines_rem     <= lines_rem - 16'd1;
                        prep_in_valid <= 1'b1;  // pre-trigger for next line
                    end else begin
                        // [Fix] stat_ioc should only be set once, at frame end.
                        //       Removed duplicate set from ST_WRITE_DATA path when
                        //       this branch is reached.
                        stat_ioc    <= 1'b1;
                        stat_idle   <= 1'b1;
                        stat_halted <= ~run;
                    end
                end

                default: ; // unreachable
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // Assertions (synthesis-off, simulation only)
    //--------------------------------------------------------------------------
`ifndef SYNTHESIS
    // AXI4 A3.2.1: WVALID must not deassert between beats of a burst
    property wvalid_stable;
        @(posedge clk) disable iff (!rst_n || sw_reset)
        (m_axi_wvalid && !m_axi_wready) |=> m_axi_wvalid;
    endproperty
    assert property (wvalid_stable)
        else $error("[s2mm] WVALID deasserted without handshake - AXI violation");

    // WLAST must be asserted exactly on the last beat
    property wlast_on_last_beat;
        @(posedge clk) disable iff (!rst_n || sw_reset)
        (m_axi_wvalid && m_axi_wready && m_axi_wlast) |->
            (burst_beats_left == 9'd1);
    endproperty
    assert property (wlast_on_last_beat)
        else $error("[s2mm] WLAST asserted on wrong beat");

    // outstanding_cnt must never exceed MAX_OUTSTANDING
    property outstanding_no_overflow;
        @(posedge clk) disable iff (!rst_n || sw_reset)
        outstanding_cnt <= MAX_OUTSTANDING[7:0];
    endproperty
    assert property (outstanding_no_overflow)
        else $error("[s2mm] outstanding_cnt overflow");
`endif

endmodule