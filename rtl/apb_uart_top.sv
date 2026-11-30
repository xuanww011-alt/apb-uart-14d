// Day 8/9 TODO: APB -> TX FIFO -> UART TX 最小可交付顶层。
`timescale 1ns/1ps
`default_nettype none
module apb_uart_top #(
    parameter integer FIFO_DEPTH = 8
)(
    input  wire        pclk,
    input  wire        presetn,
    input  wire        psel,
    input  wire        penable,
    input  wire        pwrite,
    input  wire [7:0]  paddr,
    input  wire [31:0] pwdata,
    output wire [31:0] prdata,
    output wire        pready,
    output wire        pslverr,
    output wire        uart_txd
);
    // TODO: 实例化 apb_regs、sync_fifo、uart_tx，使用端口名连接。
    // v1 没有 uart_rxd 输入；UART RX 属于第二阶段扩展。
    // FIFO 是 FWFT：队首 rd_data 在读之前有效，可在同一时钟边沿被 UART TX 锁存。
    // pop 条件建议：tx_enable && !tx_busy && !tx_fifo_empty。
    // u_apb_regs ro fifo
    wire tx_fifo_full;
    wire tx_fifo_empty;
    wire tx_push;
    wire tx_busy;
    wire tx_enable;
    wire[7:0] tx_data;
    wire[15:0] baud_div;

    // fifo 2 uart_tx;
    wire fifo_rd_en;
    wire[7:0] fifo_pop_data;
    wire[$clog2(FIFO_DEPTH+1)-1:0] fifo_level;
    wire uart_tx_done;

    assign fifo_rd_en=tx_enable&& !tx_busy && !tx_fifo_empty;
    apb_regs u_apb_regs ( .pclk(pclk), .presetn(presetn), .psel(psel),  .penable(penable),
    .pwrite(pwrite), .paddr(paddr), .pwdata(pwdata), 
    .prdata(prdata), .pready(pready), .pslverr(pslverr),
    .tx_push(tx_push),  .tx_data(tx_data),
    .tx_fifo_full(tx_fifo_full),  .tx_fifo_empty(tx_fifo_empty), .tx_busy(tx_busy),
    .baud_div(baud_div),  .tx_enable(tx_enable)
);
sync_fifo #( .DATA_WIDTH(8), .DEPTH(FIFO_DEPTH)) 
u_sync_fifo (
    .clk(pclk),
    .rst_n(presetn),
    .wr_en(tx_push),
    .wr_data(tx_data),
    .full(tx_fifo_full),
    .rd_en(fifo_rd_en),
    .rd_data(fifo_pop_data),
    .empty(tx_fifo_empty),
    .level(fifo_level)
);
uart_tx u_uart_tx (
    .clk(pclk),
    .rst_n(presetn),
    .start(fifo_rd_en),
    .data_in(fifo_pop_data),
    .baud_div(baud_div),
    .txd(uart_txd),
    .busy(tx_busy),
    .done(uart_tx_done)
);

endmodule
`default_nettype wire
