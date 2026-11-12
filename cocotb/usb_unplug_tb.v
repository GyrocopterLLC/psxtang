// usb_host_wb on a port with the board's 15k pull-downs on D+ and D-, and a device that can be
// plugged in (1.5k pull-up on D+ for full speed, on D- for low speed) or drive SE0 itself (an
// EOP), see test_usb_unplug.py. Strengths: our drivers strong, device pull-up pull, board
// pull-down weak. Inputs left undriven count as 0.
`timescale 1ns/1ps
module usb_unplug_tb (
    input  wire        wb_clk_i,
    input  wire        wb_rst_i,
    input  wire        wb_cyc_i,
    input  wire        wb_stb_i,
    input  wire        wb_we_i,
    input  wire [4:0]  wb_adr_i,
    input  wire [31:0] wb_dat_i,
    output wire        wb_stall_o,
    output wire        wb_ack_o,
    output wire [31:0] wb_dat_o,
    output wire        irq_o,
    input  wire        usb_clk_i,
    input  wire        usb_rst_i,
    input  wire        dev_fs,          // full speed device attached
    input  wire        dev_ls,          // low speed device attached
    input  wire        dev_se0          // the device drives SE0
);
    wire dp, dn;
    wire fs  = (dev_fs === 1'b1);
    wire ls  = (dev_ls === 1'b1);
    wire se0 = (dev_se0 === 1'b1);

    assign (highz1, weak0) dp = 1'b0;
    assign (highz1, weak0) dn = 1'b0;
    assign (pull1, highz0) dp = fs;
    assign (pull1, highz0) dn = ls;
    assign (highz1, strong0) dp = se0 ? 1'b0 : 1'b1;
    assign (highz1, strong0) dn = se0 ? 1'b0 : 1'b1;

    usb_host_wb #(.USB_CLK_MHZ(48)) dut (
        .wb_clk_i(wb_clk_i), .wb_rst_i(wb_rst_i), .wb_cyc_i(wb_cyc_i), .wb_stb_i(wb_stb_i),
        .wb_we_i(wb_we_i), .wb_adr_i(wb_adr_i), .wb_dat_i(wb_dat_i), .wb_stall_o(wb_stall_o),
        .wb_ack_o(wb_ack_o), .wb_dat_o(wb_dat_o), .irq_o(irq_o),
        .usb_clk_i(usb_clk_i), .usb_rst_i(usb_rst_i), .usb_dp_io(dp), .usb_dn_io(dn)
    );
endmodule
