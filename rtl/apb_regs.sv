// Day 8 TODO: APB3 风格寄存器块（PREADY/PSLVERR）。
// 地址/错误响应规则见 docs/03_apb_register_map.md。
`timescale 1ns/1ps
`default_nettype none
module apb_regs (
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
    output wire        tx_push,       // APB TXDATA 写成功时仅高 1clk
    output wire [7:0]  tx_data,
    input  wire        tx_fifo_full,
    input  wire        tx_fifo_empty,
    input  wire        tx_busy,
    output wire [15:0] baud_div,
    output wire        tx_enable
);
localparam[7:0] TXDATA=8'h00,STATUS=8'h04,BAUD_DIV=8'h08,CTRL=8'h0c;
reg[15:0] reg_baund;
reg       reg_ctrl;
reg[31:0] reg_PRdata;
reg       error;
wire apb_accsee;
wire wire_write;
wire wire_read;

assign pready=1;
// assign pready=(!tx_fifo_full && !tx_busy)? 1:0;
assign apb_accsee=pready&& psel && penable;
assign wire_read=apb_accsee && !pwrite && !pslverr;
assign wire_write =apb_accsee && pwrite && !pslverr;



always_ff @(posedge pclk,negedge presetn) begin
    if(!presetn) begin
        reg_ctrl<=1'b1;
        reg_baund<=16'd434;
    end
    else begin
        case(paddr)
        BAUD_DIV:begin
            if(wire_write) reg_baund<=pwdata[15:0];
        end
        CTRL:begin
            if(wire_write) reg_ctrl<=pwdata[0];
        end
        endcase
    end
end

always_comb begin
    reg_PRdata = 32'd0;
    error      = 1'b0;
    case(paddr)
    STATUS:begin
        if(!pwrite)  begin
            reg_PRdata={28'd0,reg_ctrl,tx_busy,tx_fifo_full,tx_fifo_empty};
        end
        else begin
            error=1;
        end
    end
    TXDATA:begin
        if(!pwrite)  error=1;
        else begin
            if( tx_fifo_full) error=1;
        end
    end
    BAUD_DIV:begin
        if(!pwrite) begin
            reg_PRdata={16'd0,reg_baund};
        end
        else begin
            if(pwdata[15:0]==16'd0) error=1;
        end
    end
    CTRL:begin
        if(!pwrite)  reg_PRdata={31'd0,reg_ctrl};
    end
    default: begin
        error = 1'b1;
    end
    endcase
end

assign baud_div=reg_baund;
assign tx_enable=reg_ctrl;
assign tx_data=(paddr==TXDATA && wire_write)? pwdata[7:0]:8'd0;
assign tx_push=(paddr==TXDATA && wire_write)? 1:0;
assign pslverr=apb_accsee && error;
assign prdata=reg_PRdata;
endmodule
`default_nettype wire
