module apb2sdram
(
input  logic        APB_PCLK,
input  logic        APB_PRSTN,
input  logic        APB_PENABLE,
input  logic        APB_PSEL,
input  logic [3:0]  APB_PADDR,
input  logic [2:0]  APB_PPROT,
input  logic        APB_PWRITE,
input  logic [3:0]  APB_PSTRB, // ignored, only write 32 bit words
input  logic [31:0] APB_PWDATA,
output logic [31:0] APB_PRDATA,
output logic        APB_PSLVERR,
output logic        APB_PREADY,

input  logic        sdram_clk_i,
output logic [26:0] sdram_addr_o,
output logic        sdram_rnw_o,
output logic        sdram_req_o,
output logic [31:0] sdram_data_o,
input  logic [31:0] sdram_data_i,
input  logic        sdram_ack_i
);

localparam bit [3:0] REG_CONTROL = 4'h0;
localparam bit [3:0] REG_ADDR = 4'h4;
localparam bit [3:0] REG_FIFO_STATUS = 4'h8;
localparam bit [3:0] REG_FIFO = 4'hC;

assign APB_PSLVERR = 1'b0;

/**************** APB domain signals **************/
typedef enum {
    SETUP,
    WRITE,
    READ
} apb_state_t;

apb_state_t apb_state;

logic write_fifo_wren;
logic read_fifo_rden;

logic [31:0] read_fifo_dout;


// registers
logic start_read; // control bit 0
logic start_write; // control bit 1
logic abort; // control bit 2 (write only)
logic [2:0] req_len; // control bits 6:4, number of reads/writes = req_len + 1

logic [31:0] control;
always_comb begin
    control = 32'h0;
    control[0] = start_read;
    control[1] = start_write;
    control[6:4] = req_len;
end

logic [26:0] addr;

logic [3:0] apb_wr_fifo_num;
logic [3:0] apb_rd_fifo_num;

logic [31:0] fifo_status;
always_comb begin
    fifo_status = 32'h0;
    fifo_status[3:0] = apb_wr_fifo_num;
    fifo_status[11:8] = apb_rd_fifo_num;
end


logic start_read_d; // one cycle delayed for pulse generation
logic start_write_d; // one cycle delayed for pulse generation
logic read_complete;
logic write_complete;


/**************** SDRAM domain signals **************/
logic [1:0] sdram_rstn_r; // cross clock domain synchronous reset
logic sdram_rstn;

typedef enum {
    SDR_IDLE,
    SDR_WRITE,
    SDR_READ
} sdram_state_t;

sdram_state_t sdram_state;

logic sdram_start_write;
logic sdram_start_read;
logic sdram_abort;
logic sdram_write_complete;
logic sdram_read_complete;

logic [3:0] sdram_wr_fifo_num;
logic [3:0] sdram_rd_fifo_num;

logic [2:0] sdram_len;

logic write_fifo_rden;
logic read_fifo_wren;

logic [31:0] sdram_write_data;

always_comb begin
    APB_PREADY = 0;
    write_fifo_wren = 0;
    read_fifo_rden = 0;

    if (apb_state == WRITE) begin
        if (APB_PSEL && APB_PENABLE && APB_PWRITE) begin
            APB_PREADY = 1;
            if (APB_PADDR == REG_FIFO) begin
                write_fifo_wren = 1;
            end
        end
    end

    if (apb_state == READ) begin
        if (APB_PSEL && APB_PENABLE && !APB_PWRITE) begin
            APB_PREADY = 1;
            if(APB_PADDR == REG_FIFO) begin
                read_fifo_rden = 1;
            end
        end
    end
end

