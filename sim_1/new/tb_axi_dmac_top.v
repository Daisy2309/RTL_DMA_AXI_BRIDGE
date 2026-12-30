`timescale 1ns / 1ps
// =============================================================================
//  tb_axi_dmac_top.v  -  Full simulation testbench for axi_dmac_top
//
//  Fixes vs. original:
//    1. dst_mem sized to 2048 words; S2MM_DA = 0x2000 maps into valid range
//    2. MM2S slave read-data address advances correctly (addr+4 before fetch)
//    3. m_axi_s2mm_wready driven only from one clocked process (no multi-driver)
//    4. AW-accept gate held until B-handshake completes (no AW/B overlap)
//    5. axi_lite_write/read tasks are edge-aligned, glitch-free
//    6. Verification checks the correct dst_mem region (offset 0x800..0x80F)
//    7. Four independent test cases:
//         TC1 - basic 4×4-word 2D transfer (stride == hsize, contiguous)
//         TC2 - 2D transfer with stride > hsize (non-contiguous source)
//         TC3 - single-line burst (vsize=1)
//         TC4 - halt/reset during transfer, confirm clean restart
// =============================================================================

module tb_axi_dmac_top;

    // -------------------------------------------------------------------------
    // Parameters
    // -------------------------------------------------------------------------
    localparam ADDR_WIDTH = 32;
    localparam DATA_WIDTH = 32;
    localparam MAX_BURST       = 256;
    localparam FIFO_DEPTH      = 512;
    localparam FIFO_ADDR_WIDTH = 9;
    localparam MEM_WORDS  = 8192;   // large enough for all addresses used

    localparam CLK_HALF   = 5;      // 10 ns clock period

    // -------------------------------------------------------------------------
    // Clock / reset
    // -------------------------------------------------------------------------
    reg clk        = 1'b0;
    reg rst_n      = 1'b0;
    reg slave_reset = 1'b0; // synchronous reset for slave models (pulsed in sw_reset_dma)

    always #CLK_HALF clk = ~clk;

    // -------------------------------------------------------------------------
    // AXI4-Lite CSR signals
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
    // MM2S AXI4-Full read master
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
    // AXI-Stream (loopback MM2S → S2MM)
    // -------------------------------------------------------------------------
    wire [DATA_WIDTH-1:0] m_axis_mm2s_tdata;
    wire                  m_axis_mm2s_tvalid;
    wire                  m_axis_mm2s_tlast;
    wire                  m_axis_mm2s_tready;

    wire [DATA_WIDTH-1:0] s_axis_s2mm_tdata;
    wire                  s_axis_s2mm_tvalid;
    wire                  s_axis_s2mm_tlast;
    wire                  s_axis_s2mm_tready;

    // Direct loopback: MM2S output feeds S2MM input
    assign s_axis_s2mm_tdata  = m_axis_mm2s_tdata;
    assign s_axis_s2mm_tvalid = m_axis_mm2s_tvalid;
    assign s_axis_s2mm_tlast  = m_axis_mm2s_tlast;
    assign m_axis_mm2s_tready = s_axis_s2mm_tready;

    // -------------------------------------------------------------------------
    // S2MM AXI4-Full write master
    // -------------------------------------------------------------------------
    wire [ADDR_WIDTH-1:0] m_axi_s2mm_awaddr;
    wire [7:0]            m_axi_s2mm_awlen;
    wire [2:0]            m_axi_s2mm_awsize;
    wire [1:0]            m_axi_s2mm_awburst;
    wire                  m_axi_s2mm_awvalid;
    wire                  m_axi_s2mm_awready;
    wire [DATA_WIDTH-1:0] m_axi_s2mm_wdata;
    wire                  m_axi_s2mm_wvalid;
    wire                  m_axi_s2mm_wlast;
    wire                  m_axi_s2mm_wready;
    wire [1:0]            m_axi_s2mm_bresp;
    wire                  m_axi_s2mm_bvalid;
    wire                  m_axi_s2mm_bready;

    // Interrupt
    wire irq;

    // -------------------------------------------------------------------------
    // Memory models
    // -------------------------------------------------------------------------
    reg [DATA_WIDTH-1:0] src_mem [0:MEM_WORDS-1];
    reg [DATA_WIDTH-1:0] dst_mem [0:MEM_WORDS-1];

    // =========================================================================
    // DUT instantiation
    // =========================================================================
    axi_dmac_top #(
        .ADDR_WIDTH (ADDR_WIDTH),
        .DATA_WIDTH (DATA_WIDTH),
        .MAX_BURST       (MAX_BURST),
        .FIFO_DEPTH      (FIFO_DEPTH),
        .FIFO_ADDR_WIDTH (FIFO_ADDR_WIDTH)
    ) dut (
        .clk  (clk),
        .rst_n(rst_n),

        // AXI4-Lite CSR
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

        // MM2S read master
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

        // MM2S stream output
        .m_axis_mm2s_tdata (m_axis_mm2s_tdata),
        .m_axis_mm2s_tvalid(m_axis_mm2s_tvalid),
        .m_axis_mm2s_tlast (m_axis_mm2s_tlast),
        .m_axis_mm2s_tready(m_axis_mm2s_tready),

        // S2MM stream input
        .s_axis_s2mm_tdata (s_axis_s2mm_tdata),
        .s_axis_s2mm_tvalid(s_axis_s2mm_tvalid),
        .s_axis_s2mm_tlast (s_axis_s2mm_tlast),
        .s_axis_s2mm_tready(s_axis_s2mm_tready),

        // S2MM write master
        .m_axi_s2mm_awaddr (m_axi_s2mm_awaddr),
        .m_axi_s2mm_awlen  (m_axi_s2mm_awlen),
        .m_axi_s2mm_awsize (m_axi_s2mm_awsize),
        .m_axi_s2mm_awburst(m_axi_s2mm_awburst),
        .m_axi_s2mm_awvalid(m_axi_s2mm_awvalid),
        .m_axi_s2mm_awready(m_axi_s2mm_awready),
        .m_axi_s2mm_wdata  (m_axi_s2mm_wdata),
        .m_axi_s2mm_wvalid (m_axi_s2mm_wvalid),
        .m_axi_s2mm_wlast  (m_axi_s2mm_wlast),
        .m_axi_s2mm_wready (m_axi_s2mm_wready),
        .m_axi_s2mm_bresp  (m_axi_s2mm_bresp),
        .m_axi_s2mm_bvalid (m_axi_s2mm_bvalid),
        .m_axi_s2mm_bready (m_axi_s2mm_bready),

        .irq(irq)
    );

    // =========================================================================
    // MM2S read slave model
    //   - accepts one AR burst at a time
    //   - returns data from src_mem[], advancing address correctly each beat
    // =========================================================================
    reg [7:0]            mm2s_rem;
    reg                  mm2s_active;
    reg                  mm2s_rvalid_r;
    reg                  mm2s_rlast_r;
    reg [DATA_WIDTH-1:0] mm2s_rdata_r;
    // Running byte-address of the *next* word to present
    reg [ADDR_WIDTH-1:0] mm2s_cur_addr;

    assign m_axi_mm2s_arready = ~mm2s_active;
    assign m_axi_mm2s_rvalid  =  mm2s_rvalid_r;
    assign m_axi_mm2s_rlast   =  mm2s_rlast_r;
    assign m_axi_mm2s_rdata   =  mm2s_rdata_r;
    assign m_axi_mm2s_rresp   =  2'b00;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || slave_reset) begin
            mm2s_active   <= 1'b0;
            mm2s_rem      <= 8'd0;
            mm2s_rvalid_r <= 1'b0;
            mm2s_rlast_r  <= 1'b0;
            mm2s_rdata_r  <= {DATA_WIDTH{1'b0}};
            mm2s_cur_addr <= {ADDR_WIDTH{1'b0}};
        end else begin
            // ------- accept new burst address -------
            if (!mm2s_active && m_axi_mm2s_arvalid)
                begin
                    if (m_axi_mm2s_arsize != 3'b010)
                    begin
                        $display("[%0t] ERROR: Unsupported ARSIZE=%0d",
                                 $time,
                                 m_axi_mm2s_arsize);
                        $fatal;
                    end
                
                    if (m_axi_mm2s_arburst != 2'b01)
                    begin
                        $display("[%0t] ERROR: Unsupported ARBURST=%0d",
                                 $time,
                                 m_axi_mm2s_arburst);
                        $fatal;
                    end
                
                    mm2s_active   <= 1'b1;
                    mm2s_cur_addr <= m_axi_mm2s_araddr;
                    mm2s_rem      <= m_axi_mm2s_arlen;
                end

            // ------- drive read data -------
            if (mm2s_active) begin
                if (!mm2s_rvalid_r) begin
                    // pre-load first / next beat
                    mm2s_rvalid_r <= 1'b1;
                    mm2s_rdata_r  <= src_mem[mm2s_cur_addr >> 2];
                    mm2s_rlast_r  <= (mm2s_rem == 8'd0);
                end else if (m_axi_mm2s_rready) begin
                    // beat was consumed
                    if (mm2s_rem == 8'd0) begin
                        // last beat done
                        mm2s_active   <= 1'b0;
                        mm2s_rvalid_r <= 1'b0;
                        mm2s_rlast_r  <= 1'b0;
                    end else begin
                        // advance to next beat: increment address FIRST, then
                        // sample memory so we get the correct word
                        mm2s_rem      <= mm2s_rem - 8'd1;
                        mm2s_cur_addr <= mm2s_cur_addr + 4;
                        mm2s_rdata_r  <= src_mem[(mm2s_cur_addr + 4) >> 2];
                        mm2s_rlast_r  <= (mm2s_rem == 8'd1);
                    end
                end
            end
        end
    end

    // =========================================================================
    // S2MM write slave model
    //   - accepts AW, then W beats, then issues B
    //   - does NOT accept a new AW until B has been acknowledged (no overlap)
    //   - wready driven ONLY here (single driver, no multi-driver conflict)
    // =========================================================================
    reg [7:0]            s2mm_rem;
    reg                  s2mm_w_active;   // currently receiving W beats
    reg                  s2mm_awready_r;
    reg                  s2mm_wready_r;
    reg                  s2mm_bvalid_r;
    reg [ADDR_WIDTH-1:0] s2mm_cur_addr;

    assign m_axi_s2mm_awready = s2mm_awready_r;
    assign m_axi_s2mm_wready  = s2mm_wready_r;
    assign m_axi_s2mm_bvalid  = s2mm_bvalid_r;
    assign m_axi_s2mm_bresp   = 2'b00;
    //assign m_axi_s2mm_bready  = 1'b1;  // DUT drives this; slave always accepts B

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || slave_reset) begin
            s2mm_awready_r <= 1'b1;
            s2mm_wready_r  <= 1'b0;
            s2mm_bvalid_r  <= 1'b0;
            s2mm_w_active  <= 1'b0;
            s2mm_rem       <= 8'd0;
            s2mm_cur_addr  <= {ADDR_WIDTH{1'b0}};
        end else begin
            // ------- AW handshake -------
            if (s2mm_awready_r && m_axi_s2mm_awvalid)
                begin
                    if (m_axi_s2mm_awsize != 3'b010)
                    begin
                        $display("[%0t] ERROR: Unsupported AWSIZE=%0d",
                                 $time,
                                 m_axi_s2mm_awsize);
                        $fatal;
                    end
                
                    if (m_axi_s2mm_awburst != 2'b01)
                    begin
                        $display("[%0t] ERROR: Unsupported AWBURST=%0d",
                                 $time,
                                 m_axi_s2mm_awburst);
                        $fatal;
                    end
                
                    s2mm_awready_r <= 1'b0;
                    s2mm_wready_r  <= 1'b1;
                    s2mm_w_active  <= 1'b1;
                    s2mm_cur_addr  <= m_axi_s2mm_awaddr;
                    s2mm_rem       <= m_axi_s2mm_awlen;
                end

            // ------- W beat handshake -------
            if (s2mm_w_active && s2mm_wready_r && m_axi_s2mm_wvalid) begin
                if ((s2mm_rem == 0) && !m_axi_s2mm_wlast) begin
                    $display("[%0t] ERROR: Missing WLAST", $time);
                    $fatal;
                end

                if ((s2mm_rem != 0) && m_axi_s2mm_wlast) begin
                    $display("[%0t] ERROR: Early WLAST", $time);
                    $fatal;
                end

                dst_mem[s2mm_cur_addr >> 2] <= m_axi_s2mm_wdata;
                s2mm_cur_addr               <= s2mm_cur_addr + 4;

                if (m_axi_s2mm_wlast) begin
                    s2mm_w_active  <= 1'b0;
                    s2mm_wready_r  <= 1'b0;
                    s2mm_bvalid_r  <= 1'b1;
                end else begin
                    s2mm_rem <= s2mm_rem - 1;
                end
            end

            // ------- B handshake (bready is always 1 from DUT side) -------
            if (s2mm_bvalid_r && m_axi_s2mm_bready) begin
                s2mm_bvalid_r  <= 1'b0;
                s2mm_awready_r <= 1'b1;   // now safe to accept next AW
            end
        end
    end

    // =========================================================================
    // AXI4-Lite task: write
    //   Edge-aligned: assert on rising edge, deassert after response
    // =========================================================================
    task automatic axi_lite_write;
        input [31:0] addr;
        input [31:0] data;
        begin
            // Assert AW + W on the same cycle
            @(negedge clk);  // drive in stable region
            s_axil_awaddr  = addr;
            s_axil_awvalid = 1'b1;
            s_axil_wdata   = data;
            s_axil_wstrb   = 4'hF;
            s_axil_wvalid  = 1'b1;
            s_axil_bready  = 1'b1;

            // Wait until both AW and W are accepted (may happen same cycle)
            fork
                begin : aw_wait
                    @(posedge clk);
                    while (!s_axil_awready) @(posedge clk);
                    @(negedge clk);
                    s_axil_awvalid = 1'b0;
                end
                begin : w_wait
                    @(posedge clk);
                    while (!s_axil_wready) @(posedge clk);
                    @(negedge clk);
                    s_axil_wvalid = 1'b0;
                end
            join

            // Wait for write response
            @(posedge clk);
            while (!s_axil_bvalid) @(posedge clk);
            @(negedge clk);
            s_axil_bready = 1'b0;
            @(posedge clk);
        end
    endtask

    // =========================================================================
    // AXI4-Lite task: read
    // =========================================================================
    task automatic axi_lite_read;
        input  [31:0] addr;
        output [31:0] rdata;
        begin
            @(negedge clk);
            s_axil_araddr  = addr;
            s_axil_arvalid = 1'b1;
            s_axil_rready  = 1'b1;

            @(posedge clk);
            while (!s_axil_arready) @(posedge clk);
            @(negedge clk);
            s_axil_arvalid = 1'b0;

            @(posedge clk);
            while (!s_axil_rvalid) @(posedge clk);
            rdata = s_axil_rdata;
            @(negedge clk);
            s_axil_rready = 1'b0;
            @(posedge clk);
        end
    endtask

    // =========================================================================
    // Helper: wait for IRQ with timeout
    // =========================================================================
    task automatic wait_irq;
        input integer timeout_cycles;
        integer cnt;
        begin
            cnt = 0;
            while (!irq && cnt < timeout_cycles) begin
                @(posedge clk);
                cnt = cnt + 1;
            end
            if (cnt >= timeout_cycles) begin
                $display("[%0t] TIMEOUT waiting for IRQ", $time);
                $fatal(1, "IRQ timeout");
            end
        end
    endtask

    // =========================================================================
    // Helper: verify destination memory region
    //   dst_base_word = byte_addr >> 2
    //   src_base_word = byte_addr >> 2
    //   count         = number of 32-bit words
    // =========================================================================
    task automatic verify_mem;
        input [31:0] dst_base_word;
        input [31:0] src_base_word;
        input integer count;
        integer i;
        integer errors;
        begin
            errors = 0;
            for (i = 0; i < count; i = i + 1) begin
                if (dst_mem[dst_base_word + i] !== src_mem[src_base_word + i]) begin
                    $display("  MISMATCH: dst_mem[%0d]=%08h  expected src_mem[%0d]=%08h",
                             dst_base_word + i, dst_mem[dst_base_word + i],
                             src_base_word + i, src_mem[src_base_word + i]);
                    errors = errors + 1;
                end
            end
            if (errors == 0)
                $display("  Verification PASSED (%0d words)", count);
            else begin
                $display("  Verification FAILED (%0d errors)", errors);
                $fatal(1, "Data mismatch");
            end
        end
    endtask

    // =========================================================================
    // Helper: software reset of DMA channels via CTRL register RESET bit [2].
    // Asserts sw_reset so the engines halt immediately (stat_halted=1 while
    // sw_reset is high), then de-asserts and clears any stale IOC flags so
    // the next test case starts with a clean slate.
    // =========================================================================
    task automatic sw_reset_dma;
        begin
            axi_lite_write(32'h0000_0000, 32'h0000_0004); // MM2S CTRL: sw_reset=1
            axi_lite_write(32'h0000_0030, 32'h0000_0004); // S2MM CTRL: sw_reset=1
            repeat(4) @(posedge clk);                      // let reset propagate
            // Force-reset testbench slave models to clear stale w_active/mm2s_active state
            slave_reset = 1'b1;
            @(posedge clk);
            slave_reset = 1'b0;
            axi_lite_write(32'h0000_0000, 32'h0000_0000); // MM2S: clear sw_reset, run=0
            axi_lite_write(32'h0000_0030, 32'h0000_0000); // S2MM: clear sw_reset, run=0
            axi_lite_write(32'h0000_0004, 32'h0000_D000); // MM2S DMASR: W1C clear IOC+DECERR+SLVERR
            axi_lite_write(32'h0000_0034, 32'h0001_D000); // S2MM DMASR: W1C clear IOC+DECERR+SLVERR+LENERR
        end
    endtask

    // =========================================================================
    // Helper: clear IRQ by writing 1 to IOC_irq bit in STATUS (W1C)
    // =========================================================================
    task automatic clear_irq;
        reg [31:0] dummy;
        begin
            axi_lite_write(32'h0000_0004, 32'h0000_D000); // MM2S DMASR: W1C clear IOC+DECERR+SLVERR
            axi_lite_write(32'h0000_0034, 32'h0001_D000); // S2MM DMASR: W1C clear IOC+DECERR+SLVERR+LENERR
            axi_lite_read(32'h0000_0004, dummy);
            axi_lite_read(32'h0000_0034, dummy);
        end
    endtask

    // =========================================================================
    // Helper: poll S2MM STATUS until IOC bit [12] is set, with timeout
    // =========================================================================
    task automatic wait_s2mm_ioc;
        input integer max_polls;
        reg   [31:0] s_status;
        integer      j;
        begin
            for (j = 0; j < max_polls; j = j + 1) begin
                axi_lite_read(32'h0000_0034, s_status);
                if (s_status[12]) disable wait_s2mm_ioc;
            end
            $fatal(1, "[%0t] TIMEOUT: S2MM IOC bit khong duoc nhan trong %0d polls", $time, max_polls);
        end
    endtask

    // =========================================================================
    // Main stimulus
    // =========================================================================
    integer i;
    reg [31:0] rd_data;
    // move loop/local counters here to avoid declarations in unnamed blocks
    integer err2;
    integer line;
    integer col;
    
    initial begin
        // ------------------------------------------------------------------
        // Initialise memories
        // ------------------------------------------------------------------
        for (i = 0; i < MEM_WORDS; i = i + 1) begin
            src_mem[i] = 32'hA000_0000 | i;
            dst_mem[i] = 32'hDEAD_BEEF;
        end

        // ------------------------------------------------------------------
        // Initialise bus-side signals
        // ------------------------------------------------------------------
        s_axil_awaddr  = 32'd0;
        s_axil_awvalid = 1'b0;
        s_axil_wdata   = 32'd0;
        s_axil_wstrb   = 4'h0;
        s_axil_wvalid  = 1'b0;
        s_axil_bready  = 1'b0;
        s_axil_araddr  = 32'd0;
        s_axil_arvalid = 1'b0;
        s_axil_rready  = 1'b0;

        // ------------------------------------------------------------------
        // Reset sequence
        // ------------------------------------------------------------------
        rst_n = 1'b0;
        repeat(5) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;
        repeat(5) @(posedge clk);

        // ==================================================================
        // TC1 - Basic contiguous 2D transfer
        //        SA  = 0x0000_0000  (src_mem[0])
        //        DA  = 0x0000_2000  (dst_mem[0x800] = dst_mem[2048>>2? no: 0x2000>>2=0x800])
        //        HSIZE  = 16 bytes (4 words/line)
        //        VSIZE  = 4 lines
        //        STRIDE = 16 bytes  (= HSIZE, contiguous)
        //        Expected: dst_mem[0x800..0x80F] == src_mem[0x000..0x00F]
        // ==================================================================
        $display("\n[%0t] ===== TC1: Basic contiguous 2D transfer =====", $time);

        axi_lite_write(32'h0000_0008, 32'h0000_0000); // MM2S_SA
        axi_lite_write(32'h0000_000C, 32'h0000_0010); // MM2S_HSIZE  = 16 B
        axi_lite_write(32'h0000_0010, 32'h0000_0004); // MM2S_VSIZE  = 4 lines
        axi_lite_write(32'h0000_0014, 32'h0000_0010); // MM2S_STRIDE = 16 B

        axi_lite_write(32'h0000_0038, 32'h0000_2000); // S2MM_DA  = 0x2000 → word 0x800
        axi_lite_write(32'h0000_003C, 32'h0000_0010); // S2MM_HSIZE  = 16 B
        axi_lite_write(32'h0000_0040, 32'h0000_0004); // S2MM_VSIZE  = 4 lines
        axi_lite_write(32'h0000_0044, 32'h0000_0010); // S2MM_STRIDE = 16 B

        // Start both channels (run=1, IOC_irqEn=1)
        axi_lite_write(32'h0000_0000, 32'h0000_1001); // MM2S CTRL
        axi_lite_write(32'h0000_0030, 32'h0000_1001); // S2MM CTRL

        wait_irq(5000);
        wait_s2mm_ioc(300);

        axi_lite_read(32'h0000_0004, rd_data);
        $display("  MM2S STATUS = 0x%08h", rd_data);
        axi_lite_read(32'h0000_0034, rd_data);
        $display("  S2MM STATUS = 0x%08h", rd_data);

        verify_mem(32'h800, 32'h000, 16);
        clear_irq;
        sw_reset_dma; // halt both engines before reconfiguring for TC2

        // ==================================================================
        // TC2 - 2D transfer with stride > hsize (non-contiguous source)
        //        SA  = 0x0000_0080  (src_mem[0x20] = src_mem[32])
        //        DA  = 0x0000_3000  (dst_mem[0xC00])
        //        HSIZE  = 8 bytes (2 words/line)
        //        VSIZE  = 3 lines
        //        STRIDE = 16 bytes  (skip 2 words between lines)
        //        Expected: dst_mem[0xC00]=src_mem[0x20]
        //                  dst_mem[0xC01]=src_mem[0x21]
        //                  dst_mem[0xC02]=src_mem[0x24]  (stride 16B = 4 words jump)
        //                  dst_mem[0xC03]=src_mem[0x25]
        //                  dst_mem[0xC04]=src_mem[0x28]
        //                  dst_mem[0xC05]=src_mem[0x29]
        // ==================================================================
        $display("\n[%0t] ===== TC2: Non-contiguous stride transfer =====", $time);

        axi_lite_write(32'h0000_0008, 32'h0000_0080); // MM2S_SA   = 0x80 → src_mem[32]
        axi_lite_write(32'h0000_000C, 32'h0000_0008); // MM2S_HSIZE  = 8 B
        axi_lite_write(32'h0000_0010, 32'h0000_0003); // MM2S_VSIZE  = 3 lines
        axi_lite_write(32'h0000_0014, 32'h0000_0010); // MM2S_STRIDE = 16 B

        axi_lite_write(32'h0000_0038, 32'h0000_3000); // S2MM_DA   = 0x3000 → dst_mem[0xC00]
        axi_lite_write(32'h0000_003C, 32'h0000_0008); // S2MM_HSIZE  = 8 B
        axi_lite_write(32'h0000_0040, 32'h0000_0003); // S2MM_VSIZE  = 3 lines
        axi_lite_write(32'h0000_0044, 32'h0000_0008); // S2MM_STRIDE = 8 B  (packed dest)

        axi_lite_write(32'h0000_0000, 32'h0000_1001); // MM2S run
        axi_lite_write(32'h0000_0030, 32'h0000_1001); // S2MM run

        wait_irq(5000);
        wait_s2mm_ioc(300);

        axi_lite_read(32'h0000_0004, rd_data);
        $display("  MM2S STATUS = 0x%08h", rd_data);
        axi_lite_read(32'h0000_0034, rd_data);
        $display("  S2MM STATUS = 0x%08h", rd_data);

        // Verify line-by-line using stride
        begin
            err2 = 0;
            for (line = 0; line < 3; line = line + 1) begin
                for (col = 0; col < 2; col = col + 1) begin
                    // source word index: base 0x20, stride 4 words (16 bytes)
                    if (dst_mem[32'hC00 + line*2 + col] !==
                        src_mem[32'h20  + line*4 + col]) begin
                        $display("  MISMATCH TC2 line=%0d col=%0d: dst=%08h expected=%08h",
                            line, col,
                            dst_mem[32'hC00 + line*2 + col],
                            src_mem[32'h20  + line*4 + col]);
                        err2 = err2 + 1;
                    end
                end
            end
            if (err2 == 0) $display("  TC2 Verification PASSED");
            else           $fatal(1, "TC2 Data mismatch");
        end
        clear_irq;
        sw_reset_dma; // halt both engines before reconfiguring for TC3

        // ==================================================================
        // TC3 - Single-line burst (vsize = 1)
        //        SA  = 0x0000_0100  (src_mem[0x40])
        //        DA  = 0x0000_4000  (dst_mem[0x1000])
        //        HSIZE  = 64 bytes (16 words)
        //        VSIZE  = 1
        //        STRIDE = 64 bytes
        // ==================================================================
        $display("\n[%0t] ===== TC3: Single-line burst (vsize=1) =====", $time);

        axi_lite_write(32'h0000_0008, 32'h0000_0100); // MM2S_SA   = 0x100 → src_mem[0x40]
        axi_lite_write(32'h0000_000C, 32'h0000_0040); // MM2S_HSIZE  = 64 B
        axi_lite_write(32'h0000_0010, 32'h0000_0001); // MM2S_VSIZE  = 1
        axi_lite_write(32'h0000_0014, 32'h0000_0040); // MM2S_STRIDE = 64 B

        axi_lite_write(32'h0000_0038, 32'h0000_4000); // S2MM_DA  = 0x4000 → dst_mem[0x1000]
        axi_lite_write(32'h0000_003C, 32'h0000_0040); // S2MM_HSIZE  = 64 B
        axi_lite_write(32'h0000_0040, 32'h0000_0001); // S2MM_VSIZE  = 1
        axi_lite_write(32'h0000_0044, 32'h0000_0040); // S2MM_STRIDE = 64 B

        axi_lite_write(32'h0000_0000, 32'h0000_1001); // MM2S run
        axi_lite_write(32'h0000_0030, 32'h0000_1001); // S2MM run

        wait_irq(5000);
        wait_s2mm_ioc(300);

        axi_lite_read(32'h0000_0004, rd_data);
        $display("  MM2S STATUS = 0x%08h", rd_data);
        axi_lite_read(32'h0000_0034, rd_data);
        $display("  S2MM STATUS = 0x%08h", rd_data);

        verify_mem(32'h1000, 32'h40, 16);
        clear_irq;
        sw_reset_dma; // halt both engines before reconfiguring for TC4

        // ==================================================================
        // TC4 - Halt mid-transfer, assert reset, verify clean restart
        //        Start a large transfer, then immediately halt (clear run bit),
        //        apply sw_reset, reprogram, and run again to completion.
        // ==================================================================
        $display("\n[%0t] ===== TC4: Halt + reset + restart =====", $time);

        // Re-initialise destination so we can detect stale writes
        for (i = 0; i < MEM_WORDS; i = i + 1)
            dst_mem[i] = 32'hDEAD_BEEF;

        // Start a long transfer (8 lines × 16 B)
        axi_lite_write(32'h0000_0008, 32'h0000_0000); // MM2S_SA
        axi_lite_write(32'h0000_000C, 32'h0000_0010); // MM2S_HSIZE = 16 B
        axi_lite_write(32'h0000_0010, 32'h0000_0008); // MM2S_VSIZE = 8
        axi_lite_write(32'h0000_0014, 32'h0000_0010); // MM2S_STRIDE

        axi_lite_write(32'h0000_0038, 32'h0000_2000); // S2MM_DA
        axi_lite_write(32'h0000_003C, 32'h0000_0010);
        axi_lite_write(32'h0000_0040, 32'h0000_0008);
        axi_lite_write(32'h0000_0044, 32'h0000_0010);

        axi_lite_write(32'h0000_0000, 32'h0000_1001); // MM2S run
        axi_lite_write(32'h0000_0030, 32'h0000_1001); // S2MM run

        // Let a few cycles pass then halt
        wait(m_axi_mm2s_arvalid);
        @(posedge clk);
        
        wait(m_axi_s2mm_awvalid);
        @(posedge clk);
        
        repeat(5) @(posedge clk);
        axi_lite_write(32'h0000_0000, 32'h0000_0000); // MM2S: clear run
        axi_lite_write(32'h0000_0030, 32'h0000_0000); // S2MM: clear run
        repeat(10) @(posedge clk);

        // Software reset
        sw_reset_dma;
        repeat(10) @(posedge clk);

        // Re-initialise dst region and re-run the same config from scratch
        for (i = 32'h800; i < 32'h810; i = i + 1)
            dst_mem[i] = 32'hDEAD_BEEF;

        axi_lite_write(32'h0000_0008, 32'h0000_0000);
        axi_lite_write(32'h0000_000C, 32'h0000_0010);
        axi_lite_write(32'h0000_0010, 32'h0000_0004);
        axi_lite_write(32'h0000_0014, 32'h0000_0010);

        axi_lite_write(32'h0000_0038, 32'h0000_2000);
        axi_lite_write(32'h0000_003C, 32'h0000_0010);
        axi_lite_write(32'h0000_0040, 32'h0000_0004);
        axi_lite_write(32'h0000_0044, 32'h0000_0010);

        axi_lite_write(32'h0000_0000, 32'h0000_1001);
        axi_lite_write(32'h0000_0030, 32'h0000_1001);

        wait_irq(10000);
        wait_s2mm_ioc(300);

        axi_lite_read(32'h0000_0004, rd_data);
        $display("  MM2S STATUS = 0x%08h", rd_data);
        axi_lite_read(32'h0000_0034, rd_data);
        $display("  S2MM STATUS = 0x%08h", rd_data);

        verify_mem(32'h800, 32'h000, 16);
        clear_irq;

        // ==================================================================
        $display("\n[%0t] ===== ALL TEST CASES PASSED =====\n", $time);
        $finish;
    end

    // =========================================================================
    // Bus monitors — print every AR/AW/W(LAST)/TLAST handshake for debugging
    // =========================================================================
    always @(posedge clk) begin
        if (m_axi_mm2s_arvalid && m_axi_mm2s_arready)
            $display("[%0t] DBG AR: addr=0x%08h len=%0d", $time,
                     m_axi_mm2s_araddr, m_axi_mm2s_arlen);
        if (m_axi_s2mm_awvalid && m_axi_s2mm_awready)
            $display("[%0t] DBG AW: addr=0x%08h len=%0d", $time,
                     m_axi_s2mm_awaddr, m_axi_s2mm_awlen);
        if (m_axi_s2mm_wvalid && m_axi_s2mm_wready && m_axi_s2mm_wlast)
            $display("[%0t] DBG WLAST: data=0x%08h", $time, m_axi_s2mm_wdata);
        if (s_axis_s2mm_tvalid && s_axis_s2mm_tready && s_axis_s2mm_tlast)
            $display("[%0t] DBG TLAST on stream: data=0x%08h", $time, s_axis_s2mm_tdata);
    end

    // =========================================================================
    // Simulation watchdog - abort after 10 ms to catch infinite loops
    // =========================================================================
    initial begin
        #10_000_000;
        $display("[%0t] WATCHDOG: simulation exceeded 10 ms", $time);
        $fatal(1, "Watchdog timeout");
    end

    // =========================================================================
    // Optional: dump waveforms (XSim / ModelSim / Questa / VCS)
    // =========================================================================
    //initial begin
    //    $dumpfile("tb_axi_dmac_top.vcd");
    //    $dumpvars(0, tb_axi_dmac_top);
    //end

endmodule