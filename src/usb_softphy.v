


// =====================================================================
//
//  __      __      __
//  \ \    /  \    / /   [File name   ] usb_fs_phy.v
//   \ \  / /\ \  / /    [Description ] Verilog file for the soft phy design
//    \ \/ /  \ \/ /     [Timestamp   ] Fri Nov 27 14:30:00 2020
//     \  /    \  /      [version     ] 1.0
//      \/      \/
// --------------------------------------------------------------------
// Code Revision History :
// --------------------------------------------------------------------
// Ver: | Author     |Date      |Changes Made:
// V1.0 | MaoWenJian |27/11/20  |Initial version
// V2.0 | GyrocopterLLC 
//      | & Claude   |26/10/26  | Various bugfixes:
// ===========Oooo==========================================Oooo========

//-----------------------------------------------------------------
//                          Generated File
//-----------------------------------------------------------------

module usb_fs_phy #(
    parameter CLK_FREQ = 48 // allowed values: 36, 48, or 60 (MHz)
)
(
     input           clk_i
    ,input           rst_i
    ,input  [  7:0]  utmi_data_out_i
    ,input           utmi_txvalid_i
    ,input  [  1:0]  utmi_op_mode_i
    ,input  [  1:0]  utmi_xcvrselect_i
    ,input           utmi_termselect_i
    ,input           usb_reset_assert_i  // drive SE0 (host bus reset / low speed keep-alive)
    ,output [  7:0]  utmi_data_in_o
    ,output          utmi_txready_o
    ,output          utmi_rxvalid_o
    ,output          utmi_rxactive_o
    ,output          utmi_rxerror_o
    ,output [  1:0]  utmi_linestate_o
    // the received line {D-, D+} (synchronised pins) and whether we drive the bus, for the
    // host's connect / disconnect detection (usb_host_wb.sv)
    ,output [  1:0]  usb_line_rx_o
    ,output          usb_tx_active_o
    // USB D+ / D-
    ,inout           usb_dp_io
    ,inout           usb_dn_io
);

wire           usb_pads_rx_rcv_w;
wire           usb_pads_rx_dn_w;
wire           usb_pads_rx_dp_w;
wire           usb_pads_tx_dn_w;
wire           usb_pads_tx_dp_w;
wire           usb_pads_tx_oen_w;


usb_fs_transceiver  u_usb_transceiver
(
    // Inputs
     .usb_phy_tx_dp_i  (usb_pads_tx_dp_w )
    ,.usb_phy_tx_dn_i  (usb_pads_tx_dn_w )
    ,.usb_phy_tx_oen_i (usb_pads_tx_oen_w)
    ,.mode_i           (1'b1             )
    ,.utmi_termselect_i(utmi_termselect_i)
    // Outputs
    ,.usb_phy_rx_rcv_o (usb_pads_rx_rcv_w)
    ,.usb_phy_rx_dp_o  (usb_pads_rx_dp_w )
    ,.usb_phy_rx_dn_o  (usb_pads_rx_dn_w )
    ,.usb_dp_io        (usb_dp_io        )
    ,.usb_dn_io        (usb_dn_io        )
);



usb_fs_phy_rt  #(.CLK_FREQ(CLK_FREQ))
u_usb_phy_rt
(
    // Inputs
     .clk_i                   (clk_i            )
    ,.rst_i                   (rst_i            )
    ,.utmi_data_out_i         (utmi_data_out_i  )
    ,.utmi_txvalid_i          (utmi_txvalid_i   )
    ,.utmi_op_mode_i          (utmi_op_mode_i   )
    ,.utmi_xcvrselect_i       (utmi_xcvrselect_i)
    ,.utmi_termselect_i       (utmi_termselect_i)
    ,.usb_rx_rcv_i            (usb_pads_rx_rcv_w)
    ,.usb_rx_dp_i             (usb_pads_rx_dp_w )
    ,.usb_rx_dn_i             (usb_pads_rx_dn_w )
    ,.usb_reset_assert_i      (usb_reset_assert_i)
    ,.utmi_data_in_o          (utmi_data_in_o   )
    ,.utmi_txready_o          (utmi_txready_o   )
    ,.utmi_rxvalid_o          (utmi_rxvalid_o   )
    ,.utmi_rxactive_o         (utmi_rxactive_o  )
    ,.utmi_rxerror_o          (utmi_rxerror_o   )
    ,.utmi_linestate_o        (utmi_linestate_o )
    ,.usb_line_rx_o           (usb_line_rx_o    )
    ,.usb_tx_dp_o             (usb_pads_tx_dp_w )
    ,.usb_tx_dn_o             (usb_pads_tx_dn_w )
    ,.usb_tx_oen_o            (usb_pads_tx_oen_w)
    ,.usb_reset_detect_o      (                 )
    ,.usb_en_o                (                 )
);

assign usb_tx_active_o = ~usb_pads_tx_oen_w;

endmodule



module usb_fs_phy_rt
#(
    parameter CLK_FREQ = 48 // allowed values: 36, 48, or 60 (MHz)
)
(
    // Inputs
     input           clk_i
    ,input           rst_i
    ,input  [  7:0]  utmi_data_out_i
    ,input           utmi_txvalid_i
    ,input  [  1:0]  utmi_op_mode_i
    ,input  [  1:0]  utmi_xcvrselect_i
    ,input           utmi_termselect_i

    ,input           usb_rx_rcv_i
    ,input           usb_rx_dp_i
    ,input           usb_rx_dn_i
    ,input           usb_reset_assert_i

    ,output [  7:0]  utmi_data_in_o
    ,output          utmi_txready_o
    ,output          utmi_rxvalid_o
    ,output          utmi_rxactive_o
    ,output          utmi_rxerror_o
    ,output [  1:0]  utmi_linestate_o
    ,output [  1:0]  usb_line_rx_o
    ,output          usb_tx_dp_o
    ,output          usb_tx_dn_o
    ,output          usb_tx_oen_o
    ,output          usb_reset_detect_o
    ,output          usb_en_o
);


