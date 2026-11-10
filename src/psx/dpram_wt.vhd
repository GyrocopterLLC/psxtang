-- Dual port RAM: port A read/write in write-through mode, port B read only. Registered reads.
--
-- For RAMs whose write port is also read (cd_top's track table: written by the disc table,
-- read by GetTD on the same port). dpram_same.vhd returns the old contents on a port that
-- writes (read-before-write), and Gowin synthesizes that as WRITE_MODE 2'b10, which its place
-- and route then rejects. Here a write returns the new data on q_a (write-through, mode 2'b01).
-- Only port A writes, so the memory has a single driver and simulates without the X problem
-- of dpram_same.vhd (see cocotb/dpram_sim.vhd).

library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity dpram_wt is
generic (
    data_width : integer := 32;
    addr_width : integer := 8
);
port (
    clock_a   : in  std_logic;
    address_a : in  std_logic_vector(addr_width-1 downto 0);
    data_a    : in  std_logic_vector(data_width-1 downto 0);
    wren_a    : in  std_logic := '0';
    q_a       : out std_logic_vector(data_width-1 downto 0);

    clock_b   : in  std_logic;
    address_b : in  std_logic_vector(addr_width-1 downto 0);
    q_b       : out std_logic_vector(data_width-1 downto 0)
);
end entity;

architecture arch of dpram_wt is
    type mem_array is array (0 to 2**addr_width-1) of std_logic_vector(data_width-1 downto 0);
    signal mem : mem_array := (others => (others => '0'));
        attribute syn_ramstyle: string;
        attribute syn_ramstyle of mem: signal is "block_ram";
    signal dout_a_r : std_logic_vector(data_width-1 downto 0) := (others => '0');
    signal dout_b_r : std_logic_vector(data_width-1 downto 0) := (others => '0');
begin
    process (clock_a) begin
        if rising_edge(clock_a) then
            if (wren_a = '1') then
                mem(to_integer(unsigned(address_a))) <= data_a;
                dout_a_r <= data_a;
            else
                dout_a_r <= mem(to_integer(unsigned(address_a)));
            end if;
        end if;
    end process;

    process (clock_b) begin
        if rising_edge(clock_b) then
            dout_b_r <= mem(to_integer(unsigned(address_b)));
        end if;
    end process;

    q_a <= dout_a_r;
    q_b <= dout_b_r;
end architecture;
