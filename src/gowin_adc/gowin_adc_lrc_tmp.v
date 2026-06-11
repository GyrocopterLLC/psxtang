//Copyright (C)2014-2026 Gowin Semiconductor Corporation.
//All rights reserved.
//File Title: Template file for instantiation
//Tool Version: V1.9.12.02 (64-bit)
//IP Version: 1.0
//Part Number: GW5AST-LV138PG484AC1/I0
//Device: GW5AST-138
//Device Version: C
//Created Time: Sun Jun  7 23:52:45 2026

//Change the instance name and port connections to the signal names
//--------Copy here to design--------

    Gowin_ADC_LRC your_instance_name(
        .adcrdy(adcrdy), //output adcrdy
        .adcvalue(adcvalue), //output [13:0] adcvalue
        .drstn(drstn), //input drstn
        .adcreqi(adcreqi), //input adcreqi
        .fscal_value(fscal_value), //input [9:0] fscal_value
        .offset_value(offset_value) //input [11:0] offset_value
    );

//--------Copy end-------------------
