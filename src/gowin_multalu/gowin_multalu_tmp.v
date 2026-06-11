//Copyright (C)2014-2026 Gowin Semiconductor Corporation.
//All rights reserved.
//File Title: Template file for instantiation
//Tool Version: V1.9.12.02 (64-bit)
//IP Version: 1.1
//Part Number: GW5AST-LV138PG484AC1/I0
//Device: GW5AST-138
//Device Version: C
//Created Time: Mon Jun  1 11:33:29 2026

//Change the instance name and port connections to the signal names
//--------Copy here to design--------

    Gowin_MULTALU your_instance_name(
        .dout(dout), //output [47:0] dout
        .a(a), //input [26:0] a
        .b(b), //input [17:0] b
        .c(c), //input [47:0] c
        .casi(casi), //input [47:0] casi
        .clk(clk), //input clk
        .ce(ce), //input ce
        .reset(reset) //input reset
    );

//--------Copy end-------------------
