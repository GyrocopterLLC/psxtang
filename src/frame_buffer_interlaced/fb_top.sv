module frame_buffer_top #(
    // ** Global parameters **
    parameter int BURST_SIZE = 48, // Number of pixels per burst
    // Read bursts buffered ahead of the output (fb_read_control). 6 bursts of 9 words need the 64
    // word output FIFO ((6-1)*9 + 1 + 9 = 55 words) and give the DDR3 5 bursts of display time,
    // about 4 us at 640 wide (8 us at 320) per read. 3 fits a 32 word FIFO (about 1.6 us).
    parameter int PREFETCH_BURSTS = 6,
    parameter int OUT_FIFO_DEPTH = 64, // output FIFO words, a power of 2 (fb_mem_control)
    parameter int PIXEL_SIZE = 24, // Bits per pixel (24 bit = 888 format)
    parameter int MEMORY_WIDTH = 128,  // Memory data word size

    // ** Memory parameters **
    parameter int ADDR_WIDTH = 32, // Memory bus address size
    parameter int MAX_LINE_WIDTH = 9, // Bits needed to describe the number of memory words per line
    parameter int MEM_INCREMENT = 1, // amount to change address in counts of bursts (128bit/16byte)

    // ** Output parameters **
    // CEA-861 standard for 720p
    parameter int VOUT_WIDTH = 1280,
    parameter int VOUT_HEIGHT = 720,
    parameter int VOUT_H_FRONT_PORCH = 110,
    parameter int VOUT_H_SYNC_WIDTH = 40,
    parameter int VOUT_H_BACK_PORCH = 220,
    parameter int VOUT_V_FRONT_PORCH = 5,
    parameter int VOUT_V_SYNC_WIDTH = 5,
    parameter int VOUT_V_BACK_PORCH = 20,
    parameter string BACKGROUND_TYPE = "GRADIENT" // SOLID or GRADIENT
)
(
    input  logic                    rstn_i,

    // ** Video input clock domain **
    input  logic                    vin_clk_i,
    input  logic                    vin_hsync_i,
    input  logic                    vin_vsync_i,
    input  logic                    vin_de_i,
    input  logic                    vin_ce_i,
    input  logic [7:0]              vin_r_i,
    input  logic [7:0]              vin_g_i,
    input  logic [7:0]              vin_b_i,
    input  logic                    vin_il_frame_i, // interlaced frame, alternates when input is interlaced

    input  logic [9:0]              vin_width_i,  // input image width (max: 1024)
    input  logic [8:0]              vin_height_i, // input image height (max: 512)

    // ** Video output clock domain **
    input  logic                    vout_clk_i,
    input  logic [10:0]             vout_width_i,  // output container width (max: 2048)
    input  logic [9:0]              vout_height_i, // output container height (max: 1024)
    // container is the region within the 720p image that contains upscaled video
    input  logic [PIXEL_SIZE-1:0]   vout_bg_color_i, // for solid color background
    output logic                    vout_hsync_o,
    output logic                    vout_vsync_o,
    output logic                    vout_de_o,
    output logic [7:0]              vout_r_o,
    output logic [7:0]              vout_g_o,
    output logic [7:0]              vout_b_o,
    output logic [10:0]             vout_h_count_o, // real pixel output counts
    output logic [9:0]              vout_v_count_o,

    // ** Memory clock domain **
    input  logic                    mem_clk_i,
    input  logic                    mem_busy_i,
    output logic                    mem_wr_en_o,
    output logic                    mem_rd_en_o,
    output logic [ADDR_WIDTH-1:0]   mem_addr_o,
    output logic [MEMORY_WIDTH-1:0] mem_wr_data_o,
    input  logic [MEMORY_WIDTH-1:0] mem_rd_data_i,
    input  logic                    mem_rd_data_valid_i,

    // ** Debug ** (outputs not synchronized: vout_clk and mem_clk domains)
    input  logic                    dbg_clear_i,          // toggle to clear both
    output logic [15:0]             dbg_underrun_lines_o, // output lines shown with missing DDR3 data
    output logic [15:0]             dbg_max_rd_latency_o, // longest read burst latency, mem_clk cycles
    output logic [31:0]             dbg_wr_o              // write side, see fb_mem_control
);

