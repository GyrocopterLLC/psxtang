
/* verilator lint_off UNOPTFLAT */
/* verilator lint_off LATCH */
/* verilator lint_off WIDTH */

module gte_mac123_dsp
(
input logic [31:0] Mul1,
input logic [31:0] Mul2,
input logic [44:0] Add,
input logic Invert_Add,
input logic Invert_Mul,

output logic [44:0] Out
);



logic [26:0] dsp1_mul1; // lower 26 bits
logic [26:0] dsp2_mul1; // upper 6 bits
logic [17:0] dsp_mul2; // resized input 2. note that the largest bit width for input 2 in GTE is 17 bits anyway (literal 65536)
logic [47:0] dsp_addval;

logic [47:0] dsp_lower_out;
logic [47:0] dsp_upper_out;
logic [47:0] dsp_upper_addval; // output of lower dsp shifted and sign extended

logic gw_gnd;
assign gw_gnd = 1'b0;

assign dsp1_mul1 =          {1'b0, Mul1[25:0]};             // no sign extend
assign dsp2_mul1 =          { {21{Mul1[31]}}, Mul1[31:26] }; // yes sign extend
assign dsp_mul2 =           Mul2[17:0]; // just truncate. don't need sign extension, original input should have ones in upper bits when negative anyway
assign dsp_addval =         { {3{Add[44]}}, Add[44:0] };    // yes sign extend
assign dsp_upper_addval =   { {26{dsp_lower_out[47]}}, dsp_lower_out[47:26] }; // sign extend of everything at or above bit 26

assign Out =                { dsp_upper_out[18:0], dsp_lower_out[25:0] }; // bit 25 and below of lower dsp goes directly to output. appended with remaining upper dsp output

MULTALU27X18
#(
    .AREG_CLK           ( "BYPASS"  ),
    .AREG_CE            ( "CE0" ),
    .AREG_RESET         ( "RESET0"  ),
    .BREG_CLK           ( "BYPASS"  ),
    .BREG_CE            ( "CE0" ),
    .BREG_RESET         ( "RESET0"  ),
    .DREG_CLK           ( "BYPASS"  ),
    .DREG_CE            ( "CE0" ),
    .DREG_RESET         ( "RESET0"  ),
    .C_IREG_CLK         ( "BYPASS"  ),
    .C_IREG_CE          ( "CE0" ),
    .C_IREG_RESET       ( "RESET0"  ),
    .PSEL_IREG_CLK      ( "BYPASS"  ),
    .PSEL_IREG_CE       ( "CE0" ),
    .PSEL_IREG_RESET    ( "RESET0"  ),
    .PADDSUB_IREG_CLK   ( "BYPASS"  ),
    .PADDSUB_IREG_CE    ( "CE0" ),
    .PADDSUB_IREG_RESET ( "RESET0"  ),
    .ADDSUB0_IREG_CLK   ( "BYPASS"  ),
    .ADDSUB0_IREG_CE    ( "CE0" ),
    .ADDSUB0_IREG_RESET ( "RESET0"  ),
    .ADDSUB1_IREG_CLK   ( "BYPASS"  ),
    .ADDSUB1_IREG_CE    ( "CE0" ),
    .ADDSUB1_IREG_RESET ( "RESET0"  ),
    .CSEL_IREG_CLK      ( "BYPASS"  ),
    .CSEL_IREG_CE       ( "CE0" ),
    .CSEL_IREG_RESET    ( "RESET0"  ),
    .CASISEL_IREG_CLK   ( "BYPASS"  ),
    .CASISEL_IREG_CE    ( "CE0" ),
    .CASISEL_IREG_RESET ( "RESET0"  ),
    .ACCSEL_IREG_CLK    ( "BYPASS"  ),
    .ACCSEL_IREG_CE     ( "CE0" ),
    .ACCSEL_IREG_RESET  ( "RESET0"  ),
    .PREG_CLK           ( "BYPASS"  ),
    .PREG_CE            ( "CE0" ),
    .PREG_RESET         ( "RESET0"  ),
    .ADDSUB0_PREG_CLK   ( "BYPASS"  ),
    .ADDSUB0_PREG_CE    ( "CE0" ),
    .ADDSUB0_PREG_RESET ( "RESET0"  ),
    .ADDSUB1_PREG_CLK   ( "BYPASS"  ),
    .ADDSUB1_PREG_CE    ( "CE0" ),
    .ADDSUB1_PREG_RESET ( "RESET0"  ),
    .CSEL_PREG_CLK      ( "BYPASS"  ),
    .CSEL_PREG_CE       ( "CE0" ),
    .CSEL_PREG_RESET    ( "RESET0"  ),
    .CASISEL_PREG_CLK   ( "BYPASS"  ),
    .CASISEL_PREG_CE    ( "CE0" ),
    .CASISEL_PREG_RESET ( "RESET0"  ),
    .ACCSEL_PREG_CLK    ( "BYPASS"  ),
    .ACCSEL_PREG_CE     ( "CE0" ),
    .ACCSEL_PREG_RESET  ( "RESET0"  ),
    .C_PREG_CLK         ( "BYPASS"  ),
    .C_PREG_CE          ( "CE0" ),
    .C_PREG_RESET       ( "RESET0"  ),
    .FB_PREG_EN         ( "FALSE"   ),
    .SOA_PREG_EN        ( "FALSE"   ),
    .OREG_CLK           ( "BYPASS"  ),
    .OREG_CE            ( "CE0" ),
    .OREG_RESET         ( "RESET0"  ),
    .MULT_RESET_MODE    ( "SYNC"    ),
    .PRE_LOAD           ( 48'h000000000000  ),
    .DYN_P_SEL          ( "FALSE"   ),
    .P_SEL              ( 1'b0  ),
    .DYN_P_ADDSUB       ( "FALSE"   ),
    .P_ADDSUB           ( 1'b0  ),
    .DYN_A_SEL          ( "FALSE"   ),
    .A_SEL              ( 1'b0  ),
    .DYN_ADD_SUB_0      ( "TRUE"    ),
    .ADD_SUB_0          ( 1'b0  ),
    .DYN_ADD_SUB_1      ( "TRUE"    ),
    .ADD_SUB_1          ( 1'b0  ),
    .DYN_C_SEL          ( "FALSE"   ),
    .C_SEL              ( 1'b1  ),
    .DYN_CASI_SEL       ( "FALSE"   ),
    .CASI_SEL           ( 1'b0  ),
    .DYN_ACC_SEL        ( "FALSE"   ),
    .ACC_SEL            ( 1'b0  ),
    .MULT12X12_EN       ( "FALSE"   )
)
dsp_inst_lower (
    .DOUT(dsp_lower_out),
    .CASO(),
    .SOA(),
    .A(dsp1_mul1),
    .B(dsp_mul2),
    .C(dsp_addval),
    .D({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .SIA({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .CASI({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .ACCSEL(gw_gnd),
    .CASISEL(gw_gnd),
    .ASEL(gw_gnd),
    .PSEL(gw_gnd),
    .CSEL(gw_gnd),
    .ADDSUB({Invert_Add, Invert_Mul}),
    .PADDSUB(gw_gnd),
    .CLK({gw_gnd,gw_gnd}),
    .CE({gw_gnd,gw_gnd}),
    .RESET({gw_gnd,gw_gnd})
);

MULTALU27X18
#(
    .AREG_CLK           ( "BYPASS"  ),
    .AREG_CE            ( "CE0" ),
    .AREG_RESET         ( "RESET0"  ),
    .BREG_CLK           ( "BYPASS"  ),
    .BREG_CE            ( "CE0" ),
    .BREG_RESET         ( "RESET0"  ),
    .DREG_CLK           ( "BYPASS"  ),
    .DREG_CE            ( "CE0" ),
    .DREG_RESET         ( "RESET0"  ),
    .C_IREG_CLK         ( "BYPASS"  ),
    .C_IREG_CE          ( "CE0" ),
    .C_IREG_RESET       ( "RESET0"  ),
    .PSEL_IREG_CLK      ( "BYPASS"  ),
    .PSEL_IREG_CE       ( "CE0" ),
    .PSEL_IREG_RESET    ( "RESET0"  ),
    .PADDSUB_IREG_CLK   ( "BYPASS"  ),
    .PADDSUB_IREG_CE    ( "CE0" ),
    .PADDSUB_IREG_RESET ( "RESET0"  ),
    .ADDSUB0_IREG_CLK   ( "BYPASS"  ),
    .ADDSUB0_IREG_CE    ( "CE0" ),
    .ADDSUB0_IREG_RESET ( "RESET0"  ),
    .ADDSUB1_IREG_CLK   ( "BYPASS"  ),
    .ADDSUB1_IREG_CE    ( "CE0" ),
    .ADDSUB1_IREG_RESET ( "RESET0"  ),
    .CSEL_IREG_CLK      ( "BYPASS"  ),
    .CSEL_IREG_CE       ( "CE0" ),
    .CSEL_IREG_RESET    ( "RESET0"  ),
    .CASISEL_IREG_CLK   ( "BYPASS"  ),
    .CASISEL_IREG_CE    ( "CE0" ),
    .CASISEL_IREG_RESET ( "RESET0"  ),
    .ACCSEL_IREG_CLK    ( "BYPASS"  ),
    .ACCSEL_IREG_CE     ( "CE0" ),
    .ACCSEL_IREG_RESET  ( "RESET0"  ),
    .PREG_CLK           ( "BYPASS"  ),
    .PREG_CE            ( "CE0" ),
    .PREG_RESET         ( "RESET0"  ),
    .ADDSUB0_PREG_CLK   ( "BYPASS"  ),
    .ADDSUB0_PREG_CE    ( "CE0" ),
    .ADDSUB0_PREG_RESET ( "RESET0"  ),
    .ADDSUB1_PREG_CLK   ( "BYPASS"  ),
    .ADDSUB1_PREG_CE    ( "CE0" ),
    .ADDSUB1_PREG_RESET ( "RESET0"  ),
    .CSEL_PREG_CLK      ( "BYPASS"  ),
    .CSEL_PREG_CE       ( "CE0" ),
    .CSEL_PREG_RESET    ( "RESET0"  ),
    .CASISEL_PREG_CLK   ( "BYPASS"  ),
    .CASISEL_PREG_CE    ( "CE0" ),
    .CASISEL_PREG_RESET ( "RESET0"  ),
    .ACCSEL_PREG_CLK    ( "BYPASS"  ),
    .ACCSEL_PREG_CE     ( "CE0" ),
    .ACCSEL_PREG_RESET  ( "RESET0"  ),
    .C_PREG_CLK         ( "BYPASS"  ),
    .C_PREG_CE          ( "CE0" ),
    .C_PREG_RESET       ( "RESET0"  ),
    .FB_PREG_EN         ( "FALSE"   ),
    .SOA_PREG_EN        ( "FALSE"   ),
    .OREG_CLK           ( "BYPASS"  ),
    .OREG_CE            ( "CE0" ),
    .OREG_RESET         ( "RESET0"  ),
    .MULT_RESET_MODE    ( "SYNC"    ),
    .PRE_LOAD           ( 48'h000000000000  ),
    .DYN_P_SEL          ( "FALSE"   ),
    .P_SEL              ( 1'b0  ),
    .DYN_P_ADDSUB       ( "FALSE"   ),
    .P_ADDSUB           ( 1'b0  ),
    .DYN_A_SEL          ( "FALSE"   ),
    .A_SEL              ( 1'b0  ),
    .DYN_ADD_SUB_0      ( "TRUE"    ),
    .ADD_SUB_0          ( 1'b0  ),
    .DYN_ADD_SUB_1      ( "TRUE"    ),
    .ADD_SUB_1          ( 1'b0  ),
    .DYN_C_SEL          ( "FALSE"   ),
    .C_SEL              ( 1'b1  ),
    .DYN_CASI_SEL       ( "FALSE"   ),
    .CASI_SEL           ( 1'b0  ),
    .DYN_ACC_SEL        ( "FALSE"   ),
    .ACC_SEL            ( 1'b0  ),
    .MULT12X12_EN       ( "FALSE"   )
)
dsp_inst_upper (
    .DOUT(dsp_upper_out),
    .CASO(),
    .SOA(),
    .A(dsp2_mul1),
    .B(dsp_mul2),
    .C(dsp_upper_addval),
    .D({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .SIA({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .CASI({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .ACCSEL(gw_gnd),
    .CASISEL(gw_gnd),
    .ASEL(gw_gnd),
    .PSEL(gw_gnd),
    .CSEL(gw_gnd),
    .ADDSUB({1'b0, Invert_Mul}),
    .PADDSUB(gw_gnd),
    .CLK({gw_gnd,gw_gnd}),
    .CE({gw_gnd,gw_gnd}),
    .RESET({gw_gnd,gw_gnd})
);

endmodule

/* verilator lint_on UNOPTFLAT */
/* verilator lint_on LATCH */
/* verilator lint_on WIDTH */
