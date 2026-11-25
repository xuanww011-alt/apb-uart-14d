`timescale 1ns/1ps
`default_nettype none

// Black-box directed test for the existing rtl/uart_tx.sv.
// No dependency on internal state, counter names, or encoding.
module tb_day6_uart_tx;
    reg clk = 1'b0;
    always #10 clk = ~clk; // 50 MHz

    reg rst_n = 1'b1;
    reg start = 1'b0;
    reg [7:0] data_in = 8'h00;
    reg [15:0] baud_div = 16'd1;
    wire txd, busy, done;

    uart_tx dut (
        .clk(clk), .rst_n(rst_n), .start(start),
        .data_in(data_in), .baud_div(baud_div),
        .txd(txd), .busy(busy), .done(done)
    );

    task automatic check_idle(input reg expect_done);
        begin
            if (txd !== 1'b1 || busy !== 1'b0 || done !== expect_done)
                $fatal(1, "IDLE @%0t: txd=%b busy=%b done=%b (expected 1,0,%b)",
                       $time, txd, busy, done, expect_done);
        end
    endtask

    // Drive before the sampling edge. On return we are at C0+1ns,
    // where C0 is the rising edge accepting start and launching the frame.
    task automatic begin_frame(input reg [7:0] value,
                               input integer div);
        begin
            @(negedge clk);
            if (busy !== 1'b0)
                $fatal(1, "Test attempted start while not idle");
            data_in = value;
            baud_div = div[15:0];
            start = 1'b1;
            @(posedge clk); #1;
            start = 1'b0;
        end
    endtask

    task automatic check_active(input reg expected_bit,
                                input integer cycle_no,
                                input integer bit_no,
                                input integer div,
                                input reg [7:0] value);
        begin
            if (txd !== expected_bit || busy !== 1'b1 || done !== 1'b0)
                $fatal(1, "TX @%0t data=%h DIV=%0d bit=%0d cycle=%0d: txd exp=%b got=%b busy=%b done=%b",
                       $time, value, div, bit_no, cycle_no,
                       expected_bit, txd, busy, done);
        end
    endtask

    // Expected frame: index 0=start, 1..8=data LSB first, 9=stop.
    // Sample at C0..C(10*div-1), then require done at C(10*div).
    // If disturb==1, modify input data/div and pulse start during busy.
    // The external changes must not affect the active frame.
    task automatic send_and_check(input reg [7:0] value,
                                  input integer div,
                                  input reg disturb);
        reg [9:0] expected;
        integer k, bit_no;
        begin
            expected = {1'b1, value, 1'b0};
            begin_frame(value, div);

            for (k = 0; k < 10*div; k = k+1) begin
                bit_no = k / div;
                check_active(expected[bit_no], k, bit_no, div, value);

                // Also sample within the cycle, after any changed inputs.
                @(negedge clk);
                if (disturb && k == 2*div) begin
                    data_in = ~value;
                    baud_div = 16'd1;
                    start = 1'b1;
                end
                #1;
                check_active(expected[bit_no], k, bit_no, div, value);

                @(posedge clk); #1;
                if (disturb && k == 2*div)
                    start = 1'b0; // high across one busy sampling edge
            end

            // The loop's final posedge is exactly the end of the stop bit.
            check_idle(1'b1);
            $display("[PASS] TX data=%h DIV=%0d disturb=%0b: 8N1, timing, busy/done",
                     value, div, disturb);
        end
    endtask

    task automatic check_done_cleared;
        begin
            @(posedge clk); #1;
            check_idle(1'b0);
            @(posedge clk); #1;
            check_idle(1'b0);
        end
    endtask

    initial begin
        $dumpfile("build/tb_day6_uart_tx.vcd");
        $dumpvars(0, tb_day6_uart_tx);

        // Reset assertion does not coincide with a rising edge.
        #2; rst_n = 1'b0;
        #1; check_idle(1'b0);
        repeat (2) @(posedge clk);
        @(negedge clk); rst_n = 1'b1;
        @(posedge clk); #1; check_idle(1'b0);

        // TX-01..05: directed frames and boundary divisors.
        send_and_check(8'hA5, 4, 1'b0);   check_done_cleared();
        send_and_check(8'h00, 3, 1'b0);   check_done_cleared();
        send_and_check(8'hFF, 1, 1'b0);   check_done_cleared();
        send_and_check(8'h3C, 5, 1'b0);   check_done_cleared();
        send_and_check(8'h5A, 434, 1'b0); check_done_cleared();

        // TX-06: reset during transmission; do not wait for a posedge.
        begin_frame(8'h00, 4);
        repeat (5) @(posedge clk);
        #1;
        if (busy !== 1'b1 || txd !== 1'b0 || done !== 1'b0)
            $fatal(1, "TX reset precondition failed");
        @(negedge clk); #2; rst_n = 1'b0;
        #1; check_idle(1'b0);
        repeat (2) @(posedge clk);
        @(negedge clk); rst_n = 1'b1;
        @(posedge clk); #1; check_idle(1'b0);
        send_and_check(8'h96, 2, 1'b0); check_done_cleared();
        $display("[PASS] TX asynchronous abort and restart");

        // TX-07: change data/div and request a second frame while busy.
        // Both active-frame data and timing must remain unchanged.
        send_and_check(8'hA5, 4, 1'b1); check_done_cleared();

        // TX-08: earliest legal next start. The next frame starts one
        // rising edge after completion (when the pre-edge busy is low).
        send_and_check(8'h96, 2, 1'b0);
        send_and_check(8'h69, 2, 1'b0);
        check_done_cleared();
        $display("[PASS] TX earliest next-frame start");

        $display("[PASS] Day 6 UART TX: all directed tests");
        $finish;
    end

    initial begin
        #500000;
        $fatal(1, "TX simulation watchdog timeout");
    end
endmodule

`default_nettype wire
