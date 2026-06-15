`timescale 1ns / 1ps

module axi_dmac_tb;

    localparam ADDR_WIDTH = 32;
    localparam DATA_WIDTH = 32;
    localparam MAX_BURST  = 16;
    localparam FIFO_DEPTH = 64;

    reg clk = 0;
    reg rst_n = 0;

    // AXI-Lite CSR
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

    // MM2S AXI4-Full read master / source memory slave
    wire [ADDR_WIDTH-1:0] m_axi_mm2s_araddr;
    wire [7:0]            m_axi_mm2s_arlen;
    wire [2:0]            m_axi_mm2s_arsize;
    wire [1:0]            m_axi_mm2s_arburst;
    wire                  m_axi_mm2s_arvalid;
    reg                   m_axi_mm2s_arready;
    reg  [DATA_WIDTH-1:0] m_axi_mm2s_rdata;
    reg  [1:0]            m_axi_mm2s_rresp;
    reg                   m_axi_mm2s_rlast;
    reg                   m_axi_mm2s_rvalid;
    wire                  m_axi_mm2s_rready;

    // MM2S stream output
    wire [DATA_WIDTH-1:0] m_axis_mm2s_tdata;
    wire                  m_axis_mm2s_tvalid;
    wire                  m_axis_mm2s_tlast;
    reg                   m_axis_mm2s_tready;

    // S2MM stream input
    wire [DATA_WIDTH-1:0] s_axis_s2mm_tdata;
    wire                  s_axis_s2mm_tvalid;
    wire                  s_axis_s2mm_tlast;
    wire                  s_axis_s2mm_tready;

    // S2MM AXI4-Full write master / destination memory slave
    wire [ADDR_WIDTH-1:0] m_axi_s2mm_awaddr;
    wire [7:0]            m_axi_s2mm_awlen;
    wire [2:0]            m_axi_s2mm_awsize;
    wire [1:0]            m_axi_s2mm_awburst;
    wire                  m_axi_s2mm_awvalid;
    reg                   m_axi_s2mm_awready;
    wire [DATA_WIDTH-1:0] m_axi_s2mm_wdata;
    wire                  m_axi_s2mm_wvalid;
    wire                  m_axi_s2mm_wlast;
    reg                   m_axi_s2mm_wready;
    reg  [1:0]            m_axi_s2mm_bresp;
    reg                   m_axi_s2mm_bvalid;
    wire                  m_axi_s2mm_bready;

    wire irq;

    // Source / destination memory
    reg [DATA_WIDTH-1:0] src_mem [0:1023];
    reg [DATA_WIDTH-1:0] dst_mem [0:1023];

    // Loopback stream connection
    assign s_axis_s2mm_tdata  = m_axis_mm2s_tdata;
    assign s_axis_s2mm_tvalid = m_axis_mm2s_tvalid;
    assign s_axis_s2mm_tlast  = m_axis_mm2s_tlast;
    assign m_axis_mm2s_tready = s_axis_s2mm_tready;

    // Instantiate DUT
    axi_dmac_top #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH),
        .MAX_BURST(MAX_BURST),
        .FIFO_DEPTH(FIFO_DEPTH)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),

        .s_axil_awaddr(s_axil_awaddr),
        .s_axil_awvalid(s_axil_awvalid),
        .s_axil_awready(s_axil_awready),

        .s_axil_wdata(s_axil_wdata),
        .s_axil_wstrb(s_axil_wstrb),
        .s_axil_wvalid(s_axil_wvalid),
        .s_axil_wready(s_axil_wready),

        .s_axil_bresp(s_axil_bresp),
        .s_axil_bvalid(s_axil_bvalid),
        .s_axil_bready(s_axil_bready),

        .s_axil_araddr(s_axil_araddr),
        .s_axil_arvalid(s_axil_arvalid),
        .s_axil_arready(s_axil_arready),

        .s_axil_rdata(s_axil_rdata),
        .s_axil_rresp(s_axil_rresp),
        .s_axil_rvalid(s_axil_rvalid),
        .s_axil_rready(s_axil_rready),

        .m_axi_mm2s_araddr(m_axi_mm2s_araddr),
        .m_axi_mm2s_arlen(m_axi_mm2s_arlen),
        .m_axi_mm2s_arsize(m_axi_mm2s_arsize),
        .m_axi_mm2s_arburst(m_axi_mm2s_arburst),
        .m_axi_mm2s_arvalid(m_axi_mm2s_arvalid),
        .m_axi_mm2s_arready(m_axi_mm2s_arready),

        .m_axi_mm2s_rdata(m_axi_mm2s_rdata),
        .m_axi_mm2s_rresp(m_axi_mm2s_rresp),
        .m_axi_mm2s_rlast(m_axi_mm2s_rlast),
        .m_axi_mm2s_rvalid(m_axi_mm2s_rvalid),
        .m_axi_mm2s_rready(m_axi_mm2s_rready),

        .m_axis_mm2s_tdata(m_axis_mm2s_tdata),
        .m_axis_mm2s_tvalid(m_axis_mm2s_tvalid),
        .m_axis_mm2s_tlast(m_axis_mm2s_tlast),
        .m_axis_mm2s_tready(m_axis_mm2s_tready),

        .s_axis_s2mm_tdata(s_axis_s2mm_tdata),
        .s_axis_s2mm_tvalid(s_axis_s2mm_tvalid),
        .s_axis_s2mm_tlast(s_axis_s2mm_tlast),
        .s_axis_s2mm_tready(s_axis_s2mm_tready),

        .m_axi_s2mm_awaddr(m_axi_s2mm_awaddr),
        .m_axi_s2mm_awlen(m_axi_s2mm_awlen),
        .m_axi_s2mm_awsize(m_axi_s2mm_awsize),
        .m_axi_s2mm_awburst(m_axi_s2mm_awburst),
        .m_axi_s2mm_awvalid(m_axi_s2mm_awvalid),
        .m_axi_s2mm_awready(m_axi_s2mm_awready),

        .m_axi_s2mm_wdata(m_axi_s2mm_wdata),
        .m_axi_s2mm_wvalid(m_axi_s2mm_wvalid),
        .m_axi_s2mm_wlast(m_axi_s2mm_wlast),
        .m_axi_s2mm_wready(m_axi_s2mm_wready),

        .m_axi_s2mm_bresp(m_axi_s2mm_bresp),
        .m_axi_s2mm_bvalid(m_axi_s2mm_bvalid),
        .m_axi_s2mm_bready(m_axi_s2mm_bready),

        .irq(irq)
    );

    // MM2S read slave state
    reg [ADDR_WIDTH-1:0] rd_addr;
    reg [7:0]            rd_beats_left;
    reg                  rd_busy;

    // S2MM write slave state
    reg [ADDR_WIDTH-1:0] wr_addr;
    reg [7:0]            wr_beats_left;
    reg                  wr_busy;

    assign m_axi_mm2s_rready = 1'b1; // source memory always ready
    assign m_axi_s2mm_bready = 1'b1; // always accept write response

    always #5 clk = ~clk;

    initial begin
        integer i;
        for (i = 0; i < 1024; i = i + 1) begin
            src_mem[i] = i;
            dst_mem[i] = 32'hDEAD_BEEF;
        end

        s_axil_awaddr  = 0;
        s_axil_awvalid = 0;
        s_axil_wdata   = 0;
        s_axil_wstrb   = 0;
        s_axil_wvalid  = 0;
        s_axil_bready  = 0;
        s_axil_araddr  = 0;
        s_axil_arvalid = 0;
        s_axil_rready  = 0;
        m_axi_mm2s_arready = 0;
        m_axi_mm2s_rdata  = 0;
        m_axi_mm2s_rresp  = 2'b00;
        m_axi_mm2s_rlast  = 0;
        m_axi_mm2s_rvalid = 0;
        m_axis_mm2s_tready = 0;
        m_axi_s2mm_awready = 0;
        m_axi_s2mm_wready = 0;
        m_axi_s2mm_bresp  = 2'b00;
        m_axi_s2mm_bvalid = 0;
        rst_n = 0;
        #25;
        rst_n = 1;
        #20;

        // configure MM2S
        axi_lite_write(32'h0000_0008, 32'h0000_0000); // SA
        axi_lite_write(32'h0000_000C, 32'h0000_0010); // HSIZE = 16 bytes
        axi_lite_write(32'h0000_0010, 32'h0000_0004); // VSIZE = 4 lines
        axi_lite_write(32'h0000_0014, 32'h0000_0010); // STRIDE = 16 bytes

        // configure S2MM
        axi_lite_write(32'h0000_0038, 32'h0000_1000); // DA
        axi_lite_write(32'h0000_003C, 32'h0000_0010); // HSIZE = 16 bytes
        axi_lite_write(32'h0000_0040, 32'h0000_0004); // VSIZE = 4 lines
        axi_lite_write(32'h0000_0044, 32'h0000_0010); // STRIDE = 16 bytes

        // enable interrupts and start both engines
        axi_lite_write(32'h0000_0000, 32'h0000_1001); // MM2S run + IOC_EN
        axi_lite_write(32'h0000_0030, 32'h0000_1001); // S2MM run + IOC_EN

        // wait for completion
        wait (irq == 1'b1);
        #20;

        // verify data
        for (i = 0; i < 16; i = i + 1) begin
            if (dst_mem[i] !== src_mem[i]) begin
                $display("ERROR: mismatch at word %0d: expected %08X, got %08X",
                         i, src_mem[i], dst_mem[i]);
                $fatal;
            end
        end

        $display("TEST PASSED");
        $finish;
    end

    task axi_lite_write(input [31:0] addr, input [31:0] data);
        begin
            s_axil_awaddr  <= addr;
            s_axil_awvalid <= 1;
            s_axil_wdata   <= data;
            s_axil_wstrb   <= 4'hF;
            s_axil_wvalid  <= 1;
            @(posedge clk);
            while (!s_axil_awready || !s_axil_wready) @(posedge clk);
            s_axil_awvalid <= 0;
            s_axil_wvalid  <= 0;
            @(posedge clk);
            while (!s_axil_bvalid) @(posedge clk);
            s_axil_bready <= 1;
            @(posedge clk);
            s_axil_bready <= 0;
            @(posedge clk);
        end
    endtask

    // Simple AXI4-Full read slave
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rd_busy         <= 0;
            rd_beats_left   <= 0;
            rd_addr         <= 0;
            m_axi_mm2s_rvalid <= 0;
            m_axi_mm2s_rlast  <= 0;
            m_axi_mm2s_rresp  <= 2'b00;
            m_axi_mm2s_rdata  <= 0;
            m_axi_mm2s_arready <= 1;
        end else begin
            if (!rd_busy && m_axi_mm2s_arvalid && m_axi_mm2s_arready) begin
                rd_busy       <= 1;
                rd_beats_left <= m_axi_mm2s_arlen + 1;
                rd_addr       <= m_axi_mm2s_araddr;
                m_axi_mm2s_arready <= 0;
            end

            if (rd_busy && !m_axi_mm2s_rvalid) begin
                m_axi_mm2s_rvalid <= 1;
                m_axi_mm2s_rdata  <= src_mem[rd_addr[11:2]];
                m_axi_mm2s_rlast  <= (rd_beats_left == 1);
            end else if (m_axi_mm2s_rvalid && m_axi_mm2s_rready) begin
                if (rd_beats_left == 1) begin
                    rd_busy         <= 0;
                    m_axi_mm2s_rvalid <= 0;
                    m_axi_mm2s_rlast  <= 0;
                    m_axi_mm2s_arready <= 1;
                end else begin
                    rd_beats_left <= rd_beats_left - 1;
                    rd_addr       <= rd_addr + 4;
                    m_axi_mm2s_rdata <= src_mem[(rd_addr + 4)[11:2]];
                    m_axi_mm2s_rlast <= (rd_beats_left == 2);
                end
            end
        end
    end

    // Simple AXI4-Full write slave
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_busy         <= 0;
            wr_beats_left   <= 0;
            wr_addr         <= 0;
            m_axi_s2mm_awready <= 1;
            m_axi_s2mm_wready  <= 0;
            m_axi_s2mm_bvalid  <= 0;
            m_axi_s2mm_bresp   <= 2'b00;
        end else begin
            if (!wr_busy && m_axi_s2mm_awvalid && m_axi_s2mm_awready) begin
                wr_busy         <= 1;
                wr_beats_left   <= m_axi_s2mm_awlen + 1;
                wr_addr         <= m_axi_s2mm_awaddr;
                m_axi_s2mm_awready <= 0;
                m_axi_s2mm_wready  <= 1;
            end

            if (wr_busy && m_axi_s2mm_wvalid && m_axi_s2mm_wready) begin
                dst_mem[wr_addr[11:2]] <= m_axi_s2mm_wdata;
                if (wr_beats_left == 1) begin
                    wr_busy         <= 0;
                    wr_beats_left   <= 0;
                    m_axi_s2mm_wready <= 0;
                    m_axi_s2mm_bvalid <= 1;
                end else begin
                    wr_beats_left <= wr_beats_left - 1;
                    wr_addr       <= wr_addr + 4;
                end
            end

            if (m_axi_s2mm_bvalid && m_axi_s2mm_bready) begin
                m_axi_s2mm_bvalid <= 0;
                m_axi_s2mm_awready <= 1;
            end
        end
    end

endmodule
