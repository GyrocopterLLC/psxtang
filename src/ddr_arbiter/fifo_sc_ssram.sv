// Single clock, first word fall through FIFO in distributed RAM (shadow SRAM).
//
// Built around one occupancy counter: every flag is decoded from the number of words stored, and
// the read and write positions are plain wrapping indexes that are never compared with each other.
//
// Timing, counted in clock edges:
// - a push or pop updates Wnum, Full, Almost_Full and Almost_Empty on the same edge
// - a word pushed into an empty FIFO is on Q, with Empty low, one edge after it was stored
// - after a pop, Q already shows the following word (if it was stored before that edge)
// - Q keeps its last value while the FIFO is empty
// - pushes while Full and pops while Empty are ignored
//
// DEPTH must be a power of two. Reset is asynchronous, active high.

module fifo_sc_ssram #(
    parameter int DSIZE = 32,
    parameter int DEPTH = 128,
    parameter int ASIZE = $clog2(DEPTH)
) (
    input  logic             Clk,
    input  logic             Reset,

    // push side
    input  logic             WrEn,
    input  logic [DSIZE-1:0] Data,
    output logic             Full,

    // pop side
    input  logic             RdEn,
    output logic [DSIZE-1:0] Q,
    output logic             Empty,

    // fill level, and flags with separate set and clear thresholds
    output logic [  ASIZE:0] Wnum,
    input  logic [ASIZE-1:0] AlmostEmptySetTh,
    input  logic [ASIZE-1:0] AlmostEmptyClrTh,
    input  logic [ASIZE-1:0] AlmostFullSetTh,
    input  logic [ASIZE-1:0] AlmostFullClrTh,
    output logic             Almost_Empty,
    output logic             Almost_Full
);

    typedef logic [ASIZE-1:0] index_t;
    typedef logic [  ASIZE:0] level_t;

    logic [DSIZE-1:0] storage [0:DEPTH-1]  /* synthesis syn_ramstyle = "distributed_ram" */;

    logic   push, pop;
    level_t level;        // words stored
    level_t level_kept;   // words left after this cycle's pop, without this cycle's push
    level_t level_new;    // words stored after this edge
    index_t tail;         // where the next push goes
    index_t head;         // oldest word
    index_t head_after;   // always head + 1, registered so the RAM address is only a 2:1 mux
    index_t fetch;        // word to show on Q next

    assign push = WrEn && !Full;
    assign pop  = RdEn && !Empty;

    always_comb begin
        level_kept = level;
        if (pop) level_kept = level - level_t'(1);
        level_new = level_kept;
        if (push) level_new = level_kept + level_t'(1);
    end

    assign fetch = pop ? head_after : head;
    assign Wnum  = level;

    // storage
    always_ff @(posedge Clk) begin
        if (push) storage[tail] <= Data;
    end

    // positions and level
    always_ff @(posedge Clk or posedge Reset) begin
        if (Reset) begin
            level      <= '0;
            tail       <= '0;
            head       <= '0;
            head_after <= index_t'(1);
        end else begin
            level <= level_new;
            if (push) tail <= tail + index_t'(1);
            if (pop) begin
                head       <= head_after;
                head_after <= head_after + index_t'(1);
            end
        end
    end

    // Output word. A word being pushed right now is not readable from the RAM yet, so only the words
    // kept from before count: that is what makes Empty fall one edge after the word was stored.
    always_ff @(posedge Clk or posedge Reset) begin
        if (Reset) begin
            Empty <= 1'b1;
            Q     <= '0;
        end else begin
            Empty <= (level_kept == '0);
            if (level_kept != '0) Q <= storage[fetch];
        end
    end

    // level flags
    always_ff @(posedge Clk or posedge Reset) begin
        if (Reset) begin
            Full         <= 1'b0;
            Almost_Full  <= 1'b0;
            Almost_Empty <= 1'b1;
        end else begin
            Full <= (level_new == level_t'(DEPTH));

            if (level_new < level_t'(AlmostFullClrTh)) Almost_Full <= 1'b0;
            else if (level_new >= level_t'(AlmostFullSetTh)) Almost_Full <= 1'b1;

            if (level_new > level_t'(AlmostEmptyClrTh)) Almost_Empty <= 1'b0;
            else if (level_new <= level_t'(AlmostEmptySetTh)) Almost_Empty <= 1'b1;
        end
    end

endmodule
