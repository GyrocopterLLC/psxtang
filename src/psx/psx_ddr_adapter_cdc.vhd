library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

library mem;

-- !! TODO:
-- !!  Consider making the burst reads send the number of reads across clock domain,
-- !!  rather than sending individual read commands.

entity psx_ddr_adapter_cdc is
port (
    rstn_i                      : in  std_logic;
    -- psx side
    psx_clk_i                   : in  std_logic;
    psx_busy_o                  : out std_logic := '0';
    psx_wr_en_i                 : in  std_logic;
    psx_rd_en_i                 : in  std_logic;
    psx_addr_i                  : in  std_logic_vector(31 downto 0);
    psx_burstcnt_i              : in  std_logic_vector(7 downto 0);
    psx_byte_enable_i           : in  std_logic_vector(7 downto 0);
    psx_wr_data_i               : in  std_logic_vector(63 downto 0);
    psx_rd_data_o               : out std_logic_vector(63 downto 0);
    psx_rd_data_valid_o         : out std_logic := '0';
    -- ddr side
    ddr_clk_i                   : in  std_logic;
    ddr_busy_i                  : in  std_logic;
    ddr_wr_en_o                 : out std_logic := '0';
    ddr_rd_en_o                 : out std_logic := '0';
    ddr_addr_o                  : out std_logic_vector(31 downto 0);
    ddr_byte_enable_o           : out std_logic_vector(15 downto 0);
    ddr_wr_data_o               : out std_logic_vector(127 downto 0);
    ddr_rd_data_i               : in  std_logic_vector(127 downto 0);
    ddr_rd_data_valid_i         : in  std_logic
);
end entity;

architecture arch of psx_ddr_adapter_cdc is
    type tPsxAdapterState is (
        IDLE,
        --WRITE,
        READ_DRAIN,
        READ,
        READ_FLUSH
    );
    type tDdrAdapterState is (
        IDLE,
        --WRITE,
        READ
    );
-- psx domain signals
    signal psx_adapter_state        : tPsxAdapterState := IDLE;
    signal psx_wr_en                : std_logic := '0'; -- cdc to ddr domain
    signal psx_rd_en                : std_logic := '0'; -- cdc to ddr domain
    signal psx_cmd_complete         : std_logic := '0'; -- cdc from ddr domain
    signal psx_wr_data              : std_logic_vector(127 downto 0) := (others => '0');
    signal psx_addr                 : std_logic_vector(31 downto 0) := (others => '0');
    signal psx_byte_enable          : std_logic_vector(15 downto 0);
    signal hold_addr                : std_logic_vector(31 downto 4):= (others => '0');
    signal hold_valid               : std_logic := '0';
    signal hold_data                : std_logic_vector(127 downto 0) := (others => '0');
    signal hold_be                  : std_logic_vector(15 downto 0);
    signal wfifo_wr                 : std_logic := '0';
    signal wfifo_data               : std_logic_vector(127 downto 0) := (others => '0');
    signal wfifo_addr               : std_logic_vector(31 downto 0) := (others => '0');
    signal wfifo_be                 : std_logic_vector(15 downto 0) := (others => '0');
    signal wfifo_alfull             : std_logic;
    signal wfifo_full               : std_logic;
    signal wfifo_wnum               : unsigned(4 downto 0);
    signal drain_wait               : integer range 0 to 3 := 0;

    signal first_read_is_odd       : std_logic := '0';
    signal next_fifo_pop_is_odd     : std_logic := '0';
    signal burst_count_cmds_out     : unsigned(7 downto 0) := x"00";
    signal burst_count_reads_in     : unsigned(7 downto 0) := x"00";
    signal read_wait                : std_logic := '0';

    signal read_fifo_rden           : std_logic := '0';
    signal read_fifo_alfull         : std_logic;
    signal read_fifo_empty          : std_logic;
    signal read_fifo_data           : std_logic_vector(127 downto 0);

