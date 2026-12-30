`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: LVTN
// Engineer:
//
// Module Name: <module>
// Description: <mô tả ngắn chức năng>
//
// Dependencies: (liệt kê sub-module nếu có)
//
// Reset: active-low rst_n. MIXED reset strategy (see CLAUDE.md):
//   - Registers in the BRAM-control cone (address / write-enable / read-enable that
//     reach a RAMB36) use SYNCHRONOUS reset: always @(posedge clk) with if(!rst_n)
//     INSIDE — mandatory to clear DRC REQP-1839.
//   - Everything else uses ASYNCHRONOUS reset: always @(posedge clk or negedge rst_n).
//   This template shows the ASYNC form (FSM not in BRAM cone). Switch the relevant
//   block to the SYNC form if its registers drive BRAM control pins.
//////////////////////////////////////////////////////////////////////////////////

module <module> #(
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 32
) (
    input  wire                  clk,
    input  wire                  rst_n,

    // --- CSR / control interface ---
    input  wire                  run,
    input  wire                  sw_reset,
    input  wire [ADDR_WIDTH-1:0] cfg_<param>,

    // --- Status to CSR (one-shot pulses: default <= 1'b0 EVERY cycle) ---
    output reg                   stat_idle,
    output reg                   stat_ioc,

    // --- AXI4-Full Read Master --- (delete the whole block if unused)
    output reg  [ADDR_WIDTH-1:0] m_axi_araddr,
    output reg  [7:0]            m_axi_arlen,
    output reg  [2:0]            m_axi_arsize,
    output reg  [1:0]            m_axi_arburst,
    output reg                   m_axi_arvalid,
    input  wire                  m_axi_arready
);

    localparam BYTES_PER_BEAT = DATA_WIDTH / 8;

    // --- FSM state encoding (binary localparam) ---
    localparam [2:0]
        ST_IDLE      = 3'd0,
        ST_STATE_1   = 3'd1,
        ST_STATE_2   = 3'd2;

    reg [2:0] state, next_state;

    // --- FSM Sequential (async reset; sw_reset always folded into reset cond) ---
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || sw_reset)
            state <= ST_IDLE;
        else
            state <= next_state;
    end

    // --- FSM Combinatorial (separate always @(*), default: ST_IDLE) ---
    always @(*) begin
        next_state = state;
        case (state)
            ST_IDLE:    if (run) next_state = ST_STATE_1;
            ST_STATE_1: next_state = ST_STATE_2;
            ST_STATE_2: next_state = ST_IDLE;
            default:    next_state = ST_IDLE;
        endcase
    end

    // --- FSM Datapath ---
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || sw_reset) begin
            stat_idle     <= 1'b1;
            stat_ioc      <= 1'b0;
            m_axi_arvalid <= 1'b0;
        end else begin
            // stat_* default 0 every cycle (one-shot pulse semantics)
            stat_ioc <= 1'b0;

            case (state)
                ST_IDLE: begin
                    stat_idle <= ~run;
                end
                ST_STATE_1: begin
                    // ...
                end
                default: ;
            endcase
        end
    end

endmodule
