module savestates_stub
#
(
    parameter bit FASTSIM,
    parameter integer SAVETYPESCOUNT = 17,
    parameter integer Softmap_SaveState_ADDR
)

(
    input  logic clk1x,
    input  logic clk2x,
    input  logic clk2xIndex,
    input  logic ce,
    input  logic reset_in,
    output logic reset_out,
    output logic ss_reset,

    input  logic hps_busy,
    input  logic loadExe,

    output logic load_done,
    output logic [3:0] validSStates,

    input  integer savestate_number,
    input  logic increaseSSHeaderCount,
    input  logic save,
    input  logic load,
    input  integer savestate_address,
    output logic savestate_busy,

    input  logic SS_idle,
    input  logic system_paused,
    output logic savestate_pause,
    output logic ddr3_savestate,

    input  logic useSPUSDRAM,

    output logic [31:0] SS_DataWrite,
    output logic [18:0] SS_Adr,
    output logic [SAVETYPESCOUNT-1:0] SS_wren,
    output logic [SAVETYPESCOUNT-1:0] SS_rden,
    input  logic [31:0] SS_DataRead_CPU,
    input  logic [31:0] SS_DataRead_GPU,
    input  logic [31:0] SS_DataRead_GPUTiming,
    input  logic [31:0] SS_DataRead_DMA,
    input  logic [31:0] SS_DataRead_GTE,
    input  logic [31:0] SS_DataRead_JOYPAD,
    input  logic [31:0] SS_DataRead_MDEC,
    input  logic [31:0] SS_DataRead_MEMORY,
    input  logic [31:0] SS_DataRead_TIMER,
    input  logic [31:0] SS_DataRead_SOUND,
    input  logic [31:0] SS_DataRead_IRQ,
    input  logic [31:0] SS_DataRead_SIO,
    input  logic [31:0] SS_DataRead_SCP,
    input  logic [31:0] SS_DataRead_CD,

    input  logic sdram_done,

    output logic loading_savestate,
    output logic saving_savestate,

    input  logic ddr3_BUSY,
    input  logic [63:0] ddr3_DOUT,
    input  logic ddr3_DOUT_READY,
    output logic [ 7:0] ddr3_BURSTCNT,
    output logic [25:0] ddr3_ADDR,
    output logic [63:0] ddr3_DIN,
    output logic [ 7:0] ddr3_BE,
    output logic ddr3_WE,
    output logic ddr3_RD,

    input  logic ram_done,
    input  logic [31:0] ram_data,

    output logic [15:0] SS_SPURAM_dataWrite,
    output logic [18:0] SS_SPURAM_Adr,
    output logic SS_SPURAM_request,
    output logic SS_SPURAM_rnw,
    input  logic [15:0] SS_SPURAM_dataRead,
    input  logic SS_SPURAM_done
);


// unused outputs
assign load_done = 0;
assign validSStates = 0;
assign savestate_busy = 0;
assign savestate_pause = 0;
assign ddr3_savestate = 0;
assign SS_DataWrite = 0;
assign SS_Adr = 0;
assign SS_wren = 0;
assign SS_rden = 0;
assign loading_savestate = 0;
assign saving_savestate = 0;
assign ddr3_BURSTCNT = 0;
assign ddr3_ADDR = 0;
assign ddr3_DIN = 0;
assign ddr3_BE = 0;
assign ddr3_WE = 0;
assign ddr3_RD = 0;
assign SS_SPURAM_dataWrite = 0;
assign SS_SPURAM_Adr = 0;
assign SS_SPURAM_request = 0;
assign SS_SPURAM_rnw = 0;

// reset after startup
// after reset_in goes low:
// - one cycle of nothing
// - one cycle of ss_reset asserted
// - one cycle of reset_intern asserted
logic reset_in_1;
initial begin
    reset_in_1 = 0;
    ss_reset = 0;
    reset_out = 0;
end

always_ff @(posedge clk1x) begin
    reset_in_1 <= reset_in;

    if(reset_in_1 && (~reset_in)) begin
        ss_reset <= 1;
    end

    if (ss_reset) begin
        ss_reset <= 0;
        reset_out <= 1;
    end

    if (reset_out) 
        reset_out <= 0;

end

endmodule
