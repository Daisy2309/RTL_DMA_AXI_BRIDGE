`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 06/05/2026 09:56:22 PM
// Design Name: 
// Module Name: dmac_csr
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
// Module: dmac_csr
// Description: Control and Status Register (CSR) block with AXI4-Lite slave
//   interface. Implements the full register map for both MM2S and S2MM
//   channels including interrupt management (W1C sticky bits).
//
// Register Map:
//   0x00  MM2S_DMACR  - MM2S Control Register
//   0x04  MM2S_DMASR  - MM2S Status Register
//   0x08  MM2S_SA     - MM2S Source Address
//   0x0C  MM2S_HSIZE  - MM2S Horizontal Size (bytes per line)
//   0x10  MM2S_VSIZE  - MM2S Vertical Size (lines per frame)
//   0x14  MM2S_STRIDE - MM2S Memory Stride (bytes between lines)
//   0x30  S2MM_DMACR  - S2MM Control Register
//   0x34  S2MM_DMASR  - S2MM Status Register
//   0x38  S2MM_DA     - S2MM Destination Address
//   0x3C  S2MM_HSIZE  - S2MM Horizontal Size
//   0x40  S2MM_VSIZE  - S2MM Vertical Size
//   0x44  S2MM_STRIDE - S2MM Stride
//=============================================================================
module dmac_csr #(
    parameter ADDR_WIDTH = 32
) (
    input  wire        clk,
    input  wire        rst_n,

    //----------------------------------------------------------------------
    // AXI4-Lite Slave Interface
    //----------------------------------------------------------------------
    // Write address channel
    input  wire [31:0] s_axi_awaddr,
    input  wire        s_axi_awvalid,
    output reg         s_axi_awready,
    // Write data channel
    input  wire [31:0] s_axi_wdata,
    input  wire [3:0]  s_axi_wstrb,
    input  wire        s_axi_wvalid,
    output reg         s_axi_wready,
    // Write response channel
    output reg  [1:0]  s_axi_bresp,
    output reg         s_axi_bvalid,
    input  wire        s_axi_bready,
    // Read address channel
    input  wire [31:0] s_axi_araddr,
    input  wire        s_axi_arvalid,
    output reg         s_axi_arready,
    // Read data channel
    output reg  [31:0] s_axi_rdata,
    output reg  [1:0]  s_axi_rresp,
    output reg         s_axi_rvalid,
    input  wire        s_axi_rready,

    //----------------------------------------------------------------------
    // MM2S Channel Register Outputs
    //----------------------------------------------------------------------
    output wire        mm2s_run,        // RS bit - run/stop
    output wire        mm2s_reset,      // Software reset
    output wire        mm2s_ioc_irq_en, // Interrupt on complete enable
    output wire        mm2s_err_irq_en, // Error interrupt enable
    output wire [ADDR_WIDTH-1:0] mm2s_sa,
    output wire [15:0] mm2s_hsize,
    output wire [15:0] mm2s_vsize,
    output wire [15:0] mm2s_stride,

    // MM2S Status Inputs (from engine)
    input  wire        mm2s_halted,
    input  wire        mm2s_idle,
    input  wire        mm2s_ioc_set,    // Pulse: frame complete
    input  wire        mm2s_decerr_set, // Pulse: decode error
    input  wire        mm2s_slverr_set, // Pulse: slave error

    output wire        mm2s_irq_out,    // Interrupt to CPU

    //----------------------------------------------------------------------
    // S2MM Channel Register Outputs
    //----------------------------------------------------------------------
    output wire        s2mm_run,
    output wire        s2mm_reset,
    output wire        s2mm_ioc_irq_en,
    output wire        s2mm_err_irq_en,
    output wire [ADDR_WIDTH-1:0] s2mm_da,
    output wire [15:0] s2mm_hsize,
    output wire [15:0] s2mm_vsize,
    output wire [15:0] s2mm_stride,

    // S2MM Status Inputs
    input  wire        s2mm_halted,
    input  wire        s2mm_idle,
    input  wire        s2mm_ioc_set,
    input  wire        s2mm_decerr_set,
    input  wire        s2mm_slverr_set,
    input  wire        s2mm_lenerr_set, // Packet length mismatch

    output wire        s2mm_irq_out
);

    //----------------------------------------------------------------------
    // Register storage
    //----------------------------------------------------------------------
    // MM2S Control Register bits
    reg        mm2s_cr_rs;
    reg        mm2s_cr_reset_r;
    reg        mm2s_cr_ioc_irqen;
    reg        mm2s_cr_err_irqen;

    // MM2S Status Register bits (sticky W1C)
    reg        mm2s_sr_ioc_irq;
    reg        mm2s_sr_decerr;
    reg        mm2s_sr_slverr;

    // MM2S config registers
    reg [ADDR_WIDTH-1:0] mm2s_sa_r;
    reg [15:0] mm2s_hsize_r;
    reg [15:0] mm2s_vsize_r;
    reg [15:0] mm2s_stride_r;

    // S2MM Control Register bits
    reg        s2mm_cr_rs;
    reg        s2mm_cr_reset_r;
    reg        s2mm_cr_ioc_irqen;
    reg        s2mm_cr_err_irqen;

    // S2MM Status Register bits (sticky W1C)
    reg        s2mm_sr_ioc_irq;
    reg        s2mm_sr_decerr;
    reg        s2mm_sr_slverr;
    reg        s2mm_sr_lenerr;

    // S2MM config registers
    reg [ADDR_WIDTH-1:0] s2mm_da_r;
    reg [15:0] s2mm_hsize_r;
    reg [15:0] s2mm_vsize_r;
    reg [15:0] s2mm_stride_r;

    //----------------------------------------------------------------------
    // AXI4-Lite Write FSM
    //----------------------------------------------------------------------
    reg [31:0] aw_addr_lat;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_axi_awready <= 1'b0;
            s_axi_wready  <= 1'b0;
            s_axi_bvalid  <= 1'b0;
            s_axi_bresp   <= 2'b00;
            aw_addr_lat   <= 12'h0;
            // Reset all control registers
            mm2s_cr_rs      <= 1'b0; mm2s_cr_reset_r <= 1'b0;
            mm2s_cr_ioc_irqen <= 1'b0; mm2s_cr_err_irqen <= 1'b0;
            mm2s_sa_r       <= {ADDR_WIDTH{1'b0}};
            mm2s_hsize_r    <= 16'h0; mm2s_vsize_r <= 16'h0;
            mm2s_stride_r   <= 16'h0;
            s2mm_cr_rs      <= 1'b0; s2mm_cr_reset_r <= 1'b0;
            s2mm_cr_ioc_irqen <= 1'b0; s2mm_cr_err_irqen <= 1'b0;
            s2mm_da_r       <= {ADDR_WIDTH{1'b0}};
            s2mm_hsize_r    <= 16'h0; s2mm_vsize_r <= 16'h0;
            s2mm_stride_r   <= 16'h0;
        end else begin
            // Default pulse-only signals
            mm2s_cr_reset_r <= 1'b0;
            s2mm_cr_reset_r <= 1'b0;

            // Accept write address
            if (s_axi_awvalid && !s_axi_awready) begin
                s_axi_awready <= 1'b1;
                aw_addr_lat   = s_axi_awaddr; // use immediate assignment so address is available same cycle
            end else begin
                s_axi_awready <= 1'b0;
            end

            // Accept write data and perform register write
            if (s_axi_wvalid && !s_axi_wready) begin
                s_axi_wready <= 1'b1;
                case (aw_addr_lat[11:0])
                    12'h00: begin // MM2S_DMACR
                        if (s_axi_wstrb[0]) begin
                            mm2s_cr_rs      <= s_axi_wdata[0];
                            mm2s_cr_reset_r <= s_axi_wdata[2];
                        end
                        if (s_axi_wstrb[1]) begin
                            mm2s_cr_ioc_irqen <= s_axi_wdata[12];
                            mm2s_cr_err_irqen <= s_axi_wdata[14];
                        end
                    end
                    12'h04: begin // MM2S_DMASR - W1C bits
                        if (s_axi_wstrb[1]) begin
                            if (s_axi_wdata[12]) mm2s_sr_ioc_irq <= 1'b0;
                            if (s_axi_wdata[14]) mm2s_sr_decerr  <= 1'b0;
                            if (s_axi_wdata[15]) mm2s_sr_slverr  <= 1'b0;
                        end
                    end
                    12'h08: if (s_axi_wstrb[3:0] == 4'hF) mm2s_sa_r <= s_axi_wdata;
                    12'h0C: begin
                        if (s_axi_wstrb[0]) mm2s_hsize_r[7:0]  <= s_axi_wdata[7:0];
                        if (s_axi_wstrb[1]) mm2s_hsize_r[15:8] <= s_axi_wdata[15:8];
                    end
                    12'h10: begin
                        if (s_axi_wstrb[0]) mm2s_vsize_r[7:0]  <= s_axi_wdata[7:0];
                        if (s_axi_wstrb[1]) mm2s_vsize_r[15:8] <= s_axi_wdata[15:8];
                    end
                    12'h14: begin
                        if (s_axi_wstrb[0]) mm2s_stride_r[7:0]  <= s_axi_wdata[7:0];
                        if (s_axi_wstrb[1]) mm2s_stride_r[15:8] <= s_axi_wdata[15:8];
                    end
                    12'h30: begin // S2MM_DMACR
                        if (s_axi_wstrb[0]) begin
                            s2mm_cr_rs      <= s_axi_wdata[0];
                            s2mm_cr_reset_r <= s_axi_wdata[2];
                        end
                        if (s_axi_wstrb[1]) begin
                            s2mm_cr_ioc_irqen <= s_axi_wdata[12];
                            s2mm_cr_err_irqen <= s_axi_wdata[14];
                        end
                    end
                    12'h34: begin // S2MM_DMASR - W1C bits
                        if (s_axi_wstrb[1]) begin
                            if (s_axi_wdata[12]) s2mm_sr_ioc_irq <= 1'b0;
                            if (s_axi_wdata[14]) s2mm_sr_decerr  <= 1'b0;
                            if (s_axi_wdata[15]) s2mm_sr_slverr  <= 1'b0;
                        end
                        if (s_axi_wstrb[2]) begin
                            if (s_axi_wdata[16]) s2mm_sr_lenerr  <= 1'b0;
                        end
                    end
                    12'h38: if (s_axi_wstrb[3:0] == 4'hF) s2mm_da_r <= s_axi_wdata;
                    12'h3C: begin
                        if (s_axi_wstrb[0]) s2mm_hsize_r[7:0]  <= s_axi_wdata[7:0];
                        if (s_axi_wstrb[1]) s2mm_hsize_r[15:8] <= s_axi_wdata[15:8];
                    end
                    12'h40: begin
                        if (s_axi_wstrb[0]) s2mm_vsize_r[7:0]  <= s_axi_wdata[7:0];
                        if (s_axi_wstrb[1]) s2mm_vsize_r[15:8] <= s_axi_wdata[15:8];
                    end
                    12'h44: begin
                        if (s_axi_wstrb[0]) s2mm_stride_r[7:0]  <= s_axi_wdata[7:0];
                        if (s_axi_wstrb[1]) s2mm_stride_r[15:8] <= s_axi_wdata[15:8];
                    end
                    default: ;
                endcase
            end else begin
                s_axi_wready <= 1'b0;
            end

            // Write response
            if (s_axi_wready) begin
                s_axi_bvalid <= 1'b1;
                s_axi_bresp  <= 2'b00; // OKAY
            end else if (s_axi_bvalid && s_axi_bready) begin
                s_axi_bvalid <= 1'b0;
            end
        end
    end

    //----------------------------------------------------------------------
    // Sticky status bit updates from engine pulses
    //----------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mm2s_sr_ioc_irq <= 1'b0;
            mm2s_sr_decerr  <= 1'b0;
            mm2s_sr_slverr  <= 1'b0;
            s2mm_sr_ioc_irq <= 1'b0;
            s2mm_sr_decerr  <= 1'b0;
            s2mm_sr_slverr  <= 1'b0;
            s2mm_sr_lenerr  <= 1'b0;
        end else begin
            if (mm2s_ioc_set)    mm2s_sr_ioc_irq <= 1'b1;
            if (mm2s_decerr_set) mm2s_sr_decerr  <= 1'b1;
            if (mm2s_slverr_set) mm2s_sr_slverr  <= 1'b1;
            if (s2mm_ioc_set)    s2mm_sr_ioc_irq <= 1'b1;
            if (s2mm_decerr_set) s2mm_sr_decerr  <= 1'b1;
            if (s2mm_slverr_set) s2mm_sr_slverr  <= 1'b1;
            if (s2mm_lenerr_set) s2mm_sr_lenerr  <= 1'b1;
        end
    end

    //----------------------------------------------------------------------
    // AXI4-Lite Read FSM
    //----------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_axi_arready <= 1'b0;
            s_axi_rvalid  <= 1'b0;
            s_axi_rdata   <= 32'h0;
            s_axi_rresp   <= 2'b00;
        end else begin
            if (s_axi_arvalid && !s_axi_arready) begin
                s_axi_arready <= 1'b1;
                s_axi_rvalid  <= 1'b1;
                s_axi_rresp   <= 2'b00;
                case (s_axi_araddr[11:0])
                    12'h00: s_axi_rdata <= {16'h0,
                                            1'b0, mm2s_cr_err_irqen, 1'b0,
                                            mm2s_cr_ioc_irqen, 9'h0,
                                            mm2s_cr_reset_r, 1'b0, mm2s_cr_rs};
                    12'h04: s_axi_rdata <= {16'h0,
                                            mm2s_sr_slverr, mm2s_sr_decerr, 1'b0,
                                            mm2s_sr_ioc_irq, 9'h0,
                                            1'b0, mm2s_idle, mm2s_halted};
                    12'h08: s_axi_rdata <= mm2s_sa_r;
                    12'h0C: s_axi_rdata <= {16'h0, mm2s_hsize_r};
                    12'h10: s_axi_rdata <= {16'h0, mm2s_vsize_r};
                    12'h14: s_axi_rdata <= {16'h0, mm2s_stride_r};
                    12'h30: s_axi_rdata <= {16'h0,
                                            1'b0, s2mm_cr_err_irqen, 1'b0,
                                            s2mm_cr_ioc_irqen, 9'h0,
                                            s2mm_cr_reset_r, 1'b0, s2mm_cr_rs};
                    12'h34: s_axi_rdata <= {15'h0, s2mm_sr_lenerr,
                                            s2mm_sr_slverr, s2mm_sr_decerr, 1'b0,
                                            s2mm_sr_ioc_irq, 9'h0,
                                            1'b0, s2mm_idle, s2mm_halted};
                    12'h38: s_axi_rdata <= s2mm_da_r;
                    12'h3C: s_axi_rdata <= {16'h0, s2mm_hsize_r};
                    12'h40: s_axi_rdata <= {16'h0, s2mm_vsize_r};
                    12'h44: s_axi_rdata <= {16'h0, s2mm_stride_r};
                    default: s_axi_rdata <= 32'hDEADBEEF;
                endcase
            end else begin
                s_axi_arready <= 1'b0;
                if (s_axi_rvalid && s_axi_rready)
                    s_axi_rvalid <= 1'b0;
            end
        end
    end

    //----------------------------------------------------------------------
    // Output assignments
    //----------------------------------------------------------------------
    assign mm2s_run        = mm2s_cr_rs;
    assign mm2s_reset      = mm2s_cr_reset_r;
    assign mm2s_ioc_irq_en = mm2s_cr_ioc_irqen;
    assign mm2s_err_irq_en = mm2s_cr_err_irqen;
    assign mm2s_sa         = mm2s_sa_r;
    assign mm2s_hsize      = mm2s_hsize_r;
    assign mm2s_vsize      = mm2s_vsize_r;
    assign mm2s_stride     = mm2s_stride_r;

    assign s2mm_run        = s2mm_cr_rs;
    assign s2mm_reset      = s2mm_cr_reset_r;
    assign s2mm_ioc_irq_en = s2mm_cr_ioc_irqen;
    assign s2mm_err_irq_en = s2mm_cr_err_irqen;
    assign s2mm_da         = s2mm_da_r;
    assign s2mm_hsize      = s2mm_hsize_r;
    assign s2mm_vsize      = s2mm_vsize_r;
    assign s2mm_stride     = s2mm_stride_r;

    // Interrupt outputs
    assign mm2s_irq_out = (mm2s_sr_ioc_irq & mm2s_cr_ioc_irqen) |
                          ((mm2s_sr_decerr | mm2s_sr_slverr) & mm2s_cr_err_irqen);

    assign s2mm_irq_out = (s2mm_sr_ioc_irq & s2mm_cr_ioc_irqen) |
                          ((s2mm_sr_decerr | s2mm_sr_slverr | s2mm_sr_lenerr) & s2mm_cr_err_irqen);

endmodule