// Video input (write) controller to memory controller
logic                   vin_buf_wr_en;
logic [PIXEL_SIZE-1:0]  vin_buf_data;
logic [9:0]             vin_buf_start_pixel;
logic [9:0]             vin_buf_start_word;
logic [8:0]             vin_buf_line;
logic                   vin_buf_data_ready;
logic                   vin_buf_data_flush;
logic [9:0]             vin_line_length;
logic [1:0]             vin_frame_slot;
logic [1:0]             vin_rd_even_slot;
logic [1:0]             vin_rd_odd_slot;

// Video output (read) controller to memory controller
logic                   vout_buf_data_req;
logic [8:0]             vout_buf_rd_line;
logic [9:0]             vout_buf_rd_pixel;
logic [9:0]             vout_buf_rd_word;
logic                   vout_buf_rd_complete;
logic                   vout_buf_rd_en;
logic                   vout_frame_update;
logic [PIXEL_SIZE-1:0]  vout_buf_rd_data;
logic                   vout_buf_empty;

// Interlaced video detection
// Whenever vin_il_frame_i toggles, set interlaced
// If we have a few (3) frames without toggling,
// deactivate it.
logic [2:0]             il_count;
logic                   ifl1, ifl2;
logic                   ivs1, ivs2;
logic                   i_interlace_active;

