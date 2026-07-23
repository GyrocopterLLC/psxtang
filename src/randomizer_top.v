// This module has a single purpose:
// alter the random seed used in place and route
// by adding useless logic that won't be optimized
// out by the synthesis tool. Two unused (preferably unconnected)
// IOs are needed.
// The useless logic is attached to unconnected pins on the fpga
// and simple replies with a pulse to a "password" which is randomly
// generated. The input pin is a shift-in, and whenever the latched
// data matches the password, a single pulse is sent on the output pin

module randomizer_top(
input           CLK, // V22 - 50MHz
input           RESETN, // AA13 - S1 - active low

input           LOADER_RXD, // V14 - connected to BL616 Tx
output          LOADER_TXD, // U15 - connected to BL616 Rx

input           UART2_RXD, // R19 - SDRAM1 D0 (Pin 1)
output          UART2_TXD, // P19 - SDRAM1 D1 (Pin 2)

// SD card
inout           SD_CMD,
inout [3:0]     SD_DATA,
output          SD_CLK,

// DDR3 Memory
// output      DDR3_INIT,
output [2:0]    DDR3_BANK,
output          DDR3_CS_N,
output          DDR3_RAS_N,
output          DDR3_CAS_N,
output          DDR3_WE_N,
output          DDR3_CK,
output          DDR3_CK_N,
output          DDR3_CKE,
output          DDR3_RESET_N,
output          DDR3_ODT,
output [14:0]   DDR3_ADDR,
output [1:0]    DDR3_DM,
inout [15:0]    DDR3_DQ,
inout [1:0]     DDR3_DQS,
inout [1:0]     DDR3_DQS_N,

// JTAG
input           TCK_IN,
input           TMS_IN,
input           TRST_IN,
input           TDI_IN,
output          TDO_OUT,

// HDMI video out
output          tmds_clk_p,
output          tmds_clk_n,
output [2:0]    tmds_d_p,
output [2:0]    tmds_d_n,

// GPIO from PSX for testing
// inout       [7:0]   PSX_GPIO, // SDRAM_D2, D3, D4, D5, D6, D7, D15, D14 (U21, T21, R17, P16, T18, R18, W17, V17)

// SDRAM
inout      [15:0]   SDRAM_DQ,    // 16 bit bidirectional data bus
output     [12:0]   SDRAM_A,     // 13 bit multiplexed address bus
output              SDRAM_DQML,  // two byte masks
output              SDRAM_DQMH,  //
output      [1:0]   SDRAM_BA,    // two banks
output              SDRAM_nCS,   // a single chip select
output              SDRAM_nWE,   // write enable
output              SDRAM_nRAS,  // row address select
output              SDRAM_nCAS,  // columns address select
output              SDRAM_CLK,   // clock for chip

// Randomizer in/out
input               NC_BANK6_T3,
output              NC_BANK6_W4
);

// the real top module
// straight through connections
top u_top (
    .CLK,
    .RESETN,
    .LOADER_RXD,
    .LOADER_TXD,
    .UART2_RXD,
    .UART2_TXD,
    .SD_CMD,
    .SD_DATA,
    .SD_CLK,
    .DDR3_BANK,
    .DDR3_CS_N,
    .DDR3_RAS_N,
    .DDR3_CAS_N,
    .DDR3_WE_N,
    .DDR3_CK,
    .DDR3_CK_N,
    .DDR3_CKE,
    .DDR3_RESET_N,
    .DDR3_ODT,
    .DDR3_ADDR,
    .DDR3_DM,
    .DDR3_DQ,
    .DDR3_DQS,
    .DDR3_DQS_N,
    .TCK_IN,
    .TMS_IN,
    .TRST_IN,
    .TDI_IN,
    .TDO_OUT,
    .tmds_clk_p,
    .tmds_clk_n,
    .tmds_d_p,
    .tmds_d_n,
    .SDRAM_DQ,
    .SDRAM_A,
    .SDRAM_DQML,
    .SDRAM_DQMH,
    .SDRAM_BA,
    .SDRAM_nCS,
    .SDRAM_nWE,
    .SDRAM_nRAS,
    .SDRAM_nCAS,
    .SDRAM_CLK
);

// use the chip's internal oscillator for a clock
// and make it slow so it's not that hard to meet timing
//
// not that it actually matters though
//
logic clk_int_osc;
logic [31:0] input_latch;
logic output_pulse;

// /// python
// import random
// hex(random.getrandbits(32))
// ///

// localparam bit [31:0] password = 32'hBAA750C0;
`include "randomizer_password.v"
// internal oscillator is ~210 MHz
// divide by 42 for a 5 MHz clock
OSC
#(.FREQ_DIV(42))
u_osc
(
    .OSCOUT(clk_int_osc)
);

always_ff @(posedge clk_int_osc) begin
    input_latch <= {input_latch[30:0], NC_BANK6_T3};

    if (input_latch == password)
        output_pulse <= 1'b1;
    else
        output_pulse <= 1'b0;
end

assign NC_BANK6_W4 = output_pulse;

endmodule
