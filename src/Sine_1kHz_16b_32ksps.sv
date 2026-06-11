module sine_1kHz (
    input logic         clk,
    input logic         clk_ena,
    output logic signed [15:0] audio = 16'd0
);

logic [4:0] sam_pos = 5'd0;

always_ff @(posedge clk) begin
    if (clk_ena) begin
        
        sam_pos <= sam_pos + 5'd1; // wraps at sam_pos == 31

        case(sam_pos)
        0: audio <= 16'(0);
        1: audio <= 16'(6392);
        2: audio <= 16'(12539);
        3: audio <= 16'(18204);
        4: audio <= 16'(23170);
        5: audio <= 16'(27245);
        6: audio <= 16'(30273);
        7: audio <= 16'(32138);
        8: audio <= 16'(32767);
        9: audio <= 16'(32138);
        10: audio <= 16'(30273);
        11: audio <= 16'(27245);
        12: audio <= 16'(23170);
        13: audio <= 16'(18204);
        14: audio <= 16'(12539);
        15: audio <= 16'(6392);
        16: audio <= 16'(0);
        17: audio <= 16'(-6392);
        18: audio <= 16'(-12539);
        19: audio <= 16'(-18204);
        20: audio <= 16'(-23170);
        21: audio <= 16'(-27245);
        22: audio <= 16'(-30273);
        23: audio <= 16'(-32138);
        24: audio <= 16'(-32768);
        25: audio <= 16'(-32138);
        26: audio <= 16'(-30273);
        27: audio <= 16'(-27245);
        28: audio <= 16'(-23170);
        29: audio <= 16'(-18204);
        30: audio <= 16'(-12539);
        31: audio <= 16'(-6392);
        default: audio <= 16'(0);
        endcase
    end
end

endmodule
