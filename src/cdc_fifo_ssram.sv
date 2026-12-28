// Dual clock, first word fall through FIFO in distributed RAM (shadow SRAM).
//
// Each side owns a position counter that is one bit wider than the RAM address, so equal positions
// mean empty and positions DEPTH apart mean full. A position crosses to the other clock domain as a
// registered Gray code through two flip-flops: only one bit changes per step, so a sample taken in
// the middle of a change is either the old or the new position. The far side therefore always sees
// a position that is current or a little old, which errs towards "full" on the write side and
// "empty" on the read side.
//
// Timing:
// - Full and Empty include the push or pop of the cycle before
// - Q and Empty change together; Q shows the oldest word while Empty is low, and keeps its last
//   value while the FIFO is empty
// - Wnum and Rnum are registered once more: they show the level before the latest push or pop
// - pushes while Full and pops while Empty are ignored
// - Reset is asynchronous and may be released at any time: each side leaves reset on its own
//   clock, on the second falling edge
//
// Both sides must have the same width and depth, and the depth must be a power of two. (The size
// parameters stay separate for the sake of the instances.) cdc_fifo.vhd is the same design in VHDL.

module cdc_fifo_ssram #(
    parameter int RD_D_SIZE = 32,
    parameter int WR_D_SIZE = 32,
    parameter int RD_DEPTH  = 512,
    parameter int WR_DEPTH  = 512,
    parameter int RD_A_SIZE = $clog2(RD_DEPTH),
    parameter int WR_A_SIZE = $clog2(WR_DEPTH)
) (
    input  logic                 Reset,

    // write side (WrClk)
    input  logic                 WrClk,
    input  logic                 WrEn,
    input  logic [WR_D_SIZE-1:0] Data,
    output logic                 Full,
    output logic [  WR_A_SIZE:0] Wnum,
    input  logic [WR_A_SIZE-1:0] AlmostFullSetTh,
    input  logic [WR_A_SIZE-1:0] AlmostFullClrTh,
    output logic                 Almost_Full,

    // read side (RdClk)
    input  logic                 RdClk,
    input  logic                 RdEn,
    output logic [RD_D_SIZE-1:0] Q,
    output logic                 Empty,
    output logic [  RD_A_SIZE:0] Rnum,
    input  logic [RD_A_SIZE-1:0] AlmostEmptySetTh,
    input  logic [RD_A_SIZE-1:0] AlmostEmptyClrTh,
    output logic                 Almost_Empty
);

    localparam int AW = WR_A_SIZE;
    localparam logic [AW:0] ONE = 1;
    // Gray codes of two positions DEPTH apart differ in exactly the top two bits
    localparam logic [AW:0] TOP_TWO = {2'b11, {(AW - 1) {1'b0}}};

