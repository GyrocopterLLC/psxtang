module apb_psx_control
(
input  logic        APB_PCLK,
input  logic        APB_PRSTN,
input  logic        APB_PENABLE,
input  logic        APB_PSEL,
input  logic [5:0]  APB_PADDR,    // offset within the 64 byte window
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
output logic        ram8mb_o,

// controller ports: see REG_PADn_STATE / REG_PADn_ANALOG below (APB_PCLK domain, levels)
output logic [31:0] pad1_state_o,
output logic [31:0] pad1_analog_o,
output logic [31:0] pad2_state_o,
output logic [31:0] pad2_analog_o,

// memory cards: see REG_MEMCARD
output logic        memcard1_available_o,
output logic        memcard2_available_o,
input  logic        memcard1_written_i,     // APB_PCLK domain pulse: the PSX wrote card 1 data
input  logic        memcard2_written_i
);

localparam bit [5:0] REG_CONTROL    = 6'h00;
localparam bit [5:0] REG_INITIAL_PC = 6'h04;
localparam bit [5:0] REG_INITIAL_GP = 6'h08;
localparam bit [5:0] REG_LOAD_ADDR  = 6'h0C;
localparam bit [5:0] REG_FILE_SIZE  = 6'h10;
localparam bit [5:0] REG_STACK_PTR  = 6'h14;
// Controller ports. PADn_STATE: [15:0] buttons, 1 = pressed, in the order the pad sends them
// (Select, L3, R3, Start, Up, Right, Down, Left, L2, R2, L1, R1, Triangle, Circle, Cross, Square);
// [27:16] the joypad_t port fields in record order (PadPortEnable, PadPortDigital, PadPortAnalog,
// PadPortMouse, PadPortGunCon, PadPortNeGcon, PadPortJustif, PadPortDS, PadPortStick, PadPortPopn,
// WheelMap, ToggleDS). PADn_ANALOG: signed axes, 0 = centre: [7:0] left X, [15:8] left Y,
// [23:16] right X, [31:24] right Y.
localparam bit [5:0] REG_PAD1_STATE  = 6'h18;
localparam bit [5:0] REG_PAD1_ANALOG = 6'h1C;
localparam bit [5:0] REG_PAD2_STATE  = 6'h20;
localparam bit [5:0] REG_PAD2_ANALOG = 6'h24;
// Memory cards. The card images live in DDR3 (AE350 addresses 0x0810_0000 card 1, 0x0820_0000 card 2,
// 128 KB each) and are read / written there directly by the AE350.
// [0] card 1 inserted, [1] card 2 inserted (rw). [8] card 1 written since cleared, [9] card 2 (ro,
// write 1 to clear).
localparam bit [5:0] REG_MEMCARD     = 6'h28;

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
logic [31:0]        r_pad1_state;
logic [31:0]        r_pad1_analog;
logic [31:0]        r_pad2_state;
logic [31:0]        r_pad2_analog;
logic [1:0]         r_mc_available;
logic [1:0]         r_mc_dirty;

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
assign pad1_state_o         = r_pad1_state;
assign pad1_analog_o        = r_pad1_analog;
assign pad2_state_o         = r_pad2_state;
assign pad2_analog_o        = r_pad2_analog;
assign memcard1_available_o = r_mc_available[0];
assign memcard2_available_o = r_mc_available[1];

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
        r_pad1_state <= 0;     // no controllers until firmware reports one
        r_pad1_analog <= 0;
        r_pad2_state <= 0;
        r_pad2_analog <= 0;
        r_mc_available <= 2'b00;   // no cards until firmware has loaded them
        r_mc_dirty <= 2'b00;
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
                        REG_PAD1_STATE:     APB_PRDATA <= r_pad1_state;
                        REG_PAD1_ANALOG:    APB_PRDATA <= r_pad1_analog;
                        REG_PAD2_STATE:     APB_PRDATA <= r_pad2_state;
                        REG_PAD2_ANALOG:    APB_PRDATA <= r_pad2_analog;
                        REG_MEMCARD:        APB_PRDATA <= {22'd0, r_mc_dirty, 6'd0, r_mc_available};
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
                        REG_PAD1_STATE:     r_pad1_state    <= APB_PWDATA;
                        REG_PAD1_ANALOG:    r_pad1_analog   <= APB_PWDATA;
                        REG_PAD2_STATE:     r_pad2_state    <= APB_PWDATA;
                        REG_PAD2_ANALOG:    r_pad2_analog   <= APB_PWDATA;
                        REG_MEMCARD: begin
                            r_mc_available <= APB_PWDATA[1:0];
                            r_mc_dirty     <= r_mc_dirty & ~APB_PWDATA[9:8];
                        end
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

        // after the register write, so a card write in the same cycle as a clear is not lost
        if (memcard1_written_i) r_mc_dirty[0] <= 1'b1;
        if (memcard2_written_i) r_mc_dirty[1] <= 1'b1;
    end
end

endmodule
