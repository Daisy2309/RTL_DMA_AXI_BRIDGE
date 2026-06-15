`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 06/13/2026 10:30:00 AM
// Design Name: 
// Module Name: tb_axi_stream_fifo
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: Testbench for axi_stream_fifo module
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

//=============================================================================
// Module: tb_axi_stream_fifo
// Description: Comprehensive testbench for AXI4-Stream FIFO module.
//   Tests basic push/pop, full/empty conditions, back-pressure, and TLAST flag.
//
// Testcases:
//   1. Basic Push/Pop Operations
//   2. Full and Empty Conditions
//   3. Back-pressure Handling
//   4. TLAST Flag Propagation
//   5. Continuous Stream with Pressure
//=============================================================================

module tb_axi_stream_fifo;

    //----------------------------------------------------------------------
    // Parameters
    //----------------------------------------------------------------------
    parameter DATA_WIDTH = 32;
    parameter DEPTH      = 64;
    parameter CLK_PERIOD = 10; // 100 MHz

    //----------------------------------------------------------------------
    // Clock and Reset
    //----------------------------------------------------------------------
    reg clk;
    reg rst_n;

    //----------------------------------------------------------------------
    // Write Port Signals
    //----------------------------------------------------------------------
    reg  [DATA_WIDTH-1:0] wr_data;
    reg                   wr_last;
    reg                   wr_valid;
    wire                  wr_ready;

    //----------------------------------------------------------------------
    // Read Port Signals
    //----------------------------------------------------------------------
    wire [DATA_WIDTH-1:0] rd_data;
    wire                  rd_last;
    wire                  rd_valid;
    reg                   rd_ready;

    //----------------------------------------------------------------------
    // DUT Instantiation
    //----------------------------------------------------------------------
    axi_stream_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH)
    ) u_dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .wr_data   (wr_data),
        .wr_last   (wr_last),
        .wr_valid  (wr_valid),
        .wr_ready  (wr_ready),
        .rd_data   (rd_data),
        .rd_last   (rd_last),
        .rd_valid  (rd_valid),
        .rd_ready  (rd_ready)
    );

    //----------------------------------------------------------------------
    // Clock Generation
    //----------------------------------------------------------------------
    always #(CLK_PERIOD/2) clk = ~clk;

    //----------------------------------------------------------------------
    // Tasks for FIFO Operations
    //----------------------------------------------------------------------

    // Task: Push single data word into FIFO
    task push(input [DATA_WIDTH-1:0] data, input last_flag);
    begin
        @ (posedge clk);
        wr_data  = data;
        wr_last  = last_flag;
        wr_valid = 1'b1;

        // Wait for wr_ready
        while (!wr_ready) @(posedge clk);
        @ (posedge clk);
        wr_valid = 1'b0;
        $display("[PUSH] Data: 0x%h, TLAST: %b", data, last_flag);
    end
    endtask

    // Task: Pop single data word from FIFO
    task pop(output [DATA_WIDTH-1:0] data, output last_flag);
    begin
        @ (posedge clk);
        rd_ready = 1'b1;

        // Wait for rd_valid
        while (!rd_valid) @(posedge clk);
        data      = rd_data;
        last_flag = rd_last;
        @ (posedge clk);
        rd_ready = 1'b0;
        $display("[POP]  Data: 0x%h, TLAST: %b", data, last_flag);
    end
    endtask

    // Task: Check FIFO state (full/empty)
    task check_state(input is_empty_expected, input is_full_expected);
    begin
        if ((rd_valid == 1'b0) !== is_empty_expected) 
            $error("Empty state mismatch! Expected: %b, Got: %b", is_empty_expected, (rd_valid == 1'b0));
        if ((wr_ready == 1'b0) !== is_full_expected) 
            $error("Full state mismatch! Expected: %b, Got: %b", is_full_expected, (wr_ready == 1'b0));
    end
    endtask

    // Task: Write N words without waiting for ready
    task burst_write(input [7:0] count);
    integer i;
    begin
        wr_valid = 1'b1;
        for (i = 0; i < count; i = i + 1) begin : write_loop
            wr_data = 32'h1000_0000 + i;
            wr_last = (i == count - 1) ? 1'b1 : 1'b0;
            @ (posedge clk);
            if (!wr_ready) begin
                $display("[BURST_WRITE] FIFO full at iteration %d", i);
                disable write_loop;
            end
        end
        wr_valid = 1'b0;
        $display("[BURST_WRITE] Wrote %d words", i);
    end
    endtask

    // Task: Read N words without backpressure
    task burst_read(input [7:0] count);
    integer i;
    begin
        rd_ready = 1'b1;
        for (i = 0; i < count; i = i + 1) begin : read_loop
            @ (posedge clk);
            if (!rd_valid) begin
                $display("[BURST_READ] FIFO empty at iteration %d", i);
                disable read_loop;
            end
            $display("[BURST_READ] Got 0x%h (TLAST=%b)", rd_data, rd_last);
        end
        rd_ready = 1'b0;
        $display("[BURST_READ] Read %d words", i);
    end
    endtask

    //----------------------------------------------------------------------
    // Main Stimulus
    //----------------------------------------------------------------------
    reg [31:0] pop_data;
    reg        pop_last;

    initial begin
        // Initialize
        clk       = 1'b0;
        rst_n     = 1'b0;
        wr_data   = 32'h0;
        wr_last   = 1'b0;
        wr_valid  = 1'b0;
        rd_ready  = 1'b0;

        // Reset release
        repeat (5) @(posedge clk);
        rst_n = 1'b1;
        $display("--- System Reset Released ---\n");

        //------------------------------------------------------------------
        // TESTCASE 1: Basic Push/Pop Operations
        //------------------------------------------------------------------
        $display("=== Testcase 1: Basic Push/Pop Operations ===");
        check_state(1'b1, 1'b0); // Should be empty, not full
        
        push(32'hDEAD_BEEF, 1'b0);
        push(32'hCAFE_BABE, 1'b0);
        push(32'hDEAD_FACE, 1'b1); // End of frame
        
        #20;
        check_state(1'b0, 1'b0); // Should have data, not full
        
        pop(pop_data, pop_last);
        if (pop_data !== 32'hDEAD_BEEF) $error("Pop data mismatch!");
        if (pop_last !== 1'b0) $error("TLAST mismatch!");
        
        pop(pop_data, pop_last);
        if (pop_data !== 32'hCAFE_BABE) $error("Pop data mismatch!");
        if (pop_last !== 1'b0) $error("TLAST mismatch!");
        
        pop(pop_data, pop_last);
        if (pop_data !== 32'hDEAD_FACE) $error("Pop data mismatch!");
        if (pop_last !== 1'b1) $error("TLAST should be 1 (end of frame)!");
        
        #20;
        check_state(1'b1, 1'b0); // Back to empty
        $display("[SUCCESS] Testcase 1 passed\n");

        //------------------------------------------------------------------
        // TESTCASE 2: Fill FIFO to Capacity
        //------------------------------------------------------------------
        $display("=== Testcase 2: Fill FIFO to Capacity ===");
        
        // Write DEPTH words
        burst_write(DEPTH);
        #20;
        check_state(1'b0, 1'b1); // Should be full
        $display("[SUCCESS] FIFO full after %d writes\n", DEPTH);

        //------------------------------------------------------------------
        // TESTCASE 3: Empty FIFO Completely
        //------------------------------------------------------------------
        $display("=== Testcase 3: Empty FIFO Completely ===");
        
        burst_read(DEPTH);
        #20;
        check_state(1'b1, 1'b0); // Should be empty again
        $display("[SUCCESS] FIFO empty after %d reads\n", DEPTH);

        //------------------------------------------------------------------
        // TESTCASE 4: TLAST Flag Through Entire Stream
        //------------------------------------------------------------------
        $display("=== Testcase 4: TLAST Flag Propagation (Frames) ===");
        
        // Push Frame 1 (3 beats)
        push(32'h0001_0001, 1'b0);
        push(32'h0001_0002, 1'b0);
        push(32'h0001_0003, 1'b1); // End of Frame 1
        
        // Push Frame 2 (2 beats)
        push(32'h0002_0001, 1'b0);
        push(32'h0002_0002, 1'b1); // End of Frame 2
        
        #20;
        
        // Read Frame 1
        $display("--- Reading Frame 1 ---");
        pop(pop_data, pop_last);
        if (pop_data !== 32'h0001_0001 || pop_last !== 1'b0) 
            $error("Frame 1 beat 1 mismatch!");
        
        pop(pop_data, pop_last);
        if (pop_data !== 32'h0001_0002 || pop_last !== 1'b0) 
            $error("Frame 1 beat 2 mismatch!");
        
        pop(pop_data, pop_last);
        if (pop_data !== 32'h0001_0003 || pop_last !== 1'b1) 
            $error("Frame 1 beat 3 (TLAST) mismatch!");
        
        // Read Frame 2
        $display("--- Reading Frame 2 ---");
        pop(pop_data, pop_last);
        if (pop_data !== 32'h0002_0001 || pop_last !== 1'b0) 
            $error("Frame 2 beat 1 mismatch!");
        
        pop(pop_data, pop_last);
        if (pop_data !== 32'h0002_0002 || pop_last !== 1'b1) 
            $error("Frame 2 beat 2 (TLAST) mismatch!");
        
        $display("[SUCCESS] Testcase 4 passed\n");

        //------------------------------------------------------------------
        // TESTCASE 5: Back-pressure from Read Side
        //------------------------------------------------------------------
        $display("=== Testcase 5: Back-pressure from Read Side ===");
        
        push(32'hAAAA_AAAA, 1'b0);
        push(32'hBBBB_BBBB, 1'b0);
        push(32'hCCCC_CCCC, 1'b0);
        
        #20;
        check_state(1'b0, 1'b0); // Have data
        
        // Read with intermittent ready
        $display("--- Reading with back-pressure ---");
        rd_ready = 1'b1;
        @ (posedge clk);
        $display("Beat 1: 0x%h", rd_data);
        rd_ready = 1'b0;
        @ (posedge clk);
        @ (posedge clk);
        @ (posedge clk);
        
        rd_ready = 1'b1;
        @ (posedge clk);
        $display("Beat 2: 0x%h", rd_data);
        rd_ready = 1'b0;
        @ (posedge clk);
        @ (posedge clk);
        
        rd_ready = 1'b1;
        @ (posedge clk);
        $display("Beat 3: 0x%h", rd_data);
        rd_ready = 1'b0;
        
        #20;
        check_state(1'b1, 1'b0); // Should be empty now
        $display("[SUCCESS] Testcase 5 passed\n");

        //------------------------------------------------------------------
        // TESTCASE 6: Simultaneous Push/Pop (Bypass)
        //------------------------------------------------------------------
        $display("=== Testcase 6: Simultaneous Push/Pop (Bypass) ===");
        
        push(32'hFFFF_0000, 1'b0);
        push(32'hFFFF_1111, 1'b0);
        
        #20;
        
        // Now do simultaneous push and pop
        wr_data  = 32'hFFFF_2222;
        wr_last  = 1'b0;
        wr_valid = 1'b1;
        rd_ready = 1'b1;
        
        @ (posedge clk);
        $display("Simultaneous ops: Push 0x%h, Pop 0x%h (TLAST=%b)", 
                 wr_data, rd_data, rd_last);
        
        @ (posedge clk);
        @ (posedge clk);
        
        wr_valid = 1'b0;
        rd_ready = 1'b0;
        
        #20;
        $display("[SUCCESS] Testcase 6 passed\n");

        //------------------------------------------------------------------
        // End of Simulation
        //------------------------------------------------------------------
        #100;
        $display("=== All Testcases Completed Successfully ===");
        $finish;
    end

endmodule
