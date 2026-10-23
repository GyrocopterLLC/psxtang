//
// sdram
// Copyright (c) 2015-2019 Sorgelig
//
// Some parts of SDRAM code used from project:
// http://hamsterworks.co.nz/mediawiki/index.php/Simple_SDRAM_Controller
//
// This source file is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published
// by the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This source file is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program.  If not, see <http://www.gnu.org/licenses/>.

module sdram
(
	input              init,        // reset to initialize RAM
	input              clk,         // clock ~100MHz
	input              clk_base,    // clock ~33MHz

	input              SDRAM_EN,    // Set all output SDRAM_* signals to Z ASAP if SDRAM2_EN is 0

	inout  reg [15:0]  SDRAM_DQ,    // 16 bit bidirectional data bus
	output reg [12:0]  SDRAM_A,     // 13 bit multiplexed address bus
	output             SDRAM_DQML,  // two byte masks
	output             SDRAM_DQMH,  //
	output reg  [1:0]  SDRAM_BA,    // two banks
	output             SDRAM_nCS,   // a single chip select
	output             SDRAM_nWE,   // write enable
	output             SDRAM_nRAS,  // row address select
	output             SDRAM_nCAS,  // columns address select
	output             SDRAM_CKE,   // clock enable
	output             SDRAM_CLK,   // clock for chip

	input              refreshForce,
	output             ram_idle,    // used to tell the core a write command on ch2 will be accepted instantly

	input      [26:0]  ch1_addr,    // 25 bit address for 8bit mode. addr[0] = 0 for 16bit mode for correct operations.
	output reg [127:0] ch1_dout,    // data output to cpu
	output reg [31:0]  ch1_dout32,  // data output to cpu
	input      [15:0]  ch1_din,     // data input from cpu
	input              ch1_req,     // request
	input              ch1_rnw,     // 1 - read, 0 - write
	input              ch1_dma,     // 1 - read 128bit for dma
	input      [ 1:0]  ch1_cntDMA,  // count of words-1 for dma read
	input              ch1_cache,   // 1 - read 128bit for cache
	output reg         ch1_ready,
	output reg [ 3:0]  cache_wr,
	output reg [31:0]  cache_data,
	output reg [ 7:0]  cache_addr,
	output reg         dma_wr,
	output reg         dma_reqprocessed,
	output reg [31:0]  dma_data,

	input      [26:0]  ch2_addr,    // 25 bit address for 8bit mode. addr[0] = 0 for 16bit mode for correct operations.
	output reg [31:0]  ch2_dout,    // data output to cpu
	input      [31:0]  ch2_din,     // data input from cpu
	input              ch2_req,     // request
	input              ch2_rnw,     // 1 - read, 0 - write
   input      [3:0]   ch2_be,
	output reg         ch2_ready,

	input      [26:0]  ch3_addr,    // 25 bit address for 8bit mode. addr[0] = 0 for 16bit mode for correct operations.
	output reg [31:0]  ch3_dout,    // data output to cpu
	input      [31:0]  ch3_din,     // data input from cpu
	input              ch3_req,     // request
	input              ch3_rnw,     // 1 - read, 0 - write
	input      [3:0]   ch3_be,
	output reg         ch3_ready,

	input      [26:0]  dmafifo_adr,
	input      [31:0]  dmafifo_data,
	input              dmafifo_empty,
	output reg         dmafifo_read
);

