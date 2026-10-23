library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity cdc_pulse is
port (
    rstn_i                 : in  std_logic;
    clk_src_i              : in  std_logic;
    clk_dest_i             : in  std_logic;
    pulse_src_i            : in  std_logic;
    pulse_dest_o           : out std_logic := '0'
);
end entity;

architecture arch of cdc_pulse is
    signal src_toggle       : std_logic := '0';
    signal dest_toggle      : std_logic_vector(2 downto 0) := "000";
begin

process(clk_src_i, rstn_i) begin
    if (rstn_i = '0') then
        src_toggle <= '0';
    elsif rising_edge(clk_src_i) then
        if(pulse_src_i = '1') then
            src_toggle <= not src_toggle;
        end if;
    end if;
end process;

process(clk_dest_i, rstn_i) begin
    if(rstn_i = '0') then
        dest_toggle <= "000";
    elsif rising_edge(clk_dest_i) then
        dest_toggle <= dest_toggle(1 downto 0) & src_toggle;
    end if;
end process;

pulse_dest_o <= dest_toggle(2) xor dest_toggle(1);

end architecture;
