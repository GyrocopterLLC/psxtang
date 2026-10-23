//Copyright (C)2014-2026 Gowin Semiconductor Corporation.
//All rights reserved.
//File Title: IP file
//Tool Version: V1.9.12.02 (64-bit)
//IP Version: 1.0
//Part Number: GW5AST-LV138PG484AC1/I0
//Device: GW5AST-138
//Device Version: C
//Created Time: Thu Jun 25 21:39:26 2026

module Gowin_ADC_ULC (adcrdy, adcvalue, drstn, adcreqi, fscal_value, offset_value);

output adcrdy;
output [13:0] adcvalue;
input drstn;
input adcreqi;
input [9:0] fscal_value;
input [11:0] offset_value;

wire gw_vcc;
wire gw_gnd;

assign gw_vcc = 1'b1;
assign gw_gnd = 1'b0;

ADCULC adculc_inst (
    .ADCRDY(adcrdy),
    .ADCVALUE(adcvalue),
    .ADCINBK6A(gw_gnd),
    .ADCINBK6B(gw_gnd),
    .ADCINBK7A(gw_gnd),
    .ADCINBK7B(gw_gnd),
    .VSENCTL({gw_gnd,gw_gnd,gw_gnd}),
    .ADCEN(gw_vcc),
    .CLK(gw_gnd),
    .DRSTN(drstn),
    .ADCREQI(adcreqi),
    .FSCAL_VALUE(fscal_value),
    .OFFSET_VALUE(offset_value)
);

defparam adculc_inst.CLK_SEL = 1'b0;
defparam adculc_inst.DIV_CTL = 2'd0;
defparam adculc_inst.DYN_BKEN = "FALSE";
defparam adculc_inst.BUF_VCC_EN = 1'b0;
defparam adculc_inst.BUF_VCCM_EN = 1'b0;
defparam adculc_inst.BUF_MIPI_M0_EN = 3'b000;
defparam adculc_inst.BUF_MIPI_M1_EN = 3'b000;
defparam adculc_inst.BUF_SERDES_Q0_EN = 3'b000;
defparam adculc_inst.BUF_BK6_EN = 6'b000000;
defparam adculc_inst.BUF_BK7_EN = 6'b000000;
defparam adculc_inst.PIOCLK_SEL = 1'b0;
defparam adculc_inst.VSEN_CTL = 3'b000;
defparam adculc_inst.VSEN_CTL_SEL = 1'b0;
defparam adculc_inst.ADC_MODE = 1'b0;
defparam adculc_inst.SAMPLE_CNT_SEL = 3'd1;
defparam adculc_inst.RATE_CHANGE_CTRL = 3'd2;

endmodule //Gowin_ADC_ULC