//`ifdef FS_MODE
//    localparam    SPEED_MODE = 1;
//`elsif LS_MODE
//    localparam    SPEED_MODE = 0;
//`else
//    localparam    SPEED_MODE = 1;
//`endif

  wire SPEED_MODE;
  assign  SPEED_MODE = (utmi_xcvrselect_i[1] == 1'b0);//Full Spedd or High Speed, only support full speed

  // clocks per bit: CLK_FREQ / 12 MHz (full speed) or CLK_FREQ / 1.5 MHz (low speed).
  // (was declared as a wire named CLK_FREQ, the same name as the parameter it is derived from,
  // and had 40 for low speed at 48 MHz, which is 1.2 Mbit/s)
  wire [7:0] CLK_DIV;
  assign     CLK_DIV  = (CLK_FREQ == 36) ?
                            (SPEED_MODE ? 8'd3 : 8'd24) : (
                        (CLK_FREQ == 48) ?
                            (SPEED_MODE ? 8'd4 : 8'd32) : (
                        // default is 60.
                            (SPEED_MODE ? 8'd5 : 8'd40)));

  // assign  CLK_FREQ = `ifdef CLK_FREQ36
  //                         SPEED_MODE ? 8'd3 : 8'd24;
  //                    `elsif CLK_FREQ48
  //                         SPEED_MODE ? 8'd4 : 8'd32;
  //                    `elsif CLK_FREQ60
  //                         SPEED_MODE ? 8'd5 : 8'd40;
  //                    `else
  //                         SPEED_MODE ? 8'd5 : 8'd40;
  //                    `endif
  wire [5:0] SAMPLE_POS;
  assign     SAMPLE_POS = (CLK_FREQ == 36) ?
                            (SPEED_MODE ? 8'd0 : 8'd11) : (
                          (CLK_FREQ == 48) ?
                            (SPEED_MODE ? 8'd1 : 8'd15) : (
                          // default is 60.
                            (SPEED_MODE ? 8'd1 : 8'd19)));
  // assign  SAMPLE_POS = `ifdef CLK_FREQ36
  //                         SPEED_MODE ? 8'd0 : 8'd11;
  //                    `elsif CLK_FREQ48
  //                         SPEED_MODE ? 8'd1 : 8'd15;
  //                    `elsif CLK_FREQ60
  //                         SPEED_MODE ? 8'd1 : 8'd19;
  //                    `else
  //                         SPEED_MODE ? 8'd1 : 8'd19;
  //                    `endif

//-----------------------------------------------------------------
// Wires / Registers
//-----------------------------------------------------------------
reg         rx_en_q;

// Xilinx placement pragmas:
//synthesis attribute IOB of out_dp_q is "TRUE"
//synthesis attribute IOB of out_dn_q is "TRUE"
reg         out_dp_q;
reg         out_dn_q;

wire        in_dp_w;
wire        in_dn_w;
wire        in_rx_w;

wire        in_j_w;
wire        in_k_w;
wire        in_se0_w;
wire        in_invalid_w;

wire        sample_w;


wire        bit_edge_w;
wire        bit_transition_w;

reg [2:0]   bit_count_q;
reg [2:0]   ones_count_q;
reg [7:0]   data_q;
reg         send_eop_q;

reg         sync_j_detected_q;

wire        bit_stuff_bit_w;
wire        next_is_bit_stuff_w;
wire        utmi_dppulldown_i=1'b0;
wire        utmi_dmpulldown_i=1'b0;

wire        usb_reset_assert_w = usb_reset_assert_i |
                                (utmi_xcvrselect_i == 2'b00 &&
                                 utmi_termselect_i == 1'b0  &&
                                 utmi_op_mode_i    == 2'b10 &&
                                 utmi_dppulldown_i &&
                                 utmi_dmpulldown_i);

//-----------------------------------------------------------------
// Resample async signals
//-----------------------------------------------------------------
reg         rx_dp_ms;
reg         rx_dn_ms;
reg         rxd_ms;
always @ (posedge clk_i or posedge rst_i)
if (rst_i)
begin
    rx_dp_ms <= 1'b0;
    rx_dn_ms <= 1'b0;
    rxd_ms   <= 1'b0;
end
else
begin
    rx_dp_ms <= in_dp_w;
    rx_dn_ms <= in_dn_w;
    rxd_ms   <= ((in_dp_w == 1'b1)&&(in_dn_w == 1'b0)) ? 1'b1 : (((in_dp_w == 1'b0)&&(in_dn_w == 1'b1)) ? 1'b0 : rxd_ms);//in_rx_w;
