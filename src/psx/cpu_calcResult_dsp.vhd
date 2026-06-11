library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity cpu_calcResult_dsp is
port (
    value1_in                   : in  unsigned(31 downto 0);
    value2_in                   : in  unsigned(31 downto 0);
    --immData_in                  : in  unsigned(15 downto 0);

    -- addsub coding:
    -- 0 - value1 + value2
     --1 - value1 - value2
    addsub                      : in  std_logic;

    calcResult_out              : out unsigned(31 downto 0)
);
end entity;

architecture arch of cpu_calcResult_dsp is

signal C_i                      : std_logic_vector(47 downto 0);
signal D0_i                     : std_logic_vector(25 downto 0);
signal D1_i                     : std_logic_vector(25 downto 0);

signal CASO0                    : std_logic_vector(47 downto 0);

signal DOUT1                    : std_logic_vector(47 downto 0);

--component declaration
component MULTALU27X18
    generic (
          AREG_CLK : string := "BYPASS";
          AREG_CE : string := "CE0";
          AREG_RESET : string := "RESET0";
          BREG_CLK : string := "BYPASS";
          BREG_CE : string := "CE0";
          BREG_RESET : string := "RESET0";
          DREG_CLK : string := "BYPASS";
          DREG_CE : string := "CE0";
          DREG_RESET : string := "RESET0";
          C_IREG_CLK : string := "BYPASS";
          C_IREG_CE : string := "CE0";
          C_IREG_RESET : string := "RESET0";
          PSEL_IREG_CLK : string := "BYPASS";
          PSEL_IREG_CE : string := "CE0";
          PSEL_IREG_RESET : string := "RESET0";
          PADDSUB_IREG_CLK : string := "BYPASS";
          PADDSUB_IREG_CE : string := "CE0";
          PADDSUB_IREG_RESET : string := "RESET0";
          ADDSUB0_IREG_CLK : string := "BYPASS";
          ADDSUB0_IREG_CE : string := "CE0";
          ADDSUB0_IREG_RESET : string := "RESET0";
          ADDSUB1_IREG_CLK : string := "BYPASS";
          ADDSUB1_IREG_CE : string := "CE0";
          ADDSUB1_IREG_RESET : string := "RESET0";
          CSEL_IREG_CLK : string := "BYPASS";
          CSEL_IREG_CE : string := "CE0";
          CSEL_IREG_RESET : string := "RESET0";
          CASISEL_IREG_CLK : string := "BYPASS";
          CASISEL_IREG_CE : string := "CE0";
          CASISEL_IREG_RESET : string := "RESET0";
          ACCSEL_IREG_CLK : string := "BYPASS";
          ACCSEL_IREG_CE : string := "CE0";
          ACCSEL_IREG_RESET : string := "RESET0";
          PREG_CLK : string := "BYPASS";
          PREG_CE : string := "CE0";
          PREG_RESET : string := "RESET0";
          ADDSUB0_PREG_CLK : string := "BYPASS";
          ADDSUB0_PREG_CE : string := "CE0";
          ADDSUB0_PREG_RESET : string := "RESET0";
          ADDSUB1_PREG_CLK : string := "BYPASS";
          ADDSUB1_PREG_CE : string := "CE0";
          ADDSUB1_PREG_RESET : string := "RESET0";
          CSEL_PREG_CLK : string := "BYPASS";
          CSEL_PREG_CE : string := "CE0";
          CSEL_PREG_RESET : string := "RESET0";
          CASISEL_PREG_CLK : string := "BYPASS";
          CASISEL_PREG_CE : string := "CE0";
          CASISEL_PREG_RESET : string := "RESET0";
          ACCSEL_PREG_CLK : string := "BYPASS";
          ACCSEL_PREG_CE : string := "CE0";
          ACCSEL_PREG_RESET : string := "RESET0";
          C_PREG_CLK : string := "BYPASS";
          C_PREG_CE : string := "CE0";
          C_PREG_RESET : string := "RESET0";
          FB_PREG_EN : string := "FALSE";
          SOA_PREG_EN : string := "FALSE";
          OREG_CLK : string := "BYPASS";
          OREG_CE : string := "CE0";
          OREG_RESET : string := "RESET0";
          MULT_RESET_MODE : string := "SYNC";
          PRE_LOAD : bit_vector := X"000000000000";
          DYN_P_SEL : string := "FALSE";
          P_SEL : bit := '0';
          DYN_P_ADDSUB : string := "FALSE";
          P_ADDSUB : bit := '0';
          DYN_A_SEL : string := "FALSE";
          A_SEL : bit := '0';
          DYN_ADD_SUB_0 : string := "FALSE";
          ADD_SUB_0 : bit := '0';
          DYN_ADD_SUB_1 : string := "FALSE";
          ADD_SUB_1 : bit := '0';
          DYN_C_SEL : string := "FALSE";
          C_SEL : bit := '0';
          DYN_CASI_SEL : string := "FALSE";
          CASI_SEL : bit := '0';
          DYN_ACC_SEL : string := "FALSE";
          ACC_SEL : bit := '0';
          MULT12X12_EN : string := "FALSE"
    );
    port (
        DOUT: out std_logic_vector(47 downto 0);
        CASO: out std_logic_vector(47 downto 0);
        SOA: out std_logic_vector(26 downto 0);
        A: in std_logic_vector(26 downto 0);
        B: in std_logic_vector(17 downto 0);
        C: in std_logic_vector(47 downto 0);
        D: in std_logic_vector(25 downto 0);
        SIA: in std_logic_vector(26 downto 0);
        CASI: in std_logic_vector(47 downto 0);
        ACCSEL: in std_logic;
        CASISEL: in std_logic;
        ASEL: in std_logic;
        PSEL: in std_logic;
        CSEL: in std_logic;
        ADDSUB: in std_logic_vector(1 downto 0);
        PADDSUB: in std_logic;
        CLK: in std_logic_vector(1 downto 0);
        CE: in std_logic_vector(1 downto 0);
        RESET: in std_logic_vector(1 downto 0)
    );
