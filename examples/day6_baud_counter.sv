`timescale 1ns/1ps
`default_nettype none

// Day 6 exercise: implement a reusable bit-period counter.
// Valid configuration: baud_div >= 1; change it while en == 0.
module day6_baud_counter (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        en,
    input  wire [15:0] baud_div,
    output logic [15:0] count,
    output logic        tick
);
    // TODO 1: asynchronous active-low reset -> count = 0.
    // TODO 2: en == 0 -> count = 0 on the next rising edge.
    // TODO 3: en == 1 -> count cycles through 0 .. baud_div-1.
    // TODO 4: tick is combinational, high iff rst_n && en
    //         && count is at the terminal value. DIV=1 is legal.
    //         Consecutive ticks may remain high for DIV=1.
    // The placeholders intentionally fail functional tests.
    // Remove BOTH placeholder assignments before implementing.

    reg[15:0] cnt=0;
    
    always_ff @(posedge clk,negedge rst_n) begin
        if(!rst_n) cnt<=0;
        else begin
            if(en==1) begin
                if(cnt==baud_div-1) begin
                    cnt<=0;
                end
                else begin cnt<=cnt+1; end
            end
            else begin
                 cnt<=0;
            end
        end
    end

    assign count=cnt;
    assign tick=(cnt==baud_div-1 && rst_n && en)? 1:0;
    
endmodule

`default_nettype wire
