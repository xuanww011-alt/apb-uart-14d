// Day 3/6 TODO: 实现满足 docs/02_fifo_spec.md 的同步 FIFO。
// 注意：以下默认赋值只是为了接口骨架可被解析；功能测试应失败。
`timescale 1ns/1ps
`default_nettype none
module sync_fifo #(
    parameter integer DATA_WIDTH = 8,
    parameter integer DEPTH = 8
)(
    input  wire                             clk,
    input  wire                             rst_n,
    input  wire                             wr_en,
    input  wire [DATA_WIDTH-1:0]            wr_data,
    output logic                             full,
    input  wire                             rd_en,
    output logic [DATA_WIDTH-1:0]            rd_data,
    output logic                             empty,
    output logic [$clog2(DEPTH+1)-1:0]       level
);
    // TODO: wr_ptr, rd_ptr, count, mem; 参照 spec 定义 wr_fire/rd_fire。
    // TODO: FWFT：非空时 rd_data 显示队首，空时输出 0。
    // TODO: 支持满时同时读写；空时同周期写+读，只接受写入。

    logic[$clog2(DEPTH)-1:0] wr_ptr;    //写指针
    logic[$clog2(DEPTH)-1:0] rd_ptr;    //读指针
    logic PTR_W=$clog2(DATA_WIDTH);     //指针宽度；一次跳几位
    logic wr_fire;
    logic rd_fire;
    logic[DATA_WIDTH-1:0] mem[DEPTH];

    always_comb begin
        empty   = (level == '0);
        full    = (level == DEPTH[$clog2(DEPTH+1)-1:0]);
        rd_fire = rd_en && !empty;
        wr_fire = wr_en && (!full || rd_fire);
        rd_data=(empty)? 0:mem[rd_ptr];
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            level<=0;
            wr_ptr<=0;
            rd_ptr<=0;
        end
        else begin
            case({rd_fire,wr_fire})
            2'b10: begin
                rd_ptr<=(rd_ptr==DEPTH-1)? 0:rd_ptr+1;
                level<=level-1;
            end
            2'b01:begin
                mem[wr_ptr]<=wr_data;
                wr_ptr<=(wr_ptr==DEPTH-1)? 0:wr_ptr+1;
                level<=level+1;
            end
            2'b11:begin
                rd_ptr<=(rd_ptr==DEPTH-1)? 0:rd_ptr+1;
                mem[wr_ptr]<=wr_data;
                wr_ptr<=(wr_ptr==DEPTH-1)? 0:wr_ptr+1;
            end

            endcase
        end

    end


    
endmodule
`default_nettype wire
