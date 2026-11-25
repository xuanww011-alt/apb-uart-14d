// Day 7 TODO: UART 发送模块，8N1、低位先发、配置波特率分频。
`timescale 1ns/1ps
`default_nettype none
module uart_tx (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,         // !busy 时采样高电平：启动发送
    input  wire [7:0]  data_in,
    input  wire [15:0] baud_div,      // 每个串行 bit 占多少个 clk 周期（>=1）
    output wire        txd,           // 空闲/复位时为高电平
    output wire        busy,
    output wire        done           // 发送完一帧后 1 clk 脉冲
);
    // TODO: IDLE -> START -> DATA -> STOP -> IDLE
    localparam[2:0] IDLE=3'd0,START=3'd1, DATA=3'd2, STOP=3'd3,DONE=3'd4;
    reg[2:0] state,next_state;
    reg[15:0] baud_cnt,baud_reg;
    reg[2:0] bit_idx;
    reg[7:0] data_reg;


    always_comb begin
        next_state=state;
        case(state)
        IDLE: next_state=(start)? START:IDLE;
        START:next_state=(baud_cnt==baud_reg-1)? DATA:START;
        DATA:next_state=(bit_idx==7 && baud_cnt==baud_reg-1)? STOP:DATA;
        STOP:next_state=(baud_cnt==baud_reg-1)?DONE:STOP;
        DONE:next_state=(start)? START:IDLE;
        default:next_state=IDLE;
        endcase
    end

    always_ff @(posedge clk, negedge rst_n) begin
        if(!rst_n) begin 
            state<=IDLE;
            baud_cnt <= 16'd0;
            baud_reg <= 16'd1;
            bit_idx  <= 3'd0;
            data_reg <= 8'd0;
        end
        else begin
            state<=next_state;
            if(!busy && start) begin
                baud_reg<=baud_div;
                data_reg<=data_in;
            end
            case(state)
            IDLE:begin
                baud_cnt<=0; 
            end
            START:begin
                if(baud_cnt==baud_reg-1) begin
                    baud_cnt<=0;
                    bit_idx<=0;
                end
                else baud_cnt<=baud_cnt+1;
            end
            DATA:begin
                if(baud_cnt==baud_reg-1) begin
                    baud_cnt<=0;
                    bit_idx<=(bit_idx==7)? 0:bit_idx+1;
                end
                else baud_cnt<=baud_cnt+1;
            end
            STOP:begin
                baud_cnt<=(baud_cnt==baud_reg-1)? 0:baud_cnt+1;
            end
            endcase
        end
    end

    assign txd=(state==DATA)? data_reg[bit_idx]:(state==START)? 0:1;
    assign busy=(state==IDLE || state==DONE)? 0:1;
    assign done=(state==DONE);

    
endmodule
`default_nettype wire
