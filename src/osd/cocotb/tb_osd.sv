// Test bench for osd_apb: video timing like fb_read_control (blanking first, then the active area
// at the end of each line and frame), an input picture whose blue channel is the constant 8'h81
// (the OSD never outputs that, so a changed blue marks the OSD box), red / green from the pixel
// counters (so the output can be checked against the delayed cx / cy).
module tb_osd #(
    parameter int H_ACTIVE = 1280,
    parameter int H_TOTAL  = 1650,
    parameter int V_ACTIVE = 720,
    parameter int V_TOTAL  = 750
)
(
    input  logic        APB_PCLK,
    input  logic        APB_PRSTN,
    input  logic        APB_PSEL,
    input  logic        APB_PENABLE,
    input  logic        APB_PWRITE,
    input  logic [4:0]  APB_PADDR,
    input  logic [31:0] APB_PWDATA,
    output logic [31:0] APB_PRDATA,

    input  logic        clk_video,
    output logic [7:0]  r_o,
    output logic [7:0]  g_o,
    output logic [7:0]  b_o,
    output logic        de_o,
    output logic        hs_o,
    output logic        vs_o,
    output logic [10:0] cx_o,
    output logic [9:0]  cy_o
);

localparam int H_BLANK = H_TOTAL - H_ACTIVE;
localparam int V_BLANK = V_TOTAL - V_ACTIVE;

logic [10:0] cx = '0;
logic [9:0]  cy = '0;
always_ff @(posedge clk_video) begin
    if (cx == 11'(H_TOTAL - 1)) begin
        cx <= '0;
        cy <= (cy == 10'(V_TOTAL - 1)) ? '0 : cy + 1'b1;
    end else
        cx <= cx + 1'b1;
end

// registered like fb_read_control's outputs: the pixel for counter value n comes with cx = n + 1
logic [7:0] r, g;
logic de, hs, vs;
always_ff @(posedge clk_video) begin
    de <= (cx >= 11'(H_BLANK)) && (cy >= 10'(V_BLANK));
    hs <= (cx >= 11'd8) && (cx < 11'd40);
    vs <= (cy >= 10'd2) && (cy < 10'd5);
    r  <= 8'h80 | cx[6:0];
    g  <= 8'h80 | {1'b0, cy[5:0]};
end

osd_apb #(.OSD_COLOR(3'b101)) dut (
    .APB_PCLK, .APB_PRSTN, .APB_PSEL, .APB_PENABLE, .APB_PWRITE, .APB_PADDR, .APB_PWDATA, .APB_PRDATA,
    .clk_video,
    .r_i(r), .g_i(g), .b_i(8'h81), .de_i(de), .hs_i(hs), .vs_i(vs), .cx_i(cx), .cy_i(cy),
    .r_o, .g_o, .b_o, .de_o, .hs_o, .vs_o, .cx_o, .cy_o
);

endmodule
