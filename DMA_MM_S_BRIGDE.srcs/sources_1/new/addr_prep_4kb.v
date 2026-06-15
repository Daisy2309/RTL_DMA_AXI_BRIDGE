`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 06/05/2026 09:53:33 PM
// Design Name: 
// Module Name: addr_prep_4kb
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
// Module: addr_prep_4kb
// Description: AXI 4KB boundary checker and burst length calculator.
//   Ensures AXI bursts do not cross 4KB page boundaries as required by the
//   AXI specification. Calculates the maximum valid burst length given a
//   starting address and desired transfer size.
//
// Parameters:
//   ADDR_WIDTH   - AXI address bus width (default 32)
//   DATA_WIDTH   - AXI data bus width in bits (default 32)
//   MAX_BURST    - Maximum burst length in beats (default 16, max 256)
//=============================================================================

module addr_prep_4kb #(
    parameter ADDR_WIDTH  = 32,
    parameter DATA_WIDTH  = 32,
    parameter MAX_BURST   = 16
) (
    input  wire                  clk,
    input  wire                  rst_n,

    // Input: desired transfer
    input  wire [ADDR_WIDTH-1:0] i_addr,        // Starting address
    input  wire [15:0]           i_bytes_rem,   // Bytes remaining in line
    input  wire                  i_valid,

    // Output: computed burst
    output reg  [ADDR_WIDTH-1:0] o_addr,
    output reg  [7:0]            o_burst_len,   // ARLEN/AWLEN value (beats-1)
    output reg  [2:0]            o_burst_size,  // ARSIZE/AWSIZE (log2 bytes/beat)
    output reg                   o_valid
);

    localparam BYTES_PER_BEAT = DATA_WIDTH / 8;
    localparam BURST_SIZE_VAL = (BYTES_PER_BEAT == 1)  ? 3'b000 :
                                (BYTES_PER_BEAT == 2)  ? 3'b001 :
                                (BYTES_PER_BEAT == 4)  ? 3'b010 :
                                (BYTES_PER_BEAT == 8)  ? 3'b011 :
                                (BYTES_PER_BEAT == 16) ? 3'b100 : 3'b010;

    // Bytes until next 4KB boundary
    wire [11:0] bytes_to_boundary;
    assign bytes_to_boundary = 12'hFFF - i_addr[11:0] + 1'b1;

    // Maximum bytes we can transfer in one burst
    wire [15:0] max_burst_bytes;
    assign max_burst_bytes = MAX_BURST * BYTES_PER_BEAT;

    // Determine actual bytes to transfer in this burst
    reg [15:0] burst_bytes;
    always @(*) begin
        // Clamp to: remaining bytes, 4KB boundary, and max burst
        burst_bytes = i_bytes_rem;
        if (burst_bytes > {4'b0, bytes_to_boundary})
            burst_bytes = {4'b0, bytes_to_boundary};
        if (burst_bytes > max_burst_bytes)
            burst_bytes = max_burst_bytes;
    end

    // Convert byte count to AXI beat count (ARLEN = beats - 1)
    wire [15:0] beats;
    assign beats = (burst_bytes + BYTES_PER_BEAT - 1) / BYTES_PER_BEAT;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            o_addr       <= {ADDR_WIDTH{1'b0}};
            o_burst_len  <= 8'h00;
            o_burst_size <= BURST_SIZE_VAL;
            o_valid      <= 1'b0;
        end else begin
            o_valid <= i_valid;
            if (i_valid) begin
                o_addr       <= i_addr;
                o_burst_len  <= beats[7:0] - 1'b1;
                o_burst_size <= BURST_SIZE_VAL;
            end
        end
    end

endmodule