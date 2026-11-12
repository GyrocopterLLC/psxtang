// uart_link + uart_loader + apb_console as top.sv connects them, with a small DDR3 model for the
// loader. Driven by test_uart_link.py.
`timescale 1ns/1ps

module tb_uart_link (
    input  logic        clk,            // AHB / APB clock, 50 MHz
    input  logic        mem_clk,        // DDR3 user clock
    input  logic        rstn,           // ddr_init_done
    input  logic        presetn,        // APB reset

    input  logic        rxd,            // host -> FPGA
    output logic        txd,            // FPGA -> host

    input  logic        psel,
    input  logic        penable,
    input  logic        pwrite,
    input  logic [4:0]  paddr,
    input  logic [31:0] pwdata,
    output logic [31:0] prdata,
    output logic        con_irq,
    output logic        cpu_reset
);

logic       ldr_rx_valid, ldr_rx_abort, ldr_tx_start, ldr_tx_busy, ldr_tx_frame;
logic [7:0] ldr_rx_data, ldr_tx_data;
logic       con_rx_valid, con_tx_valid, con_tx_pop;
logic [7:0] con_rx_data, con_tx_data;

uart_link #(
    .ClkFrequency(50_000_000),
    .Baud(2_000_000),
    .FRAME_TIMEOUT_MS(1)            // short, so the test can wait for it
) u_uart_link (
    .clk_i(clk), .rstn_i(rstn),
    .RxD_i(rxd), .TxD_o(txd),
    .ldr_rx_valid_o(ldr_rx_valid), .ldr_rx_data_o(ldr_rx_data), .ldr_rx_abort_o(ldr_rx_abort),
    .ldr_tx_start_i(ldr_tx_start), .ldr_tx_data_i(ldr_tx_data), .ldr_tx_busy_o(ldr_tx_busy),
    .ldr_tx_frame_i(ldr_tx_frame),
    .con_rx_valid_o(con_rx_valid), .con_rx_data_o(con_rx_data),
    .con_tx_valid_i(con_tx_valid), .con_tx_data_i(con_tx_data), .con_tx_pop_o(con_tx_pop)
);

apb_console u_console (
    .PCLK(clk), .PRESETn(presetn),
    .PSEL(psel), .PENABLE(penable), .PWRITE(pwrite), .PADDR(paddr), .PWDATA(pwdata), .PRDATA(prdata),
    .irq_o(con_irq),
    .rx_valid_i(con_rx_valid), .rx_data_i(con_rx_data),
    .tx_valid_o(con_tx_valid), .tx_data_o(con_tx_data), .tx_pop_i(con_tx_pop)
);

logic         mem_wr_en, mem_rd_en, mem_rd_valid;
logic [31:0]  mem_addr;
logic [127:0] mem_wdata, mem_rdata;

uart_loader #(.ClkFrequency(50_000_000)) u_loader (
    .rstn_i(rstn),
    .sys_clk_i(clk),
    .rx_valid_i(ldr_rx_valid), .rx_data_i(ldr_rx_data), .rx_abort_i(ldr_rx_abort),
    .tx_start_o(ldr_tx_start), .tx_data_o(ldr_tx_data), .tx_busy_i(ldr_tx_busy),
    .tx_frame_o(ldr_tx_frame),
    .cpu_reset_o(cpu_reset),
    .mem_clk_i(mem_clk),
    .mem_busy_i(1'b0),
    .mem_wr_en_o(mem_wr_en),
    .mem_rd_en_o(mem_rd_en),
    .mem_addr_o(mem_addr),
    .mem_wr_data_o(mem_wdata),
    .mem_rd_data_i(mem_rdata),
    .mem_rd_data_valid_i(mem_rd_valid),
    .adc_lrc_result_i(14'h1234),
    .adc_ulc_result_i(14'h0567)
);

// DDR3 model: 16 KB, data 3 clocks after a read starts
logic [127:0] ddr [0:1023];
logic         rd_en_q;
logic [2:0]   rd_pipe;
logic [9:0]   rd_word;

initial for (int i = 0; i < 1024; i++) ddr[i] = '0;

always_ff @(posedge mem_clk) begin
    rd_en_q      <= mem_rd_en;
    rd_pipe      <= {rd_pipe[1:0], mem_rd_en && !rd_en_q};
    mem_rd_valid <= rd_pipe[2];
    if (mem_rd_en && !rd_en_q) rd_word <= mem_addr[13:4];
    mem_rdata    <= ddr[rd_word];
    if (mem_wr_en) ddr[mem_addr[13:4]] <= mem_wdata;
end

endmodule