end

//-----------------------------------------------------------------
// Edge Detection
//-----------------------------------------------------------------
reg         rx_dp0_q;
reg         rx_dn0_q;
reg         rx_dp1_q;
reg         rx_dn1_q;
reg         rx_dp_q;
reg         rx_dn_q;
reg         rxd0_q;
reg         rxd1_q;
reg         rxd_q;

always @ (posedge clk_i or posedge rst_i)
if (rst_i)
begin
    rx_dp0_q    <= 1'b0;
    rx_dn0_q    <= 1'b0;
    rx_dp1_q    <= 1'b0;
    rx_dn1_q    <= 1'b0;
    rx_dp_q     <= 1'b0;
    rx_dn_q     <= 1'b0;
    rxd0_q      <= 1'b0;
    rxd1_q      <= 1'b0;
    rxd_q       <= 1'b0;
end
else
begin
    // Glitch free versions
    if (rx_dp0_q & rx_dp1_q)
        rx_dp_q     <= 1'b1;
    else if (!rx_dp0_q & !rx_dp1_q)
        rx_dp_q     <= 1'b0;

    if (rx_dn0_q & rx_dn1_q)
        rx_dn_q     <= 1'b1;
    else if (!rx_dn0_q & !rx_dn1_q)
        rx_dn_q     <= 1'b0;

    if (rxd0_q & rxd1_q)
        rxd_q     <= 1'b1;
    else if (!rxd0_q & !rxd1_q)
        rxd_q     <= 1'b0;

    // Resyncs
    rx_dp1_q    <= rx_dp0_q;
    rx_dp0_q    <= rx_dp_ms;

    rx_dn1_q    <= rx_dn0_q;
    rx_dn0_q    <= rx_dn_ms;

    rxd1_q      <= rxd0_q;
    rxd0_q      <= rxd_ms;
end

// For Full Speed USB:
// SE0 = D+ = 0 && D- = 0
// J   = D+ = 1 && D- = 0
// K   = D+ = 0 && D- = 1


//For Low Speed USB:
// SE0 = D+ = 0 && D- = 0
// J   = D+ = 0 && D- = 1
// K   = D+ = 1 && D- = 0

assign in_k_w       = in_se0_w ? 1'b0 : (SPEED_MODE ? ~rxd_q:rxd_q);
assign in_j_w       = in_se0_w ? 1'b0 : (SPEED_MODE ? rxd_q:~rxd_q);
assign in_se0_w     = (!rx_dp_q & !rx_dn_q);
assign in_invalid_w = (rx_dp_q & rx_dn_q);

// Line state matches tx outputs if drivers enabled
assign utmi_linestate_o = usb_tx_oen_o ? {rx_dn_q, rx_dp_q} : {usb_tx_dn_o, usb_tx_dp_o};
assign usb_line_rx_o    = {rx_dn_q, rx_dp_q};

//-----------------------------------------------------------------
// State Machine
//-----------------------------------------------------------------
localparam STATE_W              = 16;
localparam STATE_IDLE           = 16'h0000;
localparam STATE_RX_DETECT      = 16'h0001;
localparam STATE_RX_SYNC_J      = 16'h0002;
localparam STATE_RX_SYNC_K      = 16'h0004;
localparam STATE_RX_ACTIVE      = 16'h0008;
localparam STATE_RX_EOP0        = 16'h0010;
localparam STATE_RX_EOP1        = 16'h0020;
localparam STATE_TX_SYNC        = 16'h0040;
localparam STATE_TX_ACTIVE      = 16'h0080;
localparam STATE_TX_EOP_STUFF   = 16'h0100;
localparam STATE_TX_EOP0        = 16'h0200;
localparam STATE_TX_EOP1        = 16'h0400;
localparam STATE_TX_EOP2        = 16'h0800;
localparam STATE_TX_EOP3        = 16'h1000;
localparam STATE_TX_RST         = 16'h2000;
localparam STATE_TX_BP          = 16'h4000;
localparam STATE_TX_RST_J       = 16'h8000;

// Current state
reg [STATE_W-1:0] state_q;

