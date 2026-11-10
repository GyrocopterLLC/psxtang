// On-screen display for the AE350: MiSTer's osd.sv between the frame buffer and the HDMI encoder,
// written through APB (top.sv maps it at APB offset 0x60, AE350 address 0xF800_0060).
//
// Registers (32 bit, APB_PCLK domain):
//   0x00 CTRL  write: [0] select (osd.sv io_osd). Raise it, write a command and its data to DATA,
//                     then drop it (enable / disable take effect when select drops).
//              read:  [0] select, [1] osd_status (menu shown), [31:16] 16'h05D1 (ID)
//   0x04 DATA  write: [15:0] one command or data word (io_din, one io_strobe per write); the
//                     bitmap uses [7:0], the info window commands [11:0]
//
// Commands (MiSTer Main osd.cpp): 0x20 | line (+ 0x08 for the 128 line highres bitmap) then the
// bitmap bytes from that line on (256 bytes per line, one byte = 8 pixel column, bit 0 on top);
// 0x41 enable, 0x40 disable.
//
// Video: osd.sv adds 4 clk_video cycles to pixels and syncs; cx / cy (the frame buffer's pixel
// counters, used by fb_to_hdmi to place the video and data islands) are delayed to match.
// The OSD control registers inside osd.sv cross into clk_video unsynchronized (as on MiSTer): they
// only change when the menu opens, closes or redraws, and osd.sv starts showing the OSD two frames
// after an enable.

module osd_apb #(
    parameter bit [2:0] OSD_COLOR = 3'd1    // background tint inside the OSD box: {R, G, B}
)
(
    input  logic        APB_PCLK,
    input  logic        APB_PRSTN,
    input  logic        APB_PSEL,
    input  logic        APB_PENABLE,
    input  logic        APB_PWRITE,
    input  logic [4:0]  APB_PADDR,      // offset within the 32 byte window
    input  logic [31:0] APB_PWDATA,
    output logic [31:0] APB_PRDATA,

    input  logic        clk_video,
    input  logic [7:0]  r_i,
    input  logic [7:0]  g_i,
    input  logic [7:0]  b_i,
    input  logic        de_i,
    input  logic        hs_i,
    input  logic        vs_i,
    input  logic [10:0] cx_i,
    input  logic [9:0]  cy_i,
    output logic [7:0]  r_o,
    output logic [7:0]  g_o,
    output logic [7:0]  b_o,
    output logic        de_o,
    output logic        hs_o,
    output logic        vs_o,
    output logic [10:0] cx_o,
    output logic [9:0]  cy_o
);

localparam bit [4:0] REG_CTRL = 5'h00;
localparam bit [4:0] REG_DATA = 5'h04;

logic        r_select;
logic        r_strobe;
logic [15:0] r_din;
logic        osd_status;

always_ff @(posedge APB_PCLK or negedge APB_PRSTN) begin
    if (!APB_PRSTN) begin
        r_select   <= 1'b0;
        r_strobe   <= 1'b0;
        r_din      <= '0;
        APB_PRDATA <= '0;
    end else begin
        r_strobe <= 1'b0;   // one cycle per DATA write; APB writes are at least 2 cycles apart
        if (APB_PSEL && !APB_PENABLE && !APB_PWRITE)
            APB_PRDATA <= (APB_PADDR == REG_CTRL) ? {16'h05D1, 14'd0, osd_status, r_select} : 32'd0;
        if (APB_PSEL && APB_PENABLE && APB_PWRITE) begin
            case (APB_PADDR)
                REG_CTRL: r_select <= APB_PWDATA[0];
                REG_DATA: begin
                    r_din    <= APB_PWDATA[15:0];
                    r_strobe <= 1'b1;
                end
                default: ;
            endcase
        end
    end
end

osd #(.OSD_COLOR(OSD_COLOR)) u_osd (
    .clk_sys    (APB_PCLK),
    .io_osd     (r_select),
    .io_strobe  (r_strobe),
    .io_din     (r_din),

    .clk_video  (clk_video),
    .din        ({r_i, g_i, b_i}),
    .de_in      (de_i),
    .vs_in      (vs_i),
    .hs_in      (hs_i),
    .dout       ({r_o, g_o, b_o}),
    .de_out     (de_o),
    .vs_out     (vs_o),
    .hs_out     (hs_o),

    .osd_status (osd_status)
);

// pixel counters, delayed like the pixels (osd.sv: din -> 4 registers -> dout)
logic [10:0] cx_d [4];
logic [9:0]  cy_d [4];
always_ff @(posedge clk_video) begin
    cx_d[0] <= cx_i;
    cy_d[0] <= cy_i;
    for (int i = 1; i < 4; i++) begin
        cx_d[i] <= cx_d[i-1];
        cy_d[i] <= cy_d[i-1];
    end
end
assign cx_o = cx_d[3];
assign cy_o = cy_d[3];

endmodule
