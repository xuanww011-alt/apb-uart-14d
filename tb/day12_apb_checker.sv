// Day 12 procedural protocol checker. Compatible with Icarus Verilog.
// Checks the APB master transaction sequence and selected slave responses.
// These immediate checks are NOT an implementation of full concurrent SVA.
`timescale 1ns/1ps
module day12_apb_checker (
    input wire pclk, presetn, psel, penable, pwrite,
    input wire [7:0] paddr,
    input wire [31:0] pwdata, prdata,
    input wire pready, pslverr
);
    reg prev_setup = 0;
    reg prev_access = 0;
    reg [7:0] prev_addr = 0;
    reg prev_write = 0;
    reg [31:0] prev_data = 0;
    integer checks = 0;

    always @(posedge pclk) begin
        if (!presetn) begin
            prev_setup <= 0;
            prev_access <= 0;
            prev_addr <= 0;
            prev_write <= 0;
            prev_data <= 0;
            checks <= 0;
        end else begin
            // SETUP must be followed by an ACCESS cycle with stable controls.
            if (prev_setup) begin
                if (psel !== 1'b1 || penable !== 1'b1)
                    $fatal(1, "DAY12: SETUP was not followed by ACCESS");
                if ({paddr,pwrite,pwdata} !== {prev_addr,prev_write,prev_data})
                    $fatal(1, "DAY12: controls changed between SETUP and ACCESS");
                checks <= checks + 1;
            end
            // A completed ACCESS cannot be repeated without a new SETUP.
            if (prev_access && psel && penable)
                $fatal(1, "DAY12: duplicate ACCESS without SETUP");

            if (psel && penable) begin
                // Project's APB slave is always ready (no wait states).
                if (pready !== 1'b1)
                    $fatal(1, "DAY12: zero-wait PREADY contract violated");
                // Project-specific invalid alignment rule.
                if (paddr[1:0] !== 2'b00 && pslverr !== 1'b1)
                    $fatal(1, "DAY12: unaligned APB transfer did not signal error");
                // Successful reads must return known data.
                if (!pwrite && pslverr === 1'b0 && (^prdata === 1'bx))
                    $fatal(1, "DAY12: successful APB read contains X or Z");
            end
            prev_setup <= (psel && !penable);
            prev_access <= (psel && penable && pready);
            prev_addr <= paddr;
            prev_write <= pwrite;
            prev_data <= pwdata;
        end
    end
endmodule
