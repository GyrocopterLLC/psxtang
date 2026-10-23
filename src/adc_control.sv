/*
** Continuously triggers the ADC and provides the most recent
** conversion result, reclocked to the input clock domain.
**/



module adc_control
#(
    parameter bit [9:0] ADC_FSCAL = 10'd730,
    parameter bit signed [11:0] ADC_OFFSET = -1180
)
(
input  logic        clk_i,
input  logic        rst_i,
output logic [13:0] data_o,

output logic        adcrstn_o,
output logic        adcreq_o,
output logic [9:0]  fscal_o,
output logic [11:0] offset_o,
input  logic        adcrdy_i,
input  logic [13:0] adcvalue_i
);

assign fscal_o = ADC_FSCAL;
assign offset_o = ADC_OFFSET;
`default_nettype none
typedef enum {
    IDLE,
    WAIT_READY_FALL,
    WAIT_READY_RISE,
    WAIT_STABLE
} adc_state_t;

adc_state_t adc_state;
logic [15:0] adc_timer;

logic [2:0] adcrdy_cdc;

always_ff @(posedge clk_i) begin
    if(rst_i) begin
        adc_state <= IDLE;
        adc_timer <= '0;
        adcrdy_cdc <= '0;
        adcrstn_o <= 1'b0;
        adcreq_o <= 1'b0;
    end else begin
        adcrdy_cdc <= {adcrdy_cdc[1:0], adcrdy_i};

        case(adc_state)
        IDLE: begin
            if(adc_timer < 16'h00FF)
                adcrstn_o <= 1'b0;
            else
                adcrstn_o <= 1'b1;

            // perform a dummy conversion
            if(adc_timer == 16'h4000)
                adcreq_o <= 1'b1;
            if(adc_timer == 16'h4050)
                adcreq_o <= 1'b0;

            if(adc_timer == 16'hFFFF) begin
                if(adcrdy_i) begin
                    adc_state <= WAIT_READY_FALL;
                    adcreq_o <= 1'b1;
                end
            end else begin
                adc_timer <= adc_timer + 16'd1;
            end
        end
        WAIT_READY_FALL: begin
            if ( adcrdy_cdc[2] && (!adcrdy_cdc[1]) ) begin // falling edge
                adc_state <= WAIT_READY_RISE;
                adcreq_o <= 1'b0;
            end
        end
        WAIT_READY_RISE: begin
            if ( (!adcrdy_cdc[2]) && adcrdy_cdc[1] ) begin // rising edge
                adc_state <= WAIT_STABLE;
                adc_timer <= 16'hFFF0;
            end
        end

        WAIT_STABLE: begin
            if(adc_timer == 16'hFFFF) begin
                adc_state <= WAIT_READY_FALL;
                adcreq_o <= 1'b1;
                data_o <= adcvalue_i;
            end else
                adc_timer <= adc_timer + 16'd1;
        end
    endcase
    end
end

endmodule

`default_nettype wire
