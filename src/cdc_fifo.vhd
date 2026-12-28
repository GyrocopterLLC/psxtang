-- Dual clock, first word fall through FIFO: the VHDL version of cdc_fifo_ssram.sv, which explains
-- the design and its timing. One difference: here each side leaves reset on the second rising edge of
-- its clock. BLOCK_SRAM picks the kind of RAM.
--
-- Both sides must have the same width and depth, and the depth must be a power of two.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;

entity cdc_fifo is
    generic (
        RD_D_SIZE  : integer := 32;
        WR_D_SIZE  : integer := 32;
        RD_DEPTH   : integer := 512;
        WR_DEPTH   : integer := 512;
        RD_A_SIZE  : integer := integer(ceil(log2(real(RD_DEPTH))));
        WR_A_SIZE  : integer := integer(ceil(log2(real(WR_DEPTH))));
        BLOCK_SRAM : boolean := true
    );
    port (
        Reset            : in  std_logic;

        -- write side (WrClk)
        WrClk            : in  std_logic;
        WrEn             : in  std_logic;
        Data             : in  std_logic_vector(WR_D_SIZE-1 downto 0);
        Full             : out std_logic;
        Wnum             : out unsigned(WR_A_SIZE downto 0);
        AlmostFullSetTh  : in  unsigned(WR_A_SIZE-1 downto 0);
        AlmostFullClrTh  : in  unsigned(WR_A_SIZE-1 downto 0);
        Almost_Full      : out std_logic;

        -- read side (RdClk)
        RdClk            : in  std_logic;
        RdEn             : in  std_logic;
        Q                : out std_logic_vector(RD_D_SIZE-1 downto 0);
        Empty            : out std_logic;
        Rnum             : out unsigned(RD_A_SIZE downto 0);
        AlmostEmptySetTh : in  unsigned(RD_A_SIZE-1 downto 0);
        AlmostEmptyClrTh : in  unsigned(RD_A_SIZE-1 downto 0);
        Almost_Empty     : out std_logic
    );
end entity;

architecture rtl of cdc_fifo is

    subtype position_t is unsigned(WR_A_SIZE downto 0);
    type storage_t is array (0 to WR_DEPTH-1) of std_logic_vector(WR_D_SIZE-1 downto 0);

    -- Gray codes of two positions DEPTH apart differ in exactly the top two bits
    constant TOP_TWO : position_t := shift_left(to_unsigned(3, WR_A_SIZE+1), WR_A_SIZE-1);

    function to_gray(pos : position_t) return position_t is
    begin
        return pos xor shift_right(pos, 1);
    end function;

    function from_gray(code : position_t) return position_t is
        variable pos    : position_t;
        variable parity : std_logic := '0';
    begin
        for i in position_t'range loop
            parity := parity xor code(i);
            pos(i) := parity;
        end loop;
        return pos;
    end function;

    signal wr_code      : position_t;   -- write position, Gray, sent to the read side
    signal rd_code      : position_t;   -- read position, Gray, sent to the write side

    signal wr_rst_pipe  : std_logic_vector(1 downto 0);
    signal wr_rst       : std_logic;
    signal push         : std_logic;
    signal full_r       : std_logic;
    signal wr_pos       : position_t;
    signal wr_pos_new   : position_t;
    signal rd_code_meta : position_t;
    signal rd_code_far  : position_t;
    signal wr_level     : position_t;   -- before this cycle's push
    signal wr_level_en  : position_t;   -- counting this cycle's write request

    signal rd_rst_pipe  : std_logic_vector(1 downto 0);
    signal rd_rst       : std_logic;
    signal empty_r      : std_logic;
    signal drained      : std_logic;    -- nothing left to show after this cycle's pop
    signal rd_pos       : position_t;
    signal rd_pos_new   : position_t;
    signal wr_code_meta : position_t;
    signal wr_code_far  : position_t;
    signal rd_level     : position_t;   -- before this cycle's pop
    signal empty_set_at : position_t;
    signal empty_clr_at : position_t;

