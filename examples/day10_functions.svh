// Day 10 practice: edit this file only. Included by tb/tb_day10_functions.sv.
// Function: returns one 32-bit pseudo-random generator state. No delays allowed.
function automatic [31:0] day10_lcg_next(input [31:0] state);
    begin
        // TODO 1: next = state*1664525 + 1013904223 (modulo 2^32).
        day10_lcg_next = state * 32'd1664525 + 32'd1013904223;
        return day10_lcg_next[31:0];
    end
endfunction

// STATUS map: bit0 EMPTY, bit1 FULL, bit2 BUSY, bit3 ENABLE; others 0.
function automatic [31:0] day10_pack_status(
    input bit empty, input bit full, input bit busy, input bit enable
);
    begin
        // TODO 2: return exactly {28'b0,enable,busy,full,empty}.
        return {28'b0,enable,busy,full,empty};
    end
endfunction
