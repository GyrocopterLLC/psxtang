-- cd_bridge: lets the AE350 stand in for MiSTer's HPS as the CD image source of cd_top.
--
-- The AE350 reads the disc image from the SD card. It writes each requested 2352 byte raw sector
-- (sync and header included) into the buffer here, then tells the bridge which LBA it holds.
-- The bridge plays it into cd_top with the same handshake hps_io uses on MiSTer:
--   cd_top raises cd_hps_req with cd_hps_lba, the bridge raises cd_hps_ack, cd_top drops req,
--   then 1176 cd_hps_write strobes carry 16 bit words (low half of each 32 bit word first),
--   then ack drops.
-- The disc table (MiSTer's disk_t, download index 251) goes through the same buffer and is
-- replayed as trackinfo writes. cd_top ignores those while it is in reset (its TOC state survives
-- reset), so the replay waits for psx_reset_i to be low.
--
-- Register map (wb_adr_i is the byte offset in the 4 KB window, EXTS 0x3000 on the AE350).
-- 32 bit accesses only, wb_sel is not used.
--   0x000-0xBFF  BUFFER     wo  768 words. Sector: words 0..587. Disc table: words 0..count-1.
--   0xC00        CTRL       rw  [0] HAS_CD  [1] LID_OPEN  [2] FAST_CD  [4] IRQ_EN
--   0xC04        STATUS     ro  [0] REQ_PENDING  sector requested and not yet answered
--                               [1] BUSY         a SECTOR or TOC command is still running
--                               [2] STALE        the last SECTOR command did not match cd_top's
--                                                request (nothing sent, request announced again)
--                               [3] REQ_LINE     cd_hps_req as it is now
--                               [31:16]          sectors delivered (wraps)
--   0xC08        REQ_LBA    ro  LBA of the pending request (LBA 150 is MSF 00:02:00)
--   0xC0C        SECTOR     wo  LBA held in the buffer: starts the transfer, clears REQ_PENDING
--   0xC10        TOC        wo  [9:0] disc table length in words (1..512): starts the replay
-- SECTOR and TOC writes while BUSY are ignored. irq_o = REQ_PENDING and IRQ_EN.
--
-- A SECTOR command is only played if cd_top still requests that LBA. If its request went away
-- (reset) or changed in the meantime, the bridge sends nothing, sets STALE and reports the
-- current request again, so the firmware can never answer a request with the wrong sector.

library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

library mem;

entity cd_bridge is
   port
   (
      -- AE350 EXTS wishbone (one access at a time, as ahb2wb_pipelined drives it)
      wb_clk_i          : in  std_logic;
      wb_rst_i          : in  std_logic;
      wb_cyc_i          : in  std_logic;
      wb_stb_i          : in  std_logic;
      wb_we_i           : in  std_logic;
      wb_adr_i          : in  std_logic_vector(11 downto 0);
      wb_dat_i          : in  std_logic_vector(31 downto 0);
      wb_stall_o        : out std_logic;
      wb_ack_o          : out std_logic := '0';
      wb_dat_o          : out std_logic_vector(31 downto 0) := (others => '0');
      irq_o             : out std_logic := '0';

      -- PSX side, clk1x (cd_top's clock)
      clk1x             : in  std_logic;
      psx_reset_i       : in  std_logic;   -- any domain, synchronized here

      hasCD_o           : out std_logic := '0';
      LIDopen_o         : out std_logic := '0';
      fastCD_o          : out std_logic := '0';

      trackinfo_data_o  : out std_logic_vector(31 downto 0) := (others => '0');
      trackinfo_addr_o  : out std_logic_vector(8 downto 0) := (others => '0');
      trackinfo_write_o : out std_logic := '0';

      cd_hps_req_i      : in  std_logic;
      cd_hps_lba_i      : in  std_logic_vector(31 downto 0);
      cd_hps_ack_o      : out std_logic := '0';
      cd_hps_write_o    : out std_logic := '0';
      cd_hps_data_o     : out std_logic_vector(15 downto 0) := (others => '0')
   );
end entity;

architecture arch of cd_bridge is

   constant SECTOR_HALFWORDS : integer := 1176;   -- 2352 bytes

   -- wishbone side
   signal wb_busy        : std_logic := '0';
   signal ctrl           : std_logic_vector(4 downto 0) := (others => '0');
   signal cmd_busy       : std_logic := '0';
   signal req_pending    : std_logic := '0';
   signal req_lba_wb     : std_logic_vector(31 downto 0) := (others => '0');
   signal stale_wb       : std_logic := '0';
   signal served_count   : unsigned(15 downto 0) := (others => '0');
   signal cmd_tgl        : std_logic := '0';
   signal cmd_is_toc     : std_logic := '0';                          -- stable while cmd_busy
   signal cmd_lba        : std_logic_vector(31 downto 0) := (others => '0');
   signal cmd_count      : unsigned(9 downto 0) := (others => '0');
   signal req_tgl_sync   : std_logic_vector(2 downto 0) := (others => '0');
   signal done_tgl_sync  : std_logic_vector(2 downto 0) := (others => '0');
   signal req_line_sync  : std_logic_vector(1 downto 0) := (others => '0');

   -- buffer
   signal buf_we         : std_logic;
   signal buf_rdaddr     : unsigned(9 downto 0) := (others => '0');
   signal buf_q          : std_logic_vector(31 downto 0);

   -- clk1x side
   type tstate is (S_IDLE, S_ACK, S_STREAM, S_TOC_WAIT, S_TOC_PRIME, S_TOC, S_FINISH);
   signal state          : tstate := S_IDLE;
   signal ctrl_m, ctrl_s : std_logic_vector(2 downto 0) := (others => '0');
   signal reset_m        : std_logic := '1';
   signal reset_s        : std_logic := '1';
   signal cmd_tgl_sync   : std_logic_vector(2 downto 0) := (others => '0');
   signal announced      : std_logic := '0';
   signal req_tgl        : std_logic := '0';
   signal req_lba_1x     : std_logic_vector(31 downto 0) := (others => '0');
   signal done_tgl       : std_logic := '0';
   signal stale_1x       : std_logic := '0';
   signal halfword       : integer range 0 to SECTOR_HALFWORDS - 1 := 0;
   signal toc_index      : unsigned(8 downto 0) := (others => '0');
   signal toc_last       : unsigned(8 downto 0) := (others => '0');

begin

   --##############################################################
   --############################### wishbone side
   --##############################################################

   wb_stall_o <= wb_busy;
   irq_o      <= req_pending and ctrl(4);
   buf_we     <= '1' when (wb_cyc_i = '1' and wb_stb_i = '1' and wb_busy = '0' and wb_we_i = '1' and
                           wb_adr_i(11 downto 10) /= "11") else '0';

   process (wb_clk_i)
      variable req_event  : boolean;
      variable done_event : boolean;
   begin
      if rising_edge(wb_clk_i) then

         req_tgl_sync  <= req_tgl_sync(1 downto 0) & req_tgl;
         done_tgl_sync <= done_tgl_sync(1 downto 0) & done_tgl;
         req_line_sync <= req_line_sync(0) & cd_hps_req_i;
         req_event     := (req_tgl_sync(2) /= req_tgl_sync(1));
         done_event    := (done_tgl_sync(2) /= done_tgl_sync(1));

         wb_ack_o <= '0';

         if (wb_rst_i = '1') then
            wb_busy      <= '0';
            ctrl         <= (others => '0');
            cmd_busy     <= '0';
            req_pending  <= '0';
            stale_wb     <= '0';
            served_count <= (others => '0');
         else

            -- register access: accept, answer on the next cycle
            if (wb_busy = '1') then
               wb_busy  <= '0';
               wb_ack_o <= '1';
            elsif (wb_cyc_i = '1' and wb_stb_i = '1') then
               wb_busy  <= '1';
               wb_dat_o <= (others => '0');
               if (wb_adr_i(11 downto 10) = "11") then
                  if (wb_we_i = '1') then
                     case (wb_adr_i(4 downto 2)) is
                        when "000" =>
                           ctrl <= wb_dat_i(4 downto 0);
                        when "011" =>
                           if (cmd_busy = '0') then
                              cmd_is_toc  <= '0';
                              cmd_lba     <= wb_dat_i;
                              cmd_busy    <= '1';
                              cmd_tgl     <= not cmd_tgl;
                              req_pending <= '0';
                           end if;
                        when "100" =>
                           if (cmd_busy = '0') then
                              cmd_is_toc <= '1';
                              cmd_count  <= unsigned(wb_dat_i(9 downto 0));
                              cmd_busy   <= '1';
                              cmd_tgl    <= not cmd_tgl;
                           end if;
                        when others => null;
                     end case;
                  else
                     case (wb_adr_i(4 downto 2)) is
                        when "000" => wb_dat_o(4 downto 0) <= ctrl;
                        when "001" =>
                           wb_dat_o(0)            <= req_pending;
                           wb_dat_o(1)            <= cmd_busy;
                           wb_dat_o(2)            <= stale_wb;
                           wb_dat_o(3)            <= req_line_sync(1);
                           wb_dat_o(31 downto 16) <= std_logic_vector(served_count);
                        when "010" => wb_dat_o <= req_lba_wb;
                        when others => null;
                     end case;
                  end if;
               end if;
            end if;

            -- req_lba_1x was written two or more wb_clk_i cycles before its toggle shows here
            if (req_event) then
               req_pending <= '1';
               req_lba_wb  <= req_lba_1x;
            end if;

            -- stale_1x is set before done_tgl flips
            if (done_event) then
               cmd_busy <= '0';
               if (cmd_is_toc = '0') then
                  stale_wb <= stale_1x;
                  if (stale_1x = '0') then
                     served_count <= served_count + 1;
                  end if;
               end if;
            end if;

         end if;
      end if;
   end process;

   ibuffer : entity mem.dpram_dif
   generic map
   (
      data_width_a => 32,
      data_width_b => 32,
      addr_width_a => 10,
      addr_width_b => 10,
      RESET_MODE   => "sync",
      READ_MODE_B  => "bypass"
   )
   port map
   (
      clka  => wb_clk_i,
      ada   => wb_adr_i(11 downto 2),
      din   => wb_dat_i,
      cea   => buf_we,
      clkb  => clk1x,
      adb   => std_logic_vector(buf_rdaddr),
      ceb   => '1',
      oce   => '1',
      reset => '0',
      dout  => buf_q
   );

   --##############################################################
   --############################### clk1x side
   --##############################################################

   hasCD_o   <= ctrl_s(0);
   LIDopen_o <= ctrl_s(1);
   fastCD_o  <= ctrl_s(2);

   process (clk1x)
      variable cmd_event : boolean;
   begin
      if rising_edge(clk1x) then

         ctrl_m       <= ctrl(2 downto 0);
         ctrl_s       <= ctrl_m;
         reset_m      <= psx_reset_i;
         reset_s      <= reset_m;
         cmd_tgl_sync <= cmd_tgl_sync(1 downto 0) & cmd_tgl;
         cmd_event    := (cmd_tgl_sync(2) /= cmd_tgl_sync(1));

         cd_hps_write_o    <= '0';
         trackinfo_write_o <= '0';

         if (cd_hps_req_i = '0') then
            announced <= '0';
         end if;

         case (state) is

            when S_IDLE =>
               if (cmd_event) then
                  -- cmd_is_toc, cmd_lba and cmd_count are stable: they were written with cmd_tgl
                  -- and do not change until done_tgl answers
                  if (cmd_is_toc = '1') then
                     state <= S_TOC_WAIT;
                  elsif (cd_hps_req_i = '1' and cd_hps_lba_i = cmd_lba) then
                     stale_1x   <= '0';
                     announced  <= '0';
                     buf_rdaddr <= (others => '0');
                     state      <= S_ACK;
                  else
                     stale_1x   <= '1';
                     announced  <= '0';   -- report a still open request again
                     state      <= S_FINISH;
                  end if;
               elsif (cd_hps_req_i = '1' and announced = '0') then
                  announced  <= '1';
                  req_lba_1x <= cd_hps_lba_i;
                  req_tgl    <= not req_tgl;
               end if;

            -- cd_top drops req in the cycle it takes ack, from then on it accepts data
            when S_ACK =>
               cd_hps_ack_o <= '1';
               halfword     <= 0;
               if (cd_hps_req_i = '0') then
                  state <= S_STREAM;
               end if;

            -- buf_q holds buffer word halfword/2: the address moves on in the low half cycle,
            -- so the next word is there two cycles later
            when S_STREAM =>
               cd_hps_write_o <= '1';
               if ((halfword mod 2) = 0) then
                  cd_hps_data_o <= buf_q(15 downto 0);
                  buf_rdaddr    <= buf_rdaddr + 1;
               else
                  cd_hps_data_o <= buf_q(31 downto 16);
               end if;
               if (halfword = SECTOR_HALFWORDS - 1) then
                  state <= S_FINISH;
               else
                  halfword <= halfword + 1;
               end if;

            when S_TOC_WAIT =>
               buf_rdaddr <= (others => '0');
               toc_index  <= (others => '0');
               toc_last   <= resize(cmd_count - 1, 9);
               if (cmd_count = 0 or cmd_count > 512) then
                  state <= S_FINISH;
               elsif (reset_s = '0') then
                  state <= S_TOC_PRIME;
               end if;

            when S_TOC_PRIME =>
               buf_rdaddr <= buf_rdaddr + 1;
               state      <= S_TOC;

            when S_TOC =>
               trackinfo_data_o  <= buf_q;
               trackinfo_addr_o  <= std_logic_vector(toc_index);
               trackinfo_write_o <= '1';
               buf_rdaddr        <= buf_rdaddr + 1;
               toc_index         <= toc_index + 1;
               if (toc_index = toc_last) then
                  state <= S_FINISH;
               end if;

            when S_FINISH =>
               cd_hps_ack_o <= '0';
               done_tgl     <= not done_tgl;
               state        <= S_IDLE;

         end case;

      end if;
   end process;

end architecture;