always_ff @(posedge APB_PCLK or negedge APB_PRSTN) begin
    if (~APB_PRSTN) begin
        apb_state <= SETUP;
        APB_PRDATA <= 0;
        addr <= '0;
        start_read <= 0;
        start_write <= 0;
        abort <= 0;
        req_len <= '0;
        start_read_d <= 0;
        start_write_d <= 0;
    end else begin
        start_read_d <= start_read;
        start_write_d <= start_write;

        case (apb_state)
        
        SETUP: begin
            if(APB_PSEL && !APB_PENABLE) begin
                if(APB_PWRITE)
                    apb_state <= WRITE;
                else begin
                    apb_state <= READ;
                    case (APB_PADDR)
                    REG_CONTROL: begin
                        APB_PRDATA <= control;
                    end
                    REG_ADDR: begin
                        APB_PRDATA[26:0] <= addr;
                        APB_PRDATA[31:27] <= '0;
                    end
                    REG_FIFO_STATUS: begin
                        APB_PRDATA <= fifo_status;
                    end
                    REG_FIFO: begin
                        APB_PRDATA <= read_fifo_dout;
                    end
                    default: begin end
                    endcase
                end
            end
        end

        WRITE: begin
            if(APB_PSEL && APB_PENABLE) begin
                apb_state <= SETUP;
                if (APB_PWRITE) begin
                    
                    case (APB_PADDR)
                    REG_CONTROL: begin
                        start_read <= APB_PWDATA[0];
                        start_write <= APB_PWDATA[1];
                        abort <= APB_PWDATA[2];
                        req_len <= APB_PWDATA[6:4];
                    end
                    REG_ADDR: addr <= APB_PWDATA[26:0];
                    REG_FIFO_STATUS: begin /* nothing to update, read only register */ end
                    REG_FIFO: begin /* fifo write done with write_fifo_wren pulse */ end
                    default: begin end
                    endcase
                end
            end
            if(!APB_PSEL) 
                apb_state <= SETUP;
        end

        READ: begin
            if(APB_PSEL && APB_PENABLE)
                apb_state <= SETUP;
            if(!APB_PSEL)
                apb_state <= SETUP;
        end

        default: begin
            apb_state <= SETUP;
        end
        endcase

        if(abort) begin
            abort <= 0;
            start_read <= 0;
            start_write <= 0;
        end

        if (read_complete)
            start_read <= 0;
        if (write_complete)
            start_write <= 0;

    end
end

