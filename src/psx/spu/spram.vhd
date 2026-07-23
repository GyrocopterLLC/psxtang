library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all; 

entity spram is
generic (
    data_width : integer := 32;
    addr_width : integer := 14
);
port (
		clock		: IN STD_LOGIC;
		clken		: IN STD_LOGIC := '1';
		address	    : IN STD_LOGIC_VECTOR (addr_width-1 DOWNTO 0);
		data		: IN STD_LOGIC_VECTOR (data_width-1 DOWNTO 0);
		wren		: IN STD_LOGIC := '0';
		q			: OUT STD_LOGIC_VECTOR (data_width-1 DOWNTO 0)
);
end entity;

architecture arch of spram is
    signal dout_r  : std_logic_vector(data_width-1 downto 0) := (others => '0');
    type mem_array is array (0 to 2**addr_width-1) of std_logic_vector(data_width-1 downto 0);
    signal mem : mem_array := (others => (others => '0'));
        attribute syn_ramstyle: string;
        attribute syn_ramstyle of mem: signal is "block_ram";

begin
    process(clock) begin
        if rising_edge(clock) then
            if (clken = '1') then
                if (wren = '1') then
                    dout_r <= data; -- read pass-through
                                    -- since read-before-write is not supported on this device
                else
                    dout_r  <= mem(to_integer(unsigned(address)));
                end if;
            end if;
            if (wren = '1') then
                mem(to_integer(unsigned(address))) <= data;
            end if;
        end if;
    end process;

    q <= dout_r;

end architecture;


