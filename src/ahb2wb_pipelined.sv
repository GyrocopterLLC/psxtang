module ahb2wb_pipelined
#(
    parameter int AW = 32,
    parameter int DW = 32
)

(
    // AHB signals
    input  logic            HCLK,
    input  logic            HRSTN,
    input  logic            HSEL,
    input  logic            HREADY,
    input  logic  [AW-1:0]  HADDR,
    input  logic            HWRITE,
    input  logic  [2:0]     HBURST,
    input  logic  [3:0]     HPROT,
    input  logic  [2:0]     HSIZE,
    input  logic  [1:0]     HTRANS,
    input  logic  [DW-1:0]  HWDATA,
    output logic            HRESP,
    output logic  [DW-1:0]  HRDATA,
    output logic            HREADYOUT,

    // Wishbone B4 (pipelined) signals
    output logic            clk_o,
    output logic            cyc_o,
    output logic            stb_o,
    output logic            we_o,
    output logic [AW-1:0]   addr_o,
    output logic [DW-1:0]   data_o,
    output logic [DW/8-1:0] sel_o,
    input  logic            stall_i,
    input  logic            ack_i,
    input  logic [DW-1:0]   data_i
);

// Timing: on the AE350 EXTS port HREADYOUT goes into the SoC and comes back out
// combinationally on HTRANS / HSEL / HADDR. So nothing on the wishbone side is
// driven from the AHB address phase directly: every request (read or write) is
// registered in the address phase and offered on wishbone in the next cycle, which
// costs reads one HCLK. The wishbone outputs (cyc, stb, we, addr, sel) all come
// from flops; only HWDATA (write data phase) passes straight through.

assign clk_o = HCLK;
assign HRESP = 1'b0;

logic ahb_trans_in_flight; // an accepted address phase whose data phase is not done yet
logic ahb_queued_write;    // write offered on wishbone (stb), until not stalled
logic ahb_queued_read;     // read offered on wishbone (stb), until not stalled
logic [AW-1:0] latched_address;
logic [2:0]    latched_size;

logic ahb_accept;
assign ahb_accept = HTRANS[1] && HREADY && HSEL && HREADYOUT;

always @(posedge HCLK or negedge HRSTN) begin
    if(!HRSTN) begin
        ahb_trans_in_flight <= 0;
    end else begin
        if(ahb_trans_in_flight == 0) begin
            if(ahb_accept)
                ahb_trans_in_flight <= 1;
        end else begin
            // data phase done (HREADYOUT); it may also be the next address phase
            if(HREADYOUT)
                ahb_trans_in_flight <= HTRANS[1] && HREADY && HSEL;
        end
    end
end

// the address and size are only valid in the address phase, keep them for the request
always @(posedge HCLK or negedge HRSTN) begin
    if(!HRSTN) begin
        ahb_queued_write <= 0;
        ahb_queued_read <= 0;
        latched_address <= 0;
        latched_size <= 0;
    end else begin
        if(ahb_accept) begin
            latched_address <= HADDR;
            latched_size <= HSIZE;
        end

        if(ahb_accept && HWRITE)
            ahb_queued_write <= 1;
        else if(!stall_i)
            ahb_queued_write <= 0;

        if(ahb_accept && !HWRITE)
            ahb_queued_read <= 1;
        else if(!stall_i)
            ahb_queued_read <= 0;
    end
end

// HREADYOUT: free when nothing is in flight, otherwise the data phase ends with ack
always @(*) begin
    case (ahb_trans_in_flight)
    0: HREADYOUT = 1;
    1: HREADYOUT = ack_i;
    endcase
end

// cyc covers the whole transfer, from the cycle after the address phase to the ack
assign cyc_o = ahb_trans_in_flight;

// stb is offered the cycle after the address phase and held while stalled
assign stb_o = ahb_queued_write || ahb_queued_read;

assign we_o = ahb_queued_write;

assign addr_o = latched_address;

assign data_o = HWDATA; // AHB write data phase = the cycle stb is offered (held by AHB while not ready)

assign HRDATA = data_i; // only valid when ACK'ing a read transaction


// NOTE
// assumes a 32 bit bus
// make manual changes below if changing bus width
always @(*) begin
    sel_o = '0;
    case(latched_size)
    3'b000: // byte
    begin
        sel_o[latched_address[1:0]] = 1;
    end
    3'b001: // half-word
    begin
        sel_o[{latched_address[1], 1'b0}] = 1;
        sel_o[{latched_address[1], 1'b1}] = 1;
    end
    3'b010: // word
    begin
        sel_o[3:0] = 4'b1111;
    end
    default: begin
        // any other HSIZE is rejected
    end
    endcase
end

endmodule
