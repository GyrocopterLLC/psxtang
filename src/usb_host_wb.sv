// USB 1.1 host controller (full speed and low speed) for usb_fs_phy, with a Wishbone register
// interface for the AE350 (through ahb2wb_pipelined).
//
// The controller runs one transaction at a time: firmware writes the token fields to XFER and the
// hardware sends the token (with CRC5), the DATA packet for SETUP/OUT (payload from the TX FIFO,
// CRC16 appended), waits for and receives the device's response, and ACKs good IN data within the
// USB turnaround time. SOF tokens (full speed) or keep-alive EOPs (low speed) go out every 1 ms,
// and a transaction is only started when it can finish before the next one.
//
// Everything except the register handshake runs on usb_clk_i (48 MHz). A register access from
// the Wishbone side is passed over with a request/acknowledge toggle pair, so each access takes
// a few cycles of both clocks; the data FIFOs never cross clock domains.
//
// Registers (byte offsets; 32 bit accesses, byte enables are ignored):
//  0x00 CTRL     rw  [0] enable PHY  [1] low speed  [2] SOF / keep-alive enable  [3] drive bus
//                    reset (SE0, firmware times it)  [4] IRQ enable for DONE
//                    [5] flush TX FIFO (write 1, self clearing)  [6] flush RX FIFO (same)
//                    [7] IRQ enable for CONN
//  0x04 STATUS   ro  [1:0] line state {D-, D+} (J = 01 full speed, 10 low speed; 00 = SE0 /
//                    nothing attached)  [2] transaction busy  [3] device connected (see below)
//                    [4] it is low speed (D- pulled up)  [26:16] current frame number
//                    [31] 1: this controller has the connect detector
//  0x08 IRQ      rw1c [0] DONE: a transaction finished (RESULT is valid)
//                    [1] CONN: STATUS[3] changed (also set by a disconnect and reconnect that
//                    happened between two reads)
//  0x0C XFER     rw  writing starts a transaction (ignored while another one is queued or on
//                    the bus; taken during a SOF / keep-alive and started after it):
//                    [6:0] device address  [10:7] endpoint  [13:12] type 0 SETUP, 1 OUT, 2 IN
//                    [14] DATA1 instead of DATA0 for the SETUP/OUT data packet
//                    [22:16] SETUP/OUT payload length (0..64), taken from the TX FIFO
//  0x10 RESULT   ro  [7:0] PID received (ACK D2, NAK 5A, STALL 1E, DATA0 C3, DATA1 4B; 0 = none)
//                    [8] timeout (no response)  [9] CRC16 error  [10] receive error (PHY error,
//                    bad PID check)  [11] overflow (more than 64 bytes)  [22:16] IN payload length
//  0x14 TXDATA   wo  [7:0] push a byte into the TX FIFO (64 bytes)
//  0x18 RXDATA   ro  [7:0] next IN payload byte, popped by the read  [8] byte was valid
//  0x1C FIFOS    ro  [6:0] TX FIFO count  [22:16] RX FIFO count
//
// Connect detection (USB 2.0 7.1.7.3): with the bus not driven by us, SE0 held for 2.5 us
// (TDDIS) is a disconnect, and D+ or D- held high for 2.5 us (TDCNN) a connect. EOPs (at most
// 1.3 us at low speed) and our own SOF, keep-alive, bus reset and packets do not count. It runs
// all the time, so firmware no longer has to sample the line between transactions.
//
// The RX FIFO is cleared when an IN transaction starts. IN data is ACKed whatever its DATA0/1
// PID (the host must); checking the data toggle is up to firmware.

