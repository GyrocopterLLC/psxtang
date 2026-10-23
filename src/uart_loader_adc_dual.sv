module uart_loader
#(
    parameter int ClkFrequency = 50_000_000,
    parameter int Baud = 2_000_000
)
(
    input  logic            rstn_i,

    input  logic            sys_clk_i,
    input  logic            RxD_i,
    output logic            TxD_o,

    output logic            cpu_reset_o,

    input  logic            mem_clk_i,
    input  logic            mem_busy_i,
    output logic            mem_wr_en_o,
    output logic [31:0]     mem_addr_o,
    output logic [127:0]    mem_wr_data_o,

    input  logic [13:0]     adc_lrc_result_i,
    input  logic [13:0]     adc_ulc_result_i
);

localparam logic [7:0] START_FRAME      = 8'hAA;

localparam logic [7:0] CMD_RESET_MCU    = 8'h11;
localparam logic [7:0] CMD_LOAD_MEM     = 8'h12;
localparam logic [7:0] CMD_ENABLE_ADC   = 8'h13;
localparam logic [7:0] CMD_READ_MEM     = 8'h92;
localparam logic [7:0] CMD_ADC_DATA     = 8'h93;

typedef enum logic [2:0] {
    RX_IDLE, // waiting for start character
    RX_LEN0, // getting length byte 0 (MSB)
    RX_LEN1, // getting length byte 1 (LSB)
    RX_CMD, // getting command byte
    RX_PARAMS // getting all parameter bytes, unless LEN(0/1) are zero
} RxState_t;

RxState_t rx_state;

logic rx_data_ready;
logic [7:0] rx_data;

typedef enum logic [2:0] {
    TX_IDLE,
    TX_WAIT_TIMER,
    TX_LEN0,
    TX_LEN1,
    TX_CMD,
    TX_PARAMS
} TxState_t;

TxState_t tx_state;
logic [15:0] tx_timer_clkdiv;
localparam logic [15:0] CLKDIV_MAX_COUNT = ClkFrequency / 1000; // fails if input frequency is over 65.535 MHz
localparam logic [15:0] TX_WAIT_MS = 100;
logic tx_timer_pulse_1ms;
logic [15:0] tx_timer_count;
logic [3:0] tx_data_count;

logic adc_output_enabled;
logic tx_busy;
logic tx_start;
logic [7:0] tx_data;

logic [15:0] rxlen;
logic [7:0] rxcmd;
logic [15:0] rx_data_count;

logic [31:0] ram_addr;
logic [127:0] ram_data;
logic mem_wr_ready_sysclk; // memory ready to write from sysclk domain
logic mem_wr_ready_memclk; // cdc into memory clock domain

typedef enum logic [0:0] {
    MEM_IDLE,
    MEM_WRITE
} MemWriteState_t;

MemWriteState_t mem_write_state;

// rstn_i (ddr_init_done) comes from the DDR controller clock domain.
// Re-time it into each local clock domain before use.
logic rstn_sys;
logic rstn_mem;

reset_sync u_rst_sys (.clk_i(sys_clk_i), .arst_ni(rstn_i), .rst_no(rstn_sys));
reset_sync u_rst_mem (.clk_i(mem_clk_i), .arst_ni(rstn_i), .rst_no(rstn_mem));

async_receiver
#(
    .ClkFrequency(ClkFrequency),
    .Baud(Baud),
    .Oversampling(8)
)
u_uart_rx
(
    .clk(sys_clk_i),
    .RxD(RxD_i),
    .RxD_data_ready(rx_data_ready),
    .RxD_data(rx_data),
    .RxD_idle(),
    .RxD_endofpacket()
);

async_transmitter
#(
    .ClkFrequency(ClkFrequency),
    .Baud(Baud)
)
u_uart_tx
(
    .clk(sys_clk_i),
    .TxD_start(tx_start),
    .TxD_data(tx_data),
    .TxD(TxD_o),
    .TxD_busy(tx_busy)
);

