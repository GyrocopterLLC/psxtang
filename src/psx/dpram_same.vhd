library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all; 

entity dpram is
generic (
    data_width : integer := 32;
    addr_width : integer := 14
);
port (
		clock_a		: IN STD_LOGIC;
		clken_a		: IN STD_LOGIC := '1';
		address_a	: IN STD_LOGIC_VECTOR (addr_width-1 DOWNTO 0);
		data_a		: IN STD_LOGIC_VECTOR (data_width-1 DOWNTO 0);
		wren_a		: IN STD_LOGIC := '0';
		q_a			: OUT STD_LOGIC_VECTOR (data_width-1 DOWNTO 0);

		clock_b		: IN STD_LOGIC;
		clken_b		: IN STD_LOGIC := '1';
		address_b	: IN STD_LOGIC_VECTOR (addr_width-1 DOWNTO 0);
		data_b		: IN STD_LOGIC_VECTOR (data_width-1 DOWNTO 0) := (others => '0');
		wren_b		: IN STD_LOGIC := '0';
		q_b			: OUT STD_LOGIC_VECTOR (data_width-1 DOWNTO 0)
);
end entity;

architecture arch of dpram is
    signal dout_a_r  : std_logic_vector(data_width-1 downto 0) := (others => '0');
    signal dout_b_r  : std_logic_vector(data_width-1 downto 0) := (others => '0');
    type mem_array is array (0 to 2**addr_width-1) of std_logic_vector(data_width-1 downto 0);
    signal mem : mem_array := (others => (others => '0'));
        attribute syn_ramstyle: string;
        attribute syn_ramstyle of mem: signal is "block_ram";

begin
    -- PORT A
    process(clock_a) begin
        if rising_edge(clock_a) then
            if (clken_a = '1') then
                dout_a_r  <= mem(to_integer(unsigned(address_a)));
            end if;
            if (wren_a = '1') then
                mem(to_integer(unsigned(address_a))) <= data_a;
            end if;
        end if;
    end process;

    -- PORT B
    process(clock_b) begin
        if rising_edge(clock_b) then
            if (clken_b = '1') then
                dout_b_r <= mem(to_integer(unsigned(address_b)));
            end if;
            if (wren_b = '1') then  
                mem(to_integer(unsigned(address_b))) <= data_b;
            end if;
        end if;
    end process;

    q_a <= dout_a_r;
    q_b <= dout_b_r;


end architecture;


