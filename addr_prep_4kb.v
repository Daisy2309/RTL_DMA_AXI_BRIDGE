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
// Description: AXI 4KB boundary checker and burst length calculator.
//   Ensures AXI bursts do not cross 4KB page boundaries as required by the
//   AXI specification. Calculates the maximum valid burst length given a
//   starting address and desired transfer size.
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
//
// Parameters:
//   ADDR_WIDTH   - AXI address bus width (default 32)
//   DATA_WIDTH   - AXI data bus width in bits (default 32)
//   MAX_BURST    - Maximum burst length in beats (default 16, max 256)
//////////////////////////////////////////////////////////////////////////////////


module addr_prep_4kb #(
    parameter ADDR_WIDTH  = 32,
    parameter DATA_WIDTH  = 32,
    parameter MAX_BURST   = 256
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

    // Tính toán số byte per beat và số bit dịch tương ứng bằng $clog2
    localparam BYTES_PER_BEAT = DATA_WIDTH / 8;
    localparam SHIFT_AMT      = $clog2(BYTES_PER_BEAT);
    localparam [2:0] BURST_SIZE_VAL = SHIFT_AMT; // Tự động chuẩn hóa theo AXI (0=1B, 1=2B, 2=4B,...)

    // SỬA LỖI: Dùng 13-bit để tránh tràn số khi i_addr thẳng hàng biên 4KB
    wire [12:0] bytes_to_boundary;
    assign bytes_to_boundary = 13'h1000 - i_addr[11:0];

    // Maximum bytes we can transfer in one burst
    wire [15:0] max_burst_bytes;
    assign max_burst_bytes = MAX_BURST << SHIFT_AMT; // Dùng phép dịch bit thay vì nhân

    // Determine actual bytes to transfer in this burst
    reg [15:0] burst_bytes;
    always @(*) begin
        // Clamping logic
        if (i_bytes_rem < {3'b0, bytes_to_boundary}) begin
            burst_bytes = i_bytes_rem;
        end else begin
            burst_bytes = {3'b0, bytes_to_boundary};
        end
        
        if (burst_bytes > max_burst_bytes) begin
            burst_bytes = max_burst_bytes;
        end
    end

    // TỐI ƯU: Thay thế phép chia (/) bằng phép dịch phải (>> SHIFT_AMT)
    wire [15:0] beats;
    assign beats = (burst_bytes + BYTES_PER_BEAT - 1) >> SHIFT_AMT;

    // Pipeline ngõ ra
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            o_addr       <= {ADDR_WIDTH{1'b0}};
            o_burst_len  <= 8'h00;
            o_burst_size <= 3'b000;
            o_valid      <= 1'b0;
        end else begin
            o_valid <= i_valid;
            if (i_valid) begin
                o_addr       <= i_addr;
                // Guard against beats==0 (happens when i_bytes_rem==0): the
                // unsigned subtract would wrap 0 -> 8'hFF, issuing a bogus
                // 256-beat burst. Clamp to a single beat. Callers must still
                // avoid starting a transfer with zero geometry (see engine
                // ST_IDLE guards); this is defense-in-depth.
                o_burst_len  <= (beats == 16'h0) ? 8'h00 : beats[7:0] - 1'b1;
                o_burst_size <= BURST_SIZE_VAL;
            end
        end
    end
endmodule