// The TangCore bl616-fpga UART protocol
//
// Since 0.9, we've introduce a data frame to avoid spurious messages:
//
//         0xAA frame_len[15:0] payload_of_frame_len_bytes
//
// Command payloads from BL616 to FPGA:
// 0x11 resetn                set MCU in reset (resetn = 0) or running (resetn = anything else)
// 0x12 addr[31:0] {data0[127:0], data1[127:0]...dataN[127:0]} write data to DDR3 memory
// 0x13 adc_en                enable adc logging output over uart (adc_en = non-zero) or disable it (adc_en = 0)

always_ff @(posedge sys_clk_i) begin
    if(!rstn_sys) begin
        rx_state <= RX_IDLE;
        rx_data_count <= 0;
        mem_wr_ready_sysclk <= 0;
        cpu_reset_o <= 1;
        adc_output_enabled <= 1'b0;
    end else begin

        mem_wr_ready_sysclk <= 0;

        case(rx_state)
        RX_IDLE: begin
            if(rx_data_ready && (rx_data == START_FRAME))
                rx_state <= RX_LEN0;
        end

        RX_LEN0: begin
            if(rx_data_ready) begin
                if(rx_data >= 8) // maximum packet size is 2047
                    rx_state <= RX_IDLE;
                else begin
                    rxlen[15:8] <= rx_data;
                    rx_state <= RX_LEN1;
                end
            end
        end

        RX_LEN1: begin
            if(rx_data_ready) begin
                rxlen[7:0] <= rx_data;
                rx_state <= RX_CMD;
            end
        end

        RX_CMD: begin
            if(rx_data_ready) begin
                rxcmd <= rx_data;
                if(rxlen != 0) begin
                    rx_state <= RX_PARAMS;
                    rx_data_count <= 0;
                end
                else
                    // if we ever get zero-param commands, execute them here
                    rx_state <= RX_IDLE;
            end
        end

        RX_PARAMS: begin
            if(rx_data_ready) begin
                rx_data_count <= rx_data_count + 1;
                if (rx_data_count == (rxlen-1)) begin
                    rx_state <= RX_IDLE;
                end

                case(rxcmd)
                CMD_RESET_MCU: begin
                    // reset MCU
                    if (rx_data_count == 0) begin
                        if(rx_data == 0) cpu_reset_o <= 1;
                        else             cpu_reset_o <= 0;
                    end
                end
                CMD_LOAD_MEM: begin
                    // write data to DDR
                    case(rx_data_count)
                    0: ram_addr[7:0] <= rx_data;
                    1: ram_addr[15:8] <= rx_data;
                    2: ram_addr[23:16] <= rx_data;
                    3: ram_addr[31:24] <= rx_data;
                    default: begin
                        ram_data[(((rx_data_count - 4) % 16)*8) +: 8] <= rx_data;
                        if(((rx_data_count - 4) % 16) == 15) begin
                            mem_wr_ready_sysclk <= 1;
                            if(rx_data_count > 19) begin
                                // not the first word write, need to increment address
                                ram_addr <= ram_addr + 32'h10; // increase by 16 bytes, size of the write
                            end
                        end
                    end
                    endcase
                end
                CMD_ENABLE_ADC: begin
                    if(rx_data_count == 0) begin
                        if(rx_data == 0) adc_output_enabled <= 1'b0;
                        else             adc_output_enabled <= 1'b1;
                    end
                end
                default:
                    rx_state <= RX_IDLE;
                endcase
            end
        end
        endcase

    end
end

cdc_pulse u_pulse_memwr
(
    .rstn_i,
    .clk_src_i(sys_clk_i),
    .clk_dest_i(mem_clk_i),
    .pulse_src_i(mem_wr_ready_sysclk),
    .pulse_dest_o(mem_wr_ready_memclk)
);


