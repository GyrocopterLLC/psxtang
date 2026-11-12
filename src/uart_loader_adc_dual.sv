module uart_loader
#(
    parameter int ClkFrequency = 50_000_000,
    parameter int Baud = 2_000_000
)
(
    input  logic            rstn_i,

    input  logic            sys_clk_i,

    // bytes from / to uart_link, which owns the UART (shared with the AE350 console)
    input  logic            rx_valid_i,
    input  logic [7:0]      rx_data_i,
    input  logic            rx_abort_i,     // the frame being received was cut off: drop it
    output logic            tx_start_o,
    output logic [7:0]      tx_data_o,
    input  logic            tx_busy_i,
    output logic            tx_frame_o,     // a frame is being sent: uart_link keeps other bytes out

    output logic            cpu_reset_o,

    input  logic            mem_clk_i,
    input  logic            mem_busy_i,
    output logic            mem_wr_en_o,
    output logic            mem_rd_en_o,
    output logic [31:0]     mem_addr_o,
    output logic [127:0]    mem_wr_data_o,
    input  logic [127:0]    mem_rd_data_i,
    input  logic            mem_rd_data_valid_i,

    input  logic [13:0]     adc_lrc_result_i,
    input  logic [13:0]     adc_ulc_result_i
);

localparam logic [7:0] START_FRAME      = 8'hAA;

localparam logic [7:0] CMD_RESET_MCU    = 8'h11;
localparam logic [7:0] CMD_LOAD_MEM     = 8'h12;
localparam logic [7:0] CMD_ENABLE_ADC   = 8'h13;
localparam logic [7:0] CMD_READ_MEM     = 8'h14;
localparam logic [7:0] CMD_ADC_DATA     = 8'h93;
localparam logic [7:0] CMD_MEM_DATA     = 8'h94;

localparam logic [11:0] RD_MAX_WORDS    = 12'd64; // 1024 bytes per read reply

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

typedef enum logic [3:0] {
    TX_IDLE,
    TX_WAIT_TIMER,
    TX_LEN0,
    TX_LEN1,
    TX_CMD,
    TX_PARAMS,
    TX_RD_ADDR,     // memory read reply: send the start address
    TX_RD_FETCH,    // memory read reply: wait for the next 16-byte word from DDR
    TX_RD_DATA,     // memory read reply: send the 16 bytes of the word
    TX_RD_STATUS    // memory read reply: send the timeout count
} TxState_t;

TxState_t tx_state;
logic [15:0] tx_timer_clkdiv;
localparam logic [15:0] CLKDIV_MAX_COUNT = ClkFrequency / 1000; // fails if input frequency is over 65.535 MHz
localparam logic [15:0] TX_WAIT_MS = 100;
logic tx_timer_pulse_1ms;
logic [15:0] tx_timer_count;
logic [3:0] tx_data_count;
logic [15:0] tx_len;
logic [7:0] tx_cmd;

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

// memory read-back
logic        rd_pending;        // a read command was received and is waiting for the transmitter
logic [31:0] rd_start_addr;     // set by the receiver
logic [7:0]  rd_len_lo;         // low byte of the requested length
logic [12:0] rd_len_words;      // requested length in words, rounded up
logic [11:0] rd_words;          // number of 16-byte words to read, set by the receiver
logic [31:0] rd_addr;           // address of the word being fetched, held stable for the memory domain
logic [11:0] rd_words_left;
logic [7:0]  rd_timeouts;       // words that timed out, sent at the end of the reply
logic        mem_rd_req_sysclk; // fetch the word at rd_addr
logic        mem_rd_req_memclk;
logic        mem_rd_done_memclk; // rd_data_mem and rd_timeout_mem are valid
logic        mem_rd_done_sysclk;
logic [127:0] rd_data_mem;      // captured in the memory domain, read in sysclk after the done pulse
logic        rd_timeout_mem;
logic [15:0] mem_rd_timer;
logic        mem_rd_timer_max;  // mem_rd_timer is 16'hFFFF (registered a count early, keeps the 16 bit AND off the rd_data_mem enables)

typedef enum logic [1:0] {
    MEM_IDLE,
    MEM_WRITE,
    MEM_READ,
    MEM_READ_WAIT
} MemWriteState_t;

MemWriteState_t mem_write_state;

// rstn_i (ddr_init_done) comes from the DDR controller clock domain.
// Re-time it into each local clock domain before use.
logic rstn_sys;
logic rstn_mem;

reset_sync u_rst_sys (.clk_i(sys_clk_i), .arst_ni(rstn_i), .rst_no(rstn_sys));
reset_sync u_rst_mem (.clk_i(mem_clk_i), .arst_ni(rstn_i), .rst_no(rstn_mem));

