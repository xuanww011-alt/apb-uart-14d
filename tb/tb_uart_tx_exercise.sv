`timescale 1ns/1ps
module tb_uart_tx_exercise;
    // =============================
    // 1. 信号声明
    // =============================
    reg        clk=0;
    reg        rst_n;
    reg        start;         // !busy 时采样高电平：启动发送
    reg [7:0]  data_in;
    reg [15:0] baud_div;      // 每个串行 bit 占多少个 clk 周期（>=1）

    wire        txd;           // 空闲/复位时为高电平
    wire        busy;
    wire        done;           // 发送完一帧后 1 clk 脉冲

    
    uart_tx dut( .clk(clk),  .rst_n(rst_n), .start(start),
        .data_in(data_in), .baud_div(baud_div),
        .txd(txd), .busy(busy), .done(done)  );


    task automatic send_and_check(input reg[7:0] data_task,input logic [15:0] data_div); 
        reg[9:0] expected;
        integer i,j;
       expected={1'b1,data_task,1'b0};
       

       @(negedge clk);
       start=1;
       data_in=data_task;
       baud_div=data_div;

       @(posedge clk);#1 
       start=0;

        for(i=0;i<10;i++) begin
            for(j=0;j<data_div;j++) begin
            
                if(txd !==expected[i]) $fatal(1, "send process failed-txd");
                if(busy !==1 || done !==0) $fatal(1, "send process failed-budy/done");
                @(posedge clk); #1;
            end
        end
        if(txd !==1 || busy !==0 || done !==1) $fatal(1, "completed failed");
        @(posedge clk); #1;

        if(txd !==1 || busy !==0 || done !==0) $fatal(1, "done last too long");
        $display("[PASS] UART TX %h, DIV=%h",data_task,data_div);
    endtask
    
    always #10 clk=~clk;

    initial begin
        $dumpfile("build/tb_tb_uart_tx_exercise.vcd");
        $dumpvars(0,tb_uart_tx_exercise);

       rst_n=0;
       start=0;
       data_in=0;
       baud_div=0;

       repeat(2) @(posedge clk);
       @(negedge clk);
       rst_n=1;
       @(posedge clk); #1;
       if(txd !==1 || busy !==0 || done !==0) $fatal(1, "reset failed");

        send_and_check(8'h53, 16'd3);
        send_and_check(8'hC6, 16'd5);

    $display("[PASS] All tests");
    $finish;
    end

    initial begin
        #100000;
        $fatal(1, "Simulation timeout");
    end

endmodule