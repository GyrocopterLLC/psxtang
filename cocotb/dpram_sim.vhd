-- Simulation replacement for src/psx/dpram_same.vhd (entity dpram, same generics and ports).
--
-- dpram_same.vhd writes its "mem" signal from two processes (port A and port B). Gowin synthesis
-- turns that into a true dual port block RAM, but in simulation each process is a separate driver
-- of every element of mem: port B keeps driving its initial zeros even when only port A writes, and
-- std_logic resolution turns every '1' written through port A into 'X'.
--
-- This model keeps the memory in one variable with a single driver. Behaviour matches dpram_same:
-- registered reads, each port reads the old contents when it writes the same address, and when both
-- clocks rise together both ports read before either write lands.

library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity dpram is
generic (
    data_width : integer := 32;
    addr_width : integer := 14
);
port (
    clock_a     : IN STD_LOGIC;
    clken_a     : IN STD_LOGIC := '1';
    address_a   : IN STD_LOGIC_VECTOR (addr_width-1 DOWNTO 0);
    data_a      : IN STD_LOGIC_VECTOR (data_width-1 DOWNTO 0);
    wren_a      : IN STD_LOGIC := '0';
    q_a         : OUT STD_LOGIC_VECTOR (data_width-1 DOWNTO 0);

    clock_b     : IN STD_LOGIC;
    clken_b     : IN STD_LOGIC := '1';
    address_b   : IN STD_LOGIC_VECTOR (addr_width-1 DOWNTO 0);
    data_b      : IN STD_LOGIC_VECTOR (data_width-1 DOWNTO 0) := (others => '0');
    wren_b      : IN STD_LOGIC := '0';
    q_b         : OUT STD_LOGIC_VECTOR (data_width-1 DOWNTO 0)
);
end entity;

architecture sim of dpram is
    signal dout_a_r  : std_logic_vector(data_width-1 downto 0) := (others => '0');
    signal dout_b_r  : std_logic_vector(data_width-1 downto 0) := (others => '0');
begin

    process(clock_a, clock_b)
        type mem_array is array (0 to 2**addr_width-1) of std_logic_vector(data_width-1 downto 0);
        variable mem  : mem_array := (others => (others => '0'));
        variable edge_a, edge_b : boolean;
    begin
        edge_a := rising_edge(clock_a);
        edge_b := rising_edge(clock_b);

        -- reads first, so a write at the same edge (either port) is not seen until the next read
        if (edge_a and clken_a = '1') then
            dout_a_r <= mem(to_integer(unsigned(address_a)));
        end if;
        if (edge_b and clken_b = '1') then
            dout_b_r <= mem(to_integer(unsigned(address_b)));
        end if;

        if (edge_a and wren_a = '1') then
            mem(to_integer(unsigned(address_a))) := data_a;
        end if;
        if (edge_b and wren_b = '1') then
            mem(to_integer(unsigned(address_b))) := data_b;
        end if;
    end process;

    q_a <= dout_a_r;
    q_b <= dout_b_r;

end architecture;