always_ff @(posedge mem_clk_i) begin
    if(!rstn_mem) begin
        mem_wr_en_o <= 0;
        mem_write_state <= MEM_IDLE;
    end else begin
        case (mem_write_state)
        MEM_IDLE: begin
            if(mem_wr_ready_memclk) begin
                mem_write_state <= MEM_WRITE;
                mem_addr_o <= ram_addr;
                mem_wr_data_o <= ram_data;
                mem_wr_en_o <= 1;
            end
        end
        MEM_WRITE: begin
            if(!mem_busy_i) begin
                mem_wr_en_o <= 0;
                mem_write_state <= MEM_IDLE;
            end
        end
        default:
            mem_write_state <= MEM_IDLE;
        endcase
    end
end

// timer divider for tx wait period
// gives a 1ms time base
always_ff @(posedge sys_clk_i) begin
    if(!rstn_sys) begin
        tx_timer_clkdiv <= '0;
    end else begin
        tx_timer_clkdiv <= tx_timer_clkdiv + 16'd1;
        if (tx_timer_clkdiv == (CLKDIV_MAX_COUNT - 16'd1) )
            tx_timer_clkdiv <= '0;
    end
end

assign tx_timer_pulse_1ms = (tx_timer_clkdiv == (CLKDIV_MAX_COUNT - 16'd1));

always_ff @(posedge sys_clk_i) begin
    if(!rstn_sys) begin
        tx_state <= TX_IDLE;
        tx_timer_count <= '0;
        tx_start <= 1'b0;
        tx_data_count <= '0;
    end else begin
        tx_start <= 1'b0;

        case(tx_state)
        TX_IDLE: begin
            if(adc_output_enabled) begin
                tx_state <= TX_WAIT_TIMER;
                tx_timer_count <= '0;
            end
        end
        TX_WAIT_TIMER: begin
            if(tx_timer_count == TX_WAIT_MS) begin
                tx_start <= 1'b1;
                tx_data <= START_FRAME;
                tx_state <= TX_LEN0;
            end else if (tx_timer_pulse_1ms)
                tx_timer_count <= tx_timer_count + 16'd1;

        end
        TX_LEN0: begin
            if(!tx_busy && !tx_start) begin
                tx_start <= 1'b1;
                tx_data <= 8'h00;
                tx_state <= TX_LEN1;
            end
        end
        TX_LEN1: begin
            if(!tx_busy && !tx_start) begin
                tx_start <= 1'b1;
                tx_data <= 8'h04; // adc data is 14 bits, so we only need two bytes per ADC
                tx_state <= TX_CMD;
            end
        end
        TX_CMD: begin
            if(!tx_busy && !tx_start) begin
                tx_start <= 1'b1;
                tx_data <= CMD_ADC_DATA;
                tx_state <= TX_PARAMS;
                tx_data_count <= '0;
            end
        end
        TX_PARAMS: begin
            if(!tx_busy && !tx_start) begin
                tx_data_count <= tx_data_count + 4'd1;
                case(tx_data_count)
                4'd0: begin
                    tx_start <= 1'b1;
                    tx_data <= adc_lrc_result_i[7:0];
                end 
                4'd1: begin
                    tx_start <= 1'b1;
                    tx_data <= {2'b0, adc_lrc_result_i[13:8]};
                end 
                4'd2: begin
                    tx_start <= 1'b1;
                    tx_data <= adc_ulc_result_i[7:0];
                end 
                4'd3: begin
                    tx_start <= 1'b1;
                    tx_data <= {2'b0, adc_ulc_result_i[13:8]};
                end 
                default: begin
                    if(adc_output_enabled) begin
                        tx_state <= TX_WAIT_TIMER;
                        tx_timer_count <= '0;
                    end else
                        tx_state <= TX_IDLE;
                end
                endcase
            end
        end

        default: begin
            tx_state <= TX_IDLE;
        end
        endcase
    end
end

endmodule