// The UART itself is in uart_link (Baud is unused here now)
assign rx_data_ready = rx_valid_i;
assign rx_data       = rx_data_i;
assign tx_start_o    = tx_start;
assign tx_data_o     = tx_data;
assign tx_busy       = tx_busy_i;
// everything between a frame's first byte and its last; TX_WAIT_TIMER is the gap between ADC frames
assign tx_frame_o    = (tx_state != TX_IDLE) && (tx_state != TX_WAIT_TIMER);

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
// 0x14 addr[31:0] len[15:0]  read len bytes of DDR3 memory starting at addr (both little endian).
//                            len is rounded up to 16 bytes and limited to 1024; 0 also reads 1024
//
// Payloads from FPGA to BL616:
// 0x93 lrc[15:0] ulc[15:0]   adc readings
// 0x94 addr[31:0] {data0[127:0]...dataN[127:0]} timeouts[7:0]
//                            reply to 0x14. timeouts counts the words the DDR did not return (sent as zeros)

// requested length {rx_data, rd_len_lo} in words, rounded up
assign rd_len_words = {rx_data, rd_len_lo[7:4]} + {12'd0, |rd_len_lo[3:0]};

always_ff @(posedge sys_clk_i) begin
    if(!rstn_sys) begin
        rx_state <= RX_IDLE;
        rx_data_count <= 0;
        mem_wr_ready_sysclk <= 0;
        cpu_reset_o <= 1;
        adc_output_enabled <= 1'b0;
        rd_pending <= 1'b0;
    end else begin

        mem_wr_ready_sysclk <= 0;

        // the transmitter has taken rd_start_addr and rd_words, another read can be queued
        if (tx_state == TX_RD_ADDR)
            rd_pending <= 1'b0;

        if (rx_abort_i)
            rx_state <= RX_IDLE;
        else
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
                CMD_READ_MEM: begin
                    // ignored while a previous read is still queued
                    if (!rd_pending) begin
                        case(rx_data_count)
                        0: rd_start_addr[7:0] <= rx_data;
                        1: rd_start_addr[15:8] <= rx_data;
                        2: rd_start_addr[23:16] <= rx_data;
                        3: rd_start_addr[31:24] <= rx_data;
                        4: rd_len_lo <= rx_data;
                        5: begin
                            if (rd_len_words == 0 || rd_len_words > RD_MAX_WORDS)
                                rd_words <= RD_MAX_WORDS;
                            else
                                rd_words <= rd_len_words[11:0];
                            rd_pending <= 1'b1;
                        end
                        default: ;
                        endcase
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

cdc_pulse u_pulse_memrd_req
(
    .rstn_i,
    .clk_src_i(sys_clk_i),
    .clk_dest_i(mem_clk_i),
    .pulse_src_i(mem_rd_req_sysclk),
    .pulse_dest_o(mem_rd_req_memclk)
);

cdc_pulse u_pulse_memrd_done
(
    .rstn_i,
    .clk_src_i(mem_clk_i),
    .clk_dest_i(sys_clk_i),
    .pulse_src_i(mem_rd_done_memclk),
    .pulse_dest_o(mem_rd_done_sysclk)
);


always_ff @(posedge mem_clk_i) begin
    if(!rstn_mem) begin
        mem_wr_en_o <= 0;
        mem_rd_en_o <= 0;
        mem_rd_done_memclk <= 0;
        mem_write_state <= MEM_IDLE;
    end else begin
        mem_rd_done_memclk <= 0;

        case (mem_write_state)
        MEM_IDLE: begin
            if(mem_wr_ready_memclk) begin
                mem_write_state <= MEM_WRITE;
                mem_addr_o <= ram_addr;
                mem_wr_data_o <= ram_data;
                mem_wr_en_o <= 1;
            end else if(mem_rd_req_memclk) begin
                mem_write_state <= MEM_READ;
                mem_addr_o <= rd_addr;
                mem_rd_en_o <= 1;
                mem_rd_timer <= '0;
                mem_rd_timer_max <= 0;
            end
        end
        MEM_WRITE: begin
            if(!mem_busy_i) begin
                mem_wr_en_o <= 0;
                mem_write_state <= MEM_IDLE;
            end
        end
        // reads give up after 65536 cycles, so a stuck memory path still produces a reply
        MEM_READ: begin
            mem_rd_timer <= mem_rd_timer + 16'd1;
            mem_rd_timer_max <= (mem_rd_timer == 16'hFFFE);
            if(!mem_busy_i) begin
                mem_rd_en_o <= 0;
                mem_write_state <= MEM_READ_WAIT;
            end else if(mem_rd_timer_max) begin
                mem_rd_en_o <= 0;
                rd_data_mem <= '0;
                rd_timeout_mem <= 1;
                mem_rd_done_memclk <= 1;
                mem_write_state <= MEM_IDLE;
            end
        end
        MEM_READ_WAIT: begin
            mem_rd_timer <= mem_rd_timer + 16'd1;
            mem_rd_timer_max <= (mem_rd_timer == 16'hFFFE);
            if(mem_rd_data_valid_i) begin
                rd_data_mem <= mem_rd_data_i;
                rd_timeout_mem <= 0;
                mem_rd_done_memclk <= 1;
                mem_write_state <= MEM_IDLE;
            end else if(mem_rd_timer_max) begin
                rd_data_mem <= '0;
                rd_timeout_mem <= 1;
                mem_rd_done_memclk <= 1;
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
        mem_rd_req_sysclk <= 1'b0;
    end else begin
        tx_start <= 1'b0;
        mem_rd_req_sysclk <= 1'b0;

        case(tx_state)
        TX_IDLE: begin
            if(rd_pending) begin
                // memory read reply: address, 16 bytes per word, timeout count
                tx_start <= 1'b1;
                tx_data <= START_FRAME;
                tx_len <= {rd_words, 4'd0} + 16'd5;
                tx_cmd <= CMD_MEM_DATA;
                tx_state <= TX_LEN0;
            end else if(adc_output_enabled) begin
                tx_state <= TX_WAIT_TIMER;
                tx_timer_count <= '0;
            end
        end
        TX_WAIT_TIMER: begin
            if(rd_pending) begin
                tx_state <= TX_IDLE;
            end else if(tx_timer_count == TX_WAIT_MS) begin
                tx_start <= 1'b1;
                tx_data <= START_FRAME;
                tx_len <= 16'd4; // adc data is 14 bits, so we only need two bytes per ADC
                tx_cmd <= CMD_ADC_DATA;
                tx_state <= TX_LEN0;
            end else if (tx_timer_pulse_1ms)
                tx_timer_count <= tx_timer_count + 16'd1;

        end
        TX_LEN0: begin
            if(!tx_busy && !tx_start) begin
                tx_start <= 1'b1;
                tx_data <= tx_len[15:8];
                tx_state <= TX_LEN1;
            end
        end
        TX_LEN1: begin
            if(!tx_busy && !tx_start) begin
                tx_start <= 1'b1;
                tx_data <= tx_len[7:0];
                tx_state <= TX_CMD;
            end
        end
        TX_CMD: begin
            if(!tx_busy && !tx_start) begin
                tx_start <= 1'b1;
                tx_data <= tx_cmd;
                tx_data_count <= '0;
                if (tx_cmd == CMD_MEM_DATA) begin
                    tx_state <= TX_RD_ADDR;
                    rd_addr <= rd_start_addr;
                    rd_words_left <= rd_words;
                    rd_timeouts <= '0;
                end else
                    tx_state <= TX_PARAMS;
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
        TX_RD_ADDR: begin
            if(!tx_busy && !tx_start) begin
                tx_data_count <= tx_data_count + 4'd1;
                tx_start <= 1'b1;
                tx_data <= rd_addr[tx_data_count[1:0]*8 +: 8];
                if (tx_data_count == 4'd3) begin
                    // fetch the first word while the last address byte goes out
                    tx_state <= TX_RD_FETCH;
                    mem_rd_req_sysclk <= 1'b1;
                end
            end
        end
        TX_RD_FETCH: begin
            tx_data_count <= '0;
            if(mem_rd_done_sysclk) begin
                if(rd_timeout_mem && rd_timeouts != 8'hFF)
                    rd_timeouts <= rd_timeouts + 8'd1;
                tx_state <= TX_RD_DATA;
            end
        end
        TX_RD_DATA: begin
            if(!tx_busy && !tx_start) begin
                tx_data_count <= tx_data_count + 4'd1;
                tx_start <= 1'b1;
                tx_data <= rd_data_mem[tx_data_count*8 +: 8];
                if (tx_data_count == 4'd15) begin
                    rd_words_left <= rd_words_left - 12'd1;
                    if (rd_words_left == 12'd1)
                        tx_state <= TX_RD_STATUS;
                    else begin
                        // rd_addr only changes while the memory domain is idle;
                        // it has settled long before the request pulse gets through the synchroniser
                        rd_addr <= rd_addr + 32'h10;
                        tx_state <= TX_RD_FETCH;
                        mem_rd_req_sysclk <= 1'b1;
                    end
                end
            end
        end
        TX_RD_STATUS: begin
            if(!tx_busy && !tx_start) begin
                tx_start <= 1'b1;
                tx_data <= rd_timeouts;
                if(adc_output_enabled) begin
                    tx_state <= TX_WAIT_TIMER;
                    tx_timer_count <= '0;
                end else
                    tx_state <= TX_IDLE;
            end
        end

        default: begin
            tx_state <= TX_IDLE;
        end
        endcase
    end
end

endmodule
