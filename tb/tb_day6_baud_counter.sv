`timescale 1ns/1ps
`default_nettype none

module tb_day6_baud_counter;
    reg clk = 1'b0;
    always #10 clk = ~clk; // 50 MHz

    reg rst_n = 1'b1;
    reg en = 1'b0;
    reg [15:0] baud_div = 16'd1;
    wire [15:0] count;
    wire tick;

    day6_baud_counter dut (
        .clk(clk), .rst_n(rst_n), .en(en),
        .baud_div(baud_div), .count(count), .tick(tick)
    );

    // Sample after NBA and combinational outputs have settled.
    task automatic check(input integer expected_count,
                         input reg expected_tick);
        begin
            if (count !== expected_count[15:0] || tick !== expected_tick)
                $fatal(1, "BAUD @%0t DIV=%0d en=%b: count exp=%0d got=%0d, tick exp=%b got=%b",
                       $time, baud_div, en, expected_count, count,
                       expected_tick, tick);
        end
    endtask

    // Enter a new configuration while disabled, then enable.
    // The check immediately after enabling tests the initial count=0
    // interval; each following rising edge advances the reference counter.
    task automatic test_div(input integer div);
        integer k, expected_count;
        begin
            @(negedge clk);
            en = 1'b0;
            baud_div = div[15:0];
            @(posedge clk); #1;
            check(0, 1'b0);

            @(negedge clk);
            en = 1'b1;
            #1;
            check(0, div == 1);

            for (k = 1; k <= 3*div+1; k = k+1) begin
                @(posedge clk); #1;
                expected_count = k % div;
                check(expected_count, expected_count == div-1);
            end

            @(negedge clk);
            en = 1'b0;
            #1;
            if (tick !== 1'b0)
                $fatal(1, "tick must be low while disabled");
            @(posedge clk); #1;
            check(0, 1'b0);
            @(posedge clk); #1;
            check(0, 1'b0);
            $display("[PASS] BAUD DIV=%0d: terminal count, wrap, disable", div);
        end
    endtask

    initial begin
        $dumpfile("build/tb_day6_baud_counter.vcd");
        $dumpvars(0, tb_day6_baud_counter);

        #2; rst_n = 1'b0;
        #1; check(0, 1'b0); // before any rising edge
        repeat (2) @(posedge clk);
        @(negedge clk); rst_n = 1'b1;

        test_div(1);
        test_div(2);
        test_div(3);
        test_div(4);
        test_div(434);

        // Asynchronous reset during a nonzero count, away from a posedge.
        @(negedge clk); baud_div = 16'd4; en = 1'b1;
        repeat (2) @(posedge clk);
        #1; check(2, 1'b0);
        @(negedge clk); #2; rst_n = 1'b0;
        #1; check(0, 1'b0);
        @(negedge clk); en = 1'b0; rst_n = 1'b1;
        @(posedge clk); #1; check(0, 1'b0);
        $display("[PASS] BAUD asynchronous reset");
        $display("[PASS] Day 6 baud counter: all directed tests");
        $finish;
    end

    initial begin
        #500000;
        $fatal(1, "BAUD simulation watchdog timeout");
    end
endmodule

`default_nettype wire
