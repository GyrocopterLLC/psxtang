library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all; 

entity simple_gpio is
port
(
    clk1x               : in  std_logic;
    ce                  : in  std_logic;
    reset               : in  std_logic;

    bus_gpio_addr       : in  unsigned(3 downto 0);
    bus_gpio_dataWrite  : in  std_logic_vector(31 downto 0);
    bus_gpio_read       : in  std_logic;
    bus_gpio_write      : in  std_logic;
    bus_gpio_dataRead   : out std_logic_vector(31 downto 0);

    gpio_out            : out std_logic_vector(7 downto 0);
    gpio_in             : in  std_logic_vector(7 downto 0);
    gpio_tris           : out std_logic_vector(7 downto 0)
);
end entity;

architecture arch of simple_gpio is
begin
process (clk1x) begin
    if rising_edge(clk1x) then
        if (reset) then
            gpio_out <= (others => '0');
            gpio_tris <= (others => '1');
        else
            if (bus_gpio_write = '1') then
                if (bus_gpio_addr = 0) then
                    gpio_out <= bus_gpio_dataWrite(15 downto 8);
                    gpio_tris <= bus_gpio_dataWrite(7 downto 0);
                end if;
            end if;
            if (bus_gpio_read = '1') then
                bus_gpio_dataRead(31 downto 24) <= (others => '0');
                if (bus_gpio_addr = 0) then
                    bus_gpio_dataRead(7 downto 0) <= gpio_tris;
                    bus_gpio_dataRead(15 downto 8) <= gpio_out;
                    bus_gpio_dataRead(23 downto 16) <= gpio_in;
                else
                    bus_gpio_dataRead(23 downto 0) <= (others => '0');
                end if;
            end if;
        end if;
    end if;
end process;

end architecture;
