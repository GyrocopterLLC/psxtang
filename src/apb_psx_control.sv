module apb_psx_control
(
input  logic        APB_PCLK,
input  logic        APB_PRSTN,
input  logic        APB_PENABLE,
input  logic        APB_PSEL,
input  logic [4:0]  APB_PADDR,
input  logic [2:0]  APB_PPROT,
input  logic        APB_PWRITE,
input  logic [3:0]  APB_PSTRB, // ignored, only write 32 bit words
input  logic [31:0] APB_PWDATA,
output logic [31:0] APB_PRDATA,
output logic        APB_PSLVERR,
output logic        APB_PREADY,

output logic        psx_reset_o,
output logic        pause_o,
output logic        loadExe_o,
output logic [31:0] exe_initial_pc_o,
output logic [31:0] exe_initial_gp_o,
output logic [31:0] exe_load_address_o,
output logic [31:0] exe_file_size_o,
output logic [31:0] exe_stackpointer_o,
output logic        fastboot_o,
output logic        ram8mb_o
);

localparam bit [4:0] REG_CONTROL    = 5'h0;
localparam bit [4:0] REG_INITIAL_PC = 5'h4;
localparam bit [4:0] REG_INITIAL_GP = 5'h8;
localparam bit [4:0] REG_LOAD_ADDR  = 5'h0C;
localparam bit [4:0] REG_FILE_SIZE  = 5'h10;
localparam bit [4:0] REG_STACK_PTR  = 5'h14;

typedef enum {
    SETUP,
    WRITE,
    READ
} apb_state_t;

apb_state_t apb_state;

logic [31:0]        r_control;
logic [31:0]        r_initial_pc;
logic [31:0]        r_initial_gp;
logic [31:0]        r_load_addr;
logic [31:0]        r_file_size;
logic [31:0]        r_stack_ptr;

assign psx_reset_o          = r_control[0];
assign pause_o              = r_control[1];
assign loadExe_o            = r_control[2];
assign fastboot_o           = r_control[3];
assign ram8mb_o             = r_control[4];
assign exe_initial_pc_o     = r_initial_pc;
assign exe_initial_gp_o     = r_initial_gp;
assign exe_load_address_o   = r_load_addr;
assign exe_file_size_o      = r_file_size;
assign exe_stackpointer_o   = r_stack_ptr;

always_comb begin
    APB_PREADY = 0;
    APB_PSLVERR = 0;

    if (apb_state == WRITE) begin
        if (APB_PSEL && APB_PENABLE && APB_PWRITE) begin
            APB_PREADY = 1;
        end
    end

    if (apb_state == READ) begin
        if (APB_PSEL && APB_PENABLE && !APB_PWRITE) begin
            APB_PREADY = 1;
        end
    end
end


always_ff @(posedge APB_PCLK or negedge APB_PRSTN) begin
    if (~APB_PRSTN) begin
        r_control <= 32'h03; // initial reset and pause
        r_initial_pc <= 0;
        r_initial_gp <= 0;
        r_load_addr <= 0;
        r_file_size <= 0;
        r_stack_ptr <= 0;
    end else begin
        case (apb_state)
        
        SETUP: begin
            if(APB_PSEL && !APB_PENABLE) begin
                if(APB_PWRITE)
                    apb_state <= WRITE;
                else begin
                    apb_state <= READ;
                    case (APB_PADDR)
                        REG_CONTROL:        APB_PRDATA <= r_control;
                        REG_INITIAL_PC:     APB_PRDATA <= r_initial_pc;
                        REG_INITIAL_GP:     APB_PRDATA <= r_initial_gp;
                        REG_LOAD_ADDR:      APB_PRDATA <= r_load_addr;
                        REG_FILE_SIZE:      APB_PRDATA <= r_file_size;
                        REG_STACK_PTR:      APB_PRDATA <= r_stack_ptr;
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
                        REG_CONTROL:        r_control       <= APB_PWDATA;
                        REG_INITIAL_PC:     r_initial_pc    <= APB_PWDATA;
                        REG_INITIAL_GP:     r_initial_gp    <= APB_PWDATA;
                        REG_LOAD_ADDR:      r_load_addr     <= APB_PWDATA;
                        REG_FILE_SIZE:      r_file_size     <= APB_PWDATA;
                        REG_STACK_PTR:      r_stack_ptr     <= APB_PWDATA;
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
    end
end

endmodule
