// One UART to the BL616 / PC shared by the loader (uart_loader) and the AE350 console (apb_console).
//
// Host -> FPGA: a frame is 0xAA, length[15:8], length[7:0], command, then `length` parameter bytes.
//   - command 0x11..0x14 (loader): the whole frame goes to the loader byte by byte, unchanged
//   - command 0x05 (console data): the parameter bytes go to the console (any byte value, 0xAA too)
//   - other commands: the frame is skipped
//   Bytes outside a frame are console input (a plain terminal works). A frame that stops arriving
//   for FRAME_TIMEOUT_MS is dropped, and the loader is told to forget it (ldr_rx_abort_o).
//
// FPGA -> host: loader frames are sent whole; console bytes go out between them. A console 0xAA
// is sent as the frame AA 00 01 05 AA, so the host never mistakes it for a frame start.
//
// The loader keeps its own protocol logic; this module only replaces its async_receiver and
// async_transmitter. Its transmit side has a one byte holding register: the loader starts a
// frame's first byte without looking at busy, which was only safe while it owned the line.

module uart_link
#(
    parameter int ClkFrequency     = 50_000_000,
    parameter int Baud             = 2_000_000,
    parameter int FRAME_TIMEOUT_MS = 100
)
(
    input  logic        clk_i,
    input  logic        rstn_i,             // asynchronous, synchronised here

    input  logic        RxD_i,
    output logic        TxD_o,

    // loader: in place of its async_receiver / async_transmitter
    output logic        ldr_rx_valid_o,
    output logic [7:0]  ldr_rx_data_o,
    output logic        ldr_rx_abort_o,     // a frame being passed to the loader was cut off
    input  logic        ldr_tx_start_i,
    input  logic [7:0]  ldr_tx_data_i,
    output logic        ldr_tx_busy_o,
    input  logic        ldr_tx_frame_i,     // the loader is in the middle of sending a frame

    // console (apb_console's FIFOs)
    output logic        con_rx_valid_o,     // a byte for the AE350; dropped if its FIFO is full
    output logic [7:0]  con_rx_data_o,
    input  logic        con_tx_valid_i,     // TX FIFO not empty, con_tx_data_i is its head
    input  logic [7:0]  con_tx_data_i,
    output logic        con_tx_pop_o
);

localparam logic [7:0] START_FRAME = 8'hAA;
localparam logic [7:0] CMD_CONSOLE = 8'h05;
localparam int TIMEOUT_CYCLES = ClkFrequency / 1000 * FRAME_TIMEOUT_MS;

logic rstn;
reset_sync u_rst (.clk_i(clk_i), .arst_ni(rstn_i), .rst_no(rstn));

// ---------------------------------------------------------------------------------------------
// PHY

logic       rx_ready;
logic [7:0] rx_data;

async_receiver #(
    .ClkFrequency(ClkFrequency),
    .Baud(Baud),
    .Oversampling(8)
) u_uart_rx (
    .clk(clk_i),
    .RxD(RxD_i),
    .RxD_data_ready(rx_ready),
    .RxD_data(rx_data),
    .RxD_idle(),
    .RxD_endofpacket()
);

logic       phy_start;
logic [7:0] phy_data;
logic       phy_busy;

async_transmitter #(
    .ClkFrequency(ClkFrequency),
    .Baud(Baud)
) u_uart_tx (
    .clk(clk_i),
    .TxD_start(phy_start),
    .TxD_data(phy_data),
    .TxD(TxD_o),
    .TxD_busy(phy_busy)
);

// ---------------------------------------------------------------------------------------------
// receive: frame demultiplexer

typedef enum logic [2:0] {
    R_IDLE,
    R_LEN0,
    R_LEN1,
    R_CMD,
    R_REPLAY,       // passing the 4 header bytes to the loader
    R_LOADER,       // parameter bytes to the loader
    R_CONSOLE,      // parameter bytes to the console
    R_SKIP          // parameter bytes of an unknown command
} rstate_t;

rstate_t     rstate;
logic [7:0]  hdr [4];           // AA, len hi, len lo, command
logic [1:0]  replay_idx;
logic [15:0] rcount;            // parameter bytes left
logic [$clog2(TIMEOUT_CYCLES+1)-1:0] rtimer;

function automatic logic is_loader_cmd(input logic [7:0] c);
    return (c >= 8'h11) && (c <= 8'h14);
endfunction

