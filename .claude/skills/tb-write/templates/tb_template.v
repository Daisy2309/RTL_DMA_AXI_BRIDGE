`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Testbench template — AXI DMA Bridge project (Verilog-2001)
//
// Replace <module>, the DUT port list, and the test-case bodies.
// KEEP: AXI-Lite task pair, wait_for_irq timeout pattern, [%0t] display format,
//       $fatal(1,...) on assertion, $finish at the end.
//
// Drive edge-detected inputs (run, sw_reset) on @(negedge clk), NEVER @(posedge clk):
// the engine starts on (run && !run_d); flipping run at the posedge races the sample
// and the rising edge is dropped (engine stuck in ST_IDLE, every stat_* times out).
//////////////////////////////////////////////////////////////////////////////////

module tb_<module>;

    // --- Parameters ---
    parameter ADDR_WIDTH = 32;
    parameter DATA_WIDTH = 32;
    localparam CLK_HALF = 5;          // 10 ns clock (100 MHz)

    // --- DUT signals (declare ALL DUT ports here; no floating ports) ---
    reg                   clk, rst_n;
    // AXI-Lite (only if DUT is dmac_csr / top):
    reg  [31:0]           s_axil_awaddr, s_axil_wdata, s_axil_araddr;
    reg  [3:0]            s_axil_wstrb;
    reg                   s_axil_awvalid, s_axil_wvalid, s_axil_bready;
    reg                   s_axil_arvalid, s_axil_rready;
    wire                  s_axil_awready, s_axil_wready, s_axil_bvalid;
    wire                  s_axil_arready, s_axil_rvalid;
    wire [31:0]           s_axil_rdata;
    wire [1:0]            s_axil_bresp, s_axil_rresp;
    wire                  irq;
    // ... engine-specific signals (run, sw_reset, cfg_*, stat_*, m_axi_*, *_axis_*)

    // --- DUT instance (connect EVERY port) ---
    <module> #(
        .ADDR_WIDTH (ADDR_WIDTH),
        .DATA_WIDTH (DATA_WIDTH)
    ) DUT (
        .clk   (clk),
        .rst_n (rst_n)
        // , ... all remaining ports
    );

    // --- Clock ---
    always #CLK_HALF clk = ~clk;

    // --- AXI-Lite tasks (always declare BOTH) ---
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

    // --- IRQ wait with timeout (NEVER a bare while-loop without a cycle cap) ---
    task wait_for_irq;
        input integer max_cycles;
        integer i;
        begin
            for (i = 0; i < max_cycles; i = i + 1) begin
                if (irq) disable wait_for_irq;
                @(posedge clk);
            end
            $fatal(1, "[%0t] TIMEOUT: IRQ khong nhan duoc trong %0d cycles", $time, max_cycles);
        end
    endtask

    // --- Generic level wait with timeout (reuse for any stat_* bit) ---
    task wait_for_high;            // poll a 1-bit signal with a cycle cap
        // pass the signal by polling inside; or replicate per-signal as needed
        input integer max_cycles;
        integer i;
        begin
            for (i = 0; i < max_cycles; i = i + 1) @(posedge clk);
        end
    endtask

    // --- Stimulus ---
    integer j;                    // loop vars declared before begin (Verilog-2001)

    initial begin
        clk = 0; rst_n = 0;
        // initialise ALL inputs to a known value here
        #40; rst_n = 1; #20;
        $display("[%0t] --- Reset hoan thanh ---", $time);

        // TC1: <description>
        $display("[%0t] >>> TEST CASE 1: <mo ta> <<<", $time);
        // ... stimulus; assert with $fatal(1,...) on mismatch
        $display("[%0t] PASS: TC1 hoan thanh", $time);

        // TC2: <description>  (drive run/sw_reset on @(negedge clk))
        // ...

        repeat (10) @(posedge clk);
        $display("[%0t] --- TAT CA TEST CASES DA PASS ---", $time);
        $finish;
    end

endmodule
