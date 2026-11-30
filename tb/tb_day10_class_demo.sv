// Optional SystemVerilog OOP example. Requires a simulator with class and
// constrained-randomization support (not part of mandatory Icarus tests).
`timescale 1ns/1ps
module tb_day10_class_demo;
    class uart_item;
        rand bit [7:0] data;
        rand int unsigned divider;
        constraint valid_div { divider inside {[3:9]}; }
        function void print_item();
            $display("[ITEM] data=%02h divider=%0d",data,divider);
        endfunction
    endclass
    uart_item item;
    integer n;
    initial begin
        item = new();
        for (n=0;n<5;n=n+1) begin
            if (!item.randomize()) $fatal(1,"uart_item randomize failed");
            if (item.divider<3 || item.divider>9)
                $fatal(1,"Constraint violated");
            item.print_item();
        end
        $display("[PASS] Day 10 class/constraint demonstration");
        $finish;
    end
endmodule
