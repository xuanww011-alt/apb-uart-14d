`timescale 1ns/1ps
module tb_day10_functions;
    `include "examples/day10_functions.svh"
    reg [31:0] a;
    initial begin
        a = day10_lcg_next(32'd0);
        if (a !== 32'h3c6ef35f) $fatal(1, "LCG seed0: got=%h", a);
        a = day10_lcg_next(32'd1);
        if (a !== 32'h3c88596c) $fatal(1, "LCG seed1: got=%h", a);
        a = day10_lcg_next(32'd7);
        if (a !== 32'h3d20bdba) $fatal(1, "LCG seed7: got=%h", a);
        if (day10_pack_status(1'b1,1'b0,1'b1,1'b1) !== 32'h0000000d)
            $fatal(1,"STATUS empty,busy,enable expected 0xD");
        if (day10_pack_status(1'b0,1'b1,1'b0,1'b0) !== 32'h00000002)
            $fatal(1,"STATUS full only expected 0x2");
        if (day10_pack_status(1'b0,1'b0,1'b0,1'b0) !== 32'd0)
            $fatal(1,"STATUS zero expected 0");
        $display("[PASS] Day 10 functions: LCG and STATUS packing");
        $finish;
    end
endmodule