-- ddr domain signals
    signal wfifo_data_out           : std_logic_vector(128+32+15 downto 0); -- data, addr, byte enable
    signal wfifo_empty              : std_logic;
    signal wfifo_rden               : std_logic := '0';
    signal wr_slot_free             : std_logic := '0';
    -- one write parked between the FIFO and the outputs while the controller is busy, so the FIFO
    -- pop does not depend on ddr_busy_i (that path ran through the FIFO's pointer and empty logic)
    signal skid_valid               : std_logic := '0';
    signal skid_data                : std_logic_vector(128+32+15 downto 0) := (others => '0');

    signal ddr_adapter_state       : tDdrAdapterState := IDLE;
    attribute syn_encoding: string;
    attribute syn_encoding of tPsxAdapterState : type is "onehot";
    attribute syn_encoding of tDdrAdapterState : type is "onehot";
    --signal ddr_wr_en                : std_logic := '0'; -- cdc from psx domain
    signal ddr_rd_en                : std_logic := '0'; -- cdc from psx domain
    signal ddr_cmd_complete         : std_logic := '0'; -- cdc to psx domain
    signal ddr_rd_en_latched        : std_logic := '0';

begin

-- for a read:
--  - check if first address is odd. special case on the read if that happens
--  - begin issuing read requests with incrementing addresses on 128-bit boundaries (16 bytes)
--  - each read valid received from ddr will result in two read valids to PSX (except if first address is odd, or last address is even)
--  - hold busy out until burst is done

-- for a write:
--  - there are no burst writes. every ddr source in PSX uses burstcnt = 1 for writes
--  - assign the correct byte enable for upper or lower 8 bytes based on address bit 4
--  - and set the corresponding side of the write data

psx_busy_o <= '0' when ((psx_adapter_state = IDLE) and (wfifo_alfull = '0')) else '1';

process (psx_clk_i, rstn_i) begin
    if(rstn_i = '0') then
        psx_adapter_state <= IDLE;
        --psx_wr_en <= '0';
        psx_rd_en <= '0';
        psx_addr <= (others => '0');
        psx_wr_data <= (others => '0');
        psx_byte_enable <= (others => '0');
        read_wait <= '0';
        first_read_is_odd  <= '0';
        next_fifo_pop_is_odd <= '0';
        read_fifo_rden <= '0';
        burst_count_cmds_out <= (others => '0');
        burst_count_reads_in <= (others => '0');
        hold_addr   <= (others => '0');
        hold_valid  <= '0';
        hold_data   <= (others => '0');
        hold_be     <= (others => '0');
        wfifo_wr    <= '0';
        wfifo_data  <= (others => '0');
        wfifo_addr  <= (others => '0');
        wfifo_be    <= (others => '0');
        drain_wait  <= 0;

    else
        if (rising_edge(psx_clk_i)) then

            psx_rd_data_valid_o <= '0';
            read_fifo_rden <= '0';
            --psx_wr_en <= '0';
            psx_rd_en <= '0';

            wfifo_wr <= '0';
            case (psx_adapter_state) is
                when IDLE =>
                    if (psx_wr_en_i = '1' and psx_busy_o = '0') then
                        if(hold_valid = '1' and psx_addr_i(31 downto 4) = hold_addr) then
                            -- new write data is going to the same block as the the most recent write
                            -- merge / add to the same block
                            -- don't even push yet, this allows us to add even MORE data in the
                            -- case where PSX is repeatedly writing to the same address
                            if(psx_addr_i(3) = '0') then
                                -- load up the lower half
                                -- overwrite only where input byte enable is high
                                -- that allows for repeated writes to the same address when only a few bytes are changing
                                -- if that byte already was going to be written, well whoops it's getting overwritten
                                loadlower: for i in 0 to 7 loop
                                    if(psx_byte_enable_i(i) = '1') then
                                        hold_data(8*(i+1)-1 downto 8*i) <= psx_wr_data_i(8*(i+1)-1 downto 8*i);
                                        hold_be(i) <= '1';
                                    end if;
                                end loop;
                            else
                                loadupper: for i in 0 to 7 loop
                                    if(psx_byte_enable_i(i) = '1') then
                                        hold_data(64+(8*(i+1))-1 downto 64+(8*i)) <= psx_wr_data_i(8*(i+1)-1 downto 8*i);
                                        hold_be(i+8) <= '1';
                                    end if;
                                end loop;
                            end if;
                        else
                            -- got a new entry, but we need to send the old one (if there is one!) now since this address doesn't match
                            wfifo_wr <= hold_valid;
                            wfifo_data <= hold_data;
                            wfifo_addr <= hold_addr & "0000";
                            wfifo_be <= hold_be;
                            hold_valid <= '1';
                            hold_addr <= psx_addr_i(31 downto 4);
                            if (psx_addr_i(3) = '0') then
                                -- even address
                                hold_be(7 downto 0) <= psx_byte_enable_i;
                                hold_be(15 downto 8) <=  (others => '0');
                                hold_data(63 downto 0) <= psx_wr_data_i;
                            else
                                -- odd address
                                hold_be(15 downto 8) <= psx_byte_enable_i;
                                hold_be(7 downto 0) <=  (others => '0');
                                hold_data(127 downto 64) <= psx_wr_data_i;
                            end if;
                        end if;
                    elsif (hold_valid = '1' and wfifo_full = '0') then
                        -- we have an old value to send and nothing new coming in, ship it
                        wfifo_wr <= hold_valid;
                        wfifo_data <= hold_data;
                        wfifo_addr <= hold_addr & "0000";
                        wfifo_be <= hold_be;
                        hold_valid <= '0';
                    end if;

                    if (psx_rd_en_i = '1' and psx_busy_o = '0') then
                        if ((psx_burstcnt_i(0) = '1') or (psx_addr_i(3) = '1')) then
                            -- add an extra read if we have an odd address, odd count, or both
                            burst_count_cmds_out <= unsigned(psx_burstcnt_i)/2 + 1;
                        else
                            burst_count_cmds_out <= unsigned(psx_burstcnt_i)/2;
                        end if;
                        burst_count_reads_in <= unsigned(psx_burstcnt_i);
                        first_read_is_odd <= psx_addr_i(3);
                        next_fifo_pop_is_odd <= '0';
                        psx_adapter_state <= READ_DRAIN;
                        drain_wait <= 3;
                        psx_addr <= psx_addr_i(31 downto 4) & "0000";
                    end if;
                --when WRITE =>
                --    if (psx_cmd_complete = '1') then
                --        psx_adapter_state <= IDLE;
                --    end if;
                when READ_DRAIN =>
                    -- A read must see every earlier write, so all writes go out to DDR first.
                    -- Wnum uses a delayed copy of the read pointer, so it can only overestimate:
                    -- zero means everything was popped. It takes a few clocks to see a new push.
                    if (hold_valid = '1') then
                        if (wfifo_full = '0') then
                            wfifo_wr <= '1';
                            wfifo_data <= hold_data;
                            wfifo_addr <= hold_addr & "0000";
                            wfifo_be <= hold_be;
                            hold_valid <= '0';
                        end if;
                        drain_wait <= 3;
                    elsif (drain_wait > 0) then
                        drain_wait <= drain_wait - 1;
                    elsif (wfifo_wnum = 0) then
                        psx_adapter_state <= READ;
                        read_wait <= '1';
                        psx_rd_en <= '1';
                    end if;
                when READ =>

                    -- process read commands out
                    if (read_wait = '1') then
                        if (psx_cmd_complete = '1') then
                            -- a read command was accepted
                            burst_count_cmds_out <= burst_count_cmds_out - 1;
                            if (burst_count_cmds_out > 1) then
                                psx_addr <= std_logic_vector(unsigned(psx_addr) + 16);
                                if (read_fifo_alfull = '0') then
                                    -- only issue read commands if we have room to save them!
                                    psx_rd_en <= '1';
                                    read_wait <= '1';
                                else
                                    psx_rd_en <= '0';
                                    read_wait <= '0';
                                end if;
                            else
                                -- done with commands
                                psx_rd_en <= '0';
                                read_wait <= '0';
                            end if;
                        end if;
                    else
                        -- not currently waiting for a read command to complete
                        -- We could have been stalled on the FIFO full, see if we need
                        -- to issue a command now...
                        if (burst_count_cmds_out > 0) then
                            if (read_fifo_alfull = '0') then
                                psx_rd_en <= '1';
                                read_wait <= '1';
                            else
                                psx_rd_en <= '0';
                                read_wait <= '0';
                            end if;
                        else
                            -- must be done.
                            psx_rd_en <= '0';
                            read_wait <= '0';
                        end if;
                    end if;

                    -- process read valids in
                    if (burst_count_reads_in > 0) then
                        if(next_fifo_pop_is_odd = '1') then
                            psx_rd_data_o <= read_fifo_data(127 downto 64);
                            psx_rd_data_valid_o <= '1';
                            burst_count_reads_in <= burst_count_reads_in - 1;
                            next_fifo_pop_is_odd <= '0';
                        else
                            if (read_fifo_empty = '0') then
                                read_fifo_rden <= '1';
                                next_fifo_pop_is_odd <= '1';
                                psx_rd_data_o <= read_fifo_data(63 downto 0);
                                if (first_read_is_odd = '1') then
                                    psx_rd_data_valid_o <= '0'; -- skip the first read data
                                    first_read_is_odd <= '0';
                                else
                                    psx_rd_data_valid_o <= '1';
                                    burst_count_reads_in <= burst_count_reads_in - 1;
                                end if;
                            end if;
                        end if;
                    else
                        psx_adapter_state <= READ_FLUSH;
                    end if;
                when READ_FLUSH =>
                    if (read_fifo_empty = '0') then
                        read_fifo_rden <= '1';
                    else
                        psx_adapter_state <= IDLE;
                    end if;
            end case;
        end if;
    end if;
end process;


-- a write on the outputs must stay there until the controller takes it
wr_slot_free <= '1' when (ddr_wr_en_o = '0' or ddr_busy_i = '0') else '0';

-- combinational pop: Q shows the head entry while not empty, and moves on after this pop.
-- It goes to the outputs if they are free this cycle, else to the skid register, so the pop only
-- needs the skid register to be empty (registered), not ddr_busy_i.
wfifo_rden <= '1' when (ddr_adapter_state = IDLE and skid_valid = '0' and wfifo_empty = '0'
                        and ddr_rd_en = '0' and ddr_rd_en_latched = '0') else '0';

process (ddr_clk_i, rstn_i) begin
    if(rstn_i = '0') then
        ddr_adapter_state <= IDLE;
        ddr_wr_en_o <= '0';
        ddr_rd_en_o <= '0';
        ddr_cmd_complete <= '0';
        ddr_addr_o <= (others => '0');
        ddr_byte_enable_o <= (others => '0');
        ddr_wr_data_o <= (others => '0');
        ddr_rd_en_latched <= '0';
        skid_valid <= '0';
    else
        if(rising_edge(ddr_clk_i)) then

            case (ddr_adapter_state) is
                when IDLE =>
                    ddr_cmd_complete <= '0';

                    -- the read pulse lasts one clock, so remember it if a write is still stalled
                    if (ddr_rd_en = '1') then
                        ddr_rd_en_latched <= '1';
                    end if;

                    --if (ddr_wr_en = '1') then
                    --    ddr_addr_o <= psx_addr;
                    --    ddr_byte_enable_o <= psx_byte_enable;
                    --    ddr_wr_data_o <= psx_wr_data;
                    --    ddr_wr_en_o <= '1';
                    --    ddr_adapter_state <= WRITE;
                    if (wr_slot_free = '1') then
                        ddr_wr_en_o <= '0';
                        if (skid_valid = '1') then
                            -- a parked write is older than a pending read and than the FIFO head
                            ddr_byte_enable_o <= skid_data(128+32+15 downto 128+32);
                            ddr_addr_o <= skid_data(128+31 downto 128);
                            ddr_wr_data_o <= skid_data(127 downto 0);
                            ddr_wr_en_o <= '1';
                            skid_valid <= '0';
                        elsif (ddr_rd_en = '1' or ddr_rd_en_latched = '1') then
                            -- reads wait for the writes ahead of them, then go first
                            ddr_rd_en_latched <= '0';
                            ddr_addr_o <= psx_addr;
                            ddr_rd_en_o <= '1';
                            ddr_adapter_state <= READ;
                        elsif (wfifo_rden = '1') then
                            ddr_byte_enable_o <= wfifo_data_out(128+32+15 downto 128+32);
                            ddr_addr_o <= wfifo_data_out(128+31 downto 128);
                            ddr_wr_data_o <= wfifo_data_out(127 downto 0);
                            ddr_wr_en_o <= '1';
                        end if;
                    elsif (wfifo_rden = '1') then
                        -- the outputs still hold a write the controller has not taken: park this one
                        skid_data <= wfifo_data_out;
                        skid_valid <= '1';
                    end if;

                --when WRITE =>
                --    ddr_cmd_complete <= '0';
                --    if (ddr_busy_i = '0') then
                --        ddr_wr_en_o <= '0';
                --        ddr_adapter_state <= IDLE;
                --        ddr_cmd_complete <= '1';
                --    end if;

                when READ =>
                    ddr_cmd_complete <= '0';
                    if (ddr_busy_i = '0') then
                        ddr_rd_en_o <= '0';
                        ddr_adapter_state <= IDLE;
                        ddr_cmd_complete <= '1';
                    end if;

            end case;
        end if;
    end if;
end process;

--icdcpulse_wren : entity work.cdc_pulse
--port map (
--    rstn_i      => rstn_i,
--    clk_src_i   => psx_clk_i,
--    clk_dest_i  => ddr_clk_i,
--    pulse_src_i => psx_wr_en,
--    pulse_dest_o => ddr_wr_en
--);

icdcpulse_rden : entity work.cdc_pulse
port map (
    rstn_i      => rstn_i,
    clk_src_i   => psx_clk_i,
    clk_dest_i  => ddr_clk_i,
    pulse_src_i => psx_rd_en,
    pulse_dest_o => ddr_rd_en
);

icdcpulse_complete : entity work.cdc_pulse
port map (
    rstn_i      => rstn_i,
    clk_src_i   => ddr_clk_i,
    clk_dest_i  => psx_clk_i,
    pulse_src_i => ddr_cmd_complete,
    pulse_dest_o => psx_cmd_complete
);


ireadfifo : entity mem.cdc_fifo
generic map (
    RD_D_SIZE           => 128,
    WR_D_SIZE           => 128,
    RD_DEPTH            => 16,
    WR_DEPTH            => 16,
    BLOCK_SRAM          => false
)
port map(
    Data                => ddr_rd_data_i,
    WrClk               => ddr_clk_i,
    RdClk               => psx_clk_i,
    WrEn                => ddr_rd_data_valid_i,
    RdEn                => read_fifo_rden,
    Reset               => not rstn_i,
    AlmostEmptySetTh    => to_unsigned(2, 4),
    AlmostEmptyClrTh    => to_unsigned(3, 4),
    AlmostFullSetTh     => to_unsigned(8, 4),
    AlmostFullClrTh     => to_unsigned(7, 4),
    Wnum                => open,
    Rnum                => open,
    Almost_Empty        => open,
    Almost_Full         => read_fifo_alfull,
    Q                   => read_fifo_data,
    Empty               => read_fifo_empty,
    Full                => open
);

iwritefifo : entity mem.cdc_fifo
generic map (
    RD_D_SIZE           => 128+32+16, -- data, address, byte enable
    WR_D_SIZE           => 128+32+16,
    RD_DEPTH            => 16,
    WR_DEPTH            => 16,
    BLOCK_SRAM          => false
)
port map(
    Data                => (wfifo_be & wfifo_addr & wfifo_data),
    WrClk               => psx_clk_i,
    RdClk               => ddr_clk_i,
    WrEn                => wfifo_wr,
    RdEn                => wfifo_rden,
    Reset               => not rstn_i,
    AlmostEmptySetTh    => to_unsigned(2, 4),
    AlmostEmptyClrTh    => to_unsigned(3, 4),
    AlmostFullSetTh     => to_unsigned(14, 4),
    AlmostFullClrTh     => to_unsigned(13, 4),
    Wnum                => wfifo_wnum,
    Rnum                => open,
    Almost_Empty        => open,
    Almost_Full         => wfifo_alfull,
    Q                   => wfifo_data_out,
    Empty               => wfifo_empty,
    Full                => wfifo_full
);

-- ireadfifo : entity mem.SyncFifoFallThrough
-- generic map (
--     SIZE                => 16,
--     DATAWIDTH           => 128,
--     NEARFULLDISTANCE    => 8,
--     NEAREMPTYDISTANCE   => 2
-- )
-- port map (
--     clk             => ddr_clk_i,
--     reset           => not rstn_i,
--     Din             => ddr_rd_data_i,
--     Wr              => ddr_rd_data_valid_i,
--     Full            => open,
--     NearFull        => read_fifo_alfull,
--     Dout            => read_fifo_data,
--     Rd              => read_fifo_rden,
--     Empty           => read_fifo_empty,
--     NearEmpty       => open
-- );

end architecture;
