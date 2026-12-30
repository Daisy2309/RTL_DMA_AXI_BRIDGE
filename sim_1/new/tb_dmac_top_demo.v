`timescale 1ns / 1ps
//==============================================================================
// Testbench DEMO: tb_dmac_top_demo
// DUT           : axi_dmac_top (he thong DMA 2 kenh day du)
//
// MUC DICH: sinh waveform DON GIAN, sach, de chup hinh dua vao bao cao.
//   - Cau hinh qua AXI4-Lite roi chay DUNG 1 frame nho:
//       HSIZE=16 byte (4 word), VSIZE=1  -> 4 beat.
//   - MM2S doc src_mem -> stream -> (loopback) -> S2MM ghi dst_mem.
//   - Ca hai slave AXI (doc/ghi) LUON san sang -> bus lien mach, gon.
//   => 1 hinh tong quan: AXI-Lite config -> AR/R -> stream -> AW/W -> IRQ.
//
// Tin hieu chinh nen keo len wave:
//   s_axil_* (config), m_axi_mm2s_ar*/r*, m_axis_mm2s_t*, m_axi_s2mm_aw*/w*,
//   m_axi_s2mm_b*, irq.
//==============================================================================

module tb_dmac_top_demo;

    // -------------------------------------------------------------------------
    // Parameters
    // -------------------------------------------------------------------------
    localparam ADDR_WIDTH      = 32;
    localparam DATA_WIDTH      = 32;
    localparam MAX_BURST       = 256;
    localparam FIFO_DEPTH      = 512;
    localparam FIFO_ADDR_WIDTH = 9;
    localparam MEM_WORDS       = 4096;
    localparam CLK_HALF        = 5;   // 10 ns / 100 MHz

    // -------------------------------------------------------------------------
    // Clock / reset
    // -------------------------------------------------------------------------
    reg clk   = 1'b0;
    reg rst_n = 1'b0;
    always #CLK_HALF clk = ~clk;

    // -------------------------------------------------------------------------
    // AXI4-Lite CSR
    // -------------------------------------------------------------------------
    reg  [31:0] s_axil_awaddr;
    reg         s_axil_awvalid;
    wire        s_axil_awready;
    reg  [31:0] s_axil_wdata;
    reg  [3:0]  s_axil_wstrb;
    reg         s_axil_wvalid;
    wire        s_axil_wready;
    wire [1:0]  s_axil_bresp;
    wire        s_axil_bvalid;
    reg         s_axil_bready;
    reg  [31:0] s_axil_araddr;
    reg         s_axil_arvalid;
    wire        s_axil_arready;
    wire [31:0] s_axil_rdata;
    wire [1:0]  s_axil_rresp;
    wire        s_axil_rvalid;
    reg         s_axil_rready;

    // -------------------------------------------------------------------------
    // MM2S read master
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
    // AXI-Stream loopback MM2S -> S2MM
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
    // S2MM write master
    // -------------------------------------------------------------------------
    wire [ADDR_WIDTH-1:0] m_axi_s2mm_awaddr;
    wire [7:0]            m_axi_s2mm_awlen;
    wire [2:0]            m_axi_s2mm_awsize;
    wire [1:0]            m_axi_s2mm_awburst;
    wire                  m_axi_s2mm_awvalid;
    wire                  m_axi_s2mm_awready;
    wire [DATA_WIDTH-1:0] m_axi_s2mm_wdata;
    wire [DATA_WIDTH/8-1:0] m_axi_s2mm_wstrb;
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

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------
    axi_dmac_top #(
        .ADDR_WIDTH      (ADDR_WIDTH),
        .DATA_WIDTH      (DATA_WIDTH),
        .MAX_BURST       (MAX_BURST),
        .FIFO_DEPTH      (FIFO_DEPTH),
        .FIFO_ADDR_WIDTH (FIFO_ADDR_WIDTH)
    ) dut (
        .clk  (clk),
        .rst_n(rst_n),

        .s_axil_awaddr (s_axil_awaddr),
        .s_axil_awvalid(s_axil_awvalid),
        .s_axil_awready(s_axil_awready),
        .s_axil_wdata  (s_axil_wdata),
        .s_axil_wstrb  (s_axil_wstrb),
        .s_axil_wvalid (s_axil_wvalid),
        .s_axil_wready (s_axil_wready),
        .s_axil_bresp  (s_axil_bresp),
        .s_axil_bvalid (s_axil_bvalid),
        .s_axil_bready (s_axil_bready),
        .s_axil_araddr (s_axil_araddr),
        .s_axil_arvalid(s_axil_arvalid),
        .s_axil_arready(s_axil_arready),
        .s_axil_rdata  (s_axil_rdata),
        .s_axil_rresp  (s_axil_rresp),
        .s_axil_rvalid (s_axil_rvalid),
        .s_axil_rready (s_axil_rready),

        .m_axi_mm2s_araddr (m_axi_mm2s_araddr),
        .m_axi_mm2s_arlen  (m_axi_mm2s_arlen),
        .m_axi_mm2s_arsize (m_axi_mm2s_arsize),
        .m_axi_mm2s_arburst(m_axi_mm2s_arburst),
        .m_axi_mm2s_arvalid(m_axi_mm2s_arvalid),
        .m_axi_mm2s_arready(m_axi_mm2s_arready),
        .m_axi_mm2s_rdata  (m_axi_mm2s_rdata),
        .m_axi_mm2s_rresp  (m_axi_mm2s_rresp),
        .m_axi_mm2s_rlast  (m_axi_mm2s_rlast),
        .m_axi_mm2s_rvalid (m_axi_mm2s_rvalid),
        .m_axi_mm2s_rready (m_axi_mm2s_rready),

        .m_axis_mm2s_tdata (m_axis_mm2s_tdata),
        .m_axis_mm2s_tvalid(m_axis_mm2s_tvalid),
        .m_axis_mm2s_tlast (m_axis_mm2s_tlast),
        .m_axis_mm2s_tready(m_axis_mm2s_tready),

        .s_axis_s2mm_tdata (s_axis_s2mm_tdata),
        .s_axis_s2mm_tvalid(s_axis_s2mm_tvalid),
        .s_axis_s2mm_tlast (s_axis_s2mm_tlast),
        .s_axis_s2mm_tready(s_axis_s2mm_tready),

        .m_axi_s2mm_awaddr (m_axi_s2mm_awaddr),
        .m_axi_s2mm_awlen  (m_axi_s2mm_awlen),
        .m_axi_s2mm_awsize (m_axi_s2mm_awsize),
        .m_axi_s2mm_awburst(m_axi_s2mm_awburst),
        .m_axi_s2mm_awvalid(m_axi_s2mm_awvalid),
        .m_axi_s2mm_awready(m_axi_s2mm_awready),
        .m_axi_s2mm_wdata  (m_axi_s2mm_wdata),
        .m_axi_s2mm_wstrb  (m_axi_s2mm_wstrb),
        .m_axi_s2mm_wvalid (m_axi_s2mm_wvalid),
        .m_axi_s2mm_wlast  (m_axi_s2mm_wlast),
        .m_axi_s2mm_wready (m_axi_s2mm_wready),
        .m_axi_s2mm_bresp  (m_axi_s2mm_bresp),
        .m_axi_s2mm_bvalid (m_axi_s2mm_bvalid),
        .m_axi_s2mm_bready (m_axi_s2mm_bready),

        .irq(irq)
    );

    // -------------------------------------------------------------------------
    // MM2S read slave (LUON san sang, tra du lieu tu src_mem)
    // -------------------------------------------------------------------------
    reg [7:0]            mm2s_rem;
    reg                  mm2s_active;
    reg                  mm2s_rvalid_r;
    reg                  mm2s_rlast_r;
    reg [DATA_WIDTH-1:0] mm2s_rdata_r;
    reg [ADDR_WIDTH-1:0] mm2s_cur_addr;

    assign m_axi_mm2s_arready = ~mm2s_active;
    assign m_axi_mm2s_rvalid  =  mm2s_rvalid_r;
    assign m_axi_mm2s_rlast   =  mm2s_rlast_r;
    assign m_axi_mm2s_rdata   =  mm2s_rdata_r;
    assign m_axi_mm2s_rresp   =  2'b00;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mm2s_active   <= 1'b0;
            mm2s_rem      <= 8'd0;
            mm2s_rvalid_r <= 1'b0;
            mm2s_rlast_r  <= 1'b0;
            mm2s_rdata_r  <= {DATA_WIDTH{1'b0}};
            mm2s_cur_addr <= {ADDR_WIDTH{1'b0}};
        end else begin
            if (!mm2s_active && m_axi_mm2s_arvalid) begin
                mm2s_active   <= 1'b1;
                mm2s_cur_addr <= m_axi_mm2s_araddr;
                mm2s_rem      <= m_axi_mm2s_arlen;
            end
            if (mm2s_active) begin
                if (!mm2s_rvalid_r) begin
                    mm2s_rvalid_r <= 1'b1;
                    mm2s_rdata_r  <= src_mem[mm2s_cur_addr >> 2];
                    mm2s_rlast_r  <= (mm2s_rem == 8'd0);
                end else if (m_axi_mm2s_rready) begin
                    if (mm2s_rem == 8'd0) begin
                        mm2s_active   <= 1'b0;
                        mm2s_rvalid_r <= 1'b0;
                        mm2s_rlast_r  <= 1'b0;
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

    // -------------------------------------------------------------------------
    // S2MM write slave (LUON san sang, ghi vao dst_mem)
    // -------------------------------------------------------------------------
    reg [7:0]            s2mm_rem;
    reg                  s2mm_w_active;
    reg                  s2mm_awready_r;
    reg                  s2mm_wready_r;
    reg                  s2mm_bvalid_r;
    reg [ADDR_WIDTH-1:0] s2mm_cur_addr;

    assign m_axi_s2mm_awready = s2mm_awready_r;
    assign m_axi_s2mm_wready  = s2mm_wready_r;
    assign m_axi_s2mm_bvalid  = s2mm_bvalid_r;
    assign m_axi_s2mm_bresp   = 2'b00;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s2mm_awready_r <= 1'b1;
            s2mm_wready_r  <= 1'b0;
            s2mm_bvalid_r  <= 1'b0;
            s2mm_w_active  <= 1'b0;
            s2mm_rem       <= 8'd0;
            s2mm_cur_addr  <= {ADDR_WIDTH{1'b0}};
        end else begin
            if (s2mm_awready_r && m_axi_s2mm_awvalid) begin
                s2mm_awready_r <= 1'b0;
                s2mm_wready_r  <= 1'b1;
                s2mm_w_active  <= 1'b1;
                s2mm_cur_addr  <= m_axi_s2mm_awaddr;
                s2mm_rem       <= m_axi_s2mm_awlen;
            end
            if (s2mm_w_active && s2mm_wready_r && m_axi_s2mm_wvalid) begin
                dst_mem[s2mm_cur_addr >> 2] <= m_axi_s2mm_wdata;
                s2mm_cur_addr               <= s2mm_cur_addr + 4;
                if (m_axi_s2mm_wlast) begin
                    s2mm_w_active <= 1'b0;
                    s2mm_wready_r <= 1'b0;
                    s2mm_bvalid_r <= 1'b1;
                end else begin
                    s2mm_rem <= s2mm_rem - 8'd1;
                end
            end
            if (s2mm_bvalid_r && m_axi_s2mm_bready) begin
                s2mm_bvalid_r  <= 1'b0;
                s2mm_awready_r <= 1'b1;
            end
        end
    end

    // -------------------------------------------------------------------------
    // AXI4-Lite tasks (chuan du an, khong 'automatic')
    // -------------------------------------------------------------------------
    task axi_lite_write;
        input [31:0] addr;
        input [31:0] data;
        begin
            @(posedge clk);
            s_axil_awaddr  = addr; s_axil_awvalid = 1'b1;
            s_axil_wdata   = data; s_axil_wstrb   = 4'hF; s_axil_wvalid = 1'b1;
            @(posedge clk);
            while (!s_axil_awready) @(posedge clk);
            while (!s_axil_wready)  @(posedge clk);
            s_axil_awvalid = 1'b0; s_axil_wvalid = 1'b0;
            while (!s_axil_bvalid)  @(posedge clk);
            s_axil_bready = 1'b1; @(posedge clk); s_axil_bready = 1'b0;
        end
    endtask

    task axi_lite_read;
        input  [31:0] addr;
        output [31:0] data;
        begin
            @(posedge clk);
            s_axil_araddr = addr; s_axil_arvalid = 1'b1;
            while (!s_axil_arready) @(posedge clk);
            s_axil_arvalid = 1'b0;
            while (!s_axil_rvalid)  @(posedge clk);
            data = s_axil_rdata;
            s_axil_rready = 1'b1; @(posedge clk); s_axil_rready = 1'b0;
        end
    endtask

    // -------------------------------------------------------------------------
    // Cho IRQ (co gioi han chu ky, $fatal neu timeout)
    // -------------------------------------------------------------------------
    task wait_irq;
        input integer max_cycles;
        integer k;
        begin
            for (k = 0; k < max_cycles; k = k + 1) begin
                if (irq) disable wait_irq;
                @(posedge clk);
            end
            $fatal(1, "[%0t] TIMEOUT: IRQ khong nhan duoc trong %0d cycles",
                   $time, max_cycles);
        end
    endtask

    // Poll S2MM_DMASR[12] (IOC) - IRQ tu MM2S co the bao xong doc TRUOC khi
    // S2MM ghi het frame; cho S2MM IOC de chac chan du lieu da nam trong dst_mem.
    task wait_s2mm_ioc;
        input integer max_polls;
        reg   [31:0] st;
        integer p;
        begin
            for (p = 0; p < max_polls; p = p + 1) begin
                axi_lite_read(32'h0000_0034, st);
                if (st[12]) disable wait_s2mm_ioc;
            end
            $fatal(1, "[%0t] TIMEOUT: S2MM IOC khong set trong %0d polls",
                   $time, max_polls);
        end
    endtask

    // -------------------------------------------------------------------------
    // Stimulus
    // -------------------------------------------------------------------------
    integer i;
    reg [31:0] rd;
    integer errors;

    initial begin
        // Khoi tao bo nho: src_mem co gia tri de nhan biet, dst_mem = rac
        for (i = 0; i < MEM_WORDS; i = i + 1) begin
            src_mem[i] = 32'hA000_0000 | i;
            dst_mem[i] = 32'hDEAD_BEEF;
        end

        s_axil_awaddr  = 32'h0; s_axil_awvalid = 1'b0;
        s_axil_wdata   = 32'h0; s_axil_wstrb   = 4'h0; s_axil_wvalid = 1'b0;
        s_axil_bready  = 1'b0;
        s_axil_araddr  = 32'h0; s_axil_arvalid = 1'b0; s_axil_rready = 1'b0;

        rst_n = 1'b0;
        repeat (5) @(posedge clk);
        rst_n = 1'b1;
        repeat (5) @(posedge clk);
        $display("[%0t] --- Reset xong: cau hinh 1 frame (16B x 1 dong) ---", $time);

        // --- Cau hinh MM2S: doc tu src_mem[0], 16 byte, 1 dong ---
        axi_lite_write(32'h0000_0008, 32'h0000_0000); // MM2S_SA
        axi_lite_write(32'h0000_000C, 32'h0000_0010); // MM2S_HSIZE  = 16 B
        axi_lite_write(32'h0000_0010, 32'h0000_0001); // MM2S_VSIZE  = 1
        axi_lite_write(32'h0000_0014, 32'h0000_0010); // MM2S_STRIDE = 16 B

        // --- Cau hinh S2MM: ghi ra dst_mem[0x800] (byte 0x2000) ---
        axi_lite_write(32'h0000_0038, 32'h0000_2000); // S2MM_DA
        axi_lite_write(32'h0000_003C, 32'h0000_0010); // S2MM_HSIZE  = 16 B
        axi_lite_write(32'h0000_0040, 32'h0000_0001); // S2MM_VSIZE  = 1
        axi_lite_write(32'h0000_0044, 32'h0000_0010); // S2MM_STRIDE = 16 B

        // --- Khoi dong ca hai kenh (run + IOC_IRQ_EN) ---
        axi_lite_write(32'h0000_0000, 32'h0000_1001); // MM2S_DMACR
        axi_lite_write(32'h0000_0030, 32'h0000_1001); // S2MM_DMACR
        $display("[%0t] --- Da khoi dong ca 2 kenh, cho IRQ ---", $time);

        wait_irq(5000);
        $display("[%0t] --- Nhan IRQ ---", $time);
        wait_s2mm_ioc(300);
        $display("[%0t] --- S2MM ghi xong (IOC): frame hoan tat ---", $time);

        // --- Doi chieu du lieu (4 word) ---
        errors = 0;
        for (i = 0; i < 4; i = i + 1) begin
            if (dst_mem[32'h800 + i] !== src_mem[i]) begin
                $display("  MISMATCH dst_mem[%0d]=0x%08h exp 0x%08h",
                         32'h800 + i, dst_mem[32'h800 + i], src_mem[i]);
                errors = errors + 1;
            end
        end
        if (errors == 0)
            $display("[%0t] --- Doi chieu 4 word: PASS ---", $time);
        else
            $fatal(1, "[%0t] --- Doi chieu FAIL (%0d loi) ---", $time, errors);

        repeat (10) @(posedge clk);
        $display("[%0t] --- DEMO TOP hoan tat ---", $time);
        $finish;
    end

    // -------------------------------------------------------------------------
    // Watchdog
    // -------------------------------------------------------------------------
    initial begin
        #2_000_000;
        $fatal(1, "[%0t] WATCHDOG: mo phong vuot 2 ms (co the treo)", $time);
    end

endmodule