always_ff @(posedge clk_i) begin
    if (!rstn) begin
        rstate         <= R_IDLE;
        ldr_rx_valid_o <= 1'b0;
        ldr_rx_abort_o <= 1'b0;
        con_rx_valid_o <= 1'b0;
        rtimer         <= '0;
        replay_idx     <= '0;
        rcount         <= '0;
    end else begin
        ldr_rx_valid_o <= 1'b0;
        ldr_rx_abort_o <= 1'b0;
        con_rx_valid_o <= 1'b0;

        // a frame that stops arriving is dropped
        if (rstate == R_IDLE || rx_ready)
            rtimer <= '0;
        else if (rtimer == TIMEOUT_CYCLES[$bits(rtimer)-1:0]) begin
            rtimer <= '0;
            if (rstate == R_LOADER || rstate == R_REPLAY)
                ldr_rx_abort_o <= 1'b1;
            rstate <= R_IDLE;
        end else
            rtimer <= rtimer + 1'b1;

        case (rstate)
            R_IDLE: if (rx_ready) begin
                if (rx_data == START_FRAME) begin
                    hdr[0] <= rx_data;
                    rstate <= R_LEN0;
                end else begin
                    con_rx_valid_o <= 1'b1;          // plain console input
                    con_rx_data_o  <= rx_data;
                end
            end
            R_LEN0: if (rx_ready) begin
                hdr[1] <= rx_data;
                rstate <= (rx_data >= 8'd8) ? R_IDLE : R_LEN1;   // frames are at most 2047 bytes
            end
            R_LEN1: if (rx_ready) begin
                hdr[2] <= rx_data;
                rstate <= R_CMD;
            end
            R_CMD: if (rx_ready) begin
                hdr[3] <= rx_data;
                rcount <= {hdr[1], hdr[2]};
                if (is_loader_cmd(rx_data)) begin
                    rstate     <= R_REPLAY;
                    replay_idx <= '0;
                end else if ({hdr[1], hdr[2]} == 16'd0)
                    rstate <= R_IDLE;
                else
                    rstate <= (rx_data == CMD_CONSOLE) ? R_CONSOLE : R_SKIP;
            end
            R_REPLAY: begin
                // one byte per clock; the next UART byte is hundreds of clocks away
                ldr_rx_valid_o <= 1'b1;
                ldr_rx_data_o  <= hdr[replay_idx];
                replay_idx     <= replay_idx + 1'b1;
                if (replay_idx == 2'd3)
                    rstate <= (rcount == 16'd0) ? R_IDLE : R_LOADER;
            end
            R_LOADER, R_CONSOLE, R_SKIP: if (rx_ready) begin
                if (rstate == R_LOADER) begin
                    ldr_rx_valid_o <= 1'b1;
                    ldr_rx_data_o  <= rx_data;
                end else if (rstate == R_CONSOLE) begin
                    con_rx_valid_o <= 1'b1;
                    con_rx_data_o  <= rx_data;
                end
                rcount <= rcount - 1'b1;
                if (rcount == 16'd1)
                    rstate <= R_IDLE;
            end
            default: rstate <= R_IDLE;
        endcase
    end
end

// ---------------------------------------------------------------------------------------------
// transmit: loader frames whole, console bytes in between

logic       hold_valid;         // loader byte waiting for the PHY
logic [7:0] hold_data;
logic [2:0] esc_left;           // bytes of an escaped console 0xAA still to send (AA 00 01 05 AA)

assign ldr_tx_busy_o = hold_valid | phy_busy | phy_start;

always_ff @(posedge clk_i) begin
    if (!rstn) begin
        hold_valid   <= 1'b0;
        phy_start    <= 1'b0;
        esc_left     <= '0;
        con_tx_pop_o <= 1'b0;
    end else begin
        phy_start    <= 1'b0;
        con_tx_pop_o <= 1'b0;

        if (ldr_tx_start_i) begin
            hold_valid <= 1'b1;
            hold_data  <= ldr_tx_data_i;
        end

        if (!phy_busy && !phy_start) begin
            if (esc_left != 0) begin
                // finish an escape first: it must not be split by a loader frame
                phy_start <= 1'b1;
                case (esc_left)
                    3'd4:    phy_data <= 8'h00;
                    3'd3:    phy_data <= 8'h01;
                    3'd2:    phy_data <= CMD_CONSOLE;
                    default: phy_data <= START_FRAME;
                endcase
                esc_left <= esc_left - 1'b1;
            end else if (hold_valid) begin
                phy_start  <= 1'b1;
                phy_data   <= hold_data;
                hold_valid <= ldr_tx_start_i;    // (cannot happen: the loader waits for busy)
            end else if (!ldr_tx_frame_i && !ldr_tx_start_i && con_tx_valid_i && !con_tx_pop_o) begin
                phy_start    <= 1'b1;
                phy_data     <= con_tx_data_i;  // an escape starts with the 0xAA itself
                con_tx_pop_o <= 1'b1;
                if (con_tx_data_i == START_FRAME)
                    esc_left <= 3'd4;
            end
        end
    end
end

endmodule