module usb_host_wb #(
    parameter int USB_CLK_MHZ = 48      // usb_fs_phy supports 48 (and 36/60) MHz
)(
    // Wishbone (pipelined, one outstanding access, as driven by ahb2wb_pipelined)
    input  logic        wb_clk_i,
    input  logic        wb_rst_i,
    input  logic        wb_cyc_i,
    input  logic        wb_stb_i,
    input  logic        wb_we_i,
    input  logic [4:0]  wb_adr_i,       // byte address bits [4:0] within the block
    input  logic [31:0] wb_dat_i,
    output logic        wb_stall_o,
    output logic        wb_ack_o,
    output logic [31:0] wb_dat_o,
    output logic        irq_o,          // wb_clk_i domain, level

    // USB
    input  logic        usb_clk_i,
    input  logic        usb_rst_i,
    inout  wire         usb_dp_io,
    inout  wire         usb_dn_io
);

    //-------------------------------------------------------------------------
    // Register access handshake, Wishbone side
    //-------------------------------------------------------------------------
    logic        req_tgl = 1'b0;    // toggled for each access
    logic        ack_tgl_usb = 1'b0;
    logic [2:0]  ack_sync = '0;
    logic        wb_busy = 1'b0;
    logic        cmd_we;
    logic [2:0]  cmd_reg;
    logic [31:0] cmd_wdata;
    logic [31:0] rdata_usb;         // usb domain, stable when ack_tgl_usb toggles

    assign wb_stall_o = wb_busy;

    always_ff @(posedge wb_clk_i) begin
        ack_sync <= {ack_sync[1:0], ack_tgl_usb};
        wb_ack_o <= 1'b0;
        if (wb_rst_i) begin
            wb_busy <= 1'b0;
        end else if (!wb_busy) begin
            if (wb_cyc_i && wb_stb_i) begin
                wb_busy   <= 1'b1;
                cmd_we    <= wb_we_i;
                cmd_reg   <= wb_adr_i[4:2];
                cmd_wdata <= wb_dat_i;
                req_tgl   <= ~req_tgl;
            end
        end else if (ack_sync[2] ^ ack_sync[1]) begin
            wb_busy  <= 1'b0;
            wb_ack_o <= 1'b1;
            wb_dat_o <= rdata_usb;
        end
    end

    //-------------------------------------------------------------------------
    // Register access handshake, USB side
    //-------------------------------------------------------------------------
    logic [2:0] req_sync = '0;
    logic       req_pulse;

    always_ff @(posedge usb_clk_i)
        req_sync <= {req_sync[1:0], req_tgl};
    assign req_pulse = req_sync[2] ^ req_sync[1];

    //-------------------------------------------------------------------------
    // Timing constants (in usb_clk_i cycles)
    //-------------------------------------------------------------------------
    localparam int FRAME_CYCLES = USB_CLK_MHZ * 1000;   // 1 ms
    localparam int FS_BIT       = USB_CLK_MHZ / 12;
    localparam int LS_BIT       = USB_CLK_MHZ * 2 / 3;  // USB_CLK_MHZ / 1.5

    //-------------------------------------------------------------------------
    // Registers
    //-------------------------------------------------------------------------
    logic        ctrl_enable = 1'b0, ctrl_low_speed = 1'b0, ctrl_sof_en = 1'b0;
    logic        ctrl_bus_reset = 1'b0, ctrl_irq_en = 1'b0, ctrl_conn_irq_en = 1'b0;
    logic        irq_done = 1'b0;
    logic [22:0] xfer_q = '0;
    logic [22:0] result_q = '0;
    logic [10:0] frame_num = '0;

    // decoded XFER fields
    logic [6:0]  x_addr;
    logic [3:0]  x_endp;
    logic [1:0]  x_type;
    logic        x_data1;
    logic [6:0]  x_len;
    assign x_addr  = xfer_q[6:0];
    assign x_endp  = xfer_q[10:7];
    assign x_type  = xfer_q[13:12];
    assign x_data1 = xfer_q[14];
    assign x_len   = xfer_q[22:16];

    localparam logic [1:0] T_SETUP = 2'd0, T_OUT = 2'd1, T_IN = 2'd2;

    localparam logic [7:0] PID_OUT   = 8'hE1, PID_IN    = 8'h69, PID_SOF   = 8'hA5,
                           PID_SETUP = 8'h2D, PID_DATA0 = 8'hC3, PID_DATA1 = 8'h4B,
                           PID_ACK   = 8'hD2;

    //-------------------------------------------------------------------------
    // FIFOs (64 bytes each, first word fall-through)
    //-------------------------------------------------------------------------
    logic [7:0] tx_mem [0:63];
    logic [6:0] tx_wptr = '0, tx_rptr = '0;
    logic [6:0] tx_count;
    logic       tx_push, tx_pop, tx_flush;
    logic [7:0] tx_push_data;
    assign tx_count = tx_wptr - tx_rptr;

    always_ff @(posedge usb_clk_i) begin
        if (tx_push && tx_count != 7'd64) begin
            tx_mem[tx_wptr[5:0]] <= tx_push_data;
            tx_wptr <= tx_wptr + 1'b1;
        end
        if (tx_pop && tx_count != 0)
            tx_rptr <= tx_rptr + 1'b1;
        if (tx_flush)
            tx_rptr <= tx_wptr + (tx_push && tx_count != 7'd64 ? 7'd1 : 7'd0);
    end

    logic [7:0] rx_mem [0:63];
    logic [6:0] rx_wptr = '0, rx_rptr = '0;
    logic [6:0] rx_count;
    logic       rx_push, rx_pop, rx_flush;
    logic [7:0] rx_push_data;
    assign rx_count = rx_wptr - rx_rptr;

    always_ff @(posedge usb_clk_i) begin
        if (rx_flush) begin
            rx_rptr <= rx_wptr;
        end else begin
            if (rx_push && rx_count != 7'd64) begin
                rx_mem[rx_wptr[5:0]] <= rx_push_data;
                rx_wptr <= rx_wptr + 1'b1;
            end
            if (rx_pop && rx_count != 0)
                rx_rptr <= rx_rptr + 1'b1;
        end
    end

    //-------------------------------------------------------------------------
    // PHY
    //-------------------------------------------------------------------------
    logic [7:0] utmi_data_out;
    logic       utmi_txvalid = 1'b0;
    logic [7:0] utmi_data_in;
    logic       utmi_txready, utmi_rxvalid, utmi_rxactive, utmi_rxerror;
    logic [1:0] utmi_linestate;
    logic [1:0] line_rx;            // the bus as received, also while we drive it
    logic       tx_active;
    logic       keepalive = 1'b0;

    usb_fs_phy #(.CLK_FREQ(USB_CLK_MHZ)) u_phy (
        .clk_i              (usb_clk_i),
        .rst_i              (usb_rst_i),
        .utmi_data_out_i    (utmi_data_out),
        .utmi_txvalid_i     (utmi_txvalid),
        .utmi_op_mode_i     (2'b00),
        // 00 holds the PHY idle; 01 full speed; 10 low speed
        .utmi_xcvrselect_i  (!ctrl_enable ? 2'b00 : ctrl_low_speed ? 2'b10 : 2'b01),
        // must stay 1: with 0 the transceiver drives D+ and D- low
        .utmi_termselect_i  (1'b1),
        .usb_reset_assert_i (ctrl_bus_reset | keepalive),
        .utmi_data_in_o     (utmi_data_in),
        .utmi_txready_o     (utmi_txready),
        .utmi_rxvalid_o     (utmi_rxvalid),
        .utmi_rxactive_o    (utmi_rxactive),
        .utmi_rxerror_o     (utmi_rxerror),
        .utmi_linestate_o   (utmi_linestate),
        .usb_line_rx_o      (line_rx),
        .usb_tx_active_o    (tx_active),
        .usb_dp_io          (usb_dp_io),
        .usb_dn_io          (usb_dn_io)
    );

    //-------------------------------------------------------------------------
    // Connect / disconnect detection
    //-------------------------------------------------------------------------
    localparam int TDET_CYCLES = USB_CLK_MHZ * 5 / 2;   // 2.5 us
    logic [$clog2(TDET_CYCLES + 1)-1:0] det_cnt = '0;
    logic [1:0] det_line = 2'b00;   // the line state being timed
    logic       conn = 1'b0, conn_ls = 1'b0, conn_chg = 1'b0;
    logic       conn_chg_clr;       // IRQ write, register block
    logic       det_held, det_disc, det_conn;

    // det_line has been on the released bus for 2.5 us
    assign det_held = !tx_active && line_rx == det_line && det_cnt == TDET_CYCLES[$bits(det_cnt)-1:0];
    assign det_disc = det_held && det_line == 2'b00 && conn;
    assign det_conn = det_held && (det_line == 2'b01 || det_line == 2'b10) && !conn;

    always_ff @(posedge usb_clk_i) begin
        if (tx_active || line_rx != det_line) begin
            // our own drive, or the line moved: time it again from here
            det_line <= line_rx;
            det_cnt  <= '0;
        end else if (!det_held) begin
            det_cnt <= det_cnt + 1'b1;
        end
        if (det_disc) begin
            conn <= 1'b0;
        end else if (det_conn) begin
            conn    <= 1'b1;
            conn_ls <= det_line[1];
        end
        // a change wins over a clear in the same cycle
        if (det_disc || det_conn)
            conn_chg <= 1'b1;
        else if (conn_chg_clr)
            conn_chg <= 1'b0;
        if (usb_rst_i) begin
            det_cnt  <= '0;
            conn     <= 1'b0;
            conn_chg <= 1'b0;
        end
    end

    //-------------------------------------------------------------------------
    // CRCs (LSB first, as sent on the wire)
    //-------------------------------------------------------------------------
    // CRC5 over the 11 bits of a token (address + endpoint, or frame number), already inverted
    function automatic logic [4:0] crc5(input logic [10:0] d);
        logic [4:0] c;
        c = 5'h1F;
        for (int i = 0; i < 11; i++)
            c = ((c[0] ^ d[i]) ? 5'h14 : 5'h00) ^ (c >> 1);
        return ~c;
    endfunction

    // one byte step of CRC16 (polynomial 0x8005, reflected 0xA001); start 0xFFFF, send ~crc
    // low byte first; over a received payload plus its CRC the result is 0xB001
    function automatic logic [15:0] crc16_byte(input logic [15:0] c, input logic [7:0] d);
        for (int i = 0; i < 8; i++)
            c = ((c[0] ^ d[i]) ? 16'hA001 : 16'h0000) ^ (c >> 1);
        return c;
    endfunction

    //-------------------------------------------------------------------------
    // Frame timer: SOF (full speed) or keep-alive (low speed) every 1 ms
    //-------------------------------------------------------------------------
    logic [$clog2(FRAME_CYCLES)-1:0] frame_timer = '0;
    logic sof_pending = 1'b0;
    logic sof_clear;

    always_ff @(posedge usb_clk_i) begin
        if (!ctrl_enable || !ctrl_sof_en) begin
            frame_timer <= '0;
            sof_pending <= 1'b0;
        end else begin
            if (frame_timer == FRAME_CYCLES - 1) begin
                frame_timer <= '0;
                sof_pending <= 1'b1;
            end else begin
                frame_timer <= frame_timer + 1'b1;
            end
            if (sof_clear)
                sof_pending <= 1'b0;
        end
    end

    // A transaction may only start this long before the next SOF: worst case token, data packet
    // with bit stuffing (64 bytes full speed, 8 bytes low speed), handshake and the gaps
    localparam int FS_GUARD = 1000 * FS_BIT;
    localparam int LS_GUARD = 400 * LS_BIT;
    logic start_allowed;
    assign start_allowed = !ctrl_sof_en ||
        (frame_timer < FRAME_CYCLES - (ctrl_low_speed ? LS_GUARD : FS_GUARD));

    //-------------------------------------------------------------------------
    // Transaction engine
    //-------------------------------------------------------------------------
    typedef enum logic [3:0] {
        S_IDLE,
        S_KEEPALIVE,        // low speed: SE0 for two bit times instead of SOF
        S_TX,               // sending a packet through the PHY
        S_TX_GAP,           // waiting for the EOP and the inter packet gap
        S_RX_WAIT,          // waiting for the device's packet
        S_RX,               // receiving it
        S_ACK_GAP,          // gap before the host ACK of IN data
        S_RX_GAP,           // rest of the device's EOP and the gap before the next host packet
        S_DONE
    } state_t;
    state_t state = S_IDLE;

    typedef enum logic [1:0] { P_TOKEN, P_DATA, P_ACK } pkt_t;
    pkt_t        pkt;               // packet being sent
    logic        pkt_is_sof;
    logic [6:0]  tx_idx;            // byte index within the packet
    logic [6:0]  tx_last;           // index of the last byte
    logic [15:0] tx_crc;
    logic [7:0]  tok_pid;
    logic [10:0] tok_bits;          // address + endpoint, or frame number
    logic [4:0]  tok_crc;
    logic [15:0] wait_cnt;
    logic        start_req = 1'b0;  // XFER written, waiting for a start window

    // The engine is sending a SOF or low speed keep-alive, not a transaction. An XFER write is taken
    // then too and waits in start_req: it used to be accepted only in S_IDLE and was dropped without
    // a trace when it landed during the 1 ms SOF, so the firmware waited for a DONE that never came.
    logic        sof_busy;
    assign sof_busy = (state == S_KEEPALIVE) || ((state == S_TX || state == S_TX_GAP) && pkt_is_sof);

    logic [7:0]  rx_pid;
    logic [6:0]  rx_bytes;          // bytes after the PID
    logic [15:0] rx_crc;
    logic [7:0]  rx_hold0, rx_hold1;    // last two bytes, they may be the CRC
    logic        rx_err, rx_overflow, rx_timeout;
    logic        rxactive_q = 1'b0;

    logic [15:0] bit_cycles;
    assign bit_cycles = ctrl_low_speed ? LS_BIT : FS_BIT;

    // byte on UTMI data out
    always_comb begin
        utmi_data_out = 8'h00;
        case (pkt)
            P_TOKEN:
                case (tx_idx)
                    7'd0:    utmi_data_out = tok_pid;
                    7'd1:    utmi_data_out = tok_bits[7:0];
                    default: utmi_data_out = {tok_crc, tok_bits[10:8]};
                endcase
            P_DATA:
                if (tx_idx == 0)
                    utmi_data_out = x_data1 ? PID_DATA1 : PID_DATA0;
                else if (tx_idx <= x_len)
                    utmi_data_out = tx_mem[tx_rptr[5:0]];
                else if (tx_idx == x_len + 1)
                    utmi_data_out = ~tx_crc[7:0];
                else
                    utmi_data_out = ~tx_crc[15:8];
            P_ACK:
                utmi_data_out = PID_ACK;
        endcase
    end

    // register read data
    logic [31:0] reg_rdata;
    always_comb begin
        case (cmd_reg)
            3'd0: reg_rdata = {24'd0, ctrl_conn_irq_en, 2'b00, ctrl_irq_en, ctrl_bus_reset, ctrl_sof_en, ctrl_low_speed, ctrl_enable};
            3'd1: reg_rdata = {1'b1, 4'd0, frame_num, 11'd0, conn_ls, conn, (state != S_IDLE) || start_req, utmi_linestate};
            3'd2: reg_rdata = {30'd0, conn_chg, irq_done};
            3'd3: reg_rdata = {9'd0, xfer_q};
            3'd4: reg_rdata = {9'd0, result_q};
            3'd6: reg_rdata = {23'd0, rx_count != 0, rx_mem[rx_rptr[5:0]]};
            3'd7: reg_rdata = {9'd0, rx_count, 9'd0, tx_count};
            default: reg_rdata = 32'd0;
        endcase
    end

    always_ff @(posedge usb_clk_i) begin
        tx_push   <= 1'b0;
        rx_pop    <= 1'b0;
        tx_flush  <= 1'b0;
        rx_flush  <= 1'b0;
        tx_pop    <= 1'b0;
        rx_push   <= 1'b0;
        sof_clear <= 1'b0;
        conn_chg_clr <= 1'b0;
        rxactive_q <= utmi_rxactive;

        //--------------------------------------------------------------
        // register accesses
        //--------------------------------------------------------------
        if (req_pulse) begin
            rdata_usb   <= reg_rdata;
            ack_tgl_usb <= ~ack_tgl_usb;
            if (cmd_we) begin
                case (cmd_reg)
                    3'd0: begin
                        ctrl_enable    <= cmd_wdata[0];
                        ctrl_low_speed <= cmd_wdata[1];
                        ctrl_sof_en    <= cmd_wdata[2];
                        ctrl_bus_reset <= cmd_wdata[3];
                        ctrl_irq_en    <= cmd_wdata[4];
                        ctrl_conn_irq_en <= cmd_wdata[7];
                        tx_flush       <= cmd_wdata[5];
                        rx_flush       <= cmd_wdata[6];
                    end
                    3'd2: begin
                        if (cmd_wdata[0]) irq_done <= 1'b0;
                        if (cmd_wdata[1]) conn_chg_clr <= 1'b1;
                    end
                    3'd3: if ((state == S_IDLE || sof_busy) && !start_req) begin
                        xfer_q    <= cmd_wdata[22:0];
                        start_req <= 1'b1;
                    end
                    3'd5: begin
                        tx_push      <= 1'b1;
                        tx_push_data <= cmd_wdata[7:0];
                    end
                    default: ;
                endcase
            end else if (cmd_reg == 3'd6) begin
                rx_pop <= 1'b1;
            end
        end

        //--------------------------------------------------------------
        // transaction engine
        //--------------------------------------------------------------
        case (state)
            S_IDLE: begin
                utmi_txvalid <= 1'b0;
                if (!ctrl_enable || ctrl_bus_reset) begin
                    start_req <= 1'b0;
                end else if (sof_pending) begin
                    sof_clear <= 1'b1;
                    frame_num <= frame_num + 1'b1;
                    if (ctrl_low_speed) begin
                        keepalive <= 1'b1;
                        wait_cnt  <= 2 * LS_BIT;
                        state     <= S_KEEPALIVE;
                    end else begin
                        pkt        <= P_TOKEN;
                        pkt_is_sof <= 1'b1;
                        tok_pid    <= PID_SOF;
                        tok_bits   <= frame_num + 1'b1;
                        tok_crc    <= crc5(frame_num + 1'b1);
                        tx_idx     <= '0;
                        tx_last    <= 7'd2;
                        utmi_txvalid <= 1'b1;
                        state      <= S_TX;
                    end
                end else if (start_req && start_allowed) begin
                    start_req  <= 1'b0;
                    pkt        <= P_TOKEN;
                    pkt_is_sof <= 1'b0;
                    tok_pid    <= x_type == T_SETUP ? PID_SETUP : x_type == T_OUT ? PID_OUT : PID_IN;
                    tok_bits   <= {x_endp, x_addr};
                    tok_crc    <= crc5({x_endp, x_addr});
                    tx_idx     <= '0;
                    tx_last    <= 7'd2;
                    result_q   <= '0;
                    if (x_type == T_IN)
                        rx_flush <= 1'b1;
                    utmi_txvalid <= 1'b1;
                    state      <= S_TX;
                end
            end

            S_KEEPALIVE: begin
                if (wait_cnt != 0) begin
                    wait_cnt <= wait_cnt - 1'b1;
                end else begin
                    keepalive <= 1'b0;
                    state     <= S_IDLE;
                end
            end

            S_TX: begin
                // the PHY took the current byte: present the next one, or end the packet
                if (utmi_txready) begin
                    if (pkt == P_DATA && tx_idx != 0 && tx_idx <= x_len) begin
                        tx_pop <= 1'b1;
                        tx_crc <= crc16_byte(tx_crc, utmi_data_out);
                    end
                    if (tx_idx == tx_last) begin
                        utmi_txvalid <= 1'b0;
                        // last byte (8 bits, maybe a stuff bit), EOP (3) and a gap of at least 2
                        wait_cnt <= 16'(16 * bit_cycles);
                        state    <= S_TX_GAP;
                    end else begin
                        tx_idx <= tx_idx + 1'b1;
                    end
                end
            end

            S_TX_GAP: begin
                // after a token or OUT data the device's response is watched for from here
                if (pkt != P_ACK && !pkt_is_sof && (pkt == P_DATA || x_type == T_IN) && utmi_rxactive) begin
                    state <= S_RX_WAIT;     // started early, S_RX_WAIT picks it up
                end else if (wait_cnt != 0) begin
                    wait_cnt <= wait_cnt - 1'b1;
                end else if (pkt_is_sof || pkt == P_ACK) begin
                    state <= (pkt == P_ACK) ? S_DONE : S_IDLE;
                end else if (pkt == P_TOKEN && x_type != T_IN) begin
                    // SETUP / OUT: the data packet follows the token
                    pkt      <= P_DATA;
                    tx_idx   <= '0;
                    tx_last  <= x_len + 7'd2;
                    tx_crc   <= 16'hFFFF;
                    utmi_txvalid <= 1'b1;
                    state    <= S_TX;
                end else begin
                    // the response must start within 16..18 bit times of our EOP; the gap
                    // above already covered the EOP
                    wait_cnt <= 16'(24 * bit_cycles);
                    state    <= S_RX_WAIT;
                end
            end

            S_RX_WAIT: begin
                rx_pid      <= 8'h00;
                rx_bytes    <= '0;
                rx_crc      <= 16'hFFFF;
                rx_err      <= 1'b0;
                rx_overflow <= 1'b0;
                rx_timeout  <= 1'b0;
                if (utmi_rxactive) begin
                    state <= S_RX;
                end else if (wait_cnt != 0) begin
                    wait_cnt <= wait_cnt - 1'b1;
                end else begin
                    rx_timeout <= 1'b1;
                    state      <= S_DONE;
                end
            end

            S_RX: begin
                if (utmi_rxerror)
                    rx_err <= 1'b1;
                if (utmi_rxvalid) begin
                    if (rx_pid == 8'h00 && rx_bytes == 0) begin
                        rx_pid <= utmi_data_in;
                        if (utmi_data_in[7:4] != ~utmi_data_in[3:0])
                            rx_err <= 1'b1;
                        rx_bytes <= 7'd0;
                    end else begin
                        rx_crc   <= crc16_byte(rx_crc, utmi_data_in);
                        rx_hold0 <= utmi_data_in;
                        rx_hold1 <= rx_hold0;
                        // a byte two behind the newest is payload (the last two are the CRC)
                        if (rx_bytes >= 2) begin
                            if (rx_bytes >= 66)
                                rx_overflow <= 1'b1;
                            else begin
                                rx_push      <= 1'b1;
                                rx_push_data <= rx_hold1;
                            end
                        end
                        if (rx_bytes != 7'h7F)
                            rx_bytes <= rx_bytes + 1'b1;
                    end
                end
                if (rxactive_q && !utmi_rxactive) begin
                    // end of packet: rxactive drops at the start of the EOP (SE0, SE0, J), so
                    // the device is still driving the bus for about 3 bit times
                    wait_cnt <= 16'(5 * bit_cycles);
                    if ((rx_pid == PID_DATA0 || rx_pid == PID_DATA1) && x_type == T_IN &&
                        !rx_err && !rx_overflow && rx_bytes >= 2 && rx_crc == 16'hB001) begin
                        // good IN data: ACK it once the EOP is over and the gap has passed
                        state <= S_ACK_GAP;
                    end else begin
                        // nothing to send back; still keep the bus quiet until the EOP and the
                        // inter packet gap are over, so the next transaction cannot collide
                        state <= S_RX_GAP;
                    end
                end
            end

            S_ACK_GAP: begin
                if (wait_cnt != 0) begin
                    wait_cnt <= wait_cnt - 1'b1;
                end else begin
                    pkt          <= P_ACK;
                    tx_idx       <= '0;
                    tx_last      <= '0;
                    utmi_txvalid <= 1'b1;
                    state        <= S_TX;
                end
            end

            S_RX_GAP: begin
                if (wait_cnt != 0)
                    wait_cnt <= wait_cnt - 1'b1;
                else
                    state <= S_DONE;
            end

            S_DONE: begin
                result_q <= { (rx_pid == PID_DATA0 || rx_pid == PID_DATA1) ? 7'(rx_bytes - 2) : 7'd0,
                              4'd0,
                              rx_overflow,
                              rx_err,
                              (rx_pid == PID_DATA0 || rx_pid == PID_DATA1) && rx_bytes >= 2 && rx_crc != 16'hB001,
                              rx_timeout,
                              rx_pid };
                irq_done <= 1'b1;
                state    <= S_IDLE;
            end

            default: state <= S_IDLE;
        endcase

        if (usb_rst_i) begin
            state        <= S_IDLE;
            utmi_txvalid <= 1'b0;
            keepalive    <= 1'b0;
            start_req    <= 1'b0;
            ctrl_enable  <= 1'b0;
            ctrl_sof_en  <= 1'b0;
            ctrl_bus_reset <= 1'b0;
            ctrl_conn_irq_en <= 1'b0;
            irq_done     <= 1'b0;
        end
    end

    //-------------------------------------------------------------------------
    // Interrupt to the Wishbone side
    //-------------------------------------------------------------------------
    logic [1:0] irq_sync = '0;
    always_ff @(posedge wb_clk_i)
        irq_sync <= {irq_sync[0], (irq_done & ctrl_irq_en) | (conn_chg & ctrl_conn_irq_en)};
    assign irq_o = irq_sync[1];

endmodule
