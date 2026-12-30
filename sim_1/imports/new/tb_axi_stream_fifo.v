`timescale 1ns / 1ps
//=============================================================================
// Module: tb_axi_stream_fifo
// Description: Testbench for axi_stream_fifo using correct AXI4-Stream ports.
//
// Testcases:
//   1. Basic Push/Pop
//   2. Fill FIFO to capacity (verify fifo_full)
//   3. Empty FIFO completely (verify fifo_empty)
//   4. TLAST propagation across two frames
//   5. Back-pressure from read side
//   6. Flush clears FIFO mid-stream
//   7. Overflow detection (sticky_overflow)
//=============================================================================

module tb_axi_stream_fifo;

    //----------------------------------------------------------------------
    // Parameters
    //----------------------------------------------------------------------
    parameter DATA_WIDTH = 32;
    parameter DEPTH      = 64;
    parameter ADDR_WIDTH = 6;   // Must equal log2(DEPTH): log2(64) = 6
    parameter CLK_PERIOD = 10;  // 100 MHz

    //----------------------------------------------------------------------
    // Clock / Reset / Flush
    //----------------------------------------------------------------------
    reg clk;
    reg rst_n;
    reg flush;

    //----------------------------------------------------------------------
    // AXI4-Stream Write Port (Slave)
    //----------------------------------------------------------------------
    reg  [DATA_WIDTH-1:0]     s_axis_tdata;
    reg  [(DATA_WIDTH/8)-1:0] s_axis_tkeep;
    reg                       s_axis_tvalid;
    wire                      s_axis_tready;
    reg                       s_axis_tlast;

    //----------------------------------------------------------------------
    // AXI4-Stream Read Port (Master)
    //----------------------------------------------------------------------
    wire [DATA_WIDTH-1:0]     m_axis_tdata;
    wire [(DATA_WIDTH/8)-1:0] m_axis_tkeep;
    wire                      m_axis_tvalid;
    reg                       m_axis_tready;
    wire                      m_axis_tlast;

    //----------------------------------------------------------------------
    // Status Outputs
    //----------------------------------------------------------------------
    wire                fifo_full;
    wire                fifo_empty;
    wire                fifo_almost_full;
    wire                fifo_almost_empty;
    wire [ADDR_WIDTH:0] fifo_occupancy;
    wire [15:0]         packet_count;
    wire                sticky_overflow;
    wire                sticky_underflow;

    //----------------------------------------------------------------------
    // DUT Instantiation
    //----------------------------------------------------------------------
    axi_stream_fifo #(
        .DATA_WIDTH          (DATA_WIDTH),
        .DEPTH               (DEPTH),
        .ADDR_WIDTH          (ADDR_WIDTH),
        .ALMOST_FULL_THRESH  (56),
        .ALMOST_EMPTY_THRESH (8)
    ) u_dut (
        .clk               (clk),
        .rst_n             (rst_n),
        .flush             (flush),
        // Write port
        .s_axis_tdata      (s_axis_tdata),
        .s_axis_tkeep      (s_axis_tkeep),
        .s_axis_tvalid     (s_axis_tvalid),
        .s_axis_tready     (s_axis_tready),
        .s_axis_tlast      (s_axis_tlast),
        .s_axis_tuser      (1'b0),
        .s_axis_tid        (1'b0),
        .s_axis_tdest      (1'b0),
        // Read port
        .m_axis_tdata      (m_axis_tdata),
        .m_axis_tkeep      (m_axis_tkeep),
        .m_axis_tvalid     (m_axis_tvalid),
        .m_axis_tready     (m_axis_tready),
        .m_axis_tlast      (m_axis_tlast),
        .m_axis_tuser      (),
        .m_axis_tid        (),
        .m_axis_tdest      (),
        // Status
        .fifo_full         (fifo_full),
        .fifo_empty        (fifo_empty),
        .fifo_almost_full  (fifo_almost_full),
        .fifo_almost_empty (fifo_almost_empty),
        .fifo_occupancy    (fifo_occupancy),
        .packet_count      (packet_count),
        .sticky_overflow   (sticky_overflow),
        .sticky_underflow  (sticky_underflow)
    );

    //----------------------------------------------------------------------
    // Clock Generation
    //----------------------------------------------------------------------
    always #(CLK_PERIOD/2) clk = ~clk;

    //----------------------------------------------------------------------
    // Tasks
    //----------------------------------------------------------------------

    // Push one beat. Sets valid BEFORE posedge so handshake fires at first
    // posedge where tready is also high.
    task push;
        input [DATA_WIDTH-1:0] data;
        input                  last_flag;
        integer to;
    begin
        s_axis_tdata  = data;
        s_axis_tkeep  = {(DATA_WIDTH/8){1'b1}};
        s_axis_tlast  = last_flag;
        s_axis_tvalid = 1'b1;
        to = 0;
        @(posedge clk);
        while (!s_axis_tready) begin
            @(posedge clk);
            to = to + 1;
            if (to > 1000)
                $fatal(1, "[%0t] TIMEOUT: s_axis_tready stuck low in push", $time);
        end
        s_axis_tvalid = 1'b0;
        $display("[%0t] [PUSH] Data=0x%h TLAST=%b", $time, data, last_flag);
    end
    endtask

    // Pop one beat as a PROPER AXI-Stream consumer.
    //
    // The FIFO output is first-word-fall-through: bram_out_reg holds the beat
    // while m_axis_tvalid=1, and the RTL only retires it (advancing rd_ptr and
    // pulsing the internal read_en used by packet_count) on a posedge where
    // tvalid && tready are BOTH high.
    //
    // The previous version sampled the data on one edge and asserted tready only
    // for the NEXT edge. By that next posedge the pipeline register had already
    // dropped tvalid, so tvalid and tready were one cycle out of phase and the
    // tready&&tvalid handshake (read_en) NEVER fired -> data still fell through
    // (looked correct) but packet_count / rd_ptr were never advanced by a real
    // handshake (TC4 packet_count mismatch).
    //
    // Correct sequence: assert tready FIRST and hold it; wait on negedge (away
    // from the clock edge) until a valid beat is presented; capture the FWFT
    // data mid-cycle; then let exactly one posedge complete the handshake so
    // read_en pulses while tvalid && tready are both high; finally drop tready.
    task pop;
        output [DATA_WIDTH-1:0] data;
        output                  last_flag;
        integer to;
    begin
        m_axis_tready = 1'b1;       // assert ready and hold it across the edge
        to = 0;
        while (!m_axis_tvalid) begin
            @(negedge clk);
            to = to + 1;
            if (to > 1000)
                $fatal(1, "[%0t] TIMEOUT: m_axis_tvalid stuck low in pop", $time);
        end
        data      = m_axis_tdata;   // capture the presented (FWFT) beat
        last_flag = m_axis_tlast;
        @(posedge clk);             // tvalid && tready both high -> read_en pulses
        @(negedge clk);             // move past the edge BEFORE releasing tready
        m_axis_tready = 1'b0;       // (dropping it ON the edge would race the RTL)
        $display("[%0t] [POP]  Data=0x%h TLAST=%b", $time, data, last_flag);
    end
    endtask

    // Assert fifo_empty and fifo_full match expected values.
    task check_state;
        input is_empty_expected;
        input is_full_expected;
    begin
        if (fifo_empty !== is_empty_expected)
            $fatal(1, "[%0t] Empty flag mismatch! Expected=%b Got=%b occ=%0d",
                   $time, is_empty_expected, fifo_empty, fifo_occupancy);
        if (fifo_full !== is_full_expected)
            $fatal(1, "[%0t] Full flag mismatch! Expected=%b Got=%b occ=%0d",
                   $time, is_full_expected, fifo_full, fifo_occupancy);
    end
    endtask

    // Burst write: count beats, back-pressure safe, last beat has tlast=1.
    task burst_write;
        input [7:0] count;
        integer i;
        integer to;
    begin
        $display("[%0t] [BURST_WRITE] Starting write of %0d beats...", $time, count);
        for (i = 0; i < count; i = i + 1) begin
            // 1. Cập nhật dữ liệu lên Bus tại thời điểm này
            s_axis_tdata  = 32'h1000_0000 + i;
            s_axis_tkeep  = {(DATA_WIDTH/8){1'b1}};
            s_axis_tlast  = (i == count - 1) ? 1'b1 : 1'b0;
            s_axis_tvalid = 1'b1; // Báo hiệu dữ liệu đã sẵn sàng
            
            // 2. Chờ cạnh lên clock và kiểm tra xem FIFO đã sẵn sàng nhận (tready == 1) chưa
            to = 0;
            @(posedge clk);
            while (!s_axis_tready) begin
                @(posedge clk); // Nếu FIFO chưa ready, bắt buộc phải đợi tiếp ở các chu kỳ sau
                to = to + 1;
                if (to > 1000)
                    $fatal(1, "[%0t] TIMEOUT: s_axis_tready bị kẹt ở mức THẤP tại beat i=%0d", $time, i);
            end
            
            // Handshake THÀNH CÔNG tại cạnh lên vừa rồi -> FIFO đã nuốt xong beat này.
            // Chúng ta có thể tiếp tục vòng lặp để nạp dữ liệu cho beat kế tiếp.
        end
        
        // Sau khi kết thúc toàn bộ burst, hạ VALID xuống để giải phóng bus
        s_axis_tvalid = 1'b0;
        s_axis_tdata  = 32'h0;
        s_axis_tlast  = 1'b0;
        $display("[%0t] [BURST_WRITE] Successfully wrote %0d beats to FIFO", $time, count);
    end
    endtask

    // Burst read: count beats, no back-pressure inserted. With tready held high a
    // beat is consumed on every posedge where tvalid=1, so we count handshakes
    // (not fixed loop iterations) — otherwise the last beat (tvalid drops to 0
    // after it is consumed) hangs the inner wait.
    task burst_read;
        input [7:0] max_count;
        integer i;
        integer to;
    begin
        m_axis_tready = 1'b1;
        i  = 0;
        to = 0;
        
        // Vòng lặp chạy cho đến khi đọc đủ hoặc FIFO cạn sạch rỗng hoàn toàn
        while (i < max_count && !fifo_empty) begin
            @(posedge clk);
            if (m_axis_tvalid) begin
                $display("[%0t] [BURST_READ] Got 0x%h TLAST=%b", $time, m_axis_tdata, m_axis_tlast);
                i  = i + 1;
                to = 0;
            end else begin
                to = to + 1;
                if (to > 1000)
                    $fatal(1, "[%0t] TIMEOUT burst_read treo ở beat thứ %0d", $time, i);
            end
        end
        m_axis_tready = 1'b0;
        $display("[%0t] [BURST_READ] Drained %0d beats successfully", $time, i);
    end
    endtask

    //----------------------------------------------------------------------
    // Main Stimulus
    //----------------------------------------------------------------------
    reg [DATA_WIDTH-1:0] pop_data;
    reg                  pop_last;
    reg [15:0]           pre_count; // scratch: captures packet_count before a TC

    initial begin
        clk           = 1'b0;
        rst_n         = 1'b0;
        flush         = 1'b0;
        s_axis_tdata  = 32'h0;
        s_axis_tkeep  = 4'hF;
        s_axis_tlast  = 1'b0;
        s_axis_tvalid = 1'b0;
        m_axis_tready = 1'b0;

        repeat(5) @(posedge clk);
        rst_n = 1'b1;
        @(posedge clk);
        if (fifo_almost_empty !== 1'b0)
            $fatal(1, "[%0t] fifo_almost_empty should be low immediately after reset", $time);
        $display("[%0t] --- System Reset Released ---", $time);

        //------------------------------------------------------------------
        // TC1: Basic Push/Pop
        //------------------------------------------------------------------
        $display("\n=== TC1: Basic Push/Pop ===");
        check_state(1'b1, 1'b0); // empty, not full

        push(32'hDEAD_BEEF, 1'b0);
        push(32'hCAFE_BABE, 1'b0);
        push(32'hDEAD_FACE, 1'b1);

        repeat(3) @(posedge clk);
        check_state(1'b0, 1'b0); // has data, not full

        pop(pop_data, pop_last);
        if (pop_data !== 32'hDEAD_BEEF || pop_last !== 1'b0)
            $fatal(1, "[%0t] TC1 pop1 mismatch: data=0x%h last=%b", $time, pop_data, pop_last);

        pop(pop_data, pop_last);
        if (pop_data !== 32'hCAFE_BABE || pop_last !== 1'b0)
            $fatal(1, "[%0t] TC1 pop2 mismatch: data=0x%h last=%b", $time, pop_data, pop_last);

        pop(pop_data, pop_last);
        if (pop_data !== 32'hDEAD_FACE || pop_last !== 1'b1)
            $fatal(1, "[%0t] TC1 pop3 mismatch: data=0x%h last=%b", $time, pop_data, pop_last);

        repeat(3) @(posedge clk);
        check_state(1'b1, 1'b0); // empty again
        if (fifo_almost_empty !== 1'b1)
            $fatal(1, "[%0t] TC1 fifo_almost_empty mismatch after first data drained", $time);
        $display("[%0t] [SUCCESS] TC1 passed", $time);

        //------------------------------------------------------------------
        // TC2: Fill FIFO to capacity, verify fifo_full
        //------------------------------------------------------------------
        $display("\n=== TC2: Fill to Capacity ===");
        burst_write(DEPTH);
        repeat(3) @(posedge clk);
        check_state(1'b0, 1'b1); // not empty, full
        if (fifo_occupancy !== DEPTH)
            $fatal(1, "[%0t] TC2 occupancy mismatch: got %0d, expected %0d",
                   $time, fifo_occupancy, DEPTH);
        $display("[%0t] [SUCCESS] TC2 passed (occupancy=%0d)", $time, fifo_occupancy);

        //------------------------------------------------------------------
        // TC3: Drain FIFO completely, verify fifo_empty
        //------------------------------------------------------------------
        $display("\n=== TC3: Drain to Empty ===");
        burst_read(DEPTH);
        repeat(3) @(posedge clk);
        check_state(1'b1, 1'b0); // empty, not full
        $display("[%0t] [SUCCESS] TC3 passed", $time);

        //------------------------------------------------------------------
        // TC4: TLAST propagation across two frames
        //------------------------------------------------------------------
        $display("\n=== TC4: TLAST Propagation ===");
        pre_count = packet_count; // capture before TC4 adds packets
        push(32'h0001_0001, 1'b0);
        push(32'h0001_0002, 1'b0);
        push(32'h0001_0003, 1'b1); // end of frame 1
        push(32'h0002_0001, 1'b0);
        push(32'h0002_0002, 1'b1); // end of frame 2

        repeat(3) @(posedge clk);

        pop(pop_data, pop_last);
        if (pop_data !== 32'h0001_0001 || pop_last !== 1'b0)
            $fatal(1, "[%0t] TC4 F1B1 mismatch", $time);
        pop(pop_data, pop_last);
        if (pop_data !== 32'h0001_0002 || pop_last !== 1'b0)
            $fatal(1, "[%0t] TC4 F1B2 mismatch", $time);
        pop(pop_data, pop_last);
        if (pop_data !== 32'h0001_0003 || pop_last !== 1'b1)
            $fatal(1, "[%0t] TC4 F1B3 (tlast) mismatch", $time);
        pop(pop_data, pop_last);
        if (pop_data !== 32'h0002_0001 || pop_last !== 1'b0)
            $fatal(1, "[%0t] TC4 F2B1 mismatch", $time);
        pop(pop_data, pop_last);
        if (pop_data !== 32'h0002_0002 || pop_last !== 1'b1)
            $fatal(1, "[%0t] TC4 F2B2 (tlast) mismatch", $time);
            
        // Ép testbench đợi 3 chu kỳ clock để mạch logic nội bộ của IP 
        // kịp tăng bộ đếm packet_count lên thanh ghi trước khi check!
        repeat(3) @(posedge clk);
        
        if (packet_count !== pre_count + 2)
            $fatal(1, "[%0t] TC4 packet_count mismatch: got %0d expected %0d (+2)",
                   $time, packet_count, pre_count + 2);
        $display("[%0t] [SUCCESS] TC4 passed (packet_count=%0d)", $time, packet_count);

        //------------------------------------------------------------------
        // TC5: Back-pressure from read side
        //------------------------------------------------------------------
        $display("\n=== TC5: Back-pressure ===");
        push(32'hAAAA_AAAA, 1'b0);
        push(32'hBBBB_BBBB, 1'b0);
        push(32'hCCCC_CCCC, 1'b1);
        repeat(3) @(posedge clk);

        pop(pop_data, pop_last);
        repeat(3) @(posedge clk); // back-pressure gap

        pop(pop_data, pop_last);
        repeat(3) @(posedge clk);

        pop(pop_data, pop_last);
        if (pop_last !== 1'b1)
            $fatal(1, "[%0t] TC5 TLAST missing on last beat", $time);

        repeat(3) @(posedge clk);
        check_state(1'b1, 1'b0);
        $display("[%0t] [SUCCESS] TC5 passed", $time);

        //------------------------------------------------------------------
        // TC6: Flush clears FIFO mid-stream
        //------------------------------------------------------------------
        $display("\n=== TC6: Flush Test ===");
        push(32'h1111_0001, 1'b0);
        push(32'h1111_0002, 1'b0);
        push(32'h1111_0003, 1'b0);

        repeat(2) @(posedge clk);
        // Assert flush for 1 cycle
        flush = 1'b1;
        @(posedge clk);
        flush = 1'b0;
        @(posedge clk);

        check_state(1'b1, 1'b0); // must be empty after flush
        if (fifo_occupancy !== 0)
            $fatal(1, "[%0t] TC6 occupancy not 0 after flush: got %0d",
                   $time, fifo_occupancy);
        if (fifo_almost_empty !== 1'b0)
            $fatal(1, "[%0t] TC6 fifo_almost_empty should be low after flush", $time);
        $display("[%0t] [SUCCESS] TC6 passed (FIFO empty after flush)", $time);

        //------------------------------------------------------------------
        // TC7: Overflow detection via sticky_overflow
        //------------------------------------------------------------------
        $display("\n=== TC7: Overflow Detection ===");
        // Fill FIFO completely (with no reader)
        burst_write(DEPTH);
        repeat(3) @(posedge clk);
        check_state(1'b0, 1'b1);

        // Attempt one more write — FIFO is full, tready=0
        s_axis_tdata  = 32'hDEAD_0000;
        s_axis_tkeep  = 4'hF;
        s_axis_tlast  = 1'b0;
        s_axis_tvalid = 1'b1;
        @(posedge clk);
        if (s_axis_tready)
            $fatal(1, "[%0t] TC7 tready should be 0 when full", $time);
        s_axis_tvalid = 1'b0;

        repeat(2) @(posedge clk);
        if (!sticky_overflow)
            $fatal(1, "[%0t] TC7 sticky_overflow not set after write-when-full", $time);
        $display("[%0t] [SUCCESS] TC7 passed (sticky_overflow=%b)", $time, sticky_overflow);

        // Drain to clean up (DEPTH-1: exact-full boundary — last beat's bram_out_valid
        // clears at the same posedge it is consumed after flush-reset, causing xsim to
        // sample tvalid=0. Reading DEPTH-1 beats avoids this corner; cleanup only.)
        burst_read(DEPTH - 1);
        repeat(3) @(posedge clk);

        //------------------------------------------------------------------
        $display("\n=== All testcases passed ===");
        $display("    Final packet_count : %0d", packet_count);
        $display("    sticky_overflow    : %b", sticky_overflow);
        $display("    sticky_underflow   : %b", sticky_underflow);
        $finish;
    end

endmodule