reg [STATE_W-1:0] next_state_r;
always @ *
begin
    next_state_r = state_q;

    case (state_q)
    //-----------------------------------------
    // STATE_IDLE
    //-----------------------------------------
    STATE_IDLE :
    begin
        if (in_k_w)
            next_state_r    = STATE_RX_DETECT;
        else if ((utmi_txvalid_i)&&(utmi_op_mode_i==2'b10))
            next_state_r    = STATE_TX_BP;
        else if ((utmi_txvalid_i)&&(utmi_op_mode_i==2'b00))
            next_state_r    = STATE_TX_SYNC;
        else if (usb_reset_assert_w)
            next_state_r    = STATE_TX_RST;
    end
    //-----------------------------------------
    // STATE_RX_DETECT
    //-----------------------------------------
    STATE_RX_DETECT :
    begin
        if (in_k_w && sample_w)
            next_state_r    = STATE_RX_SYNC_K;
        else if (sample_w)
            next_state_r    = STATE_IDLE;
    end
    //-----------------------------------------
    // STATE_RX_SYNC_J
    //-----------------------------------------
    STATE_RX_SYNC_J :
    begin
        if (in_k_w && sample_w)
            next_state_r    = STATE_RX_SYNC_K;
        // K glitch followed by multiple J's - return to idle
        else if ((bit_count_q == 3'd1) && sample_w)
            next_state_r    = STATE_IDLE;
    end
    //-----------------------------------------
    // STATE_RX_SYNC_K
    //-----------------------------------------
    STATE_RX_SYNC_K :
    begin
        // End of SYNC field ends with 2 K's
        // Must have seen at least 1 J state first!
        if (sync_j_detected_q && in_k_w && sample_w)
            next_state_r    = STATE_RX_ACTIVE;
        // No J detected since IDLE, must be an error!
        else if (!sync_j_detected_q && in_k_w && sample_w)
            next_state_r    = STATE_IDLE;
        else if (in_j_w && sample_w)
            next_state_r    = STATE_RX_SYNC_J;
    end
    //-----------------------------------------
    // STATE_RX_ACTIVE
    //-----------------------------------------
    STATE_RX_ACTIVE :
    begin
        if (in_se0_w && sample_w)
            next_state_r    = STATE_RX_EOP0;
        // Error!
        else if (in_invalid_w && sample_w)
            next_state_r    = STATE_IDLE;
    end
    //-----------------------------------------
    // STATE_RX_EOP0
    //-----------------------------------------
    STATE_RX_EOP0 :
    begin
        if (in_se0_w && sample_w)
            next_state_r    = STATE_RX_EOP1;
        // Error!
        else if (sample_w)
            next_state_r    = STATE_IDLE;
    end
    //-----------------------------------------
    // STATE_RX_EOP1
    //-----------------------------------------
    STATE_RX_EOP1 :
    begin
        // Return to idle
        if (in_j_w && sample_w)
            next_state_r    = STATE_IDLE;
        // Error!
        else if (sample_w)
            next_state_r    = STATE_IDLE;
    end
    //-----------------------------------------
    // STATE_TX_SYNC
    //-----------------------------------------
    STATE_TX_SYNC :
    begin
        if (bit_count_q == 3'd7 && sample_w)
            next_state_r    = STATE_TX_ACTIVE;
    end
    //-----------------------------------------
    // STATE_TX_ACTIVE
    //-----------------------------------------
    STATE_TX_ACTIVE :
    begin
        if (bit_count_q == 3'd7 && sample_w && (!utmi_txvalid_i || send_eop_q) && !bit_stuff_bit_w)
        begin
            // Bit stuff required at end of packet?
            if (next_is_bit_stuff_w)
                next_state_r    = STATE_TX_EOP_STUFF;
            else
                next_state_r    = STATE_TX_EOP0;
        end
    end
    //-----------------------------------------
    // STATE_TX_EOP_STUFF
    //-----------------------------------------
    STATE_TX_EOP_STUFF :
    begin
        if (sample_w)
            next_state_r    = STATE_TX_EOP0;
    end
    //-----------------------------------------
    // STATE_TX_EOP0
    //-----------------------------------------
    STATE_TX_EOP0 :
    begin
        if (sample_w)
            next_state_r    = STATE_TX_EOP1;
    end
    //-----------------------------------------
    // STATE_TX_EOP1
    //-----------------------------------------
    STATE_TX_EOP1 :
    begin
        if (sample_w)
            next_state_r    = STATE_TX_EOP2;
    end
    //-----------------------------------------
    // STATE_TX_EOP2
    //-----------------------------------------
    STATE_TX_EOP2 :
    begin
        if (sample_w)
            next_state_r    = STATE_TX_EOP3;
    end
    STATE_TX_EOP3 :
    begin
        if (sample_w)
            next_state_r    = STATE_IDLE;
    end
    //-----------------------------------------
    // STATE_TX_RST
    //-----------------------------------------
    STATE_TX_RST :
    begin
        if (!usb_reset_assert_w)
            next_state_r    = STATE_TX_RST_J;
    end
    //-----------------------------------------
    // STATE_TX_RST_J
    //-----------------------------------------
    // End of SE0 (bus reset / low speed keep-alive): drive J for at least one bit time
    // like the J of an EOP, instead of releasing the bus to the slow pull-up.
    // Released at the second bit sample via EOP3, so 1-2 bit times.
    STATE_TX_RST_J :
    begin
        if (sample_w)
            next_state_r    = STATE_TX_EOP3;
    end
    //-----------------------------------------
    // STATE_TX_BP
    //-----------------------------------------
    STATE_TX_BP :
    begin
        if (bit_count_q == 3'd7 && sample_w && (!utmi_txvalid_i))
            next_state_r = STATE_IDLE;
    end
    default:
        ;
   endcase
end

// Update state
always @ (posedge rst_i or posedge clk_i)
if (rst_i)
    state_q   <= STATE_IDLE;
else if (utmi_xcvrselect_i == 2'b00)
    state_q   <= STATE_IDLE;
else
    state_q   <= next_state_r;

//-----------------------------------------------------------------
// SYNC detect
//-----------------------------------------------------------------
always @ (posedge clk_i or posedge rst_i)
if (rst_i)
    sync_j_detected_q  <= 1'b0;
// Reset sync detect state in IDLE
else if (state_q == STATE_IDLE)
    sync_j_detected_q  <= 1'b0;
// At least one J detected
else if (state_q == STATE_RX_SYNC_J)
    sync_j_detected_q  <= 1'b1;

//-----------------------------------------------------------------
// Rx Error Detection
//-----------------------------------------------------------------
reg rx_error_q;

always @ (posedge clk_i or posedge rst_i)
if (rst_i)
    rx_error_q  <= 1'b0;
// Rx bit stuffing error
else if (ones_count_q == 3'd7)
    rx_error_q  <= 1'b1;
// Invalid line state detection
else if (in_invalid_w && sample_w)
    rx_error_q  <= 1'b1;
// Detect invalid SYNC sequence
else if ((state_q == STATE_RX_SYNC_K) && !sync_j_detected_q && in_k_w && sample_w)
    rx_error_q  <= 1'b1;
else
    rx_error_q  <= 1'b0;

assign utmi_rxerror_o = rx_error_q;

//-----------------------------------------------------------------
// Edge Detector
//-----------------------------------------------------------------
reg rxd_last_q;

always @ (posedge clk_i or posedge rst_i)
if (rst_i)
    rxd_last_q  <= 1'b0;
else
    rxd_last_q  <= in_j_w;

assign bit_edge_w = rxd_last_q ^ in_j_w;



reg in_j_edge;
always @ (posedge clk_i or posedge rst_i) begin
    if (rst_i) begin
         in_j_edge = 1'b0;
    end
    else begin
         in_j_edge = (rxd0_q^rxd1_q);
    end
end
reg [5:0] sample_cnt_q;
reg  [1:0]adjust_delayed_q;
always @ (posedge clk_i or posedge rst_i)
if (rst_i)
begin
    sample_cnt_q        <= 6'd0;
    adjust_delayed_q    <= 2'd0;
end
else if ((bit_edge_w && (state_q < STATE_TX_SYNC))||(sample_cnt_q==CLK_DIV - 1'b1))
    sample_cnt_q        <= 6'd0;
else
    sample_cnt_q        <= sample_cnt_q + 6'd1;

generate
if (CLK_FREQ == 36) begin : sample_w_36
    assign sample_w = (state_q < STATE_TX_SYNC) ? ((~bit_edge_w)&(sample_cnt_q == SAMPLE_POS)) : (sample_cnt_q == SAMPLE_POS);// + CLK_FREQ[7:1] - 1'b1));
end
else begin : sample_w_48_60
    assign sample_w = (state_q < STATE_TX_SYNC) ? ((~bit_edge_w)&(sample_cnt_q == SAMPLE_POS)) : (sample_cnt_q == SAMPLE_POS);// + CLK_FREQ[7:1] - 1'b1));
end
endgenerate

// `ifdef CLK_FREQ36
//     assign sample_w = (state_q < STATE_TX_SYNC) ? ((~bit_edge_w)&(sample_cnt_q == SAMPLE_POS)) : (sample_cnt_q == SAMPLE_POS);// + CLK_FREQ[7:1] - 1'b1));
// //`elsif CLK_FREQ60
// //    assign sample_w = (state_q < STATE_TX_SYNC) ? ((~bit_edge_w)&(sample_cnt_q == SAMPLE_POS)) : (sample_cnt_q == SAMPLE_POS);// + CLK_FREQ[7:1] - 1'b1));
// `else
//     //assign sample_w = (state_q < STATE_TX_SYNC) ? ((~in_j_edge)&(~bit_edge_w)&(sample_cnt_q == SAMPLE_POS)) : (sample_cnt_q == SAMPLE_POS);// + CLK_FREQ[7:1] - 1'b1));
//     assign sample_w = (state_q < STATE_TX_SYNC) ? ((~bit_edge_w)&(sample_cnt_q == SAMPLE_POS)) : (sample_cnt_q == SAMPLE_POS);// + CLK_FREQ[7:1] - 1'b1));
// `endif

//-----------------------------------------------------------------
// NRZI Receiver
//-----------------------------------------------------------------
reg rxd_last_j_q;

// NRZI:
// 0 = transition between J & K
// 1 = same state
// After 6 consequitive 1's, a 0 is inserted to maintain the transitions

always @ (posedge clk_i or posedge rst_i)
if (rst_i)
    rxd_last_j_q  <= 1'b0;
else if ((state_q == STATE_IDLE) || sample_w)
    rxd_last_j_q  <= in_j_w;

assign bit_transition_w = sample_w ? rxd_last_j_q ^ in_j_w : 1'b0;

//-----------------------------------------------------------------
// Bit Counters
//-----------------------------------------------------------------
always @ (posedge clk_i or posedge rst_i)
if (rst_i)
    ones_count_q <= 3'd1;
// The packet starts with a double K (no transition)
else if (state_q == STATE_IDLE)
    ones_count_q <= 3'd1;
// Rx
else if ((state_q == STATE_RX_ACTIVE) && sample_w)
begin
    if (bit_transition_w)
        ones_count_q <= 3'b0;
    else
        ones_count_q <= ones_count_q + 3'd1;
end
// Tx
else if ((state_q == STATE_TX_ACTIVE) && sample_w)
begin
    // Toggle output data
    if (!data_q[0] || bit_stuff_bit_w)
        ones_count_q <= 3'b0;
    else
        ones_count_q <= ones_count_q + 3'd1;
end
// Tx
else if ((state_q == STATE_TX_BP) && sample_w)
begin
    ones_count_q <= 3'b0;
end

assign bit_stuff_bit_w     = (ones_count_q == 3'd6);
assign next_is_bit_stuff_w = (ones_count_q == 3'd5) && !bit_transition_w;


always @ (posedge clk_i or posedge rst_i)
if (rst_i)
    bit_count_q <= 3'd0;
else if ((state_q == STATE_IDLE) || (state_q == STATE_RX_SYNC_K))
    bit_count_q <= 3'd0;
else if ((state_q == STATE_RX_ACTIVE || state_q == STATE_TX_ACTIVE) && sample_w && !bit_stuff_bit_w)
    bit_count_q <= bit_count_q + 3'd1;
else if (((state_q == STATE_TX_SYNC) || (state_q == STATE_TX_BP) ||(state_q == STATE_RX_SYNC_J)) && sample_w)
    bit_count_q <= bit_count_q + 3'd1;


//-----------------------------------------------------------------
// Shift register
//-----------------------------------------------------------------
always @ (posedge clk_i or posedge rst_i)
if (rst_i)
    data_q  <= 8'b0;
// Pre-load shift register with SYNC word
else if (state_q == STATE_IDLE)
    if ((utmi_txvalid_i)&&(utmi_op_mode_i==2'b10)) begin
        data_q  <= utmi_data_out_i;
    end
    else begin
        data_q  <= 8'b00101010;
    end
else if ((state_q == STATE_RX_ACTIVE) && sample_w && !bit_stuff_bit_w)
    data_q  <= {~bit_transition_w, data_q[7:1]};
else if ((state_q == STATE_TX_SYNC) && sample_w)
begin
    if (bit_count_q == 3'd7)
        data_q  <= utmi_data_out_i;
    else
        data_q  <= {~bit_transition_w, data_q[7:1]};
end
else if ((state_q == STATE_TX_ACTIVE) && sample_w && !bit_stuff_bit_w)
begin
    if (bit_count_q == 3'd7)
        data_q  <= utmi_data_out_i;
    else
        data_q  <= {~bit_transition_w, data_q[7:1]};
end
else if ((state_q == STATE_TX_BP) && sample_w)
begin
    if (bit_count_q == 3'd7)
        data_q  <= utmi_data_out_i;
    else
        data_q  <= {~bit_transition_w, data_q[7:1]};
end
// Receive active (SYNC recieved)
assign utmi_rxactive_o = (state_q == STATE_RX_ACTIVE);

assign utmi_data_in_o  = data_q;

//-----------------------------------------------------------------
// Rx Ready
//-----------------------------------------------------------------
reg rx_ready_q;

always @ (posedge clk_i or posedge rst_i)
if (rst_i)
    rx_ready_q <= 1'b0;
else if ((state_q == STATE_RX_ACTIVE) && sample_w && (bit_count_q == 3'd7) && !bit_stuff_bit_w)
    rx_ready_q <= 1'b1;
else
    rx_ready_q <= 1'b0;

assign utmi_rxvalid_o  = rx_ready_q;

//-----------------------------------------------------------------
// Tx Ready
//-----------------------------------------------------------------
reg tx_ready_q;

always @ (posedge clk_i or posedge rst_i)
if (rst_i)
    tx_ready_q <= 1'b0;
else if ((state_q == STATE_TX_SYNC) && sample_w && (bit_count_q == 3'd7))
    tx_ready_q <= 1'b1;
else if ((state_q == STATE_TX_BP) && sample_w && (bit_count_q == 3'd6))
    tx_ready_q <= 1'b1;
else if ((state_q == STATE_TX_ACTIVE) && sample_w && !bit_stuff_bit_w && (bit_count_q == 3'd7) && !send_eop_q)
    tx_ready_q <= 1'b1;
else
    tx_ready_q <= 1'b0;

assign utmi_txready_o  = tx_ready_q;

//-----------------------------------------------------------------
// EOP pending
//-----------------------------------------------------------------
always @ (posedge rst_i or posedge clk_i)
if (rst_i)
    send_eop_q  <= 1'b0;
else if ((state_q == STATE_TX_ACTIVE) && !utmi_txvalid_i)
    send_eop_q  <= 1'b1;
else if (state_q == STATE_TX_EOP0)
    send_eop_q  <= 1'b0;

//-----------------------------------------------------------------
// Tx
//-----------------------------------------------------------------
wire out_bit_w = sample_w ? data_q[0] : 1'bz;

always @ (posedge clk_i or posedge rst_i)
if (rst_i)
begin
    out_dp_q <= 1'b0;
    out_dn_q <= 1'b0;
    rx_en_q  <= 1'b1;
end
else if (state_q == STATE_IDLE)
begin
    // IDLE
    if (utmi_op_mode_i==2'b10) begin
        out_dp_q <= utmi_data_out_i[0];
        out_dn_q <= utmi_data_out_i[0];
    end
    else if (usb_reset_assert_w) begin
        // SE0 (0/1 would be SE0 only in transceiver mode 0; this PHY runs it in mode 1)
        out_dp_q <= 1'b0;
        out_dn_q <= 1'b0;
    end
    else begin
        out_dp_q <= (SPEED_MODE ? 1'b1 : 1'b0);
        out_dn_q <= (SPEED_MODE ? 1'b0 : 1'b1);
    end
    if (utmi_txvalid_i || usb_reset_assert_w)
        rx_en_q <= 1'b0;
    else
        rx_en_q <= 1'b1;
end
else if ((state_q == STATE_TX_SYNC) && sample_w)
begin
    out_dp_q <= (SPEED_MODE ? data_q[0]  : ~data_q[0]);
    out_dn_q <= (SPEED_MODE ? ~data_q[0] : data_q[0]);
end
else if ((state_q == STATE_TX_ACTIVE || state_q == STATE_TX_EOP_STUFF) && sample_w)
begin
    if (utmi_op_mode_i == 2'b10) begin
        out_dp_q <= data_q[0];
        out_dn_q <= ~data_q[0];
    end
    // 0 = toggle, 1 = hold
    //if (!data_q[0] || bit_stuff_bit_w)
    else if (!data_q[0] || bit_stuff_bit_w)
    begin
        out_dp_q <= ~out_dp_q;
        out_dn_q <= ~out_dn_q;
    end
end
else if ((state_q == STATE_TX_EOP0 || state_q == STATE_TX_EOP1) && sample_w)
begin
    // SE0
    out_dp_q <= 1'b0;
    out_dn_q <= 1'b0;
end
else if ((state_q == STATE_TX_EOP2) && sample_w)
begin
    // J (D- high at low speed)
    out_dp_q <= (SPEED_MODE ? 1'b1 : 1'b0);
    out_dn_q <= (SPEED_MODE ? 1'b0 : 1'b1);
end
else if ((state_q == STATE_TX_EOP3) && sample_w)
begin
    // IDLE
    out_dp_q <= (SPEED_MODE ? 1'b1 : 1'b0);
    out_dn_q <= (SPEED_MODE ? 1'b0 : 1'b1);

    // Set bus to input
    rx_en_q <= 1'b1;
end
else if ((state_q == STATE_TX_BP) && sample_w)
begin
    out_dp_q <= (SPEED_MODE ? data_q[0]  : ~data_q[0]);
    out_dn_q <= (SPEED_MODE ? ~data_q[0] : data_q[0]);
    rx_en_q <= 1'b0;
end
else if (state_q == STATE_TX_RST)
begin
    // SE0
    out_dp_q <= 1'b0;
    out_dn_q <= 1'b0;
    rx_en_q <= 1'b0;
end
else if (state_q == STATE_TX_RST_J)
begin
    // J straight after the SE0, held through EOP3
    out_dp_q <= (SPEED_MODE ? 1'b1 : 1'b0);
    out_dn_q <= (SPEED_MODE ? 1'b0 : 1'b1);
    rx_en_q <= 1'b0;
end

//-----------------------------------------------------------------
// Reset detection
//-----------------------------------------------------------------
reg [6:0] se0_cnt_q;

always @ (posedge clk_i or posedge rst_i)
if (rst_i)
    se0_cnt_q <= 7'b0;
else if (in_se0_w)
begin
    if (se0_cnt_q != 7'd127)
        se0_cnt_q <= se0_cnt_q + 7'd1;
end
else
    se0_cnt_q <= 7'b0;

assign usb_reset_detect_o = (se0_cnt_q == 7'd127);

//-----------------------------------------------------------------
// Transceiver Interface
//-----------------------------------------------------------------
// Tx output enable (active low)
assign usb_tx_oen_o = rx_en_q;

// Tx +/-
assign usb_tx_dp_o  = out_dp_q;
assign usb_tx_dn_o  = out_dn_q;

// Receive D+/D-
assign in_dp_w = usb_rx_dp_i;
assign in_dn_w = usb_rx_dn_i;

// Receive data
assign in_rx_w = usb_rx_rcv_i;

// USB device pull-up enable
assign usb_en_o = utmi_termselect_i;


endmodule

//-----------------------------------------------------------------
//                          Generated File
//-----------------------------------------------------------------

module usb_fs_transceiver
(
    // Inputs
     input           usb_phy_tx_dp_i
    ,input           usb_phy_tx_dn_i
    ,input           usb_phy_tx_oen_i
    ,input           mode_i
    ,input           utmi_termselect_i
    // Outputs
    ,inout           usb_dp_io
    ,inout           usb_dn_io
    ,output          usb_phy_rx_rcv_o
    ,output          usb_phy_rx_dp_o
    ,output          usb_phy_rx_dn_o
);



//-----------------------------------------------------------------
// Module: usb_transceiver
// Emulate standard USB PHY interface and produce a D+/D- outputs.
// Allows direct connection of USB port to FPGA.
// Limitations:
// As no differential amplifier present, no common mode noise
// rejection occurs.
// Unlikely to work well with longer connections!
//-----------------------------------------------------------------

//-----------------------------------------------------------------
// Wires
//-----------------------------------------------------------------
reg out_dp;
reg out_dn;

//-----------------------------------------------------------------
// Assignments
//-----------------------------------------------------------------

// D+/D- Tristate buffers
assign usb_dp_io = utmi_termselect_i ? ((usb_phy_tx_oen_i == 1'b0) ? out_dp : 1'bz) : 1'b0;
assign usb_dn_io = utmi_termselect_i ? ((usb_phy_tx_oen_i == 1'b0) ? out_dn : 1'bz) : 1'b0;

// Receive D+/D-
assign usb_phy_rx_dp_o = usb_dp_io;
assign usb_phy_rx_dn_o = usb_dn_io;

// Receive output
assign usb_phy_rx_rcv_o = (usb_dp_io == 1'b1 && usb_dn_io == 1'b0) ? 1'b1 : 1'b1;

// PHY Transmit Mode:
// When phy_tx_mode_i is '0' the outputs are encoded as:
//     vmo_i, vpo_i
//      0    0    Differential Logic '0'
//      0    1    Differential Logic '1'
//      1    0    Single Ended '0'
//      1    1    Single Ended '0'
// When phy_tx_mode_i is '1' the outputs are encoded as:
//     vmo_i, vpo_i
//      0    0    Single Ended '0'
//      0    1    Differential Logic '1'
//      1    0    Differential Logic '0'
//      1    1    Illegal State
always @ (mode_i or usb_phy_tx_dp_i or usb_phy_tx_dn_i)
begin : MUX
 if (mode_i == 1'b0)
    begin
        if (usb_phy_tx_dp_i == 1'b0 && usb_phy_tx_dn_i == 1'b0)
        begin
            // Logic "0"
            out_dp = 1'b0;
            out_dn = 1'b1;
        end
        else if (usb_phy_tx_dp_i == 1'b0 && usb_phy_tx_dn_i == 1'b1)
        begin
            // SE0 (both low)
            out_dp = 1'b0;
            out_dn = 1'b0;
        end
        else if (usb_phy_tx_dp_i == 1'b1 && usb_phy_tx_dn_i == 1'b0)
        begin
            // Logic "1"
            out_dp = 1'b1;
            out_dn = 1'b0;
        end
        //else if (usb_phy_tx_dp_i == 1'b1 && usb_phy_tx_dn_i == 1'b1)
        else
        begin
            // SE0 (both low)
            out_dp = 1'b0;
            out_dn = 1'b0;
        end
    end
    else
    begin
        if (usb_phy_tx_dp_i == 1'b0 && usb_phy_tx_dn_i == 1'b0)
        begin
            // SE0 (both low)
            out_dp = 1'b0;
            out_dn = 1'b0;
        end
        else if (usb_phy_tx_dp_i == 1'b0 && usb_phy_tx_dn_i == 1'b1)
        begin
            // Logic "0"
            out_dp = 1'b0;
            out_dn = 1'b1;
        end
        else if (usb_phy_tx_dp_i == 1'b1 && usb_phy_tx_dn_i == 1'b0)
        begin
            // Logic "1"
            out_dp = 1'b1;
            out_dn = 1'b0;
        end
        //else if (usb_phy_tx_dp_i == 1'b1 && usb_phy_tx_dn_i == 1'b1)
        else
        begin
            // Illegal
            out_dp = 1'b1;
            out_dn = 1'b1;
        end
    end
 //endcase
end


endmodule
