// usb_host_wb on an empty port: the 15k pull-downs of the board on both D+ and D-, nothing
// attached, see test_usb_unplug.py.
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
    input  wire        usb_rst_i
);
    wire dp, dn;
    pulldown (dp);
    pulldown (dn);

    usb_host_wb #(.USB_CLK_MHZ(48)) dut (
        .wb_clk_i(wb_clk_i), .wb_rst_i(wb_rst_i), .wb_cyc_i(wb_cyc_i), .wb_stb_i(wb_stb_i),
        .wb_we_i(wb_we_i), .wb_adr_i(wb_adr_i), .wb_dat_i(wb_dat_i), .wb_stall_o(wb_stall_o),
        .wb_ack_o(wb_ack_o), .wb_dat_o(wb_dat_o), .irq_o(irq_o),
        .usb_clk_i(usb_clk_i), .usb_rst_i(usb_rst_i), .usb_dp_io(dp), .usb_dn_io(dn)
    );
endmodule
