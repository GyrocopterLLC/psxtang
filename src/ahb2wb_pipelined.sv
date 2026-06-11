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

assign clk_o = HCLK;
assign HRESP = 1'b0;

logic ahb_trans_in_flight; // one-bit state: if we have already latched an address on previous cycle
logic ahb_queued_write; // cycle after a write address phase has been accepted. here we can 
                        // grab the write data since for AHB its on the cycle after the address
logic ahb_queued_read; // needed only if we are trying to issue a read while stall_i asserted
logic [AW-1:0] latched_address;

always @(posedge HCLK or negedge HRSTN) begin
    if(!HRSTN) begin
        ahb_trans_in_flight <= 0;
    end else begin
        // determine if latching an address cycle
        if(ahb_trans_in_flight == 0) begin
            if(HTRANS[1] && HREADY && HSEL && HREADYOUT) begin
                ahb_trans_in_flight <= 1;
            end
        end else begin // ahb_trans_in_flight == 1
            // once there is a valid data phase (HREADYOUT), then we no longer
            // have an in-flight transaction
            if(HREADYOUT) begin
                if(HTRANS[1] && HREADY && HSEL)
                    // but the data phase could be an address phase too!
                    ahb_trans_in_flight <= 1;
                else
                    ahb_trans_in_flight <= 0;
            end
        end
    end
end

// write is queued in AHB address phase
// we only get the address for the first cycle where HREADYOUT is asserted,
// it's not guaranteed to be held steady

// reads are queued only if stall_i was asserted
always @(posedge HCLK or negedge HRSTN) begin
    if(!HRSTN) begin
        ahb_queued_write <= 0;
        ahb_queued_read <= 0;
        latched_address <= 0;
    end else begin
        if ((HTRANS[1] && HREADY && HSEL && HREADYOUT) && HWRITE) begin
            ahb_queued_write <= 1;
            latched_address <= HADDR;
        end else if(!stall_i) begin
            // keep cyc / stb active as long as there's a stall
            ahb_queued_write <= 0;
        end

        if ((HTRANS[1] && HREADY && HSEL && HREADYOUT) && (!HWRITE) && (stall_i)) begin
            // stalled read transaction
            ahb_queued_read <= 1;
            latched_address <= HADDR;
        end else if(!stall_i) begin
            ahb_queued_read <= 0;
        end
    end
end

// HREADYOUT logic:
// when we don't have a previous address (ahb_trans_in_flight == 0),
// we can accept the address cycle. Regardless if read or write.

// When we do have a previous address, then our HREADYOUT needs to reflect
// the data state.

always @(*) begin
    case (ahb_trans_in_flight)
    0: HREADYOUT = 1;
    1: HREADYOUT = ack_i;
    endcase
end

// AHB reads: 
// issued immediately to wishbone
// AHB writes:
// queued. The data phase of AHB is needed for the write data

// cyc_o needs to be asserted either: as soon as a read transaction comes in, or the cycle after a write transaction
// and it should stay asserted as long as we are waiting on a transaction
// Thankfully the "ahb_trans_in_flight" signal will go high the cycle after a write, and it stays high for the
// whole transaction, so we can just use that.
assign cyc_o = ((HTRANS[1] && HREADY && HSEL && HREADYOUT) && (!HWRITE)) || ahb_trans_in_flight;

// stb_o needs to be asserted just during the read (same cycle as AHB address phase for the read)
// or the cycle after a write so we have write data ready to send
// if read was stalled, continue to hold stb_o high until stall is released
assign stb_o = ((HTRANS[1] && HREADY && HSEL && HREADYOUT) && (!HWRITE)) || ahb_queued_write || ahb_queued_read;

assign we_o = ahb_queued_write;

// wishbone address: latched for writes, passthrough for reads. unless stalled. then use the latched address for reads.
always @(*) begin
    if(ahb_queued_write || ahb_queued_read)
        addr_o = latched_address;
    else
        addr_o = HADDR;
end

assign data_o = HWDATA; // nothing special here, only valid during cyc_o and stb_o and we_o high

assign HRDATA = data_i; // again, no fancy processing. only valid when ACK'ing a read transaction


// NOTE
// assumes a 32 bit bus
// make manual changes below if changing bus width
always @(*) begin
    sel_o = '0;
    case(HSIZE)
    3'b000: // byte
    begin
        sel_o[addr_o[1:0]] = 1;
    end
    3'b001: // half-word
    begin
        sel_o[{addr_o[1], 1'b0}] = 1;
        sel_o[{addr_o[1], 1'b1}] = 1;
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