end component;

begin

-- value1, always positive, goes to C input
C_i(31 downto 0) <= std_logic_vector(value1_in);
C_i(47 downto 32) <= (others => '0');

-- value2, which can be positive or negative, goes to input D
-- p add/sub can be used to add or subtract input D from input A
--
D0_i(15 downto 0) <= std_logic_vector(value2_in(15 downto 0));
D0_i(25 downto 16) <= (others => '0');
D1_i(15 downto 0) <= std_logic_vector(value2_in(31 downto 16));
D1_i(25 downto 16) <= (others => '0');

i_dsp_adder0 : MULTALU27X18
generic map (
    DYN_P_ADDSUB => "TRUE",
    P_SEL => '1'
)
port map (
    DOUT        => open,
    CASO        => CASO0,
    SOA         => open,
    A           => (others => '0'),
    B           => "00" & x"0001", -- multiply by 1
    C           => (others => '0'),
    D           => D0_i,
    SIA         => (others => '0'),
    CASI        => (others => '0'),
    ACCSEL      => '0',
    CASISEL     => '0',
    ASEL        => '0',
    PSEL        => '0',
    CSEL        => '0',
    ADDSUB      => (others => '0'),
    PADDSUB     => addsub,
    CLK         => (others => '0'),
    CE          => "11",
    RESET       => (others => '0')
);

i_dsp_adder1 : MULTALU27X18
generic map (
    DYN_P_ADDSUB => "TRUE",
    P_SEL => '1',
    CASI_SEL => '1'
)
port map (
    DOUT        => DOUT1,
    CASO        => open,
    SOA         => open,
    A           => (others => '0'),
    B           => "01" & x"0000", -- multiply by 2^16
    C           => C_i,
    D           => D1_i,
    SIA         => (others => '0'),
    CASI        => CASO0,
    ACCSEL      => '0',
    CASISEL     => '0',
    ASEL        => '0',
    PSEL        => '0',
    CSEL        => '0',
    ADDSUB      => (others => '0'),
    PADDSUB     => addsub,
    CLK         => (others => '0'),
    CE          => "11",
    RESET       => (others => '0')
);

calcResult_out <= unsigned(DOUT1(31 downto 0));

end architecture;
