module uart_loader
#(
    parameter int ClkFrequency = 50_000_000,
    parameter int Baud = 2_000_000
)
(
    input  logic            rstn_i,

    input  logic            sys_clk_i,
    input  logic            RxD_i,

    output logic            cpu_reset_o,

    input  logic            mem_clk_i,
    input  logic            mem_busy_i,
    output logic            mem_wr_en_o,
    output logic [31:0]     mem_addr_o,
    output logic [127:0]    mem_wr_data_o 
);

typedef enum {
    IDLE, // waiting for start character
    RX_LEN0, // getting length byte 0 (MSB)
    RX_LEN1, // getting length byte 1 (LSB)
    RX_CMD, // getting command byte
    RX_PARAMS // getting all parameter bytes, unless LEN(0/1) are zero
} RxState_t;

RxState_t rx_state;

logic rx_data_ready;
logic [7:0] rx_data;

logic [15:0] rxlen;
logic [7:0] rxcmd;
logic [15:0] data_count;

logic [31:0] ram_addr;
logic [127:0] ram_data;
logic mem_wr_ready_sysclk; // memory ready to write from sysclk domain
logic mem_wr_ready_memclk; // cdc into memory clock domain

typedef enum {
    MEM_IDLE,
    MEM_WRITE
} MemWriteState_t;

MemWriteState_t mem_write_state;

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

// The TangCore bl616-fpga UART protocol
//
// Since 0.9, we've introduce a data frame to avoid spurious messages:
//
//         0xAA frame_len[15:0] payload_of_frame_len_bytes
//
// Command payloads from BL616 to FPGA:
// 0x11 resetn                set MCU in reset (resetn = 0) or running (resetn = anything else)
// 0x12 addr[31:0] {data0[127:0], data1[127:0]...dataN[127:0]} write data to DDR3 memory

always_ff @(posedge sys_clk_i) begin
    if(!rstn_i) begin
        rx_state <= IDLE;
        data_count <= 0;
        mem_wr_ready_sysclk <= 0;
        cpu_reset_o <= 1;
    end else begin
        
        mem_wr_ready_sysclk <= 0;

        case(rx_state)
        IDLE: begin
            if(rx_data_ready && (rx_data == 8'hAA))
                rx_state <= RX_LEN0;
        end

        RX_LEN0: begin
            if(rx_data_ready) begin
                if(rx_data >= 8) // maximum packet size is 2047
                    rx_state <= IDLE;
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
                    data_count <= 0;
                end
                else
                    // if we ever get zero-param commands, execute them here
                    rx_state <= IDLE;
            end
        end

        RX_PARAMS: begin
            if(rx_data_ready) begin
                data_count <= data_count + 1;
                if (data_count == (rxlen-1)) begin
                    rx_state <= IDLE;
                end

                case(rxcmd)
                8'h11: begin
                    // reset MCU
                    if (data_count == 0) begin
                        if(rx_data == 0) cpu_reset_o <= 1;
                        else             cpu_reset_o <= 0;
                    end
                end
                8'h12: begin
                    // write data to DDR
                    case(data_count)
                    0: ram_addr[7:0] <= rx_data;
                    1: ram_addr[15:8] <= rx_data;
                    2: ram_addr[23:16] <= rx_data;
                    3: ram_addr[31:24] <= rx_data;
                    default: begin
                        ram_data[(((data_count - 4) % 16)*8) +: 8] <= rx_data;
                        if(((data_count - 4) % 16) == 15) begin
                            mem_wr_ready_sysclk <= 1;
                            if(data_count > 19) begin
                                // not the first word write, need to increment address
                                ram_addr <= ram_addr + 32'h10; // increase by 16 bytes, size of the write
                            end
                        end
                    end
                    endcase
                end
                default:
                    rx_state <= IDLE;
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
    if(!rstn_i) begin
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

endmodule

/*  
// now included as separate file
module cdc_pulse
(
    input  logic        rstn_i,
    input  logic        clk_src_i,
    input  logic        clk_dest_i,
    input  logic        pulse_src_i,
    output logic        pulse_dest_o
);

logic src_toggle;
logic [2:0] dest_toggle;

always_ff @(posedge clk_src_i) begin
    if(!rstn_i) begin
        src_toggle <= 0;
    end else begin
        if(pulse_src_i)
            src_toggle <= ~src_toggle;
    end
end

always_ff @(posedge clk_dest_i) begin
    if(!rstn_i) begin
        dest_toggle <= 3'b000;
    end else begin
        dest_toggle <= {dest_toggle[1:0], src_toggle};
    end
end

assign pulse_dest_o = dest_toggle[2] ^ dest_toggle[1];

endmodule
*/
