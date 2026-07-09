library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity gpu_reqVRAMwrap_dsp is
generic (
    subtract_amt                : unsigned(25 downto 0) := to_unsigned(1024,26)
);
port (
    reqVRAMXPos                 : in  unsigned(9 downto 0);
    reqVRAMSizeRounded          : in  unsigned(10 downto 0);

    reqVRAMwrap_out             : out signed(11 downto 0)
);
end entity;

architecture arch of gpu_reqVRAMwrap_dsp is

signal A_i                      : std_logic_vector(26 downto 0);
signal C_i                      : std_logic_vector(47 downto 0);
signal D_i                      : std_logic_vector(25 downto 0);

signal DOUT_o                   : std_logic_vector(47 downto 0);

--component declaration
--component MULTALU27X18
--    generic (
--          AREG_CLK : string := "BYPASS";
--          AREG_CE : string := "CE0";
--          AREG_RESET : string := "RESET0";
--          BREG_CLK : string := "BYPASS";
--          BREG_CE : string := "CE0";
--          BREG_RESET : string := "RESET0";
--          DREG_CLK : string := "BYPASS";
--          DREG_CE : string := "CE0";
--          DREG_RESET : string := "RESET0";
--          C_IREG_CLK : string := "BYPASS";
--          C_IREG_CE : string := "CE0";
--          C_IREG_RESET : string := "RESET0";
--          PSEL_IREG_CLK : string := "BYPASS";
--          PSEL_IREG_CE : string := "CE0";
--          PSEL_IREG_RESET : string := "RESET0";
--          PADDSUB_IREG_CLK : string := "BYPASS";
--          PADDSUB_IREG_CE : string := "CE0";
--          PADDSUB_IREG_RESET : string := "RESET0";
--          ADDSUB0_IREG_CLK : string := "BYPASS";
--          ADDSUB0_IREG_CE : string := "CE0";
--          ADDSUB0_IREG_RESET : string := "RESET0";
--          ADDSUB1_IREG_CLK : string := "BYPASS";
--          ADDSUB1_IREG_CE : string := "CE0";
--          ADDSUB1_IREG_RESET : string := "RESET0";
--          CSEL_IREG_CLK : string := "BYPASS";
--          CSEL_IREG_CE : string := "CE0";
--          CSEL_IREG_RESET : string := "RESET0";
--          CASISEL_IREG_CLK : string := "BYPASS";
--          CASISEL_IREG_CE : string := "CE0";
--          CASISEL_IREG_RESET : string := "RESET0";
--          ACCSEL_IREG_CLK : string := "BYPASS";
--          ACCSEL_IREG_CE : string := "CE0";
--          ACCSEL_IREG_RESET : string := "RESET0";
--          PREG_CLK : string := "BYPASS";
--          PREG_CE : string := "CE0";
--          PREG_RESET : string := "RESET0";
--          ADDSUB0_PREG_CLK : string := "BYPASS";
--          ADDSUB0_PREG_CE : string := "CE0";
--          ADDSUB0_PREG_RESET : string := "RESET0";
--          ADDSUB1_PREG_CLK : string := "BYPASS";
--          ADDSUB1_PREG_CE : string := "CE0";
--          ADDSUB1_PREG_RESET : string := "RESET0";
--          CSEL_PREG_CLK : string := "BYPASS";
--          CSEL_PREG_CE : string := "CE0";
--          CSEL_PREG_RESET : string := "RESET0";
--          CASISEL_PREG_CLK : string := "BYPASS";
--          CASISEL_PREG_CE : string := "CE0";
--          CASISEL_PREG_RESET : string := "RESET0";
--          ACCSEL_PREG_CLK : string := "BYPASS";
--          ACCSEL_PREG_CE : string := "CE0";
--          ACCSEL_PREG_RESET : string := "RESET0";
--          C_PREG_CLK : string := "BYPASS";
--          C_PREG_CE : string := "CE0";
--          C_PREG_RESET : string := "RESET0";
--          FB_PREG_EN : string := "FALSE";
--          SOA_PREG_EN : string := "FALSE";
--          OREG_CLK : string := "BYPASS";
--          OREG_CE : string := "CE0";
--          OREG_RESET : string := "RESET0";
--          MULT_RESET_MODE : string := "SYNC";
--          PRE_LOAD : bit_vector := X"000000000000";
--          DYN_P_SEL : string := "FALSE";
--          P_SEL : bit := '0';
--          DYN_P_ADDSUB : string := "FALSE";
--          P_ADDSUB : bit := '0';
--          DYN_A_SEL : string := "FALSE";
--          A_SEL : bit := '0';
--          DYN_ADD_SUB_0 : string := "FALSE";
--          ADD_SUB_0 : bit := '0';
--          DYN_ADD_SUB_1 : string := "FALSE";
--          ADD_SUB_1 : bit := '0';
--          DYN_C_SEL : string := "FALSE";
--          C_SEL : bit := '0';
--          DYN_CASI_SEL : string := "FALSE";
--          CASI_SEL : bit := '0';
--          DYN_ACC_SEL : string := "FALSE";
--          ACC_SEL : bit := '0';
--          MULT12X12_EN : string := "FALSE"
--    );
--    port (
--        DOUT: out std_logic_vector(47 downto 0);
--        CASO: out std_logic_vector(47 downto 0);
--        SOA: out std_logic_vector(26 downto 0);
--        A: in std_logic_vector(26 downto 0);
--        B: in std_logic_vector(17 downto 0);
--        C: in std_logic_vector(47 downto 0);
--        D: in std_logic_vector(25 downto 0);
--        SIA: in std_logic_vector(26 downto 0);
--        CASI: in std_logic_vector(47 downto 0);
--        ACCSEL: in std_logic;
--        CASISEL: in std_logic;
--        ASEL: in std_logic;
--        PSEL: in std_logic;
--        CSEL: in std_logic;
--        ADDSUB: in std_logic_vector(1 downto 0);
--        PADDSUB: in std_logic;
--        CLK: in std_logic_vector(1 downto 0);
--        CE: in std_logic_vector(1 downto 0);
--        RESET: in std_logic_vector(1 downto 0)
--    );
--end component;

begin

A_i(26 downto 10) <= (others => '0');
A_i(9 downto 0) <= std_logic_vector(reqVRAMXPos);

C_i(47 downto 11) <= (others => '0');
C_i(10 downto 0) <= std_logic_vector(reqVRAMSizeRounded);

D_i <= std_logic_vector(subtract_amt);

i_dsp_adder : entity work.MULTALU27X18
generic map (
    P_SEL => '1',
    P_ADDSUB => '1', -- always subtract
    C_SEL => '1'
)
port map (
    DOUT        => DOUT_o,
    CASO        => open,
    SOA         => open,
    A           => A_i,
    B           => "00" & x"0001", -- multiply by 1
    C           => C_i,
    D           => D_i,
    SIA         => (others => '0'),
    CASI        => (others => '0'),
    ACCSEL      => '0',
    CASISEL     => '0',
    ASEL        => '0',
    PSEL        => '0',
    CSEL        => '0',
    ADDSUB      => (others => '0'),
    PADDSUB     => '0',
    CLK         => (others => '0'),
    CE          => "11",
    RESET       => (others => '0')
);

reqVRAMwrap_out <= signed(DOUT_o(11 downto 0));

end architecture;
