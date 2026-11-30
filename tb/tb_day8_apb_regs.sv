// Day 8 standalone APB register test.
// DUT: original rtl/apb_regs.sv. No DUT code is overwritten by this addon.
`timescale 1ns/1ps
`default_nettype none
module tb_day8_apb_regs;
    reg pclk = 0;
    always #5 pclk = ~pclk;
    reg presetn = 0;
    reg psel = 0;
    reg penable = 0;
    reg pwrite = 0;
    reg [7:0] paddr = 0;
    reg [31:0] pwdata = 0;
    wire [31:0] prdata;
    wire pready, pslverr, tx_push;
    wire [7:0] tx_data;
    reg tx_fifo_full = 0, tx_fifo_empty = 1, tx_busy = 0;
    wire [15:0] baud_div;
    wire tx_enable;
    integer push_count = 0;
    reg [31:0] data_read;

    apb_regs dut (
        .pclk(pclk), .presetn(presetn),
        .psel(psel), .penable(penable), .pwrite(pwrite),
        .paddr(paddr), .pwdata(pwdata),
        .prdata(prdata), .pready(pready), .pslverr(pslverr),
        .tx_push(tx_push), .tx_data(tx_data),
        .tx_fifo_full(tx_fifo_full), .tx_fifo_empty(tx_fifo_empty), .tx_busy(tx_busy),
        .baud_div(baud_div), .tx_enable(tx_enable)
    );

    always @(posedge pclk) begin
        if (!presetn) push_count = 0;
        else if (tx_push) push_count = push_count + 1;
    end

    task automatic apb_write;
        input [7:0] addr;
        input [31:0] value;
        input expected_error;
        begin
            @(negedge pclk);
            psel=1; penable=0; pwrite=1; paddr=addr; pwdata=value;
            #1;
            if (tx_push !== 1'b0) $fatal(1, "Side effect in SETUP addr=%h",addr);
            if (pslverr !== 1'b0) $fatal(1, "PSLVERR must be inactive outside ACCESS");
            @(posedge pclk); #1;
            if (tx_push !== 1'b0) $fatal(1, "SETUP write was accepted");
            @(negedge pclk);
            penable=1;
            #1;
            if (pready !== 1'b1 || pslverr !== expected_error)
                $fatal(1, "WRITE response addr=%h error=%b (expected %b)",addr,pslverr,expected_error);
            if (addr==8'h00 && !expected_error) begin
                if (tx_push !== 1'b1 || tx_data !== value[7:0])
                    $fatal(1, "TXDATA push/data invalid");
            end else if (tx_push !== 1'b0)
                $fatal(1, "Unexpected push addr=%h err=%b",addr,expected_error);
            @(posedge pclk); #1;
            @(negedge pclk);
            psel=0; penable=0; pwrite=0; paddr=0; pwdata=0;
            #1;
            if (tx_push !== 1'b0) $fatal(1, "Push remained asserted outside ACCESS");
        end
    endtask

    task automatic apb_read;
        input [7:0] addr;
        input expected_error;
        output [31:0] value;
        begin
            @(negedge pclk);
            psel=1; penable=0; pwrite=0; paddr=addr;
            @(posedge pclk); #1;
            @(negedge pclk);
            penable=1;
            #1;
            if (pready !== 1'b1 || pslverr !== expected_error)
                $fatal(1, "READ response addr=%h err=%b (expected %b)",addr,pslverr,expected_error);
            value=prdata;
            @(posedge pclk); #1;
            @(negedge pclk);
            psel=0; penable=0; paddr=0;
        end
    endtask

    initial begin
        $dumpfile("build/day8_regs.vcd");
        $dumpvars(0,tb_day8_apb_regs);
        repeat(3) @(negedge pclk);
        presetn=1;
        #1;
        if (baud_div !== 16'd434 || tx_enable !== 1'b1)
            $fatal(1, "Bad reset values baud=%0d enable=%b",baud_div,tx_enable);
        apb_read(8'h04,0,data_read);
        if (data_read !== 32'h9) $fatal(1,"Initial STATUS=%h expected 9",data_read);

        apb_write(8'h0C,32'd0,0);
        if (tx_enable !== 1'b0) $fatal(1,"CTRL write failed");
        apb_write(8'h08,32'd7,0);
        if (baud_div !== 16'd7) $fatal(1,"BAUD_DIV write failed");
        apb_read(8'h08,0,data_read);
        if (data_read !== 32'd7) $fatal(1,"BAUD readback mismatch");
        apb_write(8'h08,32'd0,1);
        if (baud_div !== 16'd7) $fatal(1,"Invalid BAUD=0 changed register");
        apb_write(8'h09,32'h55,1); // misaligned
        apb_write(8'h10,32'h55,1); // unmapped
        apb_write(8'h04,32'h55,1); // STATUS is RO
        apb_read(8'h00,1,data_read); // TXDATA is WO
        tx_fifo_full=0;
        apb_write(8'h00,32'hA1B2C3A5,0);
        if (push_count !== 1) $fatal(1,"Expected exactly 1 TX push, got %0d",push_count);
        tx_fifo_full=1;
        apb_write(8'h00,32'h00000077,1);
        if (push_count !== 1) $fatal(1,"Full FIFO write was accepted");
        tx_fifo_full=1; tx_fifo_empty=0; tx_busy=1;
        apb_read(8'h04,0,data_read);
        if (data_read !== 32'h6) $fatal(1,"STATUS full+busy expected 6, got %h",data_read);
        tx_fifo_full=0; tx_fifo_empty=1; tx_busy=0;
        apb_write(8'h0C,32'hFFFF0001,0); // reserved bits ignored
        apb_read(8'h0C,0,data_read);
        if (data_read !== 32'h1) $fatal(1,"CTRL readback expected 1, got %h",data_read);
        apb_read(8'h04,0,data_read);
        if (data_read !== 32'h9) $fatal(1,"STATUS restored expected 9");
        $display("[PASS] DAY8 standalone APB register map, side effects, errors, reset");
        $finish;
    end
    initial begin
        #100000;
        $fatal(1,"Day8 APB registers global timeout");l begin
       
    end
endmodule
`default_nettype wire
