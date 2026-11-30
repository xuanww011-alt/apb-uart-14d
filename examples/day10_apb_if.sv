// Read and discuss only on Day 10. Do not pass this file to Icarus targets.
// An interface groups APB signals; modport names specify driving direction.
interface day10_apb_if (input logic pclk);
    logic presetn;
    logic psel;
    logic penable;
    logic pwrite;
    logic [7:0] paddr;
    logic [31:0] pwdata;
    logic [31:0] prdata;
    logic pready;
    logic pslverr;

    modport master (
        input pclk, presetn, prdata, pready, pslverr,
        output psel, penable, pwrite, paddr, pwdata
    );
    modport slave (
        input pclk, presetn, psel, penable, pwrite, paddr, pwdata,
        output prdata, pready, pslverr
    );
endinterface
