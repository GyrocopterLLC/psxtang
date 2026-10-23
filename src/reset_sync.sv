// Reset synchronizer: asynchronous assertion, synchronous de-assertion.
// rst_no goes low immediately when arst_ni goes low, and goes high
// STAGES clock edges after arst_ni goes high, aligned to clk_i.
// The output is safe to use as either an async or a sync reset in the clk_i domain.
module reset_sync
#(
    parameter int STAGES = 3
)
(
    input  logic clk_i,
    input  logic arst_ni,
    output logic rst_no
);

(* syn_preserve = 1 *) logic [STAGES-1:0] sync_r /* synthesis syn_preserve = 1 */;

always_ff @(posedge clk_i or negedge arst_ni) begin
    if(!arst_ni) begin
        sync_r <= '0;
    end else begin
        sync_r <= {sync_r[STAGES-2:0], 1'b1};
    end
end

assign rst_no = sync_r[STAGES-1];

endmodule