always_ff @(posedge sdram_clk_i or negedge APB_PRSTN) begin
    if(~APB_PRSTN) begin
        sdram_rstn_r <= 2'b00;
    end else begin
        sdram_rstn_r <= {sdram_rstn_r[0], 1'b1};
    end
end

assign sdram_rstn = sdram_rstn_r[1];

always_ff @(posedge sdram_clk_i) begin
    if(~sdram_rstn) begin
        sdram_state <= SDR_IDLE;
        sdram_len <= '0;
        sdram_addr_o <= '0;
        sdram_rnw_o <= 0;
        sdram_req_o <= 0;
        write_fifo_rden <= 0;
        read_fifo_wren <= 0;
        sdram_write_complete <= 0;
        sdram_read_complete <= 0;
        sdram_data_o <= '0;
    end
    else begin
        write_fifo_rden <= 0;
        read_fifo_wren <= 0;
        sdram_write_complete <= 0;
        sdram_read_complete <= 0;
        sdram_req_o <= 0;

        case (sdram_state)
        SDR_IDLE: begin
            if(!sdram_abort) begin
                if(sdram_start_write) begin
                    sdram_state <= SDR_WRITE;
                    sdram_len <= req_len;
                    sdram_addr_o <= addr;
                    sdram_rnw_o <= 0;
                    sdram_req_o <= 1;
                    write_fifo_rden <= 1;
                    sdram_data_o <= sdram_write_data;
                end
                else if(sdram_start_read) begin
                    sdram_state <= SDR_READ;
                    sdram_len <= req_len;
                    sdram_addr_o <= addr;
                    sdram_rnw_o <= 1;
                    sdram_req_o <= 1;
                end
            end
        end
        SDR_READ: begin
            if(sdram_abort) 
                sdram_state <= SDR_IDLE;
            else if(sdram_ack_i) begin
                read_fifo_wren <= 1;
                if(sdram_len == '0) begin
                    sdram_state <= SDR_IDLE;
                    sdram_read_complete <= 1;
                end else begin
                    sdram_addr_o <= sdram_addr_o + 26'd4; // 32 bit indexing
                    sdram_rnw_o <= 1;
                    sdram_req_o <= 1;
                    sdram_len <= sdram_len - 3'd1;
                end
            end
        end
        SDR_WRITE: begin
            if(sdram_abort) 
                sdram_state <= SDR_IDLE;
            else if(sdram_ack_i) begin
                if(sdram_len == '0) begin
                    sdram_state <= SDR_IDLE;
                    sdram_write_complete <= 1;
                end else begin
                    sdram_addr_o <= sdram_addr_o + 26'd4; // 32 bit indexing
                    sdram_rnw_o <= 0;
                    sdram_req_o <= 1;
                    write_fifo_rden <= 1;
                    sdram_data_o <= sdram_write_data;
                    sdram_len <= sdram_len - 3'd1;
                end
            end
        end
        endcase
    end
end

cdc_fifo_ssram #(
    .RD_D_SIZE(32),
    .WR_D_SIZE(32),
    .RD_DEPTH(8),
    .WR_DEPTH(8)
)
write_fifo
(
    .Data(APB_PWDATA),
    .WrClk(APB_PCLK),
    .RdClk(sdram_clk_i),
    .WrEn(write_fifo_wren),
    .RdEn(write_fifo_rden),
    .Reset(~APB_PRSTN),
    .AlmostEmptySetTh(1),
    .AlmostEmptyClrTh(2),
    .AlmostFullSetTh(6),
    .AlmostFullClrTh(5),
    .Wnum(apb_wr_fifo_num),
    .Rnum(sdram_wr_fifo_num),
    .Almost_Empty(),
    .Almost_Full(),
    .Q(sdram_write_data),
    .Empty(),
    .Full()
);

cdc_fifo_ssram #(
    .RD_D_SIZE(32),
    .WR_D_SIZE(32),
    .RD_DEPTH(8),
    .WR_DEPTH(8)
)
read_fifo
(
    .Data(sdram_data_i),
    .WrClk(sdram_clk_i),
    .RdClk(APB_PCLK),
    .WrEn(read_fifo_wren),
    .RdEn(read_fifo_rden),
    .Reset(~APB_PRSTN),
    .AlmostEmptySetTh(1),
    .AlmostEmptyClrTh(2),
    .AlmostFullSetTh(6),
    .AlmostFullClrTh(5),
    .Wnum(sdram_rd_fifo_num),
    .Rnum(apb_rd_fifo_num),
    .Almost_Empty(),
    .Almost_Full(),
    .Q(read_fifo_dout),
    .Empty(),
    .Full()
);

cdc_pulse start_write_pulse
(
    .rstn_i(APB_PRSTN),
    .clk_src_i(APB_PCLK),
    .clk_dest_i(sdram_clk_i),
    .pulse_src_i((start_write) && (~start_write_d)),
    .pulse_dest_o(sdram_start_write)
);

cdc_pulse start_read_pulse
(
    .rstn_i(APB_PRSTN),
    .clk_src_i(APB_PCLK),
    .clk_dest_i(sdram_clk_i),
    .pulse_src_i((start_read) && (~start_read_d)),
    .pulse_dest_o(sdram_start_read)
);

cdc_pulse abort_pulse
(
    .rstn_i(APB_PRSTN),
    .clk_src_i(APB_PCLK),
    .clk_dest_i(sdram_clk_i),
    .pulse_src_i(abort),
    .pulse_dest_o(sdram_abort)
);

cdc_pulse write_complete_pulse
(
    .rstn_i(APB_PRSTN),
    .clk_src_i(sdram_clk_i),
    .clk_dest_i(APB_PCLK),
    .pulse_src_i(sdram_write_complete),
    .pulse_dest_o(write_complete)
);

cdc_pulse read_complete_pulse
(
    .rstn_i(APB_PRSTN),
    .clk_src_i(sdram_clk_i),
    .clk_dest_i(APB_PCLK),
    .pulse_src_i(sdram_read_complete),
    .pulse_dest_o(read_complete)
);

endmodule
