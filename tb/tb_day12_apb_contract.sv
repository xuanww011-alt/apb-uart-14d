// Self-contained Day 12 APB checker demonstration against existing apb_uart_top.
`timescale 1ns/1ps
module tb_day12_apb_contract;
    reg pclk=0;
    always #5 pclk=~pclk;
    reg presetn=0, psel=0, penable=0, pwrite=0;
    reg [7:0] paddr=0;
    reg [31:0] pwdata=0;
    wire [31:0] prdata;
    wire pready, pslverr, uart_txd;
    reg [31:0] value;

    apb_uart_top #(.FIFO_DEPTH(4)) dut (
        .pclk(pclk), .presetn(presetn), .psel(psel), .penable(penable),
        .pwrite(pwrite), .paddr(paddr), .pwdata(pwdata),
        .prdata(prdata), .pready(pready), .pslverr(pslverr), .uart_txd(uart_txd)
    );
    day12_apb_checker u_apb_checker (
    .pclk(pclk), .presetn(presetn), .psel(psel), .penable(penable),
    .pwrite(pwrite), .paddr(paddr), .pwdata(pwdata), .prdata(prdata),
    .pready(pready), .pslverr(pslverr)
    );

    task automatic apb_write(input [7:0] addr, input [31:0] data, input bit expect_err);
        begin
            @(negedge pclk); psel=1; penable=0; pwrite=1; paddr=addr; pwdata=data;
            @(posedge pclk); #1;
            @(negedge pclk); penable=1;
            #1;
            if (pready !== 1'b1 || pslverr !== expect_err)
                $fatal(1,"DAY12 write response addr=%h err=%b expected=%b",addr,pslverr,expect_err);
            @(posedge pclk); #1;
            @(negedge pclk); psel=0; penable=0; pwrite=0; paddr=0; pwdata=0;
        end
    endtask

    task automatic apb_read(input [7:0] addr, output [31:0] data);
        begin
            @(negedge pclk); psel=1; penable=0; pwrite=0; paddr=addr;
            @(posedge pclk); #1;
            @(negedge pclk); penable=1;
            #1;
            if (pready !== 1'b1 || pslverr !== 1'b0)
                $fatal(1,"DAY12 read response addr=%h",addr);
            data=prdata;
            @(posedge pclk); #1;
            @(negedge pclk); psel=0; penable=0; paddr=0;
        end
    endtask

    initial begin
        $dumpfile("build/day12_apb_contract.vcd");
        $dumpvars(0,tb_day12_apb_contract);
        repeat (3) @(negedge pclk);
        presetn=1;
        // Disable UART to allow deterministic FIFO buffering.
        apb_write(8'h0c,32'd0,1'b0);
        apb_write(8'h08,32'd4,1'b0);
        apb_write(8'h00,32'h000000A5,1'b0);
        apb_write(8'h01,32'h00000099,1'b1); // Unaligned, rejected
        apb_write(8'h10,32'h00000099,1'b1); // Unmapped, rejected
        apb_read(8'h0c,value);
        if (value !== 32'd0) $fatal(1,"DAY12 CTRL readback=%h",value);
        apb_read(8'h08,value);
        if (value !== 32'd4) $fatal(1,"DAY12 BAUD readback=%h",value);
        apb_write(8'h0c,32'd1,1'b0); // Enable TX to drain one byte.
        repeat (100) @(posedge pclk);
        apb_read(8'h04,value);
        if (value !== 32'h00000009)
            $fatal(1,"DAY12 not drained, STATUS=%h",value);
        $display("[PASS] Day12 APB protocol checker, checks=%0d",
         u_apb_checker.checks);
        $finish;
    end
    initial begin
        #100000;
        $fatal(1,"DAY12 timeout");
    end
endmodule