begin

    -- synthesis translate_off
    assert RD_D_SIZE = WR_D_SIZE and RD_DEPTH = WR_DEPTH and WR_DEPTH = 2**WR_A_SIZE
        report "cdc_fifo: both sides need the same size, and a power of two depth"
        severity failure;
    -- synthesis translate_on

    ---------------------------------------------------------------- write side
    process (WrClk, Reset) begin
        if Reset = '1' then
            wr_rst_pipe <= "11";
        elsif rising_edge(WrClk) then
            wr_rst_pipe <= wr_rst_pipe(0) & '0';
        end if;
    end process;
    wr_rst <= wr_rst_pipe(1);

    Full        <= full_r;
    push        <= WrEn and not full_r;
    wr_pos_new  <= wr_pos + 1 when push = '1' else wr_pos;
    wr_level    <= wr_pos - from_gray(rd_code_far);
    wr_level_en <= wr_level + 1 when WrEn = '1' else wr_level;

    process (WrClk, wr_rst) begin
        if wr_rst = '1' then
            rd_code_meta <= (others => '0');
            rd_code_far  <= (others => '0');
            wr_pos       <= (others => '0');
            wr_code      <= (others => '0');
            full_r       <= '0';
            Wnum         <= (others => '0');
            Almost_Full  <= '0';
        elsif rising_edge(WrClk) then
            rd_code_meta <= rd_code;
            rd_code_far  <= rd_code_meta;
            wr_pos       <= wr_pos_new;
            wr_code      <= to_gray(wr_pos_new);
            if to_gray(wr_pos_new) = (rd_code_far xor TOP_TWO) then
                full_r <= '1';
            else
                full_r <= '0';
            end if;
            Wnum <= wr_level;
            if wr_level_en < AlmostFullClrTh then
                Almost_Full <= '0';
            elsif wr_level_en >= AlmostFullSetTh then
                Almost_Full <= '1';
            end if;
        end if;
    end process;

    ---------------------------------------------------------------- read side
    process (RdClk, Reset) begin
        if Reset = '1' then
            rd_rst_pipe <= "11";
        elsif rising_edge(RdClk) then
            rd_rst_pipe <= rd_rst_pipe(0) & '0';
        end if;
    end process;
    rd_rst <= rd_rst_pipe(1);

    Empty      <= empty_r;
    rd_pos_new <= rd_pos + 1 when RdEn = '1' and empty_r = '0' else rd_pos;
    drained    <= '1' when to_gray(rd_pos_new) = wr_code_far else '0';
    rd_level   <= from_gray(wr_code_far) - rd_pos;

    -- a read request counts as one word less: compare against thresholds one higher
    empty_set_at <= ('0' & AlmostEmptySetTh) + 1 when RdEn = '1' else '0' & AlmostEmptySetTh;
    empty_clr_at <= ('0' & AlmostEmptyClrTh) + 1 when RdEn = '1' else '0' & AlmostEmptyClrTh;

    process (RdClk, rd_rst) begin
        if rd_rst = '1' then
            wr_code_meta <= (others => '0');
            wr_code_far  <= (others => '0');
            rd_pos       <= (others => '0');
            rd_code      <= (others => '0');
            empty_r      <= '1';
            Rnum         <= (others => '0');
            Almost_Empty <= '1';
        elsif rising_edge(RdClk) then
            wr_code_meta <= wr_code;
            wr_code_far  <= wr_code_meta;
            rd_pos       <= rd_pos_new;
            rd_code      <= to_gray(rd_pos_new);
            empty_r      <= drained;
            Rnum         <= rd_level;
            if rd_level > empty_clr_at then
                Almost_Empty <= '0';
            elsif rd_level <= empty_set_at then
                Almost_Empty <= '1';
            end if;
        end if;
    end process;

    ---------------------------------------------------------------- storage
    -- one copy per kind of RAM, so that syn_ramstyle is a plain string
    in_ssram : if not BLOCK_SRAM generate
        signal storage : storage_t := (others => (others => '0'));
        attribute syn_ramstyle : string;
        attribute syn_ramstyle of storage : signal is "distributed_ram";
    begin
        process (WrClk) begin
            if rising_edge(WrClk) then
                if push = '1' then
                    storage(to_integer(wr_pos(WR_A_SIZE-1 downto 0))) <= Data;
                end if;
            end if;
        end process;

        process (RdClk, rd_rst) begin
            if rd_rst = '1' then
                Q <= (others => '0');
            elsif rising_edge(RdClk) then
                if drained = '0' then
                    Q <= storage(to_integer(rd_pos_new(RD_A_SIZE-1 downto 0)));
                end if;
            end if;
        end process;
    end generate;

    in_bsram : if BLOCK_SRAM generate
        signal storage : storage_t := (others => (others => '0'));
        attribute syn_ramstyle : string;
        attribute syn_ramstyle of storage : signal is "block_ram";
    begin
        process (WrClk) begin
            if rising_edge(WrClk) then
                if push = '1' then
                    storage(to_integer(wr_pos(WR_A_SIZE-1 downto 0))) <= Data;
                end if;
            end if;
        end process;

        process (RdClk, rd_rst) begin
            if rd_rst = '1' then
                Q <= (others => '0');
            elsif rising_edge(RdClk) then
                if drained = '0' then
                    Q <= storage(to_integer(rd_pos_new(RD_A_SIZE-1 downto 0)));
                end if;
            end if;
        end process;
    end generate;

end architecture;
