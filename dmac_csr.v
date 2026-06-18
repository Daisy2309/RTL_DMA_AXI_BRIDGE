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
//   0xF8  DMAC_CAP    - IP Capability Register (Read-Only)
//   0xFC  DMAC_VER    - IP Version Register    (Read-Only)
//=============================================================================
module dmac_csr #(
    parameter ADDR_WIDTH = 32
) (
    input  wire        clk,       // AXI Bus Clock
    input  wire        rst_n,
    
    input  wire        clk_dma,   // DMA Core Clock Domain [For CDC Pulse Synchronizers]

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
    output wire        mm2s_circular,   // Auto-restart next frame on completion
    output wire        mm2s_ioc_irq_en, // Interrupt on complete enable
    output wire        mm2s_err_irq_en, // Error interrupt enable
    output wire [ADDR_WIDTH-1:0] mm2s_sa,
    output wire [15:0] mm2s_hsize,
    output wire [15:0] mm2s_vsize,
    output wire [15:0] mm2s_stride,

    // MM2S Status Inputs (from engine)
    input  wire        mm2s_halted,    // Hardware status: 1 = Engine is stopped securely
    input  wire        mm2s_idle,
    input  wire        mm2s_ioc_set,    // Pulse: frame complete (clk_dma domain)
    input  wire        mm2s_decerr_set, // Pulse: decode error   (clk_dma domain)
    input  wire        mm2s_slverr_set, // Pulse: slave error    (clk_dma domain)

    output wire        mm2s_irq_out,    // Interrupt to CPU

    //----------------------------------------------------------------------
    // S2MM Channel Register Outputs
    //----------------------------------------------------------------------
    output wire        s2mm_run,
    output wire        s2mm_reset,
    output wire        s2mm_circular,   // Auto-restart next frame on completion
    output wire        s2mm_ioc_irq_en,
    output wire        s2mm_err_irq_en,
    output wire [ADDR_WIDTH-1:0] s2mm_da,
    output wire [15:0] s2mm_hsize,
    output wire [15:0] s2mm_vsize,
    output wire [15:0] s2mm_stride,

    // S2MM Status Inputs
    input  wire        s2mm_halted,    // Hardware status: 1 = Engine is stopped securely
    input  wire        s2mm_idle,
    input  wire        s2mm_ioc_set,    // Pulse: (clk_dma domain)
    input  wire        s2mm_decerr_set, // Pulse: (clk_dma domain)
    input  wire        s2mm_slverr_set, // Pulse: (clk_dma domain)
    input  wire        s2mm_lenerr_set, // Packet length mismatch (clk_dma domain)

    output wire        s2mm_irq_out
);

    //----------------------------------------------------------------------
    // Register Address Offsets
    //----------------------------------------------------------------------
    localparam A_MM2S_DMACR  = 12'h00;
    localparam A_MM2S_DMASR  = 12'h04;
    localparam A_MM2S_SA     = 12'h08;
    localparam A_MM2S_HSIZE  = 12'h0C;
    localparam A_MM2S_VSIZE  = 12'h10;
    localparam A_MM2S_STRIDE = 12'h14;
    
    localparam A_S2MM_DMACR  = 12'h30;
    localparam A_S2MM_DMASR  = 12'h34;
    localparam A_S2MM_DA     = 12'h38;
    localparam A_S2MM_HSIZE  = 12'h3C;
    localparam A_S2MM_VSIZE  = 12'h40;
    localparam A_S2MM_STRIDE = 12'h44;
    
    localparam A_DMAC_CAP    = 12'hF8; 
    localparam A_DMAC_VER    = 12'hFC; 
    
    localparam [7:0] CAP_ADDR_WIDTH = ADDR_WIDTH;

    //----------------------------------------------------------------------
    // Register storage
    //----------------------------------------------------------------------
    // MM2S Control Register bits
    reg        mm2s_cr_rs;
    reg        mm2s_cr_reset_r;
    reg        mm2s_cr_circular;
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
    reg        s2mm_cr_circular;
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
    // Clock Domain Crossing (CDC) Synchronized Pulses
    //----------------------------------------------------------------------
    wire mm2s_ioc_set_clk;
    wire mm2s_decerr_set_clk;
    wire mm2s_slverr_set_clk;
    wire s2mm_ioc_set_clk;
    wire s2mm_decerr_set_clk;
    wire s2mm_slverr_set_clk;
    wire s2mm_lenerr_set_clk;

    dmac_pulse_cdc cdc_mm2s_ioc    (.clk_in(clk_dma), .clk_out(clk), .rst_n(rst_n), .pulse_in(mm2s_ioc_set),    .pulse_out(mm2s_ioc_set_clk));
    dmac_pulse_cdc cdc_mm2s_decerr (.clk_in(clk_dma), .clk_out(clk), .rst_n(rst_n), .pulse_in(mm2s_decerr_set), .pulse_out(mm2s_decerr_set_clk));
    dmac_pulse_cdc cdc_mm2s_slverr (.clk_in(clk_dma), .clk_out(clk), .rst_n(rst_n), .pulse_in(mm2s_slverr_set), .pulse_out(mm2s_slverr_set_clk));
    
    dmac_pulse_cdc cdc_s2mm_ioc    (.clk_in(clk_dma), .clk_out(clk), .rst_n(rst_n), .pulse_in(s2mm_ioc_set),    .pulse_out(s2mm_ioc_set_clk));
    dmac_pulse_cdc cdc_s2mm_decerr (.clk_in(clk_dma), .clk_out(clk), .rst_n(rst_n), .pulse_in(s2mm_decerr_set), .pulse_out(s2mm_decerr_set_clk));
    dmac_pulse_cdc cdc_s2mm_slverr (.clk_in(clk_dma), .clk_out(clk), .rst_n(rst_n), .pulse_in(s2mm_slverr_set), .pulse_out(s2mm_slverr_set_clk));
    dmac_pulse_cdc cdc_s2mm_lenerr (.clk_in(clk_dma), .clk_out(clk), .rst_n(rst_n), .pulse_in(s2mm_lenerr_set), .pulse_out(s2mm_lenerr_set_clk));

    //----------------------------------------------------------------------
    // FIXED: Fully AXI4-Lite Compliant Decoupled Handshake FSM
    //----------------------------------------------------------------------
    reg        aw_received;
    reg        w_received;
    reg [11:0] aw_addr_lat;
    reg [31:0] w_data_lat;
    reg [3:0]  w_strb_lat;

    wire       slv_reg_wren;
    wire       write_addr_valid;
    reg  [1:0] write_resp_mux;

    // Check valid register addresses
    assign write_addr_valid = (aw_addr_lat == A_MM2S_DMACR)  || (aw_addr_lat == A_MM2S_DMASR)  ||
                              (aw_addr_lat == A_MM2S_SA)     || (aw_addr_lat == A_MM2S_HSIZE)  ||
                              (aw_addr_lat == A_MM2S_VSIZE)  || (aw_addr_lat == A_MM2S_STRIDE) ||
                              (aw_addr_lat == A_S2MM_DMACR)  || (aw_addr_lat == A_S2MM_DMASR)  ||
                              (aw_addr_lat == A_S2MM_DA)     || (aw_addr_lat == A_S2MM_HSIZE)  ||
                              (aw_addr_lat == A_S2MM_VSIZE)  || (aw_addr_lat == A_S2MM_STRIDE);

    // Kênh Write Address (AW)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_axi_awready <= 1'b0;
            aw_received   <= 1'b0;
            aw_addr_lat   <= 12'h0;
        end else begin
            if (s_axi_awvalid && !aw_received) begin
                s_axi_awready <= 1'b1;
                aw_received   <= 1'b1;
                aw_addr_lat   <= s_axi_awaddr[11:0];
            end else if (slv_reg_wren) begin
                aw_received   <= 1'b0; // FIXED: Chỉ hạ cờ khi dữ liệu HIỆN TẠI đã nạp xong vào thanh ghi
                s_axi_awready <= 1'b0;
            end else begin
                s_axi_awready <= 1'b0;
            end
        end
    end

    // Kênh Write Data (W)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_axi_wready <= 1'b0;
            w_received   <= 1'b0;
            w_data_lat   <= 32'h0;
            w_strb_lat   <= 4'h0;
        end else begin
            if (s_axi_wvalid && !w_received) begin
                s_axi_wready <= 1'b1;
                w_received   <= 1'b1;
                w_data_lat   <= s_axi_wdata;
                w_strb_lat   <= s_axi_wstrb;
            end else if (slv_reg_wren) begin
                w_received   <= 1'b0; // FIXED: Ngăn chặn xóa nhầm cờ do Backpressure kênh B cũ
                s_axi_wready <= 1'b0;
            end else begin
                s_axi_wready <= 1'b0;
            end
        end
    end

    // Giao dịch ghi chỉ thực thi khi nhận đủ AW + W, đồng thời kênh phản hồi B trống hoặc đang giải phóng
    assign slv_reg_wren = aw_received && w_received && (!s_axi_bvalid || s_axi_bready);

    //----------------------------------------------------------------------
    // FIXED: Runtime Configuration Lock & SLVERR Response Generation
    //----------------------------------------------------------------------
    always @(*) begin
        if (!write_addr_valid) begin
            write_resp_mux = 2'b11; // DECERR: Không tồn tại địa chỉ này
        end else begin
            case (aw_addr_lat)
                // Cấu hình MM2S chỉ hợp lệ khi Engine đã dừng hẳn phần cứng (mm2s_halted == 1)
                A_MM2S_SA, A_MM2S_HSIZE, A_MM2S_VSIZE, A_MM2S_STRIDE: begin
                    write_resp_mux = (mm2s_halted) ? 2'b00 : 2'b10; // 2'b10 = SLVERR (Ghi hụt do mạch bận)
                end
                // Cấu hình S2MM chỉ hợp lệ khi Engine đã dừng hẳn phần cứng (s2mm_halted == 1)
                A_S2MM_DA, A_S2MM_HSIZE, A_S2MM_VSIZE, A_S2MM_STRIDE: begin
                    write_resp_mux = (s2mm_halted) ? 2'b00 : 2'b10; // 2'b10 = SLVERR
                end
                default: begin
                    write_resp_mux = 2'b00; // Các thanh ghi CR/SR luôn luôn phản hồi OKAY
                end
            endcase
        end
    end

    // Kênh Write Response (B)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_axi_bvalid <= 1'b0;
            s_axi_bresp  <= 2'b00;
        end else begin
            if (slv_reg_wren) begin
                s_axi_bvalid <= 1'b1;
                s_axi_bresp  <= write_resp_mux; // Trả lỗi chuẩn xác về cho CPU/Driver xử lý ngoại lệ
            end else if (s_axi_bvalid && s_axi_bready) begin
                s_axi_bvalid <= 1'b0;
            end
        end
    end

    //----------------------------------------------------------------------
    // Register Ghi logic (Chặn ghi cứng dựa trên Hardware Status thay vì RS bit)
    //----------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mm2s_cr_rs        <= 1'b0; mm2s_cr_reset_r <= 1'b0; mm2s_cr_circular <= 1'b0;
            mm2s_cr_ioc_irqen <= 1'b0; mm2s_cr_err_irqen <= 1'b0;
            mm2s_sa_r         <= {ADDR_WIDTH{1'b0}};
            mm2s_hsize_r      <= 16'h0; mm2s_vsize_r <= 16'h0; mm2s_stride_r <= 16'h0;
            mm2s_sr_ioc_irq   <= 1'b0; mm2s_sr_decerr <= 1'b0; mm2s_sr_slverr <= 1'b0;

            s2mm_cr_rs        <= 1'b0; s2mm_cr_reset_r <= 1'b0; s2mm_cr_circular <= 1'b0;
            s2mm_cr_ioc_irqen <= 1'b0; s2mm_cr_err_irqen <= 1'b0;
            s2mm_da_r         <= {ADDR_WIDTH{1'b0}};
            s2mm_hsize_r      <= 16'h0; s2mm_vsize_r <= 16'h0; s2mm_stride_r <= 16'h0;
            s2mm_sr_ioc_irq   <= 1'b0; s2mm_sr_decerr <= 1'b0; s2mm_sr_slverr <= 1'b0; s2mm_sr_lenerr <= 1'b0;
        end else begin
            mm2s_cr_reset_r <= 1'b0;
            s2mm_cr_reset_r <= 1'b0;

            // Đồng bộ trạng thái từ lõi phần cứng (Mức ưu tiên cao nhất)
            if (mm2s_ioc_set_clk)    mm2s_sr_ioc_irq <= 1'b1;
            if (mm2s_decerr_set_clk) mm2s_sr_decerr  <= 1'b1;
            if (mm2s_slverr_set_clk) mm2s_sr_slverr  <= 1'b1;
            
            if (s2mm_ioc_set_clk)    s2mm_sr_ioc_irq <= 1'b1;
            if (s2mm_decerr_set_clk) s2mm_sr_decerr  <= 1'b1;
            if (s2mm_slverr_set_clk) s2mm_sr_slverr  <= 1'b1;
            if (s2mm_lenerr_set_clk) s2mm_sr_lenerr  <= 1'b1;

            // CPU thực thi lệnh ghi (Chỉ cho phép nếu phản hồi đạt trạng thái OKAY)
            if (slv_reg_wren && (write_resp_mux == 2'b00)) begin
                case (aw_addr_lat)
                    A_MM2S_DMACR: begin
                        if (w_strb_lat[0]) begin
                            mm2s_cr_rs       <= w_data_lat[0];
                            mm2s_cr_circular <= w_data_lat[1];
                            mm2s_cr_reset_r  <= w_data_lat[2];
                        end
                        if (w_strb_lat[1]) begin
                            mm2s_cr_ioc_irqen <= w_data_lat[12];
                            mm2s_cr_err_irqen <= w_data_lat[14];
                        end
                    end
                    
                    A_MM2S_DMASR: begin // W1C bits
                        if (w_strb_lat[1]) begin
                            if (w_data_lat[12] && !mm2s_ioc_set_clk)    mm2s_sr_ioc_irq <= 1'b0;
                            if (w_data_lat[14] && !mm2s_decerr_set_clk) mm2s_sr_decerr  <= 1'b0;
                            if (w_data_lat[15] && !mm2s_slverr_set_clk) mm2s_sr_slverr  <= 1'b0;
                        end
                    end
                    
                    // FIXED: Chỉ cho phép ghi tham số cấu hình khi lõi phần cứng báo dừng (mm2s_halted == 1)
                    A_MM2S_SA: begin
                        if (w_strb_lat[3:0] == 4'hF) mm2s_sa_r <= w_data_lat;
                    end
                    A_MM2S_HSIZE: begin
                        if (w_strb_lat[0]) mm2s_hsize_r[7:0]  <= w_data_lat[7:0];
                        if (w_strb_lat[1]) mm2s_hsize_r[15:8] <= w_data_lat[15:8];
                    end
                    A_MM2S_VSIZE: begin
                        if (w_strb_lat[0]) mm2s_vsize_r[7:0]  <= w_data_lat[7:0];
                        if (w_strb_lat[1]) mm2s_vsize_r[15:8] <= w_data_lat[15:8];
                    end
                    A_MM2S_STRIDE: begin
                        if (w_strb_lat[0]) mm2s_stride_r[7:0]  <= w_data_lat[7:0];
                        if (w_strb_lat[1]) mm2s_stride_r[15:8] <= w_data_lat[15:8];
                    end

                    A_S2MM_DMACR: begin
                        if (w_strb_lat[0]) begin
                            s2mm_cr_rs       <= w_data_lat[0];
                            s2mm_cr_circular <= w_data_lat[1];
                            s2mm_cr_reset_r  <= w_data_lat[2];
                        end
                        if (w_strb_lat[1]) begin
                            s2mm_cr_ioc_irqen <= w_data_lat[12];
                            s2mm_cr_err_irqen <= w_data_lat[14];
                        end
                    end
                    
                    A_S2MM_DMASR: begin // W1C bits
                        if (w_strb_lat[1]) begin
                            if (w_data_lat[12] && !s2mm_ioc_set_clk)    s2mm_sr_ioc_irq <= 1'b0;
                            if (w_data_lat[14] && !s2mm_decerr_set_clk) s2mm_sr_decerr  <= 1'b0;
                            if (w_data_lat[15] && !s2mm_slverr_set_clk) s2mm_sr_slverr  <= 1'b0;
                        end
                        if (w_strb_lat[2]) begin
                            if (w_data_lat[16] && !s2mm_lenerr_set_clk) s2mm_sr_lenerr  <= 1'b0;
                        end
                    end
                    
                    // FIXED: Chỉ cho phép ghi tham số cấu hình khi lõi phần cứng báo dừng (s2mm_halted == 1)
                    A_S2MM_DA: begin
                        if (w_strb_lat[3:0] == 4'hF) s2mm_da_r <= w_data_lat;
                    end
                    A_S2MM_HSIZE: begin
                        if (w_strb_lat[0]) s2mm_hsize_r[7:0]  <= w_data_lat[7:0];
                        if (w_strb_lat[1]) s2mm_hsize_r[15:8] <= w_data_lat[15:8];
                    end
                    A_S2MM_VSIZE: begin
                        if (w_strb_lat[0]) s2mm_vsize_r[7:0]  <= w_data_lat[7:0];
                        if (w_strb_lat[1]) s2mm_vsize_r[15:8] <= w_data_lat[15:8];
                    end
                    A_S2MM_STRIDE: begin
                        if (w_strb_lat[0]) s2mm_stride_r[7:0]  <= w_data_lat[7:0];
                        if (w_strb_lat[1]) s2mm_stride_r[15:8] <= w_data_lat[15:8];
                    end
                    default: ;
                endcase
            end
        end
    end

    //----------------------------------------------------------------------
    // AXI4-Lite Read Handshake & Data Mux 
    //----------------------------------------------------------------------
    reg [11:0] araddr_reg;
    wire       read_addr_valid;

    assign read_addr_valid = (araddr_reg == A_MM2S_DMACR)  || (araddr_reg == A_MM2S_DMASR)  ||
                             (araddr_reg == A_MM2S_SA)     || (araddr_reg == A_MM2S_HSIZE)  ||
                             (araddr_reg == A_MM2S_VSIZE)  || (araddr_reg == A_MM2S_STRIDE) ||
                             (araddr_reg == A_S2MM_DMACR)  || (araddr_reg == A_S2MM_DMASR)  ||
                             (araddr_reg == A_S2MM_DA)     || (araddr_reg == A_S2MM_HSIZE)  ||
                             (araddr_reg == A_S2MM_VSIZE)  || (araddr_reg == A_S2MM_STRIDE) ||
                             (araddr_reg == A_DMAC_CAP)    || (araddr_reg == A_DMAC_VER);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_axi_arready <= 1'b0;
            araddr_reg    <= 12'h0;
        end else begin
            if (s_axi_arvalid && !s_axi_arready) begin
                s_axi_arready <= 1'b1;
                araddr_reg    <= s_axi_araddr[11:0];
            end else begin
                s_axi_arready <= 1'b0;
            end
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_axi_rvalid <= 1'b0;
            s_axi_rdata  <= 32'h0;
            s_axi_rresp  <= 2'b00;
        end else begin
            if (s_axi_arready && s_axi_arvalid && !s_axi_rvalid) begin
                s_axi_rvalid <= 1'b1;
                if (read_addr_valid) begin
                    s_axi_rresp <= 2'b00; 
                    case (araddr_reg)
                        A_MM2S_DMACR:  s_axi_rdata <= {16'h0, 1'b0, mm2s_cr_err_irqen, 1'b0, mm2s_cr_ioc_irqen, 9'h0, mm2s_cr_reset_r, mm2s_cr_circular, mm2s_cr_rs};
                        A_MM2S_DMASR:  s_axi_rdata <= {16'h0, mm2s_sr_slverr, mm2s_sr_decerr, 1'b0, mm2s_sr_ioc_irq, 9'h0, 1'b0, mm2s_idle, mm2s_halted};
                        A_MM2S_SA:     s_axi_rdata <= mm2s_sa_r;
                        A_MM2S_HSIZE:  s_axi_rdata <= {16'h0, mm2s_hsize_r};
                        A_MM2S_VSIZE:  s_axi_rdata <= {16'h0, mm2s_vsize_r};
                        A_MM2S_STRIDE: s_axi_rdata <= {16'h0, mm2s_stride_r};
                        
                        A_S2MM_DMACR:  s_axi_rdata <= {16'h0, 1'b0, s2mm_cr_err_irqen, 1'b0, s2mm_cr_ioc_irqen, 9'h0, s2mm_cr_reset_r, s2mm_cr_circular, s2mm_cr_rs};
                        A_S2MM_DMASR:  s_axi_rdata <= {15'h0, s2mm_sr_lenerr, s2mm_sr_slverr, s2mm_sr_decerr, 1'b0, s2mm_sr_ioc_irq, 9'h0, 1'b0, s2mm_idle, s2mm_halted};
                        A_S2MM_DA:     s_axi_rdata <= s2mm_da_r;
                        A_S2MM_HSIZE:  s_axi_rdata <= {16'h0, s2mm_hsize_r};
                        A_S2MM_VSIZE:  s_axi_rdata <= {16'h0, s2mm_vsize_r};
                        A_S2MM_STRIDE: s_axi_rdata <= {16'h0, s2mm_stride_r};
                                
                        // [Capability Register]: Báo cấu hình thông số vật lý của IP
                        A_DMAC_CAP:    s_axi_rdata <= {16'h0, CAP_ADDR_WIDTH, 4'h1, 4'h1}; 
                        A_DMAC_VER:    s_axi_rdata <= 32'h2026_0100; 
                        default:       s_axi_rdata <= 32'h0;
                    endcase
                end else begin
                    s_axi_rresp <= 2'b11; // DECERR 
                    s_axi_rdata <= 32'hDEADBEEF;
                end
            end else if (s_axi_rvalid && s_axi_rready) begin
                s_axi_rvalid <= 1'b0;
            end
        end
    end

    //----------------------------------------------------------------------
    // Output assignments
    //----------------------------------------------------------------------
    assign mm2s_run        = mm2s_cr_rs;
    assign mm2s_reset      = mm2s_cr_reset_r;
    assign mm2s_circular   = mm2s_cr_circular;
    assign mm2s_ioc_irq_en = mm2s_cr_ioc_irqen;
    assign mm2s_err_irq_en = mm2s_cr_err_irqen;
    assign mm2s_sa         = mm2s_sa_r;
    assign mm2s_hsize      = mm2s_hsize_r;
    assign mm2s_vsize      = mm2s_vsize_r;
    assign mm2s_stride     = mm2s_stride_r;

    assign s2mm_run        = s2mm_cr_rs;
    assign s2mm_reset      = s2mm_cr_reset_r;
    assign s2mm_circular   = s2mm_cr_circular;
    assign s2mm_ioc_irq_en = s2mm_cr_ioc_irqen;
    assign s2mm_err_irq_en = s2mm_cr_err_irqen;
    assign s2mm_da         = s2mm_da_r;
    assign s2mm_hsize      = s2mm_hsize_r;
    assign s2mm_vsize      = s2mm_vsize_r;
    assign s2mm_stride     = s2mm_stride_r;

    assign mm2s_irq_out = (mm2s_sr_ioc_irq & mm2s_cr_ioc_irqen) |
                          ((mm2s_sr_decerr | mm2s_sr_slverr) & mm2s_cr_err_irqen);

    assign s2mm_irq_out = (s2mm_sr_ioc_irq & s2mm_cr_ioc_irqen) |
                          ((s2mm_sr_decerr | s2mm_sr_slverr | s2mm_sr_lenerr) & s2mm_cr_err_irqen);

endmodule

//=============================================================================
// Sub-Module Helper: dmac_pulse_cdc
//=============================================================================
module dmac_pulse_cdc (
    input  wire clk_in,
    input  wire clk_out,
    input  wire rst_n,
    input  wire pulse_in,
    output wire pulse_out
);
    reg        toggle_in;
    (* ASYNC_REG = "TRUE" *) reg  [2:0] toggle_out_sync;

    always @(posedge clk_in or negedge rst_n) begin
        if (!rst_n) toggle_in <= 1'b0;
        else if (pulse_in) toggle_in <= ~toggle_in;
    end

    always @(posedge clk_out or negedge rst_n) begin
        if (!rst_n) toggle_out_sync <= 3'b0;
        else toggle_out_sync <= {toggle_out_sync[1:0], toggle_in};
    end

    assign pulse_out = toggle_out_sync[2] ^ toggle_out_sync[1];

endmodule