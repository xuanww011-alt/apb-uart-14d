// Day 9 full-system stress verification, APB-UART TX-only IP.
// Black-box: only APB pins and uart_txd are observed; no internal DUT hierarchies.
// Simulator: Icarus Verilog (-g2012). Random data is deterministic per SEED.
`timescale 1ns/1ps
`default_nettype none
module tb_day9_apb_uart_stress;
    parameter integer DEPTH = 4;
    parameter integer SEED  = 1;

    reg pclk = 1'b0;
    always #5 pclk = ~pclk;
    reg presetn=1'b0;
    reg psel=1'b0, penable=1'b0, pwrite=1'b0;
    reg [7:0] paddr=8'h00;
    reg [31:0] pwdata=32'd0;
    wire [31:0] prdata;
    wire pready, pslverr, uart_txd;

    apb_uart_top #(.FIFO_DEPTH(DEPTH)) dut (
        .pclk(pclk), .presetn(presetn), .psel(psel), .penable(penable),
        .pwrite(pwrite), .paddr(paddr), .pwdata(pwdata),
        .prdata(prdata), .pready(pready), .pslverr(pslverr), .uart_txd(uart_txd)
    );

    // Each accepted APB TXDATA write is one expected UART frame.
    reg [7:0] expected [0:255];
    integer expected_div [0:255];
    integer accepted_count=0, received_count=0;
    integer total_accepted=0, total_received=0;
    integer active_div=434;
    reg monitor_on=1'b0;
    reg [31:0] rng;
    reg [31:0] status;
    integer batch, j, spin;
    reg [7:0] next_byte;
    string vcd_name;

    function [7:0] random_byte;
        begin
            rng = (rng * 32'd1664525) + 32'd1013904223;
            random_byte = rng[23:16];
        end
    endfunction

    task automatic record_byte(input [7:0] value);
        begin
            if (accepted_count >= 256) $fatal(1,"Expected queue overflow");
            expected[accepted_count] = value;
            expected_div[accepted_count] = active_div;
            accepted_count=accepted_count+1;
            total_accepted=total_accepted+1;
        end
    endtask

    task automatic apb_write(input [7:0] addr, input [31:0] data, input bit expect_err);
        begin
            // Master drives SETUP at falling edge and ACCESS one cycle later.
            @(negedge pclk);
            psel=1; penable=0; pwrite=1; paddr=addr; pwdata=data;
            @(posedge pclk); #1;
            @(negedge pclk); penable=1;
            #1;
            if (pready !== 1'b1 || pslverr !== expect_err)
                $fatal(1,"APB write addr=%h data=%h PREADY=%b PSLVERR=%b expected_error=%b", addr,data,pready,pslverr,expect_err);
            @(posedge pclk); #1;
            if (!expect_err && addr==8'h00) record_byte(data[7:0]);
            if (!expect_err && addr==8'h08) active_div = data[15:0];
            @(negedge pclk);
            psel=0; penable=0; pwrite=0; paddr=0; pwdata=0;
        end
    endtask

    task automatic apb_read(input [7:0] addr, input bit expect_err, output [31:0] data);
        begin
            @(negedge pclk);
            psel=1; penable=0; pwrite=0; paddr=addr; pwdata=0;
            @(posedge pclk); #1;
            @(negedge pclk); penable=1;
            #1;
            if (pready !== 1'b1 || pslverr !== expect_err)
                $fatal(1,"APB read addr=%h PREADY=%b PSLVERR=%b expected_error=%b",addr,pready,pslverr,expect_err);
            data=prdata;
            @(posedge pclk); #1;
            @(negedge pclk); psel=0; penable=0; paddr=0;
        end
    endtask

    task automatic expect_status(input [31:0] expected_status);
        reg [31:0] sampled;
        begin
            apb_read(8'h04,1'b0,sampled);
            if (sampled !== expected_status)
                $fatal(1,"STATUS expected=%h observed=%h",expected_status,sampled);
        end
    endtask

    task automatic wait_for_drain;
        integer cycles;
        reg [31:0] st;
        begin
            cycles=0;
            while(received_count < accepted_count) begin
                @(negedge pclk);
                cycles=cycles+1;
                if(cycles>20000)
                    $fatal(1,"Drain timed out: depth=%0d seed=%0d accepted=%0d received=%0d",
                        DEPTH,SEED,accepted_count,received_count);
            end
            repeat (3) @(negedge pclk);
            apb_read(8'h04,1'b0,st);
            if(st !== 32'h9)
                $fatal(1,"Drain complete but STATUS not empty/enabled/idle: %h",st);
            // The UART TX pin must remain idle after all frames have completed.
            repeat (20) @(negedge pclk);
            if(uart_txd !== 1'b1) $fatal(1,"UART TX not idle after drain");
        end
    endtask

    // Decode UART output solely from the external serial pin.
    // Every symbol is checked at all of its system-clock samples.
    integer symbol, tick, frame_div;
    reg [7:0] frame_byte;
    reg expected_bit;
    always @(negedge uart_txd) begin : SERIAL_MONITOR
        if (presetn && monitor_on) begin
            #1;
            if (!presetn || !monitor_on) disable SERIAL_MONITOR;
            if (received_count >= accepted_count)
                $fatal(1,"Unexpected frame: received=%0d accepted=%0d",received_count,accepted_count);
            frame_byte=expected[received_count];
            frame_div=expected_div[received_count];
            if(frame_div < 1) $fatal(1,"Reference divider invalid");
            for(symbol=0;symbol<10;symbol=symbol+1) begin
                if(symbol==0) expected_bit=1'b0;
                else if(symbol==9) expected_bit=1'b1;
                else expected_bit=frame_byte[symbol-1];
                for(tick=0;tick<frame_div;tick=tick+1) begin
                    if(!(symbol==0 && tick==0)) begin
                        @(posedge pclk); #1;
                    end
                    if (!presetn || !monitor_on) disable SERIAL_MONITOR;
                    if (uart_txd !== expected_bit)
                        $fatal(1,"UART mismatch depth=%0d seed=%0d frame=%0d symbol=%0d tick=%0d want=%b got=%b",
                            DEPTH,SEED,received_count,symbol,tick,expected_bit,uart_txd);
                end
            end
            @(posedge pclk); #1;
            if (!presetn || !monitor_on) disable SERIAL_MONITOR;
            if (uart_txd !== 1'b1)
                $fatal(1,"UART did not return to idle after STOP");
            received_count=received_count+1;
            total_received=total_received+1;
        end
    end

    // True ACCESS-to-SETUP APB back-to-back transfers without a PSEL idle gap.
    task automatic apb_back_to_back(input [7:0] first, input [7:0] second);
        begin
            @(negedge pclk);
            psel=1; penable=0; pwrite=1; paddr=8'h00; pwdata={24'd0,first};
            @(posedge pclk); #1;
            @(negedge pclk); penable=1;
            #1;
            if (pready !== 1'b1 || pslverr !== 1'b0) $fatal(1,"First back-to-back WRITE response failed");
            @(posedge pclk); #1;
            record_byte(first);
            @(negedge pclk);
            penable=0; paddr=8'h00; pwdata={24'd0,second};
            // PSEL remains high: next transfer starts immediately in SETUP.
            @(posedge pclk); #1;
            @(negedge pclk); penable=1;
            #1;
            if (pready !== 1'b1 || pslverr !== 1'b0) $fatal(1,"Second back-to-back WRITE response failed");
            @(posedge pclk); #1;
            record_byte(second);
            @(negedge pclk);
            psel=0; penable=0; pwrite=0; paddr=0; pwdata=0;
        end
    endtask

    // Aborted SETUP must never write TXDATA to FIFO.
    task automatic apb_aborted_setup;
        begin
            @(negedge pclk);
            psel=1; penable=0; pwrite=1; paddr=8'h00; pwdata=32'hFE;
            @(posedge pclk); #1;
            @(negedge pclk);
            psel=0; penable=0; pwrite=0; paddr=0; pwdata=0;
        end
    endtask

    initial begin
        rng=32'hC0FFEE00 ^ SEED;
        $sformat(vcd_name,"build/day9_d%0d_s%0d.vcd",DEPTH,SEED);
        $dumpfile(vcd_name);
        $dumpvars(0,tb_day9_apb_uart_stress);
        repeat(3) @(negedge pclk);
        presetn=1'b1;
        monitor_on=1'b1;
        expect_status(32'h9);
        apb_read(8'h08,1'b0,status);
        if(status !== 32'd434) $fatal(1,"Default BAUD_DIV incorrect: %h",status);

        // STRESS-01: no SETUP side effects, followed by 2 back-to-back accesses.
        apb_write(8'h0C,32'd0,1'b0); // Pause TX while filling FIFO.
        expect_status(32'h1);
        apb_aborted_setup();
        expect_status(32'h1);
        apb_write(8'h08,32'd8,1'b0);
        apb_back_to_back(8'hA5,8'h00);
        for(j=2;j<DEPTH;j=j+1) begin
            next_byte=random_byte();
            apb_write(8'h00,{24'd0,next_byte},1'b0);
        end
        expect_status(32'h2);
        apb_write(8'h00,32'hEE,1'b1);  // Full write must be rejected.
        apb_write(8'h10,32'h55,1'b1);  // Invalid address must be rejected.
        apb_write(8'h04,32'h55,1'b1);  // STATUS is read-only.
        apb_write(8'h08,32'd0,1'b1); // Zero divisor is invalid.
        apb_read(8'h08,1'b0,status);
        if(status !== 32'd8) $fatal(1,"Illegal write altered BAUD_DIV");
        apb_write(8'h0C,32'd1,1'b0);
        wait_for_drain();
        $display("[PASS] D9-01/02 APB back-to-back, full FIFO and no side effects");

        // STRESS-02: update BAUD_DIV while a frame is active. It must retain old divisor.
        apb_write(8'h08,32'd11,1'b0);
        apb_write(8'h00,32'h53,1'b0);
        @(negedge uart_txd); // Start bit of 0x53.
        apb_write(8'h08,32'd3,1'b0);
        wait_for_drain();
        apb_write(8'h00,32'hC7,1'b0);
        wait_for_drain();
        $display("[PASS] D9-03 baud divisor latched at start and applied next frame");

        // STRESS-03: buffered bursts with deterministic random bytes and non-power-of-2 depths.
        for(batch=0;batch<5;batch=batch+1) begin
            apb_write(8'h0C,32'd0,1'b0);
            apb_write(8'h08, 3 + ((SEED + batch) % 7), 1'b0);
            for(j=0;j<DEPTH;j=j+1) begin
                next_byte=random_byte();
                apb_write(8'h00,{24'd0,next_byte},1'b0);
            end
            expect_status(32'h2);
            apb_write(8'h00,32'hFF,1'b1); // Backpressure while disabled.
            apb_write(8'h0C,32'd1,1'b0);
            wait_for_drain();
        end
        $display("[PASS] D9-04 five full-capacity randomized batches");

        // STRESS-04: uninterrupted writes with a status-based producer backpressure loop.
        apb_write(8'h08,32'd4,1'b0);
        for(j=0;j<20;j=j+1) begin
            spin=0;
            apb_read(8'h04,1'b0,status);
            while(status[1]) begin
                apb_read(8'h04,1'b0,status);
                spin=spin+1;
                if(spin>2000) $fatal(1,"Producer blocked on full FIFO");
            end
            next_byte=random_byte();
            apb_write(8'h00,{24'd0,next_byte},1'b0);
        end
        wait_for_drain();
        $display("[PASS] D9-05 streaming producer with FIFO backpressure");

        // STRESS-05: asynchronous reset during a TX start bit, then clean recovery.
        apb_write(8'h08,32'd11,1'b0);
        apb_write(8'h00,32'hA5,1'b0);
        @(negedge uart_txd);
        monitor_on=1'b0; // This is an intentionally aborted frame, not a monitor failure.
        repeat(3) @(negedge pclk);
        presetn=1'b0;
        #1;
        if(uart_txd !== 1'b1) $fatal(1,"TX did not return high under asynchronous reset");
        repeat(3) @(negedge pclk);
        accepted_count=0; received_count=0; // Start a new scoreboard epoch after flush.
        @(negedge pclk);
        presetn=1'b1;
        monitor_on=1'b1;
        expect_status(32'h9);
        apb_read(8'h08,1'b0,status);
        if(status !== 32'd434) $fatal(1,"Reset did not restore BAUD_DIV");
        apb_write(8'h08,32'd4,1'b0);
        apb_write(8'h00,32'h69,1'b0);
        wait_for_drain();
        $display("[PASS] D9-06 mid-frame asynchronous reset, FIFO flush and recovery");

        if(accepted_count !== received_count)
            $fatal(1,"Final scoreboard mismatch accepted=%0d received=%0d",accepted_count,received_count);
        $display("[PASS] DAY9 depth=%0d seed=%0d completed_frames=%0d accepted_writes=%0d (one aborted by reset)",
                DEPTH,SEED,total_received,total_accepted);
        $finish;
    end

    initial begin
        #20000000;
        $fatal(1,"Day9 simulation global watchdog timeout");
    end
endmodule
`default_nettype wire
