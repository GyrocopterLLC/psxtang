library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity gpu_vram_size_rounding is
    port(
        VRAMSizeIn          : in  unsigned(10 downto 0);
        VRAMSizeRoundedOut  : out unsigned(10 downto 0)
    )
end entity;

architecture arch of gpu_vram_size_rounding is
begin


-- this process copies the logic originally found in the GPU top level file
-- splitting it for each GPU subcomponent (hopefully!) solves timing issues
-- with calculating this sizeRounded value within a single 67'ish MHz clock cycle
process(all)
    variable size_rounded_temp : unsigned(10 downto 0);
begin

    size_rounded_temp := VRAMSizeIn;
    if (VRAMSizeIn(1 downto 0) /= "00") then -- round up read size to full 4*16bit
        size_rounded_temp(10 downto 2) := size_rounded_temp(10 downto 2) + 1;
    end if;

    size_rounded_temp := VRAMSizeIn;
    if (VRAMSizeIn(1 downto 0) /= "00") then -- round up read size to full 4*16bit
       size_rounded_temp(10 downto 2) := size_rounded_temp(10 downto 2) + 1;
    end if;
    if (reqVRAMXPos(1 downto 0) /= "00" and ((to_integer(reqVRAMXPos(1 downto 0)) + to_integer(VRAMSizeIn) > 4))) then
       size_rounded_temp(10 downto 2) := size_rounded_temp(10 downto 2) + 1;
    end if;
    if (size_rounded_temp > 1024) then size_rounded_temp := to_unsigned(1024, 11); end if;

    VRAMSizeRoundedOut <= size_rounded_temp;
end process;

end architecture;
