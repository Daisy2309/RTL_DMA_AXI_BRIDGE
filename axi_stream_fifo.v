// -----------------------------------------------------------------------------
// File: axi_stream_fifo.v
// Language: Verilog-2001 (IEEE Std 1364-2001)
// Description: Fully registered AXI-Stream FIFO with BRAM pipeline control
//              utilizing ANSI-style port declarations and always @(*).
// -----------------------------------------------------------------------------

`timescale 1ns / 1ps

module axi_stream_fifo #(
    parameter DATA_WIDTH          = 32,
    parameter USER_WIDTH          = 1,
    parameter ID_WIDTH            = 1,
    parameter DEST_WIDTH          = 1,
    parameter DEPTH               = 256, // Must be power-of-2
    parameter ADDR_WIDTH          = 8,   // log2(DEPTH)
    parameter ALMOST_FULL_THRESH  = 240,
    parameter ALMOST_EMPTY_THRESH = 16
)(
    // Global Signals
    input  wire                    clk,
    input  wire                    rst_n,
    input  wire                    flush,

    // AXI-Stream Slave Interface (Write Port)
    input  wire [DATA_WIDTH-1:0]   s_axis_tdata,
    input  wire [(DATA_WIDTH/8)-1:0] s_axis_tkeep,
    input  wire                    s_axis_tvalid,
    output wire                    s_axis_tready,
    input  wire                    s_axis_tlast,
    input  wire [USER_WIDTH-1:0]   s_axis_tuser,
    input  wire [ID_WIDTH-1:0]     s_axis_tid,
    input  wire [DEST_WIDTH-1:0]   s_axis_tdest,

    // AXI-Stream Master Interface (Read Port)
    output wire [DATA_WIDTH-1:0]   m_axis_tdata,
    output wire [(DATA_WIDTH/8)-1:0] m_axis_tkeep,
    output wire                    m_axis_tvalid,
    input  wire                    m_axis_tready,
    output wire                    m_axis_tlast,
    output wire [USER_WIDTH-1:0]   m_axis_tuser,
    output wire [ID_WIDTH-1:0]     m_axis_tid,
    output wire [DEST_WIDTH-1:0]   m_axis_tdest,

    // Status / Statistics
    output wire                    fifo_full,
    output wire                    fifo_empty,
    output wire                    fifo_almost_full,
    output wire                    fifo_almost_empty,
    output wire [ADDR_WIDTH:0]     fifo_occupancy,
    output reg  [15:0]             packet_count,
    output reg                     sticky_overflow,
    output reg                     sticky_underflow
);

    // --- Local Parameters ---
    localparam KEEP_WIDTH = DATA_WIDTH / 8;
    localparam DEST_OFFSET = 0;
    localparam ID_OFFSET   = DEST_OFFSET + DEST_WIDTH;
    localparam USER_OFFSET = ID_OFFSET   + ID_WIDTH;
    localparam TLAST_OFFSET = USER_OFFSET + USER_WIDTH;
    localparam TKEEP_OFFSET = TLAST_OFFSET + 1;
    localparam TDATA_OFFSET = TKEEP_OFFSET + KEEP_WIDTH;
    localparam SLOT_WIDTH = DATA_WIDTH + KEEP_WIDTH + 1 + USER_WIDTH + ID_WIDTH + DEST_WIDTH;

    // Elaboration-time check: ADDR_WIDTH must equal log2(DEPTH)
    generate
        if (DEPTH != (1 << ADDR_WIDTH))
            FATAL_ADDR_WIDTH_must_equal_log2_of_DEPTH invalid_param_check();
    endgenerate

    // Memory array (Infer BRAM)
    reg [SLOT_WIDTH-1:0] mem [0:DEPTH-1];

    // Pointers & Flags
    reg [ADDR_WIDTH:0] wr_ptr;
    reg [ADDR_WIDTH:0] rd_ptr;

    // Handshakes
    wire write_en;
    wire read_en;
    assign write_en = s_axis_tvalid && s_axis_tready;
    assign read_en  = m_axis_tvalid && m_axis_tready;
    
    // --- 1. RAM Write Logic and Pointers ---
    reg [SLOT_WIDTH-1:0] bram_out_reg;
    reg                  bram_out_valid;
    wire                 bram_ready;
    wire                 ram_read_en;

    assign bram_ready  = !bram_out_valid || (m_axis_tready && bram_out_valid);

    // Pointer helpers for full/empty/occupancy
    wire [ADDR_WIDTH:0] wr_ptr_next = wr_ptr + 1'b1;
    wire [ADDR_WIDTH:0] rd_ptr_next = rd_ptr + 1'b1;
    wire [ADDR_WIDTH:0] fifo_occupancy_w = (wr_ptr - rd_ptr) + bram_out_valid;
    wire fifo_mem_empty_w = (wr_ptr == rd_ptr);
    reg fifo_almost_empty_seen_data;

    assign ram_read_en = (!fifo_mem_empty_w) && bram_ready;

    wire fifo_full_w = ((wr_ptr_next[ADDR_WIDTH] != rd_ptr[ADDR_WIDTH]) &&
                       (wr_ptr_next[ADDR_WIDTH-1:0] == rd_ptr[ADDR_WIDTH-1:0]));
    wire fifo_full_active_w = fifo_full_w && !ram_read_en;

    // Packing Data
    wire [SLOT_WIDTH-1:0] wdata_slot;
    assign wdata_slot = {s_axis_tdata, s_axis_tkeep, s_axis_tlast, s_axis_tuser, s_axis_tid, s_axis_tdest};

    // SYNCHRONOUS reset (co y, khac quy uoc async cua du an): wr_ptr/rd_ptr/
    // bram_out_valid lai thang chan dia chi (ADDR*) va enable (ENARDEN) cua
    // RAMB36. Neu reset bat dong bo, cac chan dieu khien BRAM co the glitch khi
    // rst_n nha -> hong noi dung/gia tri doc, va STA khong kiem (DRC REQP-1839).
    // rst_n tu proc_sys_reset da dong bo voi clk va giu nhieu chu ky nen reset
    // dong bo cho hanh vi tuong duong. Khoi mem[] ben duoi cung chi clock-only.
    always @(posedge clk) begin
        if (!rst_n) begin
            wr_ptr                      <= 0;
            rd_ptr                      <= 0;
            bram_out_valid              <= 1'b0;
            fifo_almost_empty_seen_data <= 1'b0;
        end else if (flush) begin
            wr_ptr                      <= 0;
            rd_ptr                      <= 0;
            bram_out_valid              <= 1'b0;
            fifo_almost_empty_seen_data <= 1'b0;
        end else begin
            if (write_en || ram_read_en)
                fifo_almost_empty_seen_data <= 1'b1;
            if (write_en) begin
                wr_ptr <= wr_ptr_next;
            end
            if (ram_read_en) begin
                bram_out_valid <= 1'b1;
                rd_ptr         <= rd_ptr_next;
            end else if (m_axis_tready && m_axis_tvalid) begin
                bram_out_valid <= 1'b0;
            end
        end
    end

    // BRAM inference: array write/read in a clock-only block (no async reset on
    // the storage array). KHONG gate ghi bang 'flush': flush = soft-reset
    // (s2mm_cr_reset_r, async-reset trong dmac_csr) -> neu dua vao day no se lai
    // chan WEBWE cua RAMB36 bang 1 reg async-reset (DRC REQP-1839). 'flush' da
    // reset wr_ptr/rd_ptr ve 0 o khoi tren, nen byte lo ghi trong luc flush la
    // don't-care (FIFO rong ngay sau do) -> bo !flush an toan va dung chuan.
    always @(posedge clk) begin
        if (write_en)
            mem[wr_ptr[ADDR_WIDTH-1:0]] <= wdata_slot;
        if (ram_read_en)
            bram_out_reg <= mem[rd_ptr[ADDR_WIDTH-1:0]];
    end

    // --- 3. Master Output Stage ---
    // Directly expose the pipeline stage so valid/data stay aligned.
    assign m_axis_tdata  = bram_out_reg[TDATA_OFFSET +: DATA_WIDTH];
    assign m_axis_tkeep  = bram_out_reg[TKEEP_OFFSET +: KEEP_WIDTH];
    assign m_axis_tlast  = bram_out_reg[TLAST_OFFSET];
    assign m_axis_tuser  = bram_out_reg[USER_OFFSET +: USER_WIDTH];
    assign m_axis_tid    = bram_out_reg[ID_OFFSET +: ID_WIDTH];
    assign m_axis_tdest  = bram_out_reg[DEST_OFFSET +: DEST_WIDTH];
    assign m_axis_tvalid = bram_out_valid;

    // --- 4. Occupancy Counter & Flag Gen ---
    // When full and a downstream read occurs simultaneously, m_axis_tready
    // propagates combinatorially to s_axis_tready — AXI isolation broken only at capacity.
    assign s_axis_tready = !fifo_full_active_w;
    // Total occupancy (memory + pipeline) reaches DEPTH when the MSB of the
    // ADDR_WIDTH+1 counter is set; this is the true-full condition.
    assign fifo_full     = fifo_occupancy_w[ADDR_WIDTH];
    assign fifo_empty    = fifo_mem_empty_w && !bram_out_valid;
    assign fifo_occupancy = fifo_occupancy_w;

    assign fifo_almost_full  = (fifo_occupancy_w >= ALMOST_FULL_THRESH);
    assign fifo_almost_empty = fifo_almost_empty_seen_data &&
                               (fifo_occupancy_w <= ALMOST_EMPTY_THRESH);

    // --- 6. Packet Counter & Status Sticky ---
    // Packet counter increments for packets successfully emitted to the downstream master.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            packet_count <= 0;
        end else if (flush) begin
            packet_count <= 0;
        end else if (read_en && m_axis_tlast && packet_count != 16'hFFFF) begin
            packet_count <= packet_count + 1'b1;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sticky_overflow  <= 1'b0;
            sticky_underflow <= 1'b0;
        end else if (flush) begin
            sticky_overflow  <= 1'b0;
            sticky_underflow <= 1'b0;
        end else begin
            if (s_axis_tvalid && !s_axis_tready)
                sticky_overflow  <= 1'b1;
            // Underflow: downstream ready but FIFO has nothing to offer
            if (m_axis_tready && !m_axis_tvalid)
                sticky_underflow <= 1'b1;
        end
    end

endmodule