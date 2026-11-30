// Day 8 APB-UART black-box integration test. Does not access internal FIFO/UART regs.
// Checks APB transactions, accepted TXDATA queue, serial waveform and byte ordering.
`timescale 1ns/1ps
`default_nettype none
module tb_day8_apb_uart_top;
    parameter integer DEPTH = 4;
    reg pclk = 1'b0;
    always #5 pclk = ~pclk;
    reg presetn = 1'b0;
    reg psel = 1'b0;
    reg penable = 1'b0;
    reg pwrite = 1'b0;
    reg [7:0] paddr = 8'h00;
    reg [31:0] pwdata = 32'h00000000;
    wire [31:0] prdata;
    wire pready, pslverr, uart_txd;
    reg [7:0] expected [0:127];
    integer expected_div [0:127];
    integer accepted_count = 0;
    integer received_count = 0;
    integer current_div = 434;
    integer i;
    integer cycles;
    reg [31:0] read_val;
    reg monitor_on = 1'b0;

    apb_uart_top #(.FIFO_DEPTH(DEPTH)) dut (
        .pclk(pclk), .presetn(presetn),
        .psel(psel), .penable(penable), .pwrite(pwrite),
        .paddr(paddr), .pwdata(pwdata), .prdata(prdata),
        .pready(pready), .pslverr(pslverr), .uart_txd(uart_txd)
    );

    task automatic apb_write;
        input [7:0] addr;
        input [31:0] val;
        input expected_error;
        begin
            @(negedge pclk);
            psel=1; penable=0; pwrite=1; paddr=addr; pwdata=val;
            @(posedge pclk); #1; // sample completion? not yet: SETUP
            @(negedge pclk);
            penable=1;
            #1;
            if (pready !== 1'b1 || pslverr !== expected_error)
                $fatal(1,"APB WRITE addr=%h data=%h error=%b expected=%b",addr,val,pslverr,expected_error);
            @(posedge pclk); #1; // APB write completion edge
            @(negedge pclk);
            psel=0; penable=0; pwrite=0; paddr=0; pwdata=0;
            if (!expected_error && addr==8'h00) begin
                if (accepted_count >= 128) $fatal(1,"Testbench scoreboard full");
                expected[accepted_count]=val[7:0];
                expected_div[accepted_count]=current_div;
                accepted_count=accepted_count+1;
            end
            if (!expected_error && addr==8'h08) current_div=val[15:0];
        end
    endtask

    task automatic apb_read;
        input [7:0] addr;
        input expected_error;
        output [31:0] val;
        begin
            @(negedge pclk);
            psel=1; penable=0; pwrite=0; paddr=addr;
            @(posedge pclk); #1;
            @(negedge pclk);
            penable=1;
            #1;
            if (pready !== 1'b1 || pslverr !== expected_error)
                $fatal(1,"APB READ addr=%h error=%b expected=%b",addr,pslverr,expected_error);
            val=prdata;
            @(posedge pclk); #1;
            @(negedge pclk);
            psel=0; penable=0; paddr=0;
        end
    endtask

    task automatic wait_drained;
        begin
            cycles=0;
            while (received_count < accepted_count) begin
                @(negedge pclk);
                cycles=cycles+1;
                if (cycles > 10000) begin
                    $display("accepted=%0d received=%0d",accepted_count,received_count);
                    $fatal(1,"Timeout waiting for UART output");
                end
            end
            repeat(4) @(negedge pclk);
            apb_read(8'h04,0,read_val);
            if (read_val !== 32'h9)
                $fatal(1,"Expected empty+enabled+notbusy STATUS=9, got %h",read_val);
            $display("[PASS] %0d accepted APB bytes transmitted exactly once",received_count);
        end
    endtask

    // Independent UART serial-pin Monitor. No hierarchy peeking into DUT.
    // Baud divisor is recorded from successful APB configuration for each byte.
    integer symbol_idx, tick, div;
    reg [7:0] exp_byte;
    reg exp_bit;
    always @(negedge uart_txd) begin
        if (presetn && monitor_on) begin
            #1;
            if (received_count >= accepted_count)
                $fatal(1,"Unexpected UART start: duplicate frame or no accepted TXDATA");
            exp_byte=expected[received_count];
            div=expected_div[received_count];
            if (div < 1) $fatal(1,"Invalid expected baud divider");
            for (symbol_idx=0;symbol_idx<10;symbol_idx=symbol_idx+1) begin
                if (symbol_idx==0) exp_bit=1'b0;
                else if (symbol_idx==9) exp_bit=1'b1;
                else exp_bit=exp_byte[symbol_idx-1];
                for (tick=0;tick<div;tick=tick+1) begin
                    if (!(symbol_idx==0 && tick==0)) begin
                        @(posedge pclk); #1;
                    end
                    if (uart_txd !== exp_bit)
                        $fatal(1,"UART frame#%0d symbol=%0d tick=%0d expected=%b got=%b",
                               received_count,symbol_idx,tick,exp_bit,uart_txd);
                end
            end
            @(posedge pclk); #1;
            if (uart_txd !== 1'b1)
                $fatal(1,"UART did not return to idle after stop bit");
            $display("[MONITOR] frame %0d = 0x%02h (DIV=%0d)",received_count,exp_byte,div);
            received_count=received_count+1;
        end
    end

    initial begin
        $dumpfile("build/day8_top.vcd");
        $dumpvars(0,tb_day8_apb_uart_top);
        repeat(3) @(negedge pclk);
        presetn=1'b1;
        monitor_on=1'b1;
        apb_read(8'h04,0,read_val);
        if (read_val !== 32'h9)
            $fatal(1,"Initial STATUS mismatch: %h",read_val);
        apb_read(8'h08,0,read_val);
        if (read_val !== 32'd434)
            $fatal(1,"Initial BAUD_DIV expected 434 got %h",read_val);
        // Disable transmitter before filling FIFO, so full error can be tested.
        apb_write(8'h0C,32'd0,0);
        apb_write(8'h08,32'd4,0);
        apb_read(8'h08,0,read_val);
        if (read_val !== 32'd4) $fatal(1,"BAUD_DIV readback mismatch");
        apb_write(8'h08,32'd0,1);  // illegal divider leaves old value
        apb_write(8'h09,32'h44,1); // misaligned
        apb_write(8'h10,32'h44,1); // unmapped
        apb_write(8'h04,32'h44,1); // STATUS RO
        apb_read(8'h00,1,read_val); // TXDATA WO
        for (i=0;i<DEPTH;i=i+1) begin
            case (i)
                0: apb_write(8'h00,32'hA5,0);
                1: apb_write(8'h00,32'h00,0);
                2: apb_write(8'h00,32'hFF,0);
                default: apb_write(8'h00,32'h77,0);
            endcase
        end
        apb_read(8'h04,0,read_val);
        if (read_val !== 32'h2) $fatal(1,"Expected FIFO full, TX disabled: STATUS 2 got %h",read_val);
        apb_write(8'h00,32'hEE,1); // must be rejected: do not add to scoreboard
        if (accepted_count !== DEPTH)
            $fatal(1,"TB accounting error before enable");

        // Enable TX and then disable it *during* the first frame.
        apb_write(8'h0C,32'd1,0);
        @(negedge uart_txd);
        apb_write(8'h0C,32'd0,0);
        repeat(65) @(negedge pclk);
        if (received_count !== 1)
            $fatal(1,"Disabling TX should finish current frame and block new ones; received=%0d",received_count);
        apb_read(8'h04,0,read_val);
        if (read_val !== 32'h0)
            $fatal(1,"Expected pending FIFO bytes, disabled and idle; STATUS=%h",read_val);
        apb_write(8'h0C,32'd1,0);
        wait_drained();

        // New rate is written only after all previous frames have drained.
        apb_write(8'h08,32'd3,0);
        apb_write(8'h00,32'h77,0);
        apb_write(8'h00,32'h77,0);
        apb_write(8'h00,32'h3C,0);
        wait_drained();
        $display("[PASS] DAY8 APB-UART TOP depth=%0d accepted=%0d received=%0d",DEPTH,accepted_count,received_count);
        $finish;
    end
    initial begin
        #500000;
        $fatal(1,"Day8 APB-UART global timeout");
    end
endmodule
`default_nettype wire
