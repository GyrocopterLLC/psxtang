// AE350 console on APB (offset 0x80..0x9F, AE350 address 0xF8000080), carried over the shared
// UART by uart_link: text for the host goes into a TX FIFO that uart_link sends between loader
// frames, and host input arrives in an RX FIFO.
//
// Registers (32 bit):
//   0x00 DATA    write: [7:0] a byte to send (dropped if the TX FIFO is full; check STATUS first)
//                read:  [7:0] the next received byte, [8] 1 if there was one (the read takes it)
//   0x04 STATUS  [0] TX FIFO full, [1] TX FIFO empty, [2] RX byte waiting, [3] RX overflow (a byte
//                was dropped; sticky, cleared through CTRL), [31:16] ID 0xC0E5
//   0x08 CTRL    [0] interrupt when an RX byte is waiting (irq_o, level); write [1] = 1 clears the
//                RX overflow flag
//
// Everything runs on the APB clock, which is the AHB clock uart_link runs on.

module apb_console
#(
    parameter int TX_DEPTH = 256,
    parameter int RX_DEPTH = 64
)
(
    input  logic        PCLK,
    input  logic        PRESETn,
    input  logic        PSEL,
    input  logic        PENABLE,
    input  logic        PWRITE,
    input  logic [4:0]  PADDR,
    input  logic [31:0] PWDATA,
    output logic [31:0] PRDATA,

    output logic        irq_o,

    // uart_link
    input  logic        rx_valid_i,
    input  logic [7:0]  rx_data_i,
    output logic        tx_valid_o,
    output logic [7:0]  tx_data_o,
    input  logic        tx_pop_i
);

localparam logic [15:0] ID = 16'hC0E5;

logic access, wr, rd;
assign access = PSEL && PENABLE;
assign wr     = access &&  PWRITE;
assign rd     = access && !PWRITE;

logic       tx_full, tx_empty;
logic       rx_empty, rx_full;
logic [7:0] rx_head;
logic       irq_en, rx_overflow;

byte_fifo #(.DEPTH(TX_DEPTH)) u_tx (
    .clk_i(PCLK), .rstn_i(PRESETn),
    .push_i(wr && PADDR == 5'h00 && !tx_full), .data_i(PWDATA[7:0]),
    .pop_i(tx_pop_i), .head_o(tx_data_o),
    .empty_o(tx_empty), .full_o(tx_full)
);

byte_fifo #(.DEPTH(RX_DEPTH)) u_rx (
    .clk_i(PCLK), .rstn_i(PRESETn),
    .push_i(rx_valid_i && !rx_full), .data_i(rx_data_i),
    .pop_i(rd && PADDR == 5'h00 && !rx_empty), .head_o(rx_head),
    .empty_o(rx_empty), .full_o(rx_full)
);

assign tx_valid_o = !tx_empty;
assign irq_o      = irq_en && !rx_empty;

always_ff @(posedge PCLK or negedge PRESETn) begin
    if (!PRESETn) begin
        irq_en      <= 1'b0;
        rx_overflow <= 1'b0;
    end else begin
        if (rx_valid_i && rx_full)
            rx_overflow <= 1'b1;
        if (wr && PADDR == 5'h08) begin
            irq_en <= PWDATA[0];
            if (PWDATA[1]) rx_overflow <= 1'b0;
        end
    end
end

always_comb begin
    case (PADDR)
        5'h00:   PRDATA = {23'd0, !rx_empty, rx_empty ? 8'h00 : rx_head};
        5'h04:   PRDATA = {ID, 12'd0, rx_overflow, !rx_empty, tx_empty, tx_full};
        5'h08:   PRDATA = {31'd0, irq_en};
        default: PRDATA = 32'd0;
    endcase
end

endmodule


// First word fall through byte FIFO: head_o is the oldest byte while !empty_o. Small enough for
// distributed RAM (written synchronously, read asynchronously).
module byte_fifo
#(
    parameter int DEPTH = 64        // a power of 2
)
(
    input  logic       clk_i,
    input  logic       rstn_i,
    input  logic       push_i,      // ignored when full
    input  logic [7:0] data_i,
    input  logic       pop_i,       // ignored when empty
    output logic [7:0] head_o,
    output logic       empty_o,
    output logic       full_o
);

localparam int AW = $clog2(DEPTH);

logic [7:0]  mem [DEPTH];
logic [AW:0] wptr, rptr;            // one extra bit tells full from empty

assign empty_o = (wptr == rptr);
assign full_o  = (wptr[AW-1:0] == rptr[AW-1:0]) && (wptr[AW] != rptr[AW]);
assign head_o  = mem[rptr[AW-1:0]];

always_ff @(posedge clk_i) begin
    if (push_i && !full_o)
        mem[wptr[AW-1:0]] <= data_i;
end

always_ff @(posedge clk_i or negedge rstn_i) begin
    if (!rstn_i) begin
        wptr <= '0;
        rptr <= '0;
    end else begin
        if (push_i && !full_o) wptr <= wptr + 1'b1;
        if (pop_i && !empty_o) rptr <= rptr + 1'b1;
    end
end

endmodule