`ifdef SIM
    initial begin
        if (RD_D_SIZE != WR_D_SIZE || RD_DEPTH != WR_DEPTH || WR_DEPTH != (1 << AW))
            $fatal(1, "cdc_fifo_ssram: both sides need the same size, and a power of two depth");
    end
`endif

    function automatic logic [AW:0] to_gray(input logic [AW:0] pos);
        to_gray = pos ^ (pos >> 1);
    endfunction

    function automatic logic [AW:0] from_gray(input logic [AW:0] code);
        for (int i = 0; i <= AW; i++) from_gray[i] = ^(code >> i);
    endfunction

    logic [WR_D_SIZE-1:0] storage [0:WR_DEPTH-1]  /* synthesis syn_ramstyle = "distributed_ram" */;

    logic [AW:0] wr_code;       // write position, Gray, sent to the read side
    logic [AW:0] rd_code;       // read position, Gray, sent to the write side

    // ------------------------------------------------------------------ write side
    logic [ 1:0] wr_rst_pipe;
    logic        wr_rst;
    logic        push;
    logic [AW:0] wr_pos, wr_pos_new, wr_code_new;
    logic [AW:0] rd_code_meta, rd_code_far;
    logic [AW:0] wr_level;      // before this cycle's push
    logic [AW:0] wr_level_en;   // counting this cycle's write request

    always_ff @(negedge WrClk or posedge Reset) begin
        if (Reset) wr_rst_pipe <= 2'b11;
        else wr_rst_pipe <= wr_rst_pipe << 1;
    end
    assign wr_rst = wr_rst_pipe[1];

    assign push        = WrEn && !Full;
    assign wr_pos_new  = push ? wr_pos + ONE : wr_pos;
    assign wr_code_new = to_gray(wr_pos_new);
    assign wr_level    = wr_pos - from_gray(rd_code_far);
    assign wr_level_en = WrEn ? wr_level + ONE : wr_level;

    always_ff @(posedge WrClk) begin
        if (push) storage[wr_pos[AW-1:0]] <= Data;
    end

    always_ff @(posedge WrClk or posedge wr_rst) begin
        if (wr_rst) begin
            rd_code_meta <= '0;
            rd_code_far  <= '0;
            wr_pos       <= '0;
            wr_code      <= '0;
            Full         <= 1'b0;
            Wnum         <= '0;
            Almost_Full  <= 1'b0;
        end else begin
            rd_code_meta <= rd_code;
            rd_code_far  <= rd_code_meta;
            wr_pos       <= wr_pos_new;
            wr_code      <= wr_code_new;
            Full         <= (wr_code_new == (rd_code_far ^ TOP_TWO));
            Wnum         <= wr_level;
            if (wr_level_en < {1'b0, AlmostFullClrTh}) Almost_Full <= 1'b0;
            else if (wr_level_en >= {1'b0, AlmostFullSetTh}) Almost_Full <= 1'b1;
        end
    end

    // ------------------------------------------------------------------ read side
    logic [ 1:0] rd_rst_pipe;
    logic        rd_rst;
    logic        pop;
    logic        drained;       // nothing left to show after this cycle's pop
    logic [AW:0] rd_pos, rd_pos_new, rd_code_new;
    logic [AW:0] wr_code_meta, wr_code_far;
    logic [AW:0] rd_level;      // before this cycle's pop
    logic [AW:0] empty_set_at, empty_clr_at;

    always_ff @(negedge RdClk or posedge Reset) begin
        if (Reset) rd_rst_pipe <= 2'b11;
        else rd_rst_pipe <= rd_rst_pipe << 1;
    end
    assign rd_rst = rd_rst_pipe[1];

    assign pop         = RdEn && !Empty;
    assign rd_pos_new  = pop ? rd_pos + ONE : rd_pos;
    assign rd_code_new = to_gray(rd_pos_new);
    assign drained     = (rd_code_new == wr_code_far);
    assign rd_level    = from_gray(wr_code_far) - rd_pos;

    // a read request counts as one word less: compare against thresholds one higher
    assign empty_set_at = RdEn ? {1'b0, AlmostEmptySetTh} + ONE : {1'b0, AlmostEmptySetTh};
    assign empty_clr_at = RdEn ? {1'b0, AlmostEmptyClrTh} + ONE : {1'b0, AlmostEmptyClrTh};

    always_ff @(posedge RdClk or posedge rd_rst) begin
        if (rd_rst) begin
            wr_code_meta <= '0;
            wr_code_far  <= '0;
            rd_pos       <= '0;
            rd_code      <= '0;
            Empty        <= 1'b1;
            Q            <= '0;
            Rnum         <= '0;
            Almost_Empty <= 1'b1;
        end else begin
            wr_code_meta <= wr_code;
            wr_code_far  <= wr_code_meta;
            rd_pos       <= rd_pos_new;
            rd_code      <= rd_code_new;
            Empty        <= drained;
            if (!drained) Q <= storage[rd_pos_new[AW-1:0]];
            Rnum <= rd_level;
            if (rd_level > empty_clr_at) Almost_Empty <= 1'b0;
            else if (rd_level <= empty_set_at) Almost_Empty <= 1'b1;
        end
    end

endmodule
