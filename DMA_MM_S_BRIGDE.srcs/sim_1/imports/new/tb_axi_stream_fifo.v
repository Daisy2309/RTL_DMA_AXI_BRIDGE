// -----------------------------------------------------------------------------
// File: tb_axi_stream_fifo.v
// Language: Verilog-2001 (IEEE Std 1364-2001)
// Description: Pure Verilog-2001 testbench using non-blocking simulation drive
//              and automated scoreboard verification.
// -----------------------------------------------------------------------------

`timescale 1ns / 1ps

module tb_axi_stream_fifo;

    // --- Parameters ---
    parameter DATA_WIDTH = 32;
    parameter USER_WIDTH = 2;
    parameter ID_WIDTH   = 2;
    parameter DEST_WIDTH = 2;
    parameter DEPTH      = 16;
    parameter ADDR_WIDTH = 4;

    localparam KEEP_WIDTH = DATA_WIDTH / 8;

    // --- Testbench Signals ---
    reg                    clk;
    reg                    rst_n;

    reg [DATA_WIDTH-1:0]   s_axis_tdata;
    reg [KEEP_WIDTH-1:0]   s_axis_tkeep;
    reg                    s_axis_tvalid;
    wire                   s_axis_tready;
    reg                    s_axis_tlast;
    reg [USER_WIDTH-1:0]   s_axis_tuser;
    reg [ID_WIDTH-1:0]     s_axis_tid;
    reg [DEST_WIDTH-1:0]   s_axis_tdest;

    wire [DATA_WIDTH-1:0]  m_axis_tdata;
    wire [KEEP_WIDTH-1:0]  m_axis_tkeep;
    wire                   m_axis_tvalid;
    reg                    m_axis_tready;
    wire                   m_axis_tlast;
    wire [USER_WIDTH-1:0]  m_axis_tuser;
    wire [ID_WIDTH-1:0]    m_axis_tid;
    wire [DEST_WIDTH-1:0]  m_axis_tdest;

    wire                   fifo_full;
    wire                   fifo_empty;
    wire                   fifo_almost_full;
    wire                   fifo_almost_empty;
    wire [ADDR_WIDTH:0]    fifo_occupancy;
    wire [15:0]            packet_count;
    wire                   sticky_overflow;
    wire                   sticky_underflow;

    // --- Verification Scoreboard ---
    reg [DATA_WIDTH-1:0]   scb_data [0:511];
    reg                    scb_last [0:511];
    integer                wr_match_ptr;
    integer                rd_match_ptr;
    integer                error_count;
    integer                match_count;

    // Clock Generation
    always #5 clk = ~clk;

    // DUT Instantiation (Verilog-2001 Named Parameter Pass)
    axi_stream_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .USER_WIDTH(USER_WIDTH),
        .ID_WIDTH(ID_WIDTH),
        .DEST_WIDTH(DEST_WIDTH),
        .DEPTH(DEPTH),
        .ADDR_WIDTH(ADDR_WIDTH),
        .ALMOST_FULL_THRESH(13),
        .ALMOST_EMPTY_THRESH(3)
    ) u_dut (
        .clk(clk), .rst_n(rst_n),
        .s_axis_tdata(s_axis_tdata), .s_axis_tkeep(s_axis_tkeep), .s_axis_tvalid(s_axis_tvalid), .s_axis_tready(s_axis_tready),
        .s_axis_tlast(s_axis_tlast), .s_axis_tuser(s_axis_tuser), .s_axis_tid(s_axis_tid), .s_axis_tdest(s_axis_tdest),
        .m_axis_tdata(m_axis_tdata), .m_axis_tkeep(m_axis_tkeep), .m_axis_tvalid(m_axis_tvalid), .m_axis_tready(m_axis_tready),
        .m_axis_tlast(m_axis_tlast), .m_axis_tuser(m_axis_tuser), .m_axis_tid(m_axis_tid), .m_axis_tdest(m_axis_tdest),
        .fifo_full(fifo_full), .fifo_empty(fifo_empty), .fifo_almost_full(fifo_almost_full), .fifo_almost_empty(fifo_almost_empty),
        .fifo_occupancy(fifo_occupancy), .packet_count(packet_count),
        .sticky_overflow(sticky_overflow), .sticky_underflow(sticky_underflow)
    );

    // Scoreboard Monitor Logic
    always @(posedge clk) begin
        if (rst_n && s_axis_tvalid && s_axis_tready) begin
            scb_data[wr_match_ptr] <= s_axis_tdata;
            scb_last[wr_match_ptr] <= s_axis_tlast;
            wr_match_ptr <= wr_match_ptr + 1;
        end
    end

    always @(posedge clk) begin
        if (rst_n && m_axis_tvalid && m_axis_tready) begin
            if (rd_match_ptr == wr_match_ptr) begin
                $display("[ERROR] %t: Unexpected Read Access!", $time);
                error_count = error_count + 1;
            end else begin
                if (m_axis_tdata !== scb_data[rd_match_ptr] || m_axis_tlast !== scb_last[rd_match_ptr]) begin
                    $display("[ERROR] Data Mismatch! Exp: %h, Got: %h", scb_data[rd_match_ptr], m_axis_tdata);
                    error_count = error_count + 1;
                end else begin
                    match_count = match_count + 1;
                end
                rd_match_ptr = rd_match_ptr + 1;
            end
        end
    end

    // --- Driver Tasks ---
    task task_reset;
        begin
            clk             = 0;
            rst_n           = 0;
            s_axis_tdata    = 0;
            s_axis_tkeep    = {KEEP_WIDTH{1'b1}};
            s_axis_tvalid   = 0;
            s_axis_tlast    = 0;
            s_axis_tuser    = 0;
            s_axis_tid      = 0;
            s_axis_tdest    = 0;
            m_axis_tready   = 0;
            wr_match_ptr    = 0;
            rd_match_ptr    = 0;
            error_count     = 0;
            match_count     = 0;
            repeat(5) @(posedge clk);
            rst_n           = 1;
            @(posedge clk);
        end
    endtask

    task task_write_word;
        input [DATA_WIDTH-1:0] data;
        input last;
        begin
            s_axis_tdata  <= data;
            s_axis_tlast  <= last;
            s_axis_tvalid <= 1;
            s_axis_tuser  <= $random;
            s_axis_tid    <= $random;
            s_axis_tdest  <= $random;
            @(posedge clk);
            while (!s_axis_tready) begin
                @(posedge clk);
            end
            s_axis_tvalid <= 0;
            s_axis_tlast  <= 0;
        end
    endtask

    // --- Main Test Suite ---
    integer i;
    initial begin
        // 1. Reset
        $display("======= [TC1] Reset Test =======");
        task_reset;
        
        // 2. Single Write/Read
        $display("======= [TC2] Single Write/Read =======");
        task_write_word(32'h1234_5678, 1'b0);
        repeat(2) @(posedge clk);
        
        m_axis_tready <= 1;
        @(posedge clk);
        while (!m_axis_tvalid) begin
            @(posedge clk);
        end
        @(posedge clk); 
        m_axis_tready <= 0;
        repeat(2) @(posedge clk);

        // 3. Full FIFO
        $display("======= [TC3] Full FIFO Test =======");
        for (i = 0; i < DEPTH; i = i + 1) begin
            task_write_word(i + 32'hA00, 1'b0);
        end
        repeat(2) @(posedge clk);

        // 8. Overflow
        $display("======= [TC8] Overflow Test =======");
        s_axis_tvalid <= 1; s_axis_tdata <= 32'hDEADBEEF;
        @(posedge clk);
        s_axis_tvalid <= 0;
        repeat(2) @(posedge clk);

        // 4. Empty FIFO
        $display("======= [TC4] Empty FIFO Test =======");
        m_axis_tready <= 1;
        @(posedge clk);
        while (m_axis_tvalid == 1) begin
            @(posedge clk);
        end
        m_axis_tready <= 0;
        repeat(2) @(posedge clk);

        // 8. Underflow
        $display("======= [TC8] Underflow Test =======");
        m_axis_tready <= 1;
        @(posedge clk);
        m_axis_tready <= 0;
        repeat(2) @(posedge clk);

        // 5. Simultaneous Read/Write
        $display("======= [TC5] Simultaneous Read/Write =======");
        task_reset;
        for (i = 0; i < 4; i = i + 1) begin
            task_write_word(i + 32'hB00, 1'b0);
        end
        repeat(2) @(posedge clk);
        
        m_axis_tready <= 1;
        s_axis_tvalid <= 1;
        for (i = 0; i < 10; i = i + 1) begin
            s_axis_tdata <= $random;
            @(posedge clk);
            while(!s_axis_tready) begin
                @(posedge clk);
            end
        end
        s_axis_tvalid <= 0;
        while(m_axis_tvalid == 1) begin
            @(posedge clk);
        end
        m_axis_tready <= 0;
        repeat(2) @(posedge clk);

        // 6 & 7. TLAST & Packet Counter
        $display("======= [TC6 & TC7] TLAST & Packet Counter =======");
        task_reset;
        task_write_word(32'h11, 1'b0);
        task_write_word(32'h22, 1'b1); 
        task_write_word(32'h33, 1'b0);
        task_write_word(32'h44, 1'b1); 
        repeat(2) @(posedge clk);
        
        m_axis_tready <= 1;
        @(posedge clk);
        while (m_axis_tvalid == 1) begin
            @(posedge clk);
        end
        m_axis_tready <= 0;
        repeat(2) @(posedge clk);
        $display("[STATUS] Packet Counter: %0d", packet_count);

        // 9. Random Stress Test
        $display("======= [TC9] Random Stress Test =======");
        task_reset;
        for (i = 0; i < 50; i = i + 1) begin
            s_axis_tvalid <= $random % 2;
            s_axis_tdata  <= $random;
            s_axis_tlast  <= ($random % 5 == 0);
            m_axis_tready <= $random % 2;
            @(posedge clk);
            if (s_axis_tvalid == 1 && s_axis_tready == 0) begin
                while (s_axis_tready == 0) begin
                    @(posedge clk);
                end
            end
        end
        s_axis_tvalid <= 0;
        m_axis_tready <= 1;
        @(posedge clk);
        while (m_axis_tvalid == 1) begin
            @(posedge clk);
        end
        m_axis_tready <= 0;
        repeat(5) @(posedge clk);

        // Summary
        $display("======= VERILOG 2001 TESTBENCH SUMMARY =======");
        $display("Matches: %0d, Errors: %0d", match_count, error_count);
        if (error_count == 0 && match_count > 0)
            $display(">>>>>> TEST PASSED <<<<<<");
        else
            $display(">>>>>> TEST FAILED <<<<<<");
        $finish;
    end

endmodule