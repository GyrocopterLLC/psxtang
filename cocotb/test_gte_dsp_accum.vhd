library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;
use ieee.math_real.all;

library GW;

entity test_gte_dsp_accum is
port
(
    clk         : in std_logic;
    ACCUM       : in std_logic;
    MUL_A       : in signed(31 downto 0);
    MUL_B       : in signed(15 downto 0);
    ADD_C       : in signed(31 downto 0);
    DOUT        : out signed(44 downto 0)
);
end entity;

architecture arch of test_gte_dsp_accum is
    signal mulB_sgn_ext : std_logic_vector(17 downto 0); -- sign extend the mul2 input
    signal mulA_sgn_ext : std_logic_vector(53 downto 0); -- 27 bits, two times.
    signal addC_sgn_ext : std_logic_vector(47 downto 0);

    signal dsp1out        : std_logic_vector(47 downto 0);
    signal dsp2out        : std_logic_vector(47 downto 0);

    signal full_dsp_out   : std_logic_vector(44 downto 0);
    signal dsp1out_hi_resized : std_logic_vector(47 downto 0);

begin

    mulB_sgn_ext <= std_logic_vector(resize(MUL_B, 18));
    mulA_sgn_ext <= std_logic_vector(resize(MUL_A, 54));
    addC_sgn_ext <= std_logic_vector(resize(ADD_C, 48));


    mul_lo : entity GW.MULTALU27X18
    generic map(
        OREG_CLK => "CLK0",
        DYN_ACC_SEL => "TRUE"
    )
    port map(
        A => '0' & mulA_sgn_ext(25 downto 0),
        B => mulB_sgn_ext,
        C => addC_sgn_ext,
        D => (others => '0'),
        CE => "01",
        CLK => '0' & clk,
        RESET => "00",
        ACCSEL => ACCUM,
        DOUT => dsp1out,
        SIA => (others => '0'),
        CASI => (others => '0'),
        PSEL => '0',
        ASEL => '0',
        PADDSUB => '0',
        CSEL => '0',
        CASISEL => '0',
        ADDSUB => (others => '0')
    );

    dsp1out_hi_resized <= std_logic_vector(resize(signed(dsp1out(47 downto 26)), 48));

    mul_hi : entity GW.MULTALU27X18
    generic map(
        OREG_CLK => "CLK0",
        DYN_ACC_SEL => "TRUE"
    )
    port map(
        A => mulA_sgn_ext(52 downto 26),
        B => mulB_sgn_ext,
        C => dsp1out_hi_resized,
        D => (others => '0'),
        CE => "01",
        CLK => '0' & clk,
        RESET => "00",
        ACCSEL => ACCUM,
        DOUT => dsp2out,
        SIA => (others => '0'),
        CASI => (others => '0'),
        PSEL => '0',
        ASEL => '0',
        PADDSUB => '0',
        CSEL => '0',
        CASISEL => '0',
        ADDSUB => (others => '0')
    );

    full_dsp_out <= dsp2out(18 downto 0) & dsp1out(25 downto 0);

    DOUT <= signed(full_dsp_out);
end architecture;
