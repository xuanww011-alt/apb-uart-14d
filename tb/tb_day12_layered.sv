// Day 10: Icarus-compatible layered verification exercise.
// Structure: APB driver tasks -> expectation queue -> independent UART pin monitor
// -> scoreboard. No DUT internal signals referenced.
`timescale 1ns/1ps
module tb_day12_layered;
    parameter integer DEPTH = 4;
    localparam integer MAX_ITEMS = 128;
    reg pclk=0;
    always #5 pclk = ~pclk;
    reg presetn=0, psel=0, penable=0, pwrite=0;
    reg [7:0] paddr=0;
    reg [31:0] pwdata=0;
    wire [31:0] prdata;
    wire pready, pslverr, uart_txd;

    apb_uart_top #(.FIFO_DEPTH(DEPTH)) dut (
        .pclk(pclk),.presetn(presetn),.psel(psel),.penable(penable),
        .pwrite(pwrite),.paddr(paddr),.pwdata(pwdata),
        .prdata(prdata),.pready(pready),.pslverr(pslverr),.uart_txd(uart_txd)
    );

    reg [7:0] expected [0:MAX_ITEMS-1];
    integer accepted=0, observed=0;
    integer baud_for_test=4;
    reg monitor_enable=0;
    reg [31:0] seed=32'h12345678;
    integer i,j,base;
    reg [31:0] status;
    localparam[7:0] TXDATA=8'h00,STATUS=8'h04,BAUD_DIV=8'h08,CTRL=8'h0c;
    integer before_illegal;
    integer prev_observed;

    function automatic [31:0] lcg_next(input [31:0] s);
        begin
            lcg_next = s * 32'd1664525 + 32'd1013904223;
        end
    endfunction

    // Reference model: record only the bytes the APB slave accepted.
    task automatic send_byte(input [7:0] data);
        begin
            apb_write(8'h00,{24'd0,data},1'b0);
        end
    endtask

    // APB Driver: each task controls one completed write transaction.
    task automatic apb_write(input [7:0] addr, input [31:0] value, input bit expect_err);
        begin
            @(negedge pclk);
            psel=1; penable=0; pwrite=1; paddr=addr; pwdata=value;
            @(posedge pclk); #1;
            @(negedge pclk); penable=1;
            #1;
            if (pready !== 1'b1 || pslverr !== expect_err)
                $fatal(1,"Day12 APB response addr=%h pready=%b err=%b expected_err=%b",
                    addr,pready,pslverr,expect_err);
            @(posedge pclk); #1;
            @(negedge pclk);
            psel=0; penable=0; pwrite=0; paddr=0; pwdata=0;
        end
    endtask

    task automatic apb_read(input [7:0] addr, output [31:0] value);
        begin
            @(negedge pclk);
            psel=1; penable=0; pwrite=0; paddr=addr;
            @(posedge pclk); #1;
            @(negedge pclk); penable=1;
            #1;
            if (pready !== 1'b1 || pslverr !== 1'b0)
                $fatal(1,"Day12 APB READ addr=%h failed",addr);
            value=prdata;
            @(posedge pclk); #1;
            @(negedge pclk);
            psel=0; penable=0; paddr=0;
        end
    endtask

    always @(posedge pclk) begin
        if(psel && penable && pwrite && paddr==TXDATA && !pslverr && pready && presetn) begin
            if (accepted >= MAX_ITEMS) $fatal(1,"Day12 scoreboard expected queue full");
            expected[accepted]=pwdata[7:0];
            accepted=accepted+1;
        end 
    end

    // Independent UART Monitor: decode the actual pin into one byte, not DUT internals.
    integer symbol_idx,tick;
    reg [7:0] captured;
    reg pin_sample;
    event uart_parse;
    always @(negedge uart_txd) begin
        if (monitor_enable && presetn) begin
                      
            for (symbol_idx=0;symbol_idx<10;symbol_idx=symbol_idx+1) begin
                for (tick=0;tick<baud_for_test;tick=tick+1) begin
                    if (!(symbol_idx==0 && tick==0)) begin
                        @(posedge pclk); #1;
                    end
                    if (tick == (baud_for_test/2)) begin
                        pin_sample = uart_txd;
                        if (symbol_idx==0 && pin_sample !== 1'b0)
                            $fatal(1,"Day12 start bit invalid");
                        if (symbol_idx>=1 && symbol_idx<=8)
                            captured[symbol_idx-1] = pin_sample;
                        if (symbol_idx==9 && pin_sample !== 1'b1)
                            $fatal(1,"Day12 stop bit invalid");
                    end
                end
            end
            ->uart_parse;
            // if (captured !== expected[observed])
            //     $fatal(1,"Day12 scoreboard mismatch frame=%0d actual=%h expected=%h",
            //         observed,captured,expected[observed]);
            // observed=observed+1;
            // $display("[MONITOR] depth=%0d frame=%0d data=%02h",DEPTH,observed,captured);
        end
    end

    always @(uart_parse) begin
        if (observed >= accepted)
                $fatal(1,"Day12 unexpected UART frame: observed=%0d accepted=%0d",observed,accepted);
            #1;
        if(captured !==expected[observed]) $fatal(1,"Day12 scoreboard mismatch frame=%0d actual=%h expected=%h",
                    observed,captured,expected[observed]);
        observed=observed+1;
        $display("[Scoreboard] depth=%0d frame=%0d data=%02h",DEPTH,observed,captured);
    end

    task automatic wait_drained;
        integer limit;
        reg [31:0] st;
        begin
            limit=0;
            while (observed < accepted) begin
                @(negedge pclk);
                limit=limit+1;
                if (limit>30000) $fatal(1,"Day12 timeout, accepted=%0d observed=%0d",accepted,observed);
            end
            repeat(5) @(negedge pclk);
            apb_read(8'h04,st);
            if(st !== 32'h00000009)
                $fatal(1,"Day12 drain status expected 9 got %h",st);
        end
    endtask

    initial begin
        $dumpfile("build/day12_layered.vcd");
        $dumpvars(0,tb_day12_layered);
        repeat(3) @(negedge pclk);
        presetn=1;
        monitor_enable=1;
        apb_write(8'h0C,32'd0,1'b0);   // Stop starting new frames
        apb_write(8'h08,32'd4,1'b0);   // Fast simulation
        // First: fill, reject overflow, enable, drain.
        for(i=0;i<DEPTH;i=i+1) send_byte(8'h40+i);
        apb_write(8'h00,32'h000000EE,1'b1); // FIFO full, must reject
        apb_write(8'h0C,32'd1,1'b0);
        wait_drained();
        // Next: three batches of deterministic pseudo-random bytes.
        for(base=0;base<3;base=base+1) begin
            apb_write(8'h0C,32'd0,1'b0);
            for(j=0;j<DEPTH;j=j+1) begin
                seed=lcg_next(seed);
                send_byte(seed[23:16]);
            end
            apb_write(8'h0C,32'd1,1'b0);
            wait_drained();
        end
        if(observed != accepted) $fatal(1,"Day12 frame count mismatch");

        //Case3
        apb_write(8'h0c,32'd0,1'b0);
        send_byte(8'h5a);
        send_byte(8'h5a);
        apb_write(8'h0c,32'd1,1'b0);
        wait_drained();
        if(observed != accepted) $fatal(1,"Day12 frame count mismatch");


        before_illegal = accepted; //
        apb_write(8'h10,32'd0,1'b1);
        if (accepted !== before_illegal) $fatal(1, "Illegal APB write entered expected queue");
        repeat (10 * baud_for_test + 5) @(negedge pclk);
        apb_read(8'h04,status);
        if (status !== 32'h00000009)
        $fatal(1, "Illegal APB write changed system status");
        if(observed != accepted) $fatal(1,"Day12 frame count mismatch");
        
        //Case4 8'hFF 测试
        apb_write(TXDATA,{24'd0,8'hff},1'b0);
        wait_drained();

        // case5 UART 正在发送时关闭 TX_ENABLE
        prev_observed=observed;
        apb_write(CTRL,32'd1,1'b0);
        apb_write(TXDATA,{24'd0,8'h41},1'b0);
        apb_write(TXDATA,{24'd0,8'h25},1'b0);
        apb_write(TXDATA,{24'd0,8'h67},1'b0);
        repeat(2*baud_for_test+5) @(negedge pclk);
        apb_write(CTRL,32'd0,1'b0);
        repeat(2) @(negedge pclk);
        apb_read(STATUS,status);
        if (status !== 32'd4) $fatal(1,"UART 正在发送时关闭TX_ENABLE 测试失败");
        //阻止下一帧的启动
        repeat(10*baud_for_test) @(negedge pclk);
        apb_read(STATUS,status);
        // Check 1: UART idle, disabled, FIFO still non-empty
        if (status !== 32'd0)
        $fatal(1,"Day12 disabled TX status incorrect: %h",status);

        // Check 2: only the first frame has finished
        if (observed !== prev_observed + 1)
        $fatal(1,"Day12 TX pause failed: observed=%0d expected=%0d", observed,prev_observed+1);

        // Check 3: all three writes were accepted
        if (accepted !== prev_observed + 3)
            $fatal(1,"Day12 accepted count incorrect");
        //恢复 TX_ENABLE 后继续发送
        apb_write(CTRL,32'd1,1'b0);
        wait_drained();
        if(observed != accepted) $fatal(1,"Day12 frame count mismatch");

        $display("[PASS] Day12 layered TB depth=%0d frames=%0d",DEPTH,observed);
        $finish;
    end
    initial begin
        #500000;
        $fatal(1,"Day12 global timeout");
    end
endmodule