localparam BURST_LENGTH        = 8;
//(BURST_LENGTH == 8) ? 3'b011 : (BURST_LENGTH == 4) ? 3'b010 : (BURST_LENGTH == 2) ? 3'b001 : 3'b000;  // 000=1, 001=2, 010=4, 011=8
// we do 4 bursts of 2 words(16bit) for every read. The reason is that a burst of 8 will wrap inside the page. e.g. reading address 6,7,8,.. is not possible, it will read 6,7,0,.. instead
// as bursts of 2 can be done back-to-back, this does not have any latency or bandwidth penalty compared to full 8 word burst
localparam BURST_CODE          = 3'b001;
localparam ACCESS_TYPE         = 1'b0;     // 0=sequential, 1=interleaved
localparam CAS_LATENCY         = 3'd3;     // 2 for < 100MHz, 3 for >100MHz
localparam OP_MODE             = 2'b00;    // only 00 (standard operation) allowed
localparam NO_WRITE_BURST      = 1'b1;     // 0= write burst enabled, 1=only single access write
localparam MODE                = {3'b000, NO_WRITE_BURST, OP_MODE, CAS_LATENCY, ACCESS_TYPE, BURST_CODE};

localparam sdram_startup_cycles= 14'd12100;// 100us, plus a little more, @ 100MHz
localparam cycles_per_refresh  = 14'd780;  // (64000*100)/8192-1 Calc'd as (64ms @ 100MHz)/8192 rose
localparam startup_refresh_max = 14'b11111111111111;

// SDRAM commands
wire [2:0] CMD_NOP             = 3'b111;
wire [2:0] CMD_ACTIVE          = 3'b011;
wire [2:0] CMD_READ            = 3'b101;
wire [2:0] CMD_WRITE           = 3'b100;
wire [2:0] CMD_PRECHARGE       = 3'b010;
wire [2:0] CMD_AUTO_REFRESH    = 3'b001;
wire [2:0] CMD_LOAD_MODE       = 3'b000;

reg [13:0] refresh_count = startup_refresh_max - sdram_startup_cycles;
reg  [2:0] command;
reg        chip;

localparam STATE_STARTUP = 0;
localparam STATE_WAIT    = 1;
localparam STATE_RW1     = 2;
localparam STATE_RW2     = 3;
localparam STATE_IDLE    = 4;
localparam STATE_IDLE_1  = 5;
localparam STATE_IDLE_2  = 6;
localparam STATE_IDLE_3  = 7;
localparam STATE_IDLE_4  = 8;
localparam STATE_IDLE_5  = 9;
localparam STATE_IDLE_6  = 10;
localparam STATE_IDLE_7  = 11;
localparam STATE_IDLE_8  = 12;
localparam STATE_IDLE_9  = 13;
localparam STATE_RFSH    = 14;

reg clk1xToggle     = 0;
reg clk1xToggle3X   = 0;
reg clk1xToggle3X_1 = 0;
reg clk3xIndex      = 0;

reg ram_idleNext    = 0;

assign ram_idle = ram_idleNext && !ch3_req;

reg [10:0] lastbank;

// ch3 buffered for timing closure
reg [26:0]  ch3buf_addr;
reg [31:0]  ch3buf_din;
reg         ch3buf_rnw;
reg [3:0]   ch3buf_be;

// SDRAM_DQ i/o port
wire [15:0] sdram_dq_in;
reg  [15:0] sdram_dq_out;
reg         sdram_dq_out_en;
reg         sdram_dq_out_en_hold = 0; // sdram_dq_out_en one cycle late, extends the DQ drive past the last write

// SDRAM command and address output port
reg [12:0]  sdram_a_out;     // 13 bit multiplexed address bus
wire        sdram_dqml_out;  // two byte masks
wire        sdram_dqmh_out;  //
reg  [1:0]  sdram_ba_out;    // two banks
wire        sdram_ncs_out;   // a single chip select
wire        sdram_nwe_out;   // write enable
wire        sdram_nras_out;  // row address select
wire        sdram_ncas_out;  // columns address select

assign sdram_ncs_out  = chip;
assign sdram_nras_out = command[2];
assign sdram_ncas_out = command[1];
assign sdram_nwe_out  = command[0];
assign SDRAM_CKE  = 1;
assign {sdram_dqmh_out,sdram_dqml_out} = sdram_a_out[12:11];

always @(posedge clk_base) begin

   ch1_ready <= ch1_ready_ramclock;
	ch2_ready <= ch2_ready_ramclock;
	ch3_ready <= ch3_ready_ramclock;

	dma_reqprocessed <= dma_reqprocessed_ramclock;

   clk1xToggle <= !clk1xToggle;

   ram_idleNext <= 0;
   if (state == STATE_IDLE || state == STATE_IDLE_1 || state == STATE_IDLE_2 || (state == STATE_RW1 && saved_wr) || state == STATE_RW2) begin
      if (refresh_count < (cycles_per_refresh - 14'd16) && !ch1_rq && !ch2_rq && !ch3_rq) begin
         ram_idleNext <= 1;
      end
   end

   if (ch1_ready_ramclock) begin
      ch1_dout32 <= ch1_dout[31:0];
   end

   dma_wr  <= 0;
   dma_ack <= 0;

   if (dma_wr) begin
      if (dma_counter < dma_count) begin
         dma_wr      <= 1;
         dma_counter <= dma_counter + 1'b1;
         if (dma_counter == 0) dma_data <= ch1_dout[ 63:32];
         if (dma_counter == 1) dma_data <= ch1_dout[ 95:64];
         if (dma_counter == 2) dma_data <= ch1_dout[127:96];
      end
   end

   if (dma_done) begin
      dma_ack     <= 1;
      dma_wr      <= 1;
      dma_data    <= ch1_dout[31:0];
      dma_counter <= 0;
      dma_count   <= dma_count_3x;
   end

end

reg ch1_ready_ramclock = 0;
reg ch2_ready_ramclock = 0;
reg ch3_ready_ramclock = 0;
reg refreshForce_1 = 0;

reg cache_buffer      = 0;
reg cache_buffer_next = 0;

reg cache_done_0  = 0;
reg cache_done_1  = 0;
reg cache_done_2  = 0;
reg cache_done_3  = 0;
reg [3:0] cache_wr_next = 0;

reg       dma_buffer    = 0;
reg       dma_done      = 0;
reg       dma_ack       = 0;
reg [1:0] dma_count_3x  = 0;
reg [1:0] dma_count     = 0;
reg [1:0] dma_counter   = 0;
reg       dma_reqprocessed_ramclock = 0;

reg  [3:0] state = STATE_STARTUP;

reg ch1_rq, ch2_rq, ch3_rq, refreshForce_req;
reg saved_wr;
reg saved_128read = 0;

reg [CAS_LATENCY+BURST_LENGTH+1:0] data_ready_delay1, data_ready_delay2, data_ready_delay3;

reg [12:0] cas_addr;
reg [31:0] saved_data;
reg  [3:0] saved_be;
reg [15:0] dq_reg;

reg [1:0] ch;

always @(posedge clk) begin

   clk1xToggle3X   <= clk1xToggle;
   clk1xToggle3X_1 <= clk1xToggle3X;
   clk3xIndex      <= clk1xToggle3X_1 == clk1xToggle;

	ch1_rq <= ch1_rq | (ch1_req & clk3xIndex);
	ch2_rq <= ch2_rq | (ch2_req & clk3xIndex);
	ch3_rq <= ch3_rq | (ch3_req & clk3xIndex);

   ch3buf_addr <= ch3_addr;
   ch3buf_din  <= ch3_din;
   ch3buf_rnw  <= ch3_rnw;
   ch3buf_be   <= ch3_be;

	if (ch1_ready) ch1_ready_ramclock <= 0;
	if (ch2_ready) ch2_ready_ramclock <= 0;
	if (ch3_ready) ch3_ready_ramclock <= 0;

	if (dma_ack) dma_done <= 0;

	if (dma_reqprocessed) dma_reqprocessed_ramclock <= 0;

	dmafifo_read <= 0;

	refreshForce_1 <= refreshForce;
	refreshForce_req <= refreshForce_req | (refreshForce & ~refreshForce_1);

	refresh_count <= refresh_count+1'b1;

	data_ready_delay1 <= data_ready_delay1>>1;
	data_ready_delay2 <= data_ready_delay2>>1;
	data_ready_delay3 <= data_ready_delay3>>1;

	// dq_reg <= SDRAM_DQ;
   dq_reg <= sdram_dq_in;

   cache_wr     <= 0;
   cache_done_0 <= 0;
   cache_done_1 <= 0;
   cache_done_2 <= 0;
   cache_done_3 <= 0;
   if (cache_done_0) begin cache_data <= ch1_dout[ 31: 0]; cache_wr <= cache_wr_next; cache_wr_next <= { cache_wr_next[2:0], 1'b0 }; end
   if (cache_done_1) begin cache_data <= ch1_dout[ 63:32]; cache_wr <= cache_wr_next; cache_wr_next <= { cache_wr_next[2:0], 1'b0 }; end
   if (cache_done_2) begin cache_data <= ch1_dout[ 95:64]; cache_wr <= cache_wr_next; cache_wr_next <= { cache_wr_next[2:0], 1'b0 }; end
   if (cache_done_3) begin cache_data <= ch1_dout[127:96]; cache_wr <= cache_wr_next; cache_wr_next <= { cache_wr_next[2:0], 1'b0 }; end

   if(data_ready_delay1[7]) ch1_dout[ 15: 00]  <= dq_reg;
   if(data_ready_delay1[6]) ch1_dout[ 31: 16]  <= dq_reg;
   if(data_ready_delay1[5]) ch1_dout[ 47: 32]  <= dq_reg;
   if(data_ready_delay1[4]) ch1_dout[ 63: 48]  <= dq_reg;
   if(data_ready_delay1[3]) ch1_dout[ 79: 64]  <= dq_reg;
   if(data_ready_delay1[2]) ch1_dout[ 95: 80]  <= dq_reg;
   if(data_ready_delay1[1]) ch1_dout[111: 96]  <= dq_reg;
   if(data_ready_delay1[0]) ch1_dout[127:112]  <= dq_reg;
   if(data_ready_delay1[6] && ~dma_buffer && ~cache_buffer_next) ch1_ready_ramclock <= 1;
   if(data_ready_delay1[4] && cache_buffer_next)                 ch1_ready_ramclock <= 1;
   if(data_ready_delay1[6] && dma_buffer)                        dma_done <= 1;

   if(data_ready_delay1[7]) cache_buffer_next <= cache_buffer;
   if(data_ready_delay1[6] && cache_buffer_next) cache_done_0 <= 1;
   if(data_ready_delay1[4] && cache_buffer_next) cache_done_1 <= 1;
   if(data_ready_delay1[2] && cache_buffer_next) cache_done_2 <= 1;
   if(data_ready_delay1[0] && cache_buffer_next) cache_done_3 <= 1;

	if(data_ready_delay2[7]) ch2_dout[15:00]    <= dq_reg;
	if(data_ready_delay2[6]) ch2_dout[31:16]    <= dq_reg;
	if(data_ready_delay2[2]) ch2_ready_ramclock <= 1;

	if(data_ready_delay3[7]) ch3_dout[15:00]    <= dq_reg;
	if(data_ready_delay3[6]) ch3_dout[31:16]    <= dq_reg;
	if(data_ready_delay3[2]) ch3_ready_ramclock <= 1;

	// SDRAM_DQ <= 16'bZ;
   sdram_dq_out_en <= 1'b0;
   // the write data goes through the ODELAY but OEN does not, so without this the bus is released
   // before the SDRAM latches the last write word. sdram_dq_out is not cleared, so it stays valid.
   // Read data comes back at least 5 cycles after a write ends, so there is no contention.
   sdram_dq_out_en_hold <= sdram_dq_out_en;

   if (SDRAM_EN) begin

      command <= CMD_NOP;
      case (state)
         STATE_STARTUP: begin
            sdram_a_out    <= 0;
            sdram_ba_out   <= 0;

            if (refresh_count == (startup_refresh_max-64)) chip <= 0;
            if (refresh_count == (startup_refresh_max-32)) chip <= 1;

            // All the commands during the startup are NOPS, except these
            if (refresh_count == startup_refresh_max-63 || refresh_count == startup_refresh_max-31) begin
               // ensure all rows are closed
               command     <= CMD_PRECHARGE;
               sdram_a_out[10] <= 1;  // all banks
               sdram_ba_out    <= 2'b00;
            end
            if (refresh_count == startup_refresh_max-55 || refresh_count == startup_refresh_max-23) begin
               // these refreshes need to be at least tREF (66ns) apart
               command     <= CMD_AUTO_REFRESH;
            end
            if (refresh_count == startup_refresh_max-47 || refresh_count == startup_refresh_max-15) begin
               command     <= CMD_AUTO_REFRESH;
            end
            if (refresh_count == startup_refresh_max-39 || refresh_count == startup_refresh_max-7) begin
               // Now load the mode register
               command     <= CMD_LOAD_MODE;
               sdram_a_out     <= MODE;
            end

            if (!refresh_count) begin
               state   <= STATE_IDLE;
               refresh_count <= 0;
            end
         end

         STATE_IDLE_9: begin
            state <= STATE_IDLE_8;
            if (saved_128read) begin
               cas_addr[8:0] <= cas_addr[8:0] + 2'd2;
            end
         end

         STATE_IDLE_8: begin
            state   <= STATE_IDLE_7;
            if (saved_128read) begin
               command <= CMD_READ;
               sdram_a_out <= cas_addr;
               sdram_a_out[10] <= 1'b0; // no auto precharge, more reads to this row follow
            end
         end

         STATE_IDLE_7: begin
            state <= STATE_IDLE_6;
            if (saved_128read) begin
               cas_addr[8:0] <= cas_addr[8:0] + 2'd2;
            end
         end

         STATE_IDLE_6: begin
            state <= STATE_IDLE_5;
            if (saved_128read) begin
               command <= CMD_READ;
               sdram_a_out <= cas_addr;
               sdram_a_out[10] <= 1'b0; // no auto precharge, more reads to this row follow
            end
         end

         STATE_IDLE_5: begin
            state <= STATE_IDLE_4;
            if (saved_128read) begin
               cas_addr[8:0] <= cas_addr[8:0] + 2'd2;
            end
         end

         STATE_IDLE_4: begin
            state <= STATE_IDLE_3;
            if (saved_128read) begin
               // last read of the 128 bit burst: A10 from cas_addr is set, auto precharge
               // saved_128read stays set until STATE_IDLE so STATE_IDLE_1 can hold off its refresh
               command       <= CMD_READ;
               sdram_a_out       <= cas_addr;
            end
         end

         STATE_IDLE_3: begin
            state <= STATE_IDLE_2;
         end

         STATE_IDLE_2: begin
            state <= STATE_IDLE_1;
         end

         STATE_IDLE_1: begin
            state      <= STATE_IDLE;
            // mask possible refresh to reduce colliding.
            // after a 128 bit read the auto precharge on the last read is still within tRP here,
            // so leave the refresh for STATE_IDLE one cycle later
            if (refresh_count > cycles_per_refresh && !saved_128read) begin
               //------------------------------------------------------------------------
               //-- Start the refresh cycle.
               //-- This tasks tRFC (66ns), so 7 idle cycles are needed @ 120MHz
               //------------------------------------------------------------------------
               state    <= STATE_RFSH;
               command  <= CMD_AUTO_REFRESH;
               chip     <= 0;
               refresh_count <= refresh_count - cycles_per_refresh + 1'd1;
            end
         end

         STATE_RFSH: begin
            state    <= STATE_IDLE_5;
            command  <= CMD_AUTO_REFRESH;
            chip     <= 1;
         end

         STATE_IDLE: begin
            saved_128read <= 0;
            if (refreshForce_req || refresh_count > cycles_per_refresh) begin
               state            <= STATE_RFSH;
               command          <= CMD_AUTO_REFRESH;
               chip             <= 0;
               refreshForce_req <= 0;
               if (refresh_count > cycles_per_refresh)
                  refresh_count <= refresh_count - cycles_per_refresh + 1'd1;
               else
                  refresh_count <= 14'd0;

            end else if(~dmafifo_empty) begin
               {cas_addr[12:9],sdram_ba_out,sdram_a_out,cas_addr[8:0]} <= {2'b00, 1'b0, dmafifo_adr[25:1]};
               chip         <= dmafifo_adr[26];
               saved_data   <= dmafifo_data;
               saved_wr     <= 1'b1;
               saved_be     <= 4'b1111;
               ch           <= 1;
               command      <= CMD_ACTIVE;
               state        <= STATE_WAIT;
               dmafifo_read <= 1'b1;
               lastbank     <= dmafifo_adr[20:10];
            end else if(ch1_req | ch1_rq) begin
               {cas_addr[12:9],sdram_ba_out,sdram_a_out,cas_addr[8:0]} <= {2'b00, 1'b1, ch1_addr[25:1]};
               chip         <= ch1_addr[26];
               saved_data   <= ch1_din;
               saved_wr     <= ~ch1_rnw;
               ch           <= 0;
               ch1_rq       <= 0;
               command      <= CMD_ACTIVE;
               state        <= STATE_WAIT;

               cache_buffer <= ch1_cache;
               cache_addr   <= ch1_addr[11:4];
               if (ch1_addr[3:2] == 2'b00) cache_wr_next <= 4'b0001;
               if (ch1_addr[3:2] == 2'b01) cache_wr_next <= 4'b0010;
               if (ch1_addr[3:2] == 2'b10) cache_wr_next <= 4'b0100;
               if (ch1_addr[3:2] == 2'b11) cache_wr_next <= 4'b1000;

               dma_buffer                <= ch1_dma;
               dma_reqprocessed_ramclock <= ch1_dma;
               dma_count_3x              <= ch1_cntDMA;

               saved_128read <= ch1_dma | ch1_cache;

            end else if(ch2_req | ch2_rq) begin
               {cas_addr[12:9],sdram_ba_out,sdram_a_out,cas_addr[8:0]} <= {~ch2_be[1:0], ch2_rnw, ch2_addr[25:1]};
               chip       <= ch2_addr[26];
               saved_data <= ch2_din;
               saved_wr   <= ~ch2_rnw;
               saved_be   <= ch2_be;
               ch         <= 1;
               ch2_rq     <= 0;
               command    <= CMD_ACTIVE;
               state      <= STATE_WAIT;
               ch2_ready_ramclock <= 1;
            end else if(ch3_rq) begin
               {cas_addr[12:9],sdram_ba_out,sdram_a_out,cas_addr[8:0]} <= {~ch3buf_be[1:0], ch3buf_rnw, ch3buf_addr[25:1]};
               chip       <= ch3buf_addr[26];
               saved_data <= ch3buf_din;
               saved_wr   <= ~ch3buf_rnw;
               saved_be   <= ch3buf_be;
               ch         <= 2;
               ch3_rq     <= 0;
               command    <= CMD_ACTIVE;
               state      <= STATE_WAIT;
            end
         end

         STATE_WAIT: state <= STATE_RW1;
         STATE_RW1: begin
            sdram_a_out <= cas_addr;
            if(saved_wr) begin
               command  <= CMD_WRITE;
               // SDRAM_DQ <= saved_data[15:0];
               sdram_dq_out <= saved_data[15:0];
               sdram_dq_out_en <= 1'b1;
               if(!ch) begin
                  ch1_ready_ramclock  <= 1;
                  state <= STATE_IDLE_2;
               end
               else begin
                  state <= STATE_RW2;
               end
            end
            else begin
               command <= CMD_READ;
               state   <= STATE_IDLE_9;
               // 128 bit reads issue 4 back to back reads to the same row. Auto precharge only on
               // the last one, a read to a bank that is already precharging returns garbage
               if (saved_128read) sdram_a_out[10] <= 1'b0;
                  if(ch == 0) data_ready_delay1[CAS_LATENCY+BURST_LENGTH+1] <= 1;
               else if(ch == 1) data_ready_delay2[CAS_LATENCY+BURST_LENGTH+1] <= 1;
               else             data_ready_delay3[CAS_LATENCY+BURST_LENGTH+1] <= 1;
            end
         end

         STATE_RW2: begin
            if(ch == 1) begin
               sdram_a_out[0]           <= 1;
               command              <= CMD_WRITE;
               // SDRAM_DQ             <= saved_data[31:16];
               sdram_dq_out         <= saved_data[31:16];
               sdram_dq_out_en      <= 1'b1;
               sdram_a_out[12:11]       <= ~saved_be[3:2];
               // loaded unconditionally: saved_data and cas_addr are not used again when the burst
               // ends (STATE_IDLE reloads them), and keeping the bank compare off their CE fixes clk3x setup
               saved_data               <= dmafifo_data;
               cas_addr[8:0]            <= dmafifo_adr[9:1];
               if(~dmafifo_empty && (lastbank == dmafifo_adr[20:10])) begin
                  state             <= STATE_RW1;
                  dmafifo_read      <= 1'b1;
               end else begin
                  state             <= STATE_IDLE_2;
                  sdram_a_out[10]       <= 1;
               end
            end
            else begin
               state                <= STATE_IDLE_2;
               sdram_a_out[10]          <= 1;
               sdram_a_out[0]           <= 1;
               command              <= CMD_WRITE;
               // SDRAM_DQ             <= saved_data[31:16];
               sdram_dq_out         <= saved_data[31:16];
               sdram_dq_out_en      <= 1'b1;
               sdram_a_out[12:11]       <= ~saved_be[3:2];
               ch3_ready_ramclock   <= 1;
            end
         end
      endcase

      if (init) begin
         state <= STATE_STARTUP;
         refresh_count <= startup_refresh_max - sdram_startup_cycles;
      end
   end
	else begin
		sdram_a_out <= 'Z;
		sdram_ba_out <= 'Z;
		command <= 'Z;
		chip <= 'Z;
	end
end

/*
Notes on signal timing:

Originally I had copied the psx_mister version of sdram.v. In that design, all of the signals are
timed exactly with the "clk" (psx clk3x = 101.6064MHz) matching its rising edges. That was
ridiculously unstable for me. Some builds would work fine, some would have random bit errors on
SDRAM reads (or writes, impossible to tell which was wrong), and some would be complete junk.
I first attempted to fix this by placing an iodelay on the clock output. Effectively that made the
command, address, and write data better aligned because it would be then set first, THEN the rising
edge of the clock would come after, and the SDRAM chip should have a stable data line before the
latch edge of the clock.

Cycle:  0                 1                 2                 3                 4                 5
Clock:  /--------\________/--------\________/--------\________/--------\________/--------\________/--------
ClkPin: __/--------\________/--------\________/--------\________/--------\________/--------\________/--------
Data:   x====DAT0=========x====DAT1=========x====DAT2=========x====DAT3=========x====DAT4=========x
Sdram Latch Edge:
          ^ Latches Dat0    ^ Latches Dat1    ^ Latches Dat2    ^ Latches Dat3    ^ Latches Dat4

That worked for a while, then one day it just didn't anymore. Removing big chunks of RTL would fix
it. Even with exactly the same SDRAM controller. But that's not really a fix, now is it? We still
need the other code running on the FPGA.

The working solution appears to be:
- no delay on clock
- output delay on commands and data
- input delay on read data

The output delays are similar to the clock delay from before. But now there's more time for the
data signals to reach their new values before the clock. For example...
If we set a new command on clock cycle = 0, the output is delayed to <ODELAY_VALUE> which is way
less than a clock cycle. Then, we have <clock_cycle - ODELAY_VALUE> time for the output to reach
its final value, and clock rising edge occurs at clock cycle = 1.

Cycle: 0                 1                 2                 3                 4                 5
Clock: /--------\________/--------\________/--------\________/--------\________/--------\________/--------
Data:  --x====DAT0=========x====DAT1=========x====DAT2=========x====DAT3=========x====DAT4=========x
Sdram Latch Edge:        ^ Latches Dat0    ^ Latches Dat1    ^ Latches Dat2    ^ Latches Dat3    ^ Latches Dat4

The read delay didn't make sense to me at first. According to the SDRAM datasheet
(Winbond W9825G6KH-6) there shouldn't be any delay needed. The read data is stable and is supposed
to be read at the clock rising edge. And actually won't be valid until tAC (5ns) after the previous
edge, and only until tOH (3ns) after the current edge. With a 101.6064 MHz clock (9.84ns) that's a
window of 4.84ns before and 3ns after the clock edge. Ideal case, of course.

Cycle: 0                 1                 2                 3                 4                 5
Clock: /--------\________/--------\________/--------\________/--------\________/--------\________/--------
SDRAM Data:      x==D0======x------x==D1======x------x==D2======x------x==D3======x------x==D4======x
Expected latch time:     ^                 ^                 ^                 ^                 ^

Regardless, I had lots of bit errors before I started using a read input delay. The problem is that
the clock I was using the latch incoming data was the same clock I was transmitting to the SDRAM
chip. Problem? Well, there's a propagation delay. The SDRAM would output data on that same clock
edge, but by the time it arrived at the SDRAM it was delayed from when it left the FPGA. And then
the incoming data was delayed again when it propagated back to the FPGA.

(all these waveforms aren't to scale (i mean come on, it's ascii art), but just to show the general idea)

Cycle: 0                 1                 2                 3                 4                 5
Clock:     /--------\________/--------\________/--------\________/--------\________/--------\________/--------
SDRAM Clock:    /--------\________/--------\________/--------\________/--------\________/--------\________/--------
SDRAM Data:               x==D0======x------x==D1======x------x==D2======x------x==D3======x------x==D4======x
FPGA Data:                     x====D0======x----x====D1======x----x====D2======x----x====D3======x----x====D4======x
Clock:     /--------\________/--------\________/--------\________/--------\________/--------\________/--------
FPGA latch time:             ^ missed Dat0     ^ missed Dat1     ^ missed Dat2     ^ missed Dat3     ^ missed Dat4

But now, delay that FPGA input data a little:

FPGA Pin Data:                 x====D0======x----x====D1======x----x====D2======x----x====D3======x----x====D4======x
With IODELAY:                  -----x====D0======x----x====D1======x----x====D2======x----x====D3======x----x====D4======x
Clock:     /--------\________/--------\________/--------\________/--------\________/--------\________/--------\________/--------
FPGA latch time:             ^ no data         ^ valid Dat0      ^ valid Dat1      ^ valid Dat2      ^ valid Dat3      ^ valid Dat4

Data is one cycle delayed, but captured while it's steady. So it's much more stable.

*/

ODDR u_SDRAM_CLK
(
   .D0(1'b1),
   .D1(1'b0),
   .Q0(SDRAM_CLK),
   .Q1(),
   .TX(1'b1),
   .CLK(clk)
);

// experimentally determined delays using super professional method of trying and seeing what works

// IODELAY math:
// base delay with count = 0 is around 250 ps
// each additional count is 12.5 ps
// note that while the count value is 0-255, the actual delay unit range is 1-256
// Examples:
// |   COUNT    |  FIXED DELAY   | ADDITIONAL DELAY   | TOTAL DELAY   |
// |     0      |      250       |        12.5        |     250.0 ps  |
// |    10      |      250       |       137.5        |     387.5 ps  |
// |    35      |      250       |       450.0        |     700.0 ps  |
// |   140      |      250       |      1762.5        |    2012.5 ps  |
// |   190      |      250       |      2387.5        |    2637.5 ps  |
// |   255      |      250       |      3200.0        |    3450.0 ps  |

`define ODELAY_COUNT 140
`define IDELAY_COUNT 255

genvar dqi;
generate
   for (dqi = 0; dqi < 16; dqi = dqi + 1) begin: DQ_IO
      wire dqo_postdelay;
      wire dqi_predelay;

      IODELAY #(
        .C_STATIC_DLY(`ODELAY_COUNT),
        .DYN_DLY_EN("FALSE"),
        .ADAPT_EN("FALSE")
      ) u_dq_out_iodelay
      (
         .DI(sdram_dq_out[dqi]),
         .DO(dqo_postdelay),
         .SDTAP(1'b0),
         .VALUE(1'b0),
         .DLYSTEP(8'b0),
         .DF()
      );
      IODELAY #(
        .C_STATIC_DLY(`IDELAY_COUNT),
        .DYN_DLY_EN("FALSE"),
        .ADAPT_EN("FALSE")
      ) u_dq_in_iodelay
      (
         .DI(dqi_predelay),
         .DO(sdram_dq_in[dqi]),
         .SDTAP(1'b0),
         .VALUE(1'b0),
         .DLYSTEP(8'b0),
         .DF()
      );
      IOBUF u_dq_iobuf
      (
         .IO(SDRAM_DQ[dqi]),
         .I(dqo_postdelay),
         .O(dqi_predelay),
         .OEN(!(sdram_dq_out_en | sdram_dq_out_en_hold))
      );

   end
endgenerate

genvar adri;
generate
  for(adri = 0; adri < 13; adri = adri + 1) begin: ADR_O
    IODELAY #(
      .C_STATIC_DLY(`ODELAY_COUNT),
      .DYN_DLY_EN("FALSE"),
      .ADAPT_EN("FALSE")
    ) u_adr_out_iodelay
    (
      .DI(sdram_a_out[adri]),
      .DO(SDRAM_A[adri]),
      .SDTAP(1'b0),
      .VALUE(1'b0),
      .DLYSTEP(8'b0),
      .DF()
    );
  end
endgenerate

IODELAY #(
  .C_STATIC_DLY(`ODELAY_COUNT),
  .DYN_DLY_EN("FALSE"),
  .ADAPT_EN("FALSE")
) u_BA0_out_iodelay
(
  .DI(sdram_ba_out[0]),
  .DO(SDRAM_BA[0]),
  .SDTAP(1'b0),
  .VALUE(1'b0),
  .DLYSTEP(8'b0),
  .DF()
);

IODELAY #(
  .C_STATIC_DLY(`ODELAY_COUNT),
  .DYN_DLY_EN("FALSE"),
  .ADAPT_EN("FALSE")
) u_BA1_out_iodelay
(
  .DI(sdram_ba_out[1]),
  .DO(SDRAM_BA[1]),
  .SDTAP(1'b0),
  .VALUE(1'b0),
  .DLYSTEP(8'b0),
  .DF()
);

IODELAY #(
  .C_STATIC_DLY(`ODELAY_COUNT),
  .DYN_DLY_EN("FALSE"),
  .ADAPT_EN("FALSE")
) u_dqml_out_iodelay
(
  .DI(sdram_dqml_out),
  .DO(SDRAM_DQML),
  .SDTAP(1'b0),
  .VALUE(1'b0),
  .DLYSTEP(8'b0),
  .DF()
);

IODELAY #(
  .C_STATIC_DLY(`ODELAY_COUNT),
  .DYN_DLY_EN("FALSE"),
  .ADAPT_EN("FALSE")
) u_dqmh_out_iodelay
(
  .DI(sdram_dqmh_out),
  .DO(SDRAM_DQMH),
  .SDTAP(1'b0),
  .VALUE(1'b0),
  .DLYSTEP(8'b0),
  .DF()
);

IODELAY #(
  .C_STATIC_DLY(`ODELAY_COUNT),
  .DYN_DLY_EN("FALSE"),
  .ADAPT_EN("FALSE")
) u_ncs_out_iodelay
(
  .DI(sdram_ncs_out),
  .DO(SDRAM_nCS),
  .SDTAP(1'b0),
  .VALUE(1'b0),
  .DLYSTEP(8'b0),
  .DF()
);

IODELAY #(
  .C_STATIC_DLY(`ODELAY_COUNT),
  .DYN_DLY_EN("FALSE"),
  .ADAPT_EN("FALSE")
) u_nras_out_iodelay
(
  .DI(sdram_nras_out),
  .DO(SDRAM_nRAS),
  .SDTAP(1'b0),
  .VALUE(1'b0),
  .DLYSTEP(8'b0),
  .DF()
);

IODELAY #(
  .C_STATIC_DLY(`ODELAY_COUNT),
  .DYN_DLY_EN("FALSE"),
  .ADAPT_EN("FALSE")
) u_nCAS_out_iodelay
(
  .DI(sdram_ncas_out),
  .DO(SDRAM_nCAS),
  .SDTAP(1'b0),
  .VALUE(1'b0),
  .DLYSTEP(8'b0),
  .DF()
);

IODELAY #(
  .C_STATIC_DLY(`ODELAY_COUNT),
  .DYN_DLY_EN("FALSE"),
  .ADAPT_EN("FALSE")
) u_we_out_iodelay
(
  .DI(sdram_nwe_out),
  .DO(SDRAM_nWE),
  .SDTAP(1'b0),
  .VALUE(1'b0),
  .DLYSTEP(8'b0),
  .DF()
);

endmodule