always_ff @(posedge vin_clk_i or negedge rstn_i) begin
    if(!rstn_i) begin
        il_count <= '0;
        ifl1 <= '0;
        ifl2 <= '0;
        ivs1 <= '0;
        ivs2 <= '0;
        i_interlace_active <= '0;
    end else begin
        ifl1 <= vin_il_frame_i;
        ifl2 <= ifl1;

        ivs1 <= vin_vsync_i;
        ivs2 <= ivs1;

        if (ifl1 != ifl2) begin
            il_count <= 3'd3;
        end else if((il_count > 3'd0) && (ivs1 && (!ivs2))) begin
            // rising edge vsync with interlaced already on
            il_count <= il_count - 3'd1;
        end

        i_interlace_active <= (il_count > 3'd0);
    end
end

fb_mem_control
#(
    .ADDR_WIDTH(ADDR_WIDTH),
    .MEMORY_WIDTH(MEMORY_WIDTH),
    .PIXEL_SIZE(PIXEL_SIZE),
    .BURST_SIZE(BURST_SIZE),
    .MAX_LINE_WIDTH(MAX_LINE_WIDTH),
    .MEM_INCREMENT(MEM_INCREMENT),
    .OUT_FIFO_DEPTH(OUT_FIFO_DEPTH)
)
memctrl
(
    .rstn_i,

    .mem_clk_i,
    .mem_busy_i,
    .mem_wr_en_o,
    .mem_rd_en_o,
    .mem_addr_o,
    .mem_wr_data_o,
    .mem_rd_data_i,
    .mem_rd_data_valid_i,

    .vin_clk_i,
    .vin_width_i,
    .vin_height_i,
    .vin_buf_wr_en_i(vin_buf_wr_en),
    .vin_buf_data_i(vin_buf_data),
    .vin_buf_start_pixel_i(vin_buf_start_pixel),
    .vin_buf_start_word_i(vin_buf_start_word),
    .vin_buf_line_i(vin_buf_line),
    .vin_buf_data_ready_i(vin_buf_data_ready),
    .vin_buf_data_flush_i(vin_buf_data_flush),
    .vin_line_length_i(vin_line_length),
    .vin_frame_slot_i(vin_frame_slot),
    .vin_rd_even_slot_i(vin_rd_even_slot),
    .vin_rd_odd_slot_i(vin_rd_odd_slot),

    .vout_clk_i,
    .vout_buf_data_req_i(vout_buf_data_req),
    .vout_buf_rd_line_i(vout_buf_rd_line),
    .vout_buf_rd_pixel_i(vout_buf_rd_pixel),
    .vout_buf_rd_word_i(vout_buf_rd_word),
    .vout_buf_rd_complete_o(vout_buf_rd_complete),
    .vout_frame_update_i(vout_frame_update),
    .vout_buf_rd_en_i(vout_buf_rd_en),
    .vout_buf_rd_data_o(vout_buf_rd_data),
    .vout_buf_empty_o(vout_buf_empty),

    .dbg_clear_i,
    .dbg_max_rd_latency_o,
    .dbg_wr_o
);

fb_read_control
#(
    .BURST_SIZE(BURST_SIZE),
    .PREFETCH_BURSTS(PREFETCH_BURSTS),
    .PIXEL_SIZE(PIXEL_SIZE),
    .MEMORY_WIDTH(MEMORY_WIDTH),
    .VOUT_WIDTH(VOUT_WIDTH),
    .VOUT_HEIGHT(VOUT_HEIGHT),
    .VOUT_H_FRONT_PORCH(VOUT_H_FRONT_PORCH),
    .VOUT_H_SYNC_WIDTH(VOUT_H_SYNC_WIDTH),
    .VOUT_H_BACK_PORCH(VOUT_H_BACK_PORCH),
    .VOUT_V_FRONT_PORCH(VOUT_V_FRONT_PORCH),
    .VOUT_V_SYNC_WIDTH(VOUT_V_SYNC_WIDTH),
    .VOUT_V_BACK_PORCH(VOUT_V_BACK_PORCH),
    .BACKGROUND_TYPE(BACKGROUND_TYPE)
)
rdctrl
(
    .rstn_i,

    .vout_clk_i,
    .vout_hsync_o,
    .vout_vsync_o,
    .vout_de_o,
    .vout_r_o,
    .vout_g_o,
    .vout_b_o,

    .vin_width_i,
    .vin_height_i,

    .vout_width_i,
    .vout_height_i,
    .vout_bg_color_i,

    .vout_h_count_o,
    .vout_v_count_o,

    .vout_buf_data_req_o(vout_buf_data_req),
    .vout_buf_rd_line_o(vout_buf_rd_line),
    .vout_buf_rd_pixel_o(vout_buf_rd_pixel),
    .vout_buf_rd_word_o(vout_buf_rd_word),
    .vout_buf_rd_complete_i(vout_buf_rd_complete),
    .vout_frame_update_o(vout_frame_update),
    .vout_buf_rd_en_o(vout_buf_rd_en),
    .vout_buf_rd_data_i(vout_buf_rd_data),
    .vout_buf_empty_i(vout_buf_empty),

    .dbg_clear_i,
    .dbg_underrun_lines_o
);

fb_write_control
#(
    .BURST_SIZE(BURST_SIZE),
    .PIXEL_SIZE(PIXEL_SIZE),
    .MEMORY_WIDTH(MEMORY_WIDTH)
)
wrctrl
(
    .rstn_i,

    .vin_clk_i,
    .vin_hsync_i,
    .vin_vsync_i,
    .vin_de_i,
    .vin_ce_i,
    .vin_r_i,
    .vin_g_i,
    .vin_b_i,

    .vin_interlace_active_i(i_interlace_active),
    .vin_interlaced_frame_i(vin_il_frame_i),

    .vin_width_i,
    .vin_height_i,

    .vin_buf_wr_en_o(vin_buf_wr_en),
    .vin_buf_data_o(vin_buf_data),
    .vin_buf_start_pixel_o(vin_buf_start_pixel),
    .vin_buf_start_word_o(vin_buf_start_word),
    .vin_buf_line_o(vin_buf_line),
    .vin_buf_data_ready_o(vin_buf_data_ready),
    .vin_buf_data_flush_o(vin_buf_data_flush),
    .vin_line_length_o(vin_line_length),

    .vin_frame_slot_o(vin_frame_slot),
    .vin_rd_even_slot_o(vin_rd_even_slot),
    .vin_rd_odd_slot_o(vin_rd_odd_slot)
);

endmodule
