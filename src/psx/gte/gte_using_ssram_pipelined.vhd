library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;
use STD.textio.all;

use work.pGTE.all;

entity gte is
   port
   (
      clk1x                : in  std_logic;
      clk2x                : in  std_logic;
      clk2xIndex           : in  std_logic;
      ce                   : in  std_logic;
      reset                : in  std_logic;

      WIDESCREEN           : in  std_logic_vector(1 downto 0);
      TURBO                : in  std_logic;

      gte_busy             : out std_logic;
      gte_readAddr         : in  unsigned(5 downto 0);
      gte_readData         : out unsigned(31 downto 0);
      gte_readEna          : in  std_logic;
      gte_writeAddr_in     : in  unsigned(5 downto 0);
      gte_writeData_in     : in  unsigned(31 downto 0);
      gte_writeEna_in      : in  std_logic;
      gte_cmdData          : in  unsigned(31 downto 0);
      gte_cmdEna           : in  std_logic;

      loading_savestate    : in  std_logic;
      SS_reset             : in  std_logic;
      SS_DataWrite         : in  std_logic_vector(31 downto 0);
      SS_Adr               : in  unsigned(5 downto 0);
      SS_wren              : in  std_logic;
      SS_rden              : in  std_logic;
      SS_DataRead          : out std_logic_vector(31 downto 0);
      SS_idle              : out std_logic;

      debug_firstGTE       : out std_logic
   );
end entity;

architecture arch of gte is

   -- input
   signal gte_writeAddr : unsigned(5 downto 0);
   signal gte_writeData : unsigned(31 downto 0);
   signal gte_writeEna  : std_logic;

   -- GTE data regs
   signal REG_V0X  : signed(15 downto 0);
   signal REG_V0Y  : signed(15 downto 0);
   signal REG_V0Z  : signed(15 downto 0);
   signal REG_V1X  : signed(15 downto 0);
   signal REG_V1Y  : signed(15 downto 0);
   signal REG_V1Z  : signed(15 downto 0);
   signal REG_V2X  : signed(15 downto 0);
   signal REG_V2Y  : signed(15 downto 0);
   signal REG_V2Z  : signed(15 downto 0);
   signal REG_RGBC : unsigned(31 downto 0);
   signal REG_OTZ  : unsigned(15 downto 0);
   signal REG_IR0  : signed(15 downto 0);
   signal REG_IR1  : signed(15 downto 0);
   signal REG_IR2  : signed(15 downto 0);
   signal REG_IR3  : signed(15 downto 0);
   signal REG_SX0  : signed(15 downto 0);
   signal REG_SY0  : signed(15 downto 0);
   signal REG_SX1  : signed(15 downto 0);
   signal REG_SY1  : signed(15 downto 0);
   signal REG_SX2  : signed(15 downto 0);
   signal REG_SY2  : signed(15 downto 0);
   signal REG_SZ0  : unsigned(15 downto 0);
   signal REG_SZ1  : unsigned(15 downto 0);
   signal REG_SZ2  : unsigned(15 downto 0);
   signal REG_SZ3  : unsigned(15 downto 0);
   signal REG_RGB0 : unsigned(31 downto 0);
   signal REG_RGB1 : unsigned(31 downto 0);
   signal REG_RGB2 : unsigned(31 downto 0);
   signal REG_RES1 : unsigned(31 downto 0);
   signal REG_MAC0 : signed(31 downto 0);
   signal REG_MAC1 : signed(31 downto 0);
   signal REG_MAC2 : signed(31 downto 0);
   signal REG_MAC3 : signed(31 downto 0);
   signal REG_IRGB : unsigned(14 downto 0);
   signal REG_ORGB : unsigned(14 downto 0);
   signal REG_LZCS : signed(31 downto 0);
   signal REG_LZCR : signed(31 downto 0);

   -- GTE control regs
   signal REG_RT11  : signed(15 downto 0);
   signal REG_RT12  : signed(15 downto 0);
   signal REG_RT13  : signed(15 downto 0);
   signal REG_RT21  : signed(15 downto 0);
   signal REG_RT22  : signed(15 downto 0);
   signal REG_RT23  : signed(15 downto 0);
   signal REG_RT31  : signed(15 downto 0);
   signal REG_RT32  : signed(15 downto 0);
   signal REG_RT33  : signed(15 downto 0);
   signal REG_TR0   : unsigned(31 downto 0);
   signal REG_TR1   : unsigned(31 downto 0);
   signal REG_TR2   : unsigned(31 downto 0);
   signal REG_LL11  : signed(15 downto 0);
   signal REG_LL12  : signed(15 downto 0);
   signal REG_LL13  : signed(15 downto 0);
   signal REG_LL21  : signed(15 downto 0);
   signal REG_LL22  : signed(15 downto 0);
   signal REG_LL23  : signed(15 downto 0);
   signal REG_LL31  : signed(15 downto 0);
   signal REG_LL32  : signed(15 downto 0);
   signal REG_LL33  : signed(15 downto 0);
   signal REG_BK0   : unsigned(31 downto 0);
   signal REG_BK1   : unsigned(31 downto 0);
   signal REG_BK2   : unsigned(31 downto 0);
   signal REG_LC11  : signed(15 downto 0);
   signal REG_LC12  : signed(15 downto 0);
   signal REG_LC13  : signed(15 downto 0);
   signal REG_LC21  : signed(15 downto 0);
   signal REG_LC22  : signed(15 downto 0);
   signal REG_LC23  : signed(15 downto 0);
   signal REG_LC31  : signed(15 downto 0);
   signal REG_LC32  : signed(15 downto 0);
   signal REG_LC33  : signed(15 downto 0);
   signal REG_FC0   : unsigned(31 downto 0);
   signal REG_FC1   : unsigned(31 downto 0);
   signal REG_FC2   : unsigned(31 downto 0);
   signal REG_OFX   : unsigned(31 downto 0);
   signal REG_OFY   : unsigned(31 downto 0);
   signal REG_H     : signed(15 downto 0);
   signal REG_DQA   : signed(15 downto 0);
   signal REG_DQB   : unsigned(31 downto 0);
   signal REG_ZSF3  : signed(15 downto 0);
   signal REG_ZSF4  : signed(15 downto 0);
   signal REG_FLAG  : unsigned(31 downto 0);

   -- widescreen
   signal IR1aspect     : signed(16 downto 0);
   signal IR1aspect_1   : signed(16 downto 0);
   signal IR1aspect_2   : signed(16 downto 0);

   -- calculation
   type tstate is
   (
      IDLE,
      CALC_RTPS,
      CALC_NCLIP,
      CALC_OP,
      CALC_DPCS,
      CALC_INTPL,
      CALC_MVMVA,
      CALC_NCDS,
      CALC_CDP,
      CALC_NCDT,
      CALC_NCCS,
      CALC_CC,
      CALC_NCS,
      CALC_NCT,
      CALC_SQR,
      CALC_DPCL,
      CALC_DPCT,
      CALC_AVSZ3,
      CALC_AVSZ4,
      CALC_RTPT,
      CALC_GPF,
      CALC_GPL,
      CALC_NCCT
   );
   signal state : tstate := IDLE;

   type tramsel is
   (
      RAM_IDLE,
      MAC1_MUL1,
      MAC1_MUL2,
      MAC2_MUL1,
      MAC2_MUL2,
      MAC3_MUL1,
      MAC3_MUL2,
      MACn_MUL2 -- all MUL2's
   );
   signal next_write_ram   : tramsel := RAM_IDLE;
   signal next_write_addr  : unsigned(3 downto 0);

   signal calcStep         : integer range 0 to 63;
   signal batchCount       : integer range 0 to 2;
   signal turbomode        : std_logic := '0';

   signal cmdShift         : std_logic;
   signal cmdsatIR         : std_logic;
   signal cmdMM            : unsigned(1 downto 0);
   signal cmdMV            : unsigned(1 downto 0);
   signal cmdTV            : unsigned(1 downto 0);

   --signal calcColor        : unsigned(23 downto 0);
   signal pushRGBfromMAC   : std_logic := '0';
   signal setOTZ           : std_logic := '0';
   signal pushSZandDivide  : std_logic := '0';
   signal pushSXY          : std_logic := '0';

   signal REG_IR2_1        : signed(15 downto 0);
   signal REG_IR2_2        : signed(15 downto 0);

   signal mac1_matrix      : signed(15 downto 0);
   signal mac2_matrix      : signed(15 downto 0);
   signal mac3_matrix      : signed(15 downto 0);

   signal mac1_vector      : signed(15 downto 0);
   signal mac2_vector      : signed(15 downto 0);
   signal mac3_vector      : signed(15 downto 0);

   --signal matrix00         : signed(15 downto 0);
   --signal matrix01         : signed(15 downto 0);
   --signal matrix02         : signed(15 downto 0);
   --signal matrix10         : signed(15 downto 0);
   --signal matrix11         : signed(15 downto 0);
   --signal matrix12         : signed(15 downto 0);
   --signal matrix20         : signed(15 downto 0);
   --signal matrix21         : signed(15 downto 0);
   --signal matrix22         : signed(15 downto 0);

   --signal vector0          : signed(15 downto 0);
   --signal vector1          : signed(15 downto 0);
   --signal vector2          : signed(15 downto 0);

   --signal translate0       : signed(31 downto 0);
   --signal translate1       : signed(31 downto 0);
   --signal translate2       : signed(31 downto 0);

   signal shiftvalue       : signed(31 downto 0);

   -- MAC registers ram
   -- MAC1, MUL1 input
   signal m11_reg_ra : unsigned(3 downto 0) := to_unsigned(0,4);
   signal m11_reg_wa : unsigned(3 downto 0) := to_unsigned(0,4);
   signal m11_reg_rd : signed(15 downto 0);
   signal m11_reg_wd : signed(15 downto 0);
   signal m11_reg_wen : std_logic := '0';
   -- MAC1, MUL1 input, upper 16 bits
   signal m11_upper_reg_ra : unsigned(3 downto 0) := to_unsigned(0,4);
   signal m11_upper_reg_wa : unsigned(3 downto 0) := to_unsigned(0,4);
   signal m11_upper_reg_rd : signed(15 downto 0);
   signal m11_upper_reg_wd : signed(15 downto 0);
   signal m11_upper_reg_wen : std_logic := '0';
   -- MAC1, MUL2 input
   signal m12_reg_ra : unsigned(3 downto 0) := to_unsigned(0,4);
   signal m12_reg_wa : unsigned(3 downto 0) := to_unsigned(0,4);
   signal m12_reg_rd : signed(15 downto 0);
   signal m12_reg_wd : signed(15 downto 0);
   signal m12_reg_wen : std_logic := '0';

   -- MAC2, MUL1 input
   signal m21_reg_ra : unsigned(3 downto 0) := to_unsigned(0,4);
   signal m21_reg_wa : unsigned(3 downto 0) := to_unsigned(0,4);
   signal m21_reg_rd : signed(15 downto 0);
   signal m21_reg_wd : signed(15 downto 0);
   signal m21_reg_wen : std_logic := '0';
   -- MAC2, MUL1 input, upper 16 bits
   signal m21_upper_reg_ra : unsigned(3 downto 0) := to_unsigned(0,4);
   signal m21_upper_reg_wa : unsigned(3 downto 0) := to_unsigned(0,4);
   signal m21_upper_reg_rd : signed(15 downto 0);
   signal m21_upper_reg_wd : signed(15 downto 0);
   signal m21_upper_reg_wen : std_logic := '0';
   -- MAC2, MUL2 input
   signal m22_reg_ra : unsigned(3 downto 0) := to_unsigned(0,4);
   signal m22_reg_wa : unsigned(3 downto 0) := to_unsigned(0,4);
   signal m22_reg_rd : signed(15 downto 0);
   signal m22_reg_wd : signed(15 downto 0);
   signal m22_reg_wen : std_logic := '0';

   -- MAC3, MUL1 input
   signal m31_reg_ra : unsigned(3 downto 0) := to_unsigned(0,4);
   signal m31_reg_wa : unsigned(3 downto 0) := to_unsigned(0,4);
   signal m31_reg_rd : signed(15 downto 0);
   signal m31_reg_wd : signed(15 downto 0);
   signal m31_reg_wen : std_logic := '0';
   -- MAC3, MUL1 input, upper 16 bits
   signal m31_upper_reg_ra : unsigned(3 downto 0) := to_unsigned(0,4);
   signal m31_upper_reg_wa : unsigned(3 downto 0) := to_unsigned(0,4);
   signal m31_upper_reg_rd : signed(15 downto 0);
   signal m31_upper_reg_wd : signed(15 downto 0);
   signal m31_upper_reg_wen : std_logic := '0';
   -- MAC3, MUL2 input
   signal m32_reg_ra : unsigned(3 downto 0) := to_unsigned(0,4);
   signal m32_reg_wa : unsigned(3 downto 0) := to_unsigned(0,4);
   signal m32_reg_rd : signed(15 downto 0);
   signal m32_reg_wd : signed(15 downto 0);
   signal m32_reg_wen : std_logic := '0';


   -- MACs
   signal MAC0req          : tMAC0req;
   signal mac0_result      : signed(34 downto 0);
   signal mac0_writeback   : std_logic;
   signal ir0_result       : signed(15 downto 0);
   signal ir0_writeback    : std_logic;
   signal mac0Last         : signed(34 downto 0);
   signal flagMac0UF       : std_logic;
   signal flagMac0OF       : std_logic;
   signal flagIR0          : std_logic;

   signal MAC1req          : tMAC123req;
   signal mac1_result      : signed(31 downto 0);
   signal mac1_writeback   : std_logic;
   signal ir1_result       : signed(15 downto 0);
   signal ir1_writeback    : std_logic;
   signal mac1Last         : signed(44 downto 0);
   signal flagMac1UF       : std_logic;
   signal flagMac1OF       : std_logic;
   signal flagIR1          : std_logic;

   signal MAC2req          : tMAC123req;
   signal mac2_result      : signed(31 downto 0);
   signal mac2_writeback   : std_logic;
   signal ir2_result       : signed(15 downto 0);
   signal ir2_writeback    : std_logic;
   signal mac2Last         : signed(44 downto 0);
   signal flagMac2UF       : std_logic;
   signal flagMac2OF       : std_logic;
   signal flagIR2          : std_logic;

   signal MAC3req          : tMAC123req;
   signal mac3_result      : signed(31 downto 0);
   signal mac3_writeback   : std_logic;
   signal ir3_result       : signed(15 downto 0);
   signal ir3_writeback    : std_logic;
   signal mac3Last         : signed(44 downto 0);
   signal mac3Shifted      : signed(31 downto 0);
   signal flagMac3UF       : std_logic;
   signal flagMac3OF       : std_logic;
   signal flagIR3          : std_logic;

   -- divide
   signal div_trigger      : std_logic;
   signal div_lhs          : unsigned(15 downto 0);
   signal div_rhs          : unsigned(15 downto 0);
   signal div_result       : unsigned(16 downto 0);
   signal div_Error        : std_logic;

   -- debug
   signal debugCnt         : unsigned(31 downto 0);

   -- savestates
   signal SSreadAddr       : unsigned(5 downto 0);
   signal SSrden           : std_logic;
   signal SS_readData      : std_logic_vector(31 downto 0);


   -- RAM map:
   -- | Var          | GTE Addr | MAC1         |                | MAC2           |                 | MAC3          |                |
   -- | ------------ | -------- | ------------ | -------------- | -------------- | --------------- | ------------- | -------------- |
   -- |              |          | MUL1         | MUL2           | MUL1           | MUL2            | MUL1          | MUL2           |
   -- | V0X          | 0 (lo)   |              | 0              |                | 0               |               | 0              |
   -- | V0Y          | 0 (hi)   |              | 1              |                | 1               |               | 1              |
   -- | V0Z          | 1        |              | 2              |                | 2               |               | 2              |
   -- | V1X          | 2 (lo)   |              | 3              |                | 3               |               | 3              |
   -- | V1Y          | 2 (hi)   |              | 4              |                | 4               |               | 4              |
   -- | V1Z          | 3        |              | 5              |                | 5               |               | 5              |
   -- | V2X          | 4 (lo)   |              | 6              |                | 6               |               | 6              |
   -- | V2Y          | 4 (hi)   |              | 7              |                | 7               |               | 7              |
   -- | V2Z          | 5        |              | 8              |                | 8               |               | 8              |
   -- | RGBC         | 6        | 5 (red byte) | 9 (red byte)   | 5 (green byte) | 9 (green byte)  | 5 (blue byte) | 9 (blue byte)  |
   -- | OTZ          | 7        |              |                |                |                 |               |                |
   -- | IR0          | 8        |              |                |                |                 |               |                |
   -- | IR1          | 9        |              |                |                |                 |               |                |
   -- | IR2          | 10       |              |                |                |                 |               |                |
   -- | IR3          | 11       |              |                |                |                 |               |                |
   -- | SXY0         | 12       |              |                |                |                 |               |                |
   -- | SXY1         | 13       |              |                |                |                 |               |                |
   -- | SXY2         | 14       |              |                |                |                 |               |                |
   -- | SXYP         | 15       |              |                |                |                 |               |                |
   -- | SZ0          | 16       |              |                |                |                 |               |                |
   -- | SZ1          | 17       |              |                |                |                 |               |                |
   -- | SZ2          | 18       |              |                |                |                 |               |                |
   -- | SZ3          | 19       |              |                |                |                 |               |                |
   -- | RGB0         | 20       | 6 (red byte) |                | 6 (green byte) |                 | 6 (blue byte) |                |
   -- | RGB1         | 21       |              |                |                |                 |               |                |
   -- | RGB2         | 22       |              |                |                |                 |               |                |
   -- | rsvd         | 23       |              |                |                |                 |               |                |
   -- | MAC0         | 24       |              |                |                |                 |               |                |
   -- | MAC1         | 25       |              |                |                |                 |               |                |
   -- | MAC2         | 26       |              |                |                |                 |               |                |
   -- | MAC3         | 27       |              |                |                |                 |               |                |
   -- | IRGB         | 28       |              |                |                |                 |               |                |
   -- | ORGB         | 29       |              |                |                |                 |               |                |
   -- | LZCS         | 30       |              |                |                |                 |               |                |
   -- | LZCR         | 31       |              |                |                |                 |               |                |
   -- | RT11         | 32 (lo)  | 0            |                | 4              |                 | 3             |                |
   -- | RT12         | 32 (hi)  | 1            |                |                |                 |               |                |
   -- | RT13         | 33 (lo)  | 2            |                |                |                 |               |                |
   -- | RT21         | 33 (hi)  |              |                | 0              |                 |               |                |
   -- | RT22         | 34 (lo)  | 3            |                | 1              |                 | 4             |                |
   -- | RT23         | 34 (hi)  |              |                | 2              |                 |               |                |
   -- | RT31         | 35 (lo)  |              |                |                |                 | 0             |                |
   -- | RT32         | 35 (hi)  |              |                |                |                 | 1             |                |
   -- | RT33         | 36 (lo)  | 4            |                | 3              |                 | 2             |                |
   -- | TR0          | 37       | 13           |                |                |                 |               |                |
   -- | TR1          | 38       |              |                | 13             |                 |               |                |
   -- | TR2          | 39       |              |                |                |                 | 13            |                |
   -- | LL11         | 40 (lo)  | 7            |                |                |                 |               |                |
   -- | LL12         | 40 (hi)  | 8            |                |                |                 |               |                |
   -- | LL13         | 41 (lo)  | 9            |                |                |                 |               |                |
   -- | LL21         | 41 (hi)  |              |                | 7              |                 |               |                |
   -- | LL22         | 42 (lo)  |              |                | 8              |                 |               |                |
   -- | LL23         | 42 (hi)  |              |                | 9              |                 |               |                |
   -- | LL31         | 43 (lo)  |              |                |                |                 | 7             |                |
   -- | LL32         | 43 (hi)  |              |                |                |                 | 8             |                |
   -- | LL33         | 44 (lo)  |              |                |                |                 | 9             |                |
   -- | BK0          | 45       | 14           |                |                |                 |               |                |
   -- | BK1          | 46       |              |                | 14             |                 |               |                |
   -- | BK2          | 47       |              |                |                |                 | 14            |                |
   -- | LC11         | 48 (lo)  | 10           |                |                |                 |               |                |
   -- | LC12         | 48 (hi)  | 11           |                |                |                 |               |                |
   -- | LC13         | 49 (lo)  | 12           |                |                |                 |               |                |
   -- | LC21         | 49 (hi)  |              |                | 10             |                 |               |                |
   -- | LC22         | 50 (lo)  |              |                | 11             |                 |               |                |
   -- | LC23         | 50 (hi)  |              |                | 12             |                 |               |                |
   -- | LC31         | 51 (lo)  |              |                |                |                 | 10            |                |
   -- | LC32         | 51 (hi)  |              |                |                |                 | 11            |                |
   -- | LC33         | 52 (lo)  |              |                |                |                 | 12            |                |
   -- | FC0          | 53       | 15           |                |                |                 |               |                |
   -- | FC1          | 54       |              |                | 15             |                 |               |                |
   -- | FC2          | 55       |              |                |                |                 | 15            |                |
   -- | OFX          | 56       |              |                |                |                 |               |                |
   -- | OFY          | 57       |              |                |                |                 |               |                |
   -- | H            | 58       |              |                |                |                 |               |                |
   -- | DQA          | 59       |              |                |                |                 |               |                |
   -- | DQB          | 60       |              |                |                |                 |               |                |
   -- | ZSF3         | 61       |              |                |                |                 |               |                |
   -- | ZSF4         | 62       |              |                |                |                 |               |                |
   -- | FLAG         | 63       |              |                |                |                 |               |                |
   -- | -constants-  |          |              |                |                |                 |               |                |
   -- | 4096         |          |              | 10             |                | 10              |               | 10             |
   -- | 16           |          |              | 11             |                | 11              |               | 11             |
   -- | 1            |          |              | 12             |                | 12              |               | 12             |

   -- MUL1 addresses
   constant RT11_RAMADDR : unsigned(3 downto 0) := to_unsigned(0,4);
   constant RT12_RAMADDR : unsigned(3 downto 0) := to_unsigned(1,4);
   constant RT13_RAMADDR : unsigned(3 downto 0) := to_unsigned(2,4);
   constant RT21_RAMADDR : unsigned(3 downto 0) := to_unsigned(0,4);
   constant RT22_RAMADDR : unsigned(3 downto 0) := to_unsigned(1,4);
   constant RT23_RAMADDR : unsigned(3 downto 0) := to_unsigned(2,4);
   constant RT31_RAMADDR : unsigned(3 downto 0) := to_unsigned(0,4);
   constant RT32_RAMADDR : unsigned(3 downto 0) := to_unsigned(1,4);
   constant RT33_RAMADDR : unsigned(3 downto 0) := to_unsigned(2,4);
   -- special RT's
   constant MAC1_RT22_RAMADDR : unsigned(3 downto 0) := to_unsigned(3,4);
   constant MAC1_RT33_RAMADDR : unsigned(3 downto 0) := to_unsigned(4,4);
   constant MAC2_RT33_RAMADDR : unsigned(3 downto 0) := to_unsigned(3,4);
   constant MAC2_RT11_RAMADDR : unsigned(3 downto 0) := to_unsigned(4,4);
   constant MAC3_RT11_RAMADDR : unsigned(3 downto 0) := to_unsigned(3,4);
   constant MAC3_RT22_RAMADDR : unsigned(3 downto 0) := to_unsigned(4,4);

   constant RGBC_RAMADDR : unsigned(3 downto 0) := to_unsigned(5,4);
   constant RGB0_RAMADDR : unsigned(3 downto 0) := to_unsigned(6,4);

   constant LL11_RAMADDR : unsigned(3 downto 0) := to_unsigned(7,4);
   constant LL12_RAMADDR : unsigned(3 downto 0) := to_unsigned(8,4);
   constant LL13_RAMADDR : unsigned(3 downto 0) := to_unsigned(9,4);
   constant LL21_RAMADDR : unsigned(3 downto 0) := to_unsigned(7,4);
   constant LL22_RAMADDR : unsigned(3 downto 0) := to_unsigned(8,4);
   constant LL23_RAMADDR : unsigned(3 downto 0) := to_unsigned(9,4);
   constant LL31_RAMADDR : unsigned(3 downto 0) := to_unsigned(7,4);
   constant LL32_RAMADDR : unsigned(3 downto 0) := to_unsigned(8,4);
   constant LL33_RAMADDR : unsigned(3 downto 0) := to_unsigned(9,4);

   constant LC11_RAMADDR : unsigned(3 downto 0) := to_unsigned(10,4);
   constant LC12_RAMADDR : unsigned(3 downto 0) := to_unsigned(11,4);
   constant LC13_RAMADDR : unsigned(3 downto 0) := to_unsigned(12,4);
   constant LC21_RAMADDR : unsigned(3 downto 0) := to_unsigned(10,4);
   constant LC22_RAMADDR : unsigned(3 downto 0) := to_unsigned(11,4);
   constant LC23_RAMADDR : unsigned(3 downto 0) := to_unsigned(12,4);
   constant LC31_RAMADDR : unsigned(3 downto 0) := to_unsigned(10,4);
   constant LC32_RAMADDR : unsigned(3 downto 0) := to_unsigned(11,4);
   constant LC33_RAMADDR : unsigned(3 downto 0) := to_unsigned(12,4);

   constant TR0_RAMADDR : unsigned(3 downto 0) := to_unsigned(13,4);
   constant TR1_RAMADDR : unsigned(3 downto 0) := to_unsigned(13,4);
   constant TR2_RAMADDR : unsigned(3 downto 0) := to_unsigned(13,4);
   constant BK0_RAMADDR : unsigned(3 downto 0) := to_unsigned(14,4);
   constant BK1_RAMADDR : unsigned(3 downto 0) := to_unsigned(14,4);
   constant BK2_RAMADDR : unsigned(3 downto 0) := to_unsigned(14,4);
   constant FC0_RAMADDR : unsigned(3 downto 0) := to_unsigned(15,4);
   constant FC1_RAMADDR : unsigned(3 downto 0) := to_unsigned(15,4);
   constant FC2_RAMADDR : unsigned(3 downto 0) := to_unsigned(15,4);

   -- 32 bit values need an upper 16 bit ram
   -- unfortunately mostly unused, but that's how it goes :(
   constant TR0_UPPER_RAMADDR : unsigned(3 downto 0) := to_unsigned(0, 4);
   constant TR1_UPPER_RAMADDR : unsigned(3 downto 0) := to_unsigned(0, 4);
   constant TR2_UPPER_RAMADDR : unsigned(3 downto 0) := to_unsigned(0, 4);
   constant BK0_UPPER_RAMADDR : unsigned(3 downto 0) := to_unsigned(1, 4);
   constant BK1_UPPER_RAMADDR : unsigned(3 downto 0) := to_unsigned(1, 4);
   constant BK2_UPPER_RAMADDR : unsigned(3 downto 0) := to_unsigned(1, 4);
   constant FC0_UPPER_RAMADDR : unsigned(3 downto 0) := to_unsigned(2, 4);
   constant FC1_UPPER_RAMADDR : unsigned(3 downto 0) := to_unsigned(2, 4);
   constant FC2_UPPER_RAMADDR : unsigned(3 downto 0) := to_unsigned(2, 4);

   -- MUL2 addresses
   constant V0X_RAMADDR : unsigned(3 downto 0) := to_unsigned(0,4);
   constant V0Y_RAMADDR : unsigned(3 downto 0) := to_unsigned(1,4);
   constant V0Z_RAMADDR : unsigned(3 downto 0) := to_unsigned(2,4);
   constant V1X_RAMADDR : unsigned(3 downto 0) := to_unsigned(3,4);
   constant V1Y_RAMADDR : unsigned(3 downto 0) := to_unsigned(4,4);
   constant V1Z_RAMADDR : unsigned(3 downto 0) := to_unsigned(5,4);
   constant V2X_RAMADDR : unsigned(3 downto 0) := to_unsigned(6,4);
   constant V2Y_RAMADDR : unsigned(3 downto 0) := to_unsigned(7,4);
   constant V2Z_RAMADDR : unsigned(3 downto 0) := to_unsigned(8,4);
   constant MUL2_RGBC_RAMADDR : unsigned(3 downto 0) := to_unsigned(9,4);
   constant CONST_2to12_RAMADDR : unsigned(3 downto 0) := to_unsigned(10,4);
   constant CONST_2to4_RAMADDR : unsigned(3 downto 0) := to_unsigned(11,4);
   constant CONST_2to0_RAMADDR : unsigned(3 downto 0) := to_unsigned(12,4);

begin

   gte_writeAddr <= SS_Adr                 when (loading_savestate = '1') else gte_writeAddr_in;
   gte_writeData <= unsigned(SS_DataWrite) when (loading_savestate = '1') else gte_writeData_in;
   gte_writeEna  <= SS_wren                when (loading_savestate = '1') else gte_writeEna_in;


   --process (all)
   --begin

   ---- defaults
   --mac1_matrix <= m11_reg_rd;
   --mac2_matrix <= m21_reg_rd;
   --mac3_matrix <= m31_reg_rd;
   --mac1_vector <= m12_reg_rd;
   --mac2_vector <= m22_reg_rd;
   --mac3_vector <= m32_reg_rd;
   ---- set addresses to zero
   --m11_reg_ra <= RT11_RAMADDR;
   --m21_reg_ra <= RT21_RAMADDR;
   --m31_reg_ra <= RT31_RAMADDR;
   --m11_upper_reg_ra <= TR0_UPPER_RAMADDR;
   --m21_upper_reg_ra <= TR1_UPPER_RAMADDR;
   --m31_upper_reg_ra <= TR2_UPPER_RAMADDR;
   --m12_reg_ra <= V0X_RAMADDR;
   --m22_reg_ra <= V0X_RAMADDR;
   --m32_reg_ra <= V0X_RAMADDR;

   ---- Read addresses for parameter RAM are assigned combinatorially. That way the data is ready in each
   ---- calculation step that needs it. If the address were assigned in the step that needs that data,
   ---- the data wouldn't be ready until the following clock cycle!
   --   case(state) is
   --   when IDLE =>
   --   when CALC_RTPS   =>
   --      case(calcStep) is
   --      -- step 0:  mac1 = RT11 * V0X + TR0
   --      --          mac2 = RT21 * V0X
   --      --          mac3 = RT31 * V0X
   --      -- step 1:  mac1 += RT12 * V0Y + TR1
   --      --          mac2 += RT22 * V0Y
   --      --          mac3 += RT32 * V0Y
   --      -- step 2:  mac1 += RT13 * V0Z + TR2
   --      --          mac2 += RT23 * V0Z
   --      --          mac3 += RT33 * V0Z
   --      -- other steps are MAC0 only
   --      when 0 =>
   --          m11_reg_ra <= RT11_RAMADDR;
   --          m12_reg_ra <= V0X_RAMADDR;
   --          m21_reg_ra <= RT21_RAMADDR;
   --          m22_reg_ra <= V0X_RAMADDR;
   --          m31_reg_ra <= RT31_RAMADDR;
   --          m32_reg_ra <= V0X_RAMADDR;
   --      when 1 =>
   --          m11_reg_ra <= RT12_RAMADDR;
   --          m12_reg_ra <= V0Y_RAMADDR;
   --          m21_reg_ra <= RT22_RAMADDR;
   --          m22_reg_ra <= V0Y_RAMADDR;
   --          m31_reg_ra <= RT32_RAMADDR;
   --          m32_reg_ra <= V0Y_RAMADDR;
   --      when 2 =>
   --          m11_reg_ra <= RT13_RAMADDR;
   --          m12_reg_ra <= V0Z_RAMADDR;
   --          m21_reg_ra <= RT23_RAMADDR;
   --          m22_reg_ra <= V0Z_RAMADDR;
   --          m31_reg_ra <= RT33_RAMADDR;
   --          m32_reg_ra <= V0Z_RAMADDR;
   --      when others => null;
   --      end case;
   --   when CALC_NCLIP  =>
   --   when CALC_OP     =>
   --     case(calcStep) is
   --     -- step 0:  mac1 = RT22*IR3
   --     --          mac2 = RT33*IR1
   --     --          mac3 = RT11*IR2
   --     -- step 1:  mac1 -= RT33*IR2
   --     --          mac2 -= RT11*IR3
   --     --          mac3 -= RT22*IR1
   --     when 0 =>
   --         m11_reg_ra <= MAC1_RT22_RAMADDR;
   --         m21_reg_ra <= MAC2_RT33_RAMADDR;
   --         m31_reg_ra <= MAC3_RT11_RAMADDR;
   --     when 1 =>
   --         m11_reg_ra <= MAC1_RT33_RAMADDR;
   --         m21_reg_ra <= MAC2_RT11_RAMADDR;
   --         m31_reg_ra <= MAC3_RT22_RAMADDR;
   --     when others => null;
   --     end case;
   --   when CALC_DPCS  =>
   --     case(calcStep) is
   --     -- step 0:  mac1 = RGBC[red] << 16
   --     --          mac2 = RGBC[green] << 16
   --     --          mac3 = RGBC[blue] << 16
   --     -- step 1:  mac1 = FC0 << 12 - step0_result
   --     --          mac2 = FC1 << 12 - step0_result
   --     --          mac3 = FC2 << 12 - step0_result
   --     -- step 4:  mac1 = IR1*IR0 + step0_result
   --     --          mac2 = IR2*IR0 + step0_result
   --     --          mac3 = IR3*IR0 + step0_result
   --     when 0 =>
   --         m11_reg_ra <= RGBC_RAMADDR;
   --         m21_reg_ra <= RGBC_RAMADDR;
   --         m31_reg_ra <= RGBC_RAMADDR;
   --     when 1 =>
   --         m11_reg_ra <= FC0_RAMADDR;
   --         m21_reg_ra <= FC1_RAMADDR;
   --         m31_reg_ra <= FC2_RAMADDR;
   --         m11_upper_reg_ra <= FC0_UPPER_RAMADDR;
   --         m21_upper_reg_ra <= FC1_UPPER_RAMADDR;
   --         m31_upper_reg_ra <= FC2_UPPER_RAMADDR;
   --         m12_reg_ra <= CONST_2to12_RAMADDR;
   --         m22_reg_ra <= CONST_2to12_RAMADDR;
   --         m32_reg_ra <= CONST_2to12_RAMADDR;
   --     when others => null;
   --     end case;
   --   when CALC_INTPL  =>
   --     case(calcStep) is
   --     -- step 0:  mac1 = IR1 << 12
   --     --          mac2 = IR2 << 12
   --     --          mac3 = IR3 << 12
   --     -- step 1:  mac1 = FC0 << 12 - step0_result
   --     --          mac2 = FC1 << 12 - step0_result
   --     --          mac3 = FC2 << 12 - step0_result
   --     -- step 4:  mac1 = IR1*IR0 + step0_result
   --     --          mac2 = IR2*IR0 + step0_result
   --     --          mac3 = IR3*IR0 + step0_result
   --     when 0 =>
   --         m12_reg_ra <= CONST_2to12_RAMADDR;
   --         m22_reg_ra <= CONST_2to12_RAMADDR;
   --         m32_reg_ra <= CONST_2to12_RAMADDR;
   --     when 1 =>
   --         m11_reg_ra <= FC0_RAMADDR;
   --         m11_upper_reg_ra <= FC0_UPPER_RAMADDR;
   --         m21_reg_ra <= FC1_RAMADDR;
   --         m21_upper_reg_ra <= FC1_UPPER_RAMADDR;
   --         m31_reg_ra <= FC2_RAMADDR;
   --         m31_upper_reg_ra <= FC2_UPPER_RAMADDR;
   --         m12_reg_ra <= CONST_2to12_RAMADDR;
   --         m22_reg_ra <= CONST_2to12_RAMADDR;
   --         m32_reg_ra <= CONST_2to12_RAMADDR;
   --     when others => null;
   --     end case;
   --   when CALC_MVMVA  =>
   --     case(calcStep) is
   --     -- step 0:  (original GTE vhdl)
   --     --        - assign matrix00 to 22 to either RTxx, LLxx, or LCxx
   --     --          or to a weird combo of RGBC, IR0, and RT (buggy)
   --     --        - assign vector0,1,2 to VnX, VnY, VxZ or IR1,2,3
   --     --        - assign translate0,1,2 to TRn, BKn, FCn, or zero
   --     -- step 1:  mac1 = translate0 << 12
   --     --          mac2 = translate1 << 12
   --     --          mac3 = translate2 << 12
   --     -- step 2:  mac1 += matrix00 * vector0
   --     --          mac2 += matrix10 * vector0
   --     --          mac3 += matrix20 * vector0
   --     -- step 3:  mac1 += matrix01 * vector1
   --     --          mac2 += matrix11 * vector1
   --     --          mac3 += matrix21 * vector1
   --     -- step 4:  mac1 += matrix02 * vector2
   --     --          mac2 += matrix12 * vector2
   --     --          mac3 += matrix22 * vector2
   --     --
   --     -- For this version, we don't need the step 0 from the original
   --     -- so everything can happen one cycle earlier
   --     when 0 =>
   --         case(cmdTV) is
   --             when "00" =>
   --                 m11_upper_reg_ra <= TR0_UPPER_RAMADDR;
   --                 m11_reg_ra <= TR0_RAMADDR;
   --                 m21_upper_reg_ra <= TR1_UPPER_RAMADDR;
   --                 m21_reg_ra <= TR1_RAMADDR;
   --                 m31_upper_reg_ra <= TR2_UPPER_RAMADDR;
   --                 m31_reg_ra <= TR2_RAMADDR;
   --             when "01" =>
   --                 m11_upper_reg_ra <= BK0_UPPER_RAMADDR;
   --                 m11_reg_ra <= BK0_RAMADDR;
   --                 m21_upper_reg_ra <= BK1_UPPER_RAMADDR;
   --                 m21_reg_ra <= BK1_RAMADDR;
   --                 m31_upper_reg_ra <= BK2_UPPER_RAMADDR;
   --                 m31_reg_ra <= BK2_RAMADDR;
   --             when "10" =>
   --                 m11_upper_reg_ra <= FC0_UPPER_RAMADDR;
   --                 m11_reg_ra <= FC0_RAMADDR;
   --                 m21_upper_reg_ra <= FC1_UPPER_RAMADDR;
   --                 m21_reg_ra <= FC1_RAMADDR;
   --                 m31_upper_reg_ra <= FC2_UPPER_RAMADDR;
   --                 m31_reg_ra <= FC2_RAMADDR;
   --             when "11" => null; -- zero is assigned in the function below
   --             when others => null;
   --         end case;
   --         m12_reg_ra <= CONST_2to12_RAMADDR;
   --         m22_reg_ra <= CONST_2to12_RAMADDR;
   --         m32_reg_ra <= CONST_2to12_RAMADDR;
   --     when 1 =>
   --         case(cmdMM) is
   --             when "00" =>
   --                 m11_reg_ra <= RT11_RAMADDR;
   --                 m21_reg_ra <= RT21_RAMADDR;
   --                 m31_reg_ra <= RT31_RAMADDR;
   --             when "01" =>
   --                 m11_reg_ra <= LL11_RAMADDR;
   --                 m21_reg_ra <= LL21_RAMADDR;
   --                 m31_reg_ra <= LL31_RAMADDR;
   --             when "10" =>
   --                 m11_reg_ra <= LC11_RAMADDR;
   --                 m21_reg_ra <= LC21_RAMADDR;
   --                 m31_reg_ra <= LC31_RAMADDR;
   --             when "11" => -- buggy thing, optional to implement? nothing should use it
   --                 mac1_matrix <= to_signed(0, 16) - signed((x"0" & REG_RGBC(7 downto 0) & x"0"));
   --                 mac2_matrix <= REG_RT13;
   --                 m31_reg_ra <= MAC3_RT22_RAMADDR;
   --             when others => null;
   --         end case;
   --         case(cmdMV) is
   --             when "00" =>
   --                 m12_reg_ra <= V0X_RAMADDR;
   --                 m22_reg_ra <= V0X_RAMADDR;
   --                 m32_reg_ra <= V0X_RAMADDR;
   --             when "01" =>
   --                 m12_reg_ra <= V1X_RAMADDR;
   --                 m22_reg_ra <= V1X_RAMADDR;
   --                 m32_reg_ra <= V1X_RAMADDR;
   --             when "10" =>
   --                 m12_reg_ra <= V2X_RAMADDR;
   --                 m22_reg_ra <= V2X_RAMADDR;
   --                 m32_reg_ra <= V2X_RAMADDR;
   --             when "11" => -- IRs assigned instead
   --                 mac1_vector <= REG_IR1;
   --                 mac2_vector <= REG_IR1;
   --                 mac3_vector <= REG_IR1;
   --             when others => null;
   --         end case;

   --     when 2 =>
   --         case(cmdMM) is
   --             when "00" =>
   --                 m11_reg_ra <= RT12_RAMADDR;
   --                 m21_reg_ra <= RT22_RAMADDR;
   --                 m31_reg_ra <= RT32_RAMADDR;
   --             when "01" =>
   --                 m11_reg_ra <= LL12_RAMADDR;
   --                 m21_reg_ra <= LL22_RAMADDR;
   --                 m31_reg_ra <= LL32_RAMADDR;
   --             when "10" =>
   --                 m11_reg_ra <= LC12_RAMADDR;
   --                 m21_reg_ra <= LC22_RAMADDR;
   --                 m31_reg_ra <= LC32_RAMADDR;
   --             when "11" => -- buggy thing, optional to implement? nothing should use it
   --                 mac1_matrix <= signed(x"0" & REG_RGBC(7 downto 0) & x"0");
   --                 mac2_matrix <= REG_RT13;
   --                 m31_reg_ra <= MAC3_RT22_RAMADDR;
   --             when others => null;
   --         end case;
   --         case(cmdMV) is
   --             when "00" =>
   --                 m12_reg_ra <= V0Y_RAMADDR;
   --                 m22_reg_ra <= V0Y_RAMADDR;
   --                 m32_reg_ra <= V0Y_RAMADDR;
   --             when "01" =>
   --                 m12_reg_ra <= V1Y_RAMADDR;
   --                 m22_reg_ra <= V1Y_RAMADDR;
   --                 m32_reg_ra <= V1Y_RAMADDR;
   --             when "10" =>
   --                 m12_reg_ra <= V2Y_RAMADDR;
   --                 m22_reg_ra <= V2Y_RAMADDR;
   --                 m32_reg_ra <= V2Y_RAMADDR;
   --             when "11" => -- IRs assigned instead
   --                 mac1_vector <= REG_IR2;
   --                 mac2_vector <= REG_IR2;
   --                 mac3_vector <= REG_IR2;
   --             when others => null;
   --         end case;

   --     when 3 =>
   --         case(cmdMM) is
   --             when "00" =>
   --                 m11_reg_ra <= RT13_RAMADDR;
   --                 m21_reg_ra <= RT23_RAMADDR;
   --                 m31_reg_ra <= RT33_RAMADDR;
   --             when "01" =>
   --                 m11_reg_ra <= LL13_RAMADDR;
   --                 m21_reg_ra <= LL23_RAMADDR;
   --                 m31_reg_ra <= LL33_RAMADDR;
   --             when "10" =>
   --                 m11_reg_ra <= LC13_RAMADDR;
   --                 m21_reg_ra <= LC23_RAMADDR;
   --                 m31_reg_ra <= LC33_RAMADDR;
   --             when "11" => -- buggy thing, optional to implement? nothing should use it
   --                 mac1_matrix <= REG_IR0;
   --                 mac2_matrix <= REG_RT13;
   --                 m31_reg_ra <= MAC3_RT22_RAMADDR;
   --             when others => null;
   --         end case;
   --         case(cmdMV) is
   --             when "00" =>
   --                 m12_reg_ra <= V0Z_RAMADDR;
   --                 m22_reg_ra <= V0Z_RAMADDR;
   --                 m32_reg_ra <= V0Z_RAMADDR;
   --             when "01" =>
   --                 m12_reg_ra <= V1Z_RAMADDR;
   --                 m22_reg_ra <= V1Z_RAMADDR;
   --                 m32_reg_ra <= V1Z_RAMADDR;
   --             when "10" =>
   --                 m12_reg_ra <= V2Z_RAMADDR;
   --                 m22_reg_ra <= V2Z_RAMADDR;
   --                 m32_reg_ra <= V2Z_RAMADDR;
   --             when "11" => -- IRs assigned instead
   --                 mac1_vector <= REG_IR3;
   --                 mac2_vector <= REG_IR3;
   --                 mac3_vector <= REG_IR3;
   --             when others => null;
   --         end case;
   --     when others => null;
   --     end case;
   --   when CALC_NCDS | CALC_NCDT  =>
   --     case (calcStep) is
   --     -- step 0:  mac1 = LL11*V0X
   --     --          mac2 = LL21*V0X
   --     --          mac3 = LL31*V0X
   --     -- step 1:  mac1 += LL12*V0Y
   --     --          mac2 += LL22*V0Y
   --     --          mac3 += LL32*V0Y
   --     -- step 2:  mac1 += LL13*V0Z
   --     --          mac2 += LL23*V0Z
   --     --          mac3 += LL33*V0Z
   --     -- step 3:  mac1 = BK0<<12
   --     --          mac2 = BK1<<12
   --     --          mac3 = BK2<<12
   --     -- step 5:  mac1 += LC11*IR1
   --     --          mac2 += LC21*IR1
   --     --          mac3 += LC31*IR1
   --     -- step 6:  mac1 += LC12*IR2
   --     --          mac2 += LC22*IR2
   --     --          mac3 += LC32*IR2
   --     -- step 7:  mac1 += LC13*IR3
   --     --          mac2 += LC23*IR3
   --     --          mac3 += LC33*IR3
   --     -- step 10: mac1 = IR1*RGBC[red]
   --     --          mac2 = IR2*RGBC[green]
   --     --          mac3 = IR3*RGBC[blue]
   --     -- step 12: mac1 = mac1_result<<4
   --     --          mac2 = mac2_result<<4
   --     --          mac3 = mac3_result<<4
   --     -- step 13: mac1 += FC0<<12
   --     --          mac2 += FC1<<12
   --     --          mac3 += FC2<<12
   --     -- step 16: mac1 = IR1*IR0
   --     --          mac2 = IR2*IR0
   --     --          mac3 = IR3*IR0
   --     -- NCDT: steps 0->2 repeat with V1xyz, V2xyz
   --     when 0 =>
   --         case(batchCount) is
   --             when 0 =>
   --                 m12_reg_ra <= V0X_RAMADDR;
   --                 m22_reg_ra <= V0X_RAMADDR;
   --                 m32_reg_ra <= V0X_RAMADDR;
   --             when 1 =>
   --                 m12_reg_ra <= V1X_RAMADDR;
   --                 m22_reg_ra <= V1X_RAMADDR;
   --                 m32_reg_ra <= V1X_RAMADDR;
   --             when 2 =>
   --                 m12_reg_ra <= V2X_RAMADDR;
   --                 m22_reg_ra <= V2X_RAMADDR;
   --                 m32_reg_ra <= V2X_RAMADDR;
   --             when others => null;
   --         end case;
   --         m11_reg_ra <= LL11_RAMADDR;
   --         m21_reg_ra <= LL21_RAMADDR;
   --         m31_reg_ra <= LL31_RAMADDR;
   --     when 1 =>
   --         case(batchCount) is
   --             when 0 =>
   --                 m12_reg_ra <= V0Y_RAMADDR;
   --                 m22_reg_ra <= V0Y_RAMADDR;
   --                 m32_reg_ra <= V0Y_RAMADDR;
   --             when 1 =>
   --                 m12_reg_ra <= V1Y_RAMADDR;
   --                 m22_reg_ra <= V1Y_RAMADDR;
   --                 m32_reg_ra <= V1Y_RAMADDR;
   --             when 2 =>
   --                 m12_reg_ra <= V2Y_RAMADDR;
   --                 m22_reg_ra <= V2Y_RAMADDR;
   --                 m32_reg_ra <= V2Y_RAMADDR;
   --             when others => null;
   --         end case;
   --         m11_reg_ra <= LL12_RAMADDR;
   --         m21_reg_ra <= LL22_RAMADDR;
   --         m31_reg_ra <= LL32_RAMADDR;
   --     when 2 =>
   --         case(batchCount) is
   --             when 0 =>
   --                 m12_reg_ra <= V0Z_RAMADDR;
   --                 m22_reg_ra <= V0Z_RAMADDR;
   --                 m32_reg_ra <= V0Z_RAMADDR;
   --             when 1 =>
   --                 m12_reg_ra <= V1Z_RAMADDR;
   --                 m22_reg_ra <= V1Z_RAMADDR;
   --                 m32_reg_ra <= V1Z_RAMADDR;
   --             when 2 =>
   --                 m12_reg_ra <= V2Z_RAMADDR;
   --                 m22_reg_ra <= V2Z_RAMADDR;
   --                 m32_reg_ra <= V2Z_RAMADDR;
   --             when others => null;
   --         end case;
   --         m11_reg_ra <= LL13_RAMADDR;
   --         m21_reg_ra <= LL23_RAMADDR;
   --         m31_reg_ra <= LL33_RAMADDR;
   --     when 3 =>
   --         m11_upper_reg_ra <= BK0_UPPER_RAMADDR;
   --         m11_reg_ra <= BK0_RAMADDR;
   --         m21_upper_reg_ra <= BK1_UPPER_RAMADDR;
   --         m21_reg_ra <= BK1_RAMADDR;
   --         m31_upper_reg_ra <= BK2_UPPER_RAMADDR;
   --         m31_reg_ra <= BK2_RAMADDR;
   --         m12_reg_ra <= CONST_2to12_RAMADDR;
   --         m22_reg_ra <= CONST_2to12_RAMADDR;
   --         m32_reg_ra <= CONST_2to12_RAMADDR;
   --     when 5 =>
   --         m11_reg_ra <= LC11_RAMADDR;
   --         m21_reg_ra <= LC21_RAMADDR;
   --         m31_reg_ra <= LC31_RAMADDR;
   --     when 6 =>
   --         m11_reg_ra <= LC12_RAMADDR;
   --         m21_reg_ra <= LC22_RAMADDR;
   --         m31_reg_ra <= LC32_RAMADDR;
   --     when 7 =>
   --         m11_reg_ra <= LC13_RAMADDR;
   --         m21_reg_ra <= LC23_RAMADDR;
   --         m31_reg_ra <= LC33_RAMADDR;
   --     when 10 =>
   --         m12_reg_ra <= MUL2_RGBC_RAMADDR;
   --         m22_reg_ra <= MUL2_RGBC_RAMADDR;
   --         m32_reg_ra <= MUL2_RGBC_RAMADDR;
   --     when 12 =>
   --         m12_reg_ra <= CONST_2to4_RAMADDR;
   --         m22_reg_ra <= CONST_2to4_RAMADDR;
   --         m32_reg_ra <= CONST_2to4_RAMADDR;
   --     when 13 =>
   --         m11_upper_reg_ra <= FC0_UPPER_RAMADDR;
   --         m11_reg_ra <= FC0_RAMADDR;
   --         m21_upper_reg_ra <= FC1_UPPER_RAMADDR;
   --         m21_reg_ra <= FC1_RAMADDR;
   --         m31_upper_reg_ra <= FC2_UPPER_RAMADDR;
   --         m31_reg_ra <= FC2_RAMADDR;
   --         m12_reg_ra <= CONST_2to12_RAMADDR;
   --         m22_reg_ra <= CONST_2to12_RAMADDR;
   --         m32_reg_ra <= CONST_2to12_RAMADDR;
   --     when others => null;
   --     end case;
   --   when CALC_CDP    =>
   --     case (calcStep) is
   --     -- step 0:  mac1 = BK0<<12
   --     --          mac2 = BK1<<12
   --     --          mac3 = BK2<<12
   --     -- step 1:  mac1 += LC11*IR1
   --     --          mac2 += LC21*IR1
   --     --          mac3 += LC31*IR1
   --     -- step 2:  mac1 += LC12*IR2
   --     --          mac2 += LC22*IR2
   --     --          mac3 += LC32*IR2
   --     -- step 3:  mac1 += LC13*IR3
   --     --          mac2 += LC23*IR3
   --     --          mac3 += LC33*IR3
   --     -- step 6:  mac1 += IR1*RGBC[red]
   --     --          mac2 += IR2*RGBC[green]
   --     --          mac3 += IR3*RGBC[blue]
   --     -- step 8:  mac1 = mac1_result<<4
   --     --          mac2 = mac2_result<<4
   --     --          mac3 = mac3_result<<4
   --     -- step 9:  mac1 += FC0<<12
   --     --          mac2 += FC1<<12
   --     --          mac3 += FC2<<12
   --     -- step 12: mac1 += IR1*IR0
   --     --          mac2 += IR2*IR0
   --     --          mac3 += IR3*IR0
   --     when 0 =>
   --         m11_upper_reg_ra <= BK0_UPPER_RAMADDR;
   --         m11_reg_ra <= BK0_RAMADDR;
   --         m21_upper_reg_ra <= BK1_UPPER_RAMADDR;
   --         m21_reg_ra <= BK1_RAMADDR;
   --         m31_upper_reg_ra <= BK2_UPPER_RAMADDR;
   --         m31_reg_ra <= BK2_RAMADDR;
   --         m12_reg_ra <= CONST_2to12_RAMADDR;
   --         m22_reg_ra <= CONST_2to12_RAMADDR;
   --         m32_reg_ra <= CONST_2to12_RAMADDR;
   --     when 1 =>
   --         m11_reg_ra <= LC11_RAMADDR;
   --         m21_reg_ra <= LC21_RAMADDR;
   --         m31_reg_ra <= LC31_RAMADDR;
   --     when 2 =>
   --         m11_reg_ra <= LC12_RAMADDR;
   --         m21_reg_ra <= LC22_RAMADDR;
   --         m31_reg_ra <= LC32_RAMADDR;
   --     when 3 =>
   --         m11_reg_ra <= LC13_RAMADDR;
   --         m21_reg_ra <= LC23_RAMADDR;
   --         m31_reg_ra <= LC33_RAMADDR;
   --     when 6 =>
   --         m12_reg_ra <= MUL2_RGBC_RAMADDR;
   --         m22_reg_ra <= MUL2_RGBC_RAMADDR;
   --         m32_reg_ra <= MUL2_RGBC_RAMADDR;
   --     when 8 =>
   --         m12_reg_ra <= CONST_2to4_RAMADDR;
   --         m22_reg_ra <= CONST_2to4_RAMADDR;
   --         m32_reg_ra <= CONST_2to4_RAMADDR;
   --     when 9 =>
   --         m11_upper_reg_ra <= FC0_UPPER_RAMADDR;
   --         m11_reg_ra <= FC0_RAMADDR;
   --         m21_upper_reg_ra <= FC1_UPPER_RAMADDR;
   --         m21_reg_ra <= FC1_RAMADDR;
   --         m31_upper_reg_ra <= FC2_UPPER_RAMADDR;
   --         m31_reg_ra <= FC2_RAMADDR;
   --         m12_reg_ra <= CONST_2to12_RAMADDR;
   --         m22_reg_ra <= CONST_2to12_RAMADDR;
   --         m32_reg_ra <= CONST_2to12_RAMADDR;
   --     when others => null;
   --     end case;
   --   when CALC_NCCS | CALC_NCCT  =>
   --     case (calcStep) is
   --     -- step 0:  mac1 = LL11*V0X
   --     --          mac2 = LL21*V0X
   --     --          mac3 = LL31*V0X
   --     -- step 1:  mac1 += LL12*V0Y
   --     --          mac2 += LL22*V0Y
   --     --          mac3 += LL32*V0Y
   --     -- step 2:  mac1 += LL13*V0Z
   --     --          mac2 += LL23*V0Z
   --     --          mac3 += LL33*V0Z
   --     -- step 3:  mac1 = BK0<<12
   --     --          mac2 = BK1<<12
   --     --          mac3 = BK2<<12
   --     -- step 5:  mac1 += LC11*IR1
   --     --          mac2 += LC21*IR1
   --     --          mac3 += LC31*IR1
   --     -- step 6:  mac1 += LC12*IR2
   --     --          mac2 += LC22*IR2
   --     --          mac3 += LC32*IR2
   --     -- step 7:  mac1 += LC13*IR3
   --     --          mac2 += LC23*IR3
   --     --          mac3 += LC33*IR3
   --     -- step 10: mac1 = IR1*RGBC[red]
   --     --          mac2 = IR2*RGBC[green]
   --     --          mac3 = IR3*RGBC[blue]
   --     -- step 12: mac1 = mac1_result<<4
   --     --          mac2 = mac2_result<<4
   --     --          mac3 = mac3_result<<4
   --     -- NCCT: steps 0->2 repeat with V1xyz, V2xyz
   --     when 0 =>
   --         case(batchCount) is
   --             when 0 =>
   --                 m12_reg_ra <= V0X_RAMADDR;
   --                 m22_reg_ra <= V0X_RAMADDR;
   --                 m32_reg_ra <= V0X_RAMADDR;
   --             when 1 =>
   --                 m12_reg_ra <= V1X_RAMADDR;
   --                 m22_reg_ra <= V1X_RAMADDR;
   --                 m32_reg_ra <= V1X_RAMADDR;
   --             when 2 =>
   --                 m12_reg_ra <= V2X_RAMADDR;
   --                 m22_reg_ra <= V2X_RAMADDR;
   --                 m32_reg_ra <= V2X_RAMADDR;
   --             when others => null;
   --         end case;
   --         m11_reg_ra <= LL11_RAMADDR;
   --         m21_reg_ra <= LL21_RAMADDR;
   --         m31_reg_ra <= LL31_RAMADDR;
   --     when 1 =>
   --         case(batchCount) is
   --             when 0 =>
   --                 m12_reg_ra <= V0Y_RAMADDR;
   --                 m22_reg_ra <= V0Y_RAMADDR;
   --                 m32_reg_ra <= V0Y_RAMADDR;
   --             when 1 =>
   --                 m12_reg_ra <= V1Y_RAMADDR;
   --                 m22_reg_ra <= V1Y_RAMADDR;
   --                 m32_reg_ra <= V1Y_RAMADDR;
   --             when 2 =>
   --                 m12_reg_ra <= V2Y_RAMADDR;
   --                 m22_reg_ra <= V2Y_RAMADDR;
   --                 m32_reg_ra <= V2Y_RAMADDR;
   --             when others => null;
   --         end case;
   --         m11_reg_ra <= LL12_RAMADDR;
   --         m21_reg_ra <= LL22_RAMADDR;
   --         m31_reg_ra <= LL32_RAMADDR;
   --     when 2 =>
   --         case(batchCount) is
   --             when 0 =>
   --                 m12_reg_ra <= V0Z_RAMADDR;
   --                 m22_reg_ra <= V0Z_RAMADDR;
   --                 m32_reg_ra <= V0Z_RAMADDR;
   --             when 1 =>
   --                 m12_reg_ra <= V1Z_RAMADDR;
   --                 m22_reg_ra <= V1Z_RAMADDR;
   --                 m32_reg_ra <= V1Z_RAMADDR;
   --             when 2 =>
   --                 m12_reg_ra <= V2Z_RAMADDR;
   --                 m22_reg_ra <= V2Z_RAMADDR;
   --                 m32_reg_ra <= V2Z_RAMADDR;
   --             when others => null;
   --         end case;
   --         m11_reg_ra <= LL13_RAMADDR;
   --         m21_reg_ra <= LL23_RAMADDR;
   --         m31_reg_ra <= LL33_RAMADDR;
   --     when 3 =>
   --         m11_upper_reg_ra <= BK0_UPPER_RAMADDR;
   --         m11_reg_ra <= BK0_RAMADDR;
   --         m21_upper_reg_ra <= BK1_UPPER_RAMADDR;
   --         m21_reg_ra <= BK1_RAMADDR;
   --         m31_upper_reg_ra <= BK2_UPPER_RAMADDR;
   --         m31_reg_ra <= BK2_RAMADDR;
   --         m12_reg_ra <= CONST_2to12_RAMADDR;
   --         m22_reg_ra <= CONST_2to12_RAMADDR;
   --         m32_reg_ra <= CONST_2to12_RAMADDR;
   --     when 5 =>
   --         m11_reg_ra <= LC11_RAMADDR;
   --         m21_reg_ra <= LC21_RAMADDR;
   --         m31_reg_ra <= LC31_RAMADDR;
   --     when 6 =>
   --         m11_reg_ra <= LC12_RAMADDR;
   --         m21_reg_ra <= LC22_RAMADDR;
   --         m31_reg_ra <= LC32_RAMADDR;
   --     when 7 =>
   --         m11_reg_ra <= LC13_RAMADDR;
   --         m21_reg_ra <= LC23_RAMADDR;
   --         m31_reg_ra <= LC33_RAMADDR;
   --     when 10 =>
   --         m12_reg_ra <= MUL2_RGBC_RAMADDR;
   --         m22_reg_ra <= MUL2_RGBC_RAMADDR;
   --         m32_reg_ra <= MUL2_RGBC_RAMADDR;
   --     when 12 =>
   --         m12_reg_ra <= CONST_2to4_RAMADDR;
   --         m22_reg_ra <= CONST_2to4_RAMADDR;
   --         m32_reg_ra <= CONST_2to4_RAMADDR;
   --     when others => null;
   --     end case;
   --   when CALC_CC     =>
   --     case(calcStep) is
   --     -- step 0:  mac1 = BK0<<12
   --     --          mac2 = BK1<<12
   --     --          mac3 = BK2<<12
   --     -- step 1:  mac1 += LC11*IR1
   --     --          mac2 += LC21*IR1
   --     --          mac3 += LC31*IR1
   --     -- step 2:  mac1 += LC12*IR2
   --     --          mac2 += LC22*IR2
   --     --          mac3 += LC32*IR2
   --     -- step 3:  mac1 += LC13*IR3
   --     --          mac2 += LC23*IR3
   --     --          mac3 += LC33*IR3
   --     -- step 6:  mac1 = IR1*RGBC[red]
   --     --          mac2 = IR2*RGBC[green]
   --     --          mac3 = IR3*RGBC[blue]
   --     -- step 8:  mac1 = mac1_result<<4
   --     --          mac2 = mac2_result<<4
   --     --          mac3 = mac3_result<<4
   --     when 0 =>
   --         m11_upper_reg_ra <= BK0_UPPER_RAMADDR;
   --         m11_reg_ra <= BK0_RAMADDR;
   --         m21_upper_reg_ra <= BK1_UPPER_RAMADDR;
   --         m21_reg_ra <= BK1_RAMADDR;
   --         m31_upper_reg_ra <= BK2_UPPER_RAMADDR;
   --         m31_reg_ra <= BK2_RAMADDR;
   --         m12_reg_ra <= CONST_2to12_RAMADDR;
   --         m22_reg_ra <= CONST_2to12_RAMADDR;
   --         m32_reg_ra <= CONST_2to12_RAMADDR;
   --     when 1 =>
   --         m11_reg_ra <= LC11_RAMADDR;
   --         m21_reg_ra <= LC21_RAMADDR;
   --         m31_reg_ra <= LC31_RAMADDR;
   --     when 2 =>
   --         m11_reg_ra <= LC12_RAMADDR;
   --         m21_reg_ra <= LC22_RAMADDR;
   --         m31_reg_ra <= LC32_RAMADDR;
   --     when 3 =>
   --         m11_reg_ra <= LC13_RAMADDR;
   --         m21_reg_ra <= LC23_RAMADDR;
   --         m31_reg_ra <= LC33_RAMADDR;
   --     when 6 =>
   --         m12_reg_ra <= MUL2_RGBC_RAMADDR;
   --         m22_reg_ra <= MUL2_RGBC_RAMADDR;
   --         m32_reg_ra <= MUL2_RGBC_RAMADDR;
   --     when 8 =>
   --         m12_reg_ra <= CONST_2to4_RAMADDR;
   --         m22_reg_ra <= CONST_2to4_RAMADDR;
   --         m32_reg_ra <= CONST_2to4_RAMADDR;
   --     when others => null;
   --     end case;
   --   when CALC_NCS | CALC_NCT   =>
   --   case (calcStep) is
   --   -- step 0:  mac1 = LL11*V0X
   --   --          mac2 = LL21*V0X
   --   --          mac3 = LL31*V0X
   --   -- step 1:  mac1 += LL12*V0Y
   --   --          mac2 += LL22*V0Y
   --   --          mac3 += LL32*V0Y
   --   -- step 2:  mac1 += LL13*V0Z
   --   --          mac2 += LL23*V0Z
   --   --          mac3 += LL33*V0Z
   --   -- step 3:  mac1 = BK0<<12
   --   --          mac2 = BK1<<12
   --   --          mac3 = BK2<<12
   --   -- step 5:  mac1 += LC11*IR1
   --   --          mac2 += LC21*IR1
   --   --          mac3 += LC31*IR1
   --   -- step 6:  mac1 += LC12*IR2
   --   --          mac2 += LC22*IR2
   --   --          mac3 += LC32*IR2
   --   -- step 7:  mac1 += LC13*IR3
   --   --          mac2 += LC23*IR3
   --   --          mac3 += LC33*IR3
   --   -- NCT: steps 0->2 repeat with V1xyz, V2xyz
   --     when 0 =>
   --         case(batchCount) is
   --             when 0 =>
   --                 m12_reg_ra <= V0X_RAMADDR;
   --                 m22_reg_ra <= V0X_RAMADDR;
   --                 m32_reg_ra <= V0X_RAMADDR;
   --             when 1 =>
   --                 m12_reg_ra <= V1X_RAMADDR;
   --                 m22_reg_ra <= V1X_RAMADDR;
   --                 m32_reg_ra <= V1X_RAMADDR;
   --             when 2 =>
   --                 m12_reg_ra <= V2X_RAMADDR;
   --                 m22_reg_ra <= V2X_RAMADDR;
   --                 m32_reg_ra <= V2X_RAMADDR;
   --             when others => null;
   --         end case;
   --         m11_reg_ra <= LL11_RAMADDR;
   --         m21_reg_ra <= LL21_RAMADDR;
   --         m31_reg_ra <= LL31_RAMADDR;
   --     when 1 =>
   --         case(batchCount) is
   --             when 0 =>
   --                 m12_reg_ra <= V0Y_RAMADDR;
   --                 m22_reg_ra <= V0Y_RAMADDR;
   --                 m32_reg_ra <= V0Y_RAMADDR;
   --             when 1 =>
   --                 m12_reg_ra <= V1Y_RAMADDR;
   --                 m22_reg_ra <= V1Y_RAMADDR;
   --                 m32_reg_ra <= V1Y_RAMADDR;
   --             when 2 =>
   --                 m12_reg_ra <= V2Y_RAMADDR;
   --                 m22_reg_ra <= V2Y_RAMADDR;
   --                 m32_reg_ra <= V2Y_RAMADDR;
   --             when others => null;
   --         end case;
   --         m11_reg_ra <= LL12_RAMADDR;
   --         m21_reg_ra <= LL22_RAMADDR;
   --         m31_reg_ra <= LL32_RAMADDR;
   --     when 2 =>
   --         case(batchCount) is
   --             when 0 =>
   --                 m12_reg_ra <= V0Z_RAMADDR;
   --                 m22_reg_ra <= V0Z_RAMADDR;
   --                 m32_reg_ra <= V0Z_RAMADDR;
   --             when 1 =>
   --                 m12_reg_ra <= V1Z_RAMADDR;
   --                 m22_reg_ra <= V1Z_RAMADDR;
   --                 m32_reg_ra <= V1Z_RAMADDR;
   --             when 2 =>
   --                 m12_reg_ra <= V2Z_RAMADDR;
   --                 m22_reg_ra <= V2Z_RAMADDR;
   --                 m32_reg_ra <= V2Z_RAMADDR;
   --             when others => null;
   --         end case;
   --         m11_reg_ra <= LL13_RAMADDR;
   --         m21_reg_ra <= LL23_RAMADDR;
   --         m31_reg_ra <= LL33_RAMADDR;
   --     when 3 =>
   --         m11_upper_reg_ra <= BK0_UPPER_RAMADDR;
   --         m11_reg_ra <= BK0_RAMADDR;
   --         m21_upper_reg_ra <= BK1_UPPER_RAMADDR;
   --         m21_reg_ra <= BK1_RAMADDR;
   --         m31_upper_reg_ra <= BK2_UPPER_RAMADDR;
   --         m31_reg_ra <= BK2_RAMADDR;
   --         m12_reg_ra <= CONST_2to12_RAMADDR;
   --         m22_reg_ra <= CONST_2to12_RAMADDR;
   --         m32_reg_ra <= CONST_2to12_RAMADDR;
   --     when 5 =>
   --         m11_reg_ra <= LC11_RAMADDR;
   --         m21_reg_ra <= LC21_RAMADDR;
   --         m31_reg_ra <= LC31_RAMADDR;
   --     when 6 =>
   --         m11_reg_ra <= LC12_RAMADDR;
   --         m21_reg_ra <= LC22_RAMADDR;
   --         m31_reg_ra <= LC32_RAMADDR;
   --     when 7 =>
   --         m11_reg_ra <= LC13_RAMADDR;
   --         m21_reg_ra <= LC23_RAMADDR;
   --         m31_reg_ra <= LC33_RAMADDR;
   --     when others => null;
   --     end case;
   --   when CALC_SQR    => null;
   --     -- CALC_SQR is all IRs. Don't have them in RAM.
   --   when CALC_DPCL   =>
   --     case(calcStep) is
   --     -- step 0:  mac1 = IR1*RGBC[red]
   --     --          mac2 = IR2*RGBC[green]
   --     --          mac3 = IR3*RGBC[blue]
   --     -- step 2:  mac1 = mac1_result<<4
   --     --          mac2 = mac2_result<<4
   --     --          mac3 = mac3_result<<4
   --     -- step 3:  mac1 += FC0<<12
   --     --          mac2 += FC1<<12
   --     --          mac3 += FC2<<12
   --     -- step 6:  mac1 = IR1*IR0
   --     --          mac2 = IR2*IR0
   --     --          mac3 = IR3*IR0
   --     when 0 =>
   --         m12_reg_ra <= MUL2_RGBC_RAMADDR;
   --         m22_reg_ra <= MUL2_RGBC_RAMADDR;
   --         m32_reg_ra <= MUL2_RGBC_RAMADDR;
   --     when 2 =>
   --         m12_reg_ra <= CONST_2to4_RAMADDR;
   --         m22_reg_ra <= CONST_2to4_RAMADDR;
   --         m32_reg_ra <= CONST_2to4_RAMADDR;
   --     when 3 =>
   --         m11_upper_reg_ra <= FC0_UPPER_RAMADDR;
   --         m11_reg_ra <= FC0_RAMADDR;
   --         m21_upper_reg_ra <= FC1_UPPER_RAMADDR;
   --         m21_reg_ra <= FC1_RAMADDR;
   --         m31_upper_reg_ra <= FC2_UPPER_RAMADDR;
   --         m31_reg_ra <= FC2_RAMADDR;
   --         m12_reg_ra <= CONST_2to12_RAMADDR;
   --         m22_reg_ra <= CONST_2to12_RAMADDR;
   --         m32_reg_ra <= CONST_2to12_RAMADDR;
   --     when others => null;
   --     end case;
   --   when CALC_DPCT   =>
   --     case(calcStep) is
   --     -- step 0:  mac1 = RGB0[red] << 16
   --     --          mac2 = RGB0[green] << 16
   --     --          mac3 = RGB0[blue] << 16
   --     -- step 1:  mac1 += FC0 << 12
   --     --          mac2 += FC1 << 12
   --     --          mac3 += FC2 << 12
   --     -- step 4:  mac1 += IR1*IR0
   --     --          mac2 += IR2*IR0
   --     --          mac3 += IR3*IR0
   --     -- steps 0,1,4 repeat two more times after shifting RGB results.
   --     -- calcStep is reset, so we can use same case values
   --     when 0 =>
   --         m11_reg_ra <= RGB0_RAMADDR;
   --         m21_reg_ra <= RGB0_RAMADDR;
   --         m31_reg_ra <= RGB0_RAMADDR;
   --     when 1 =>
   --         m11_reg_ra <= FC0_RAMADDR;
   --         m21_reg_ra <= FC1_RAMADDR;
   --         m31_reg_ra <= FC2_RAMADDR;
   --         m11_upper_reg_ra <= FC0_UPPER_RAMADDR;
   --         m21_upper_reg_ra <= FC1_UPPER_RAMADDR;
   --         m31_upper_reg_ra <= FC2_UPPER_RAMADDR;
   --         m12_reg_ra <= CONST_2to12_RAMADDR;
   --         m22_reg_ra <= CONST_2to12_RAMADDR;
   --         m32_reg_ra <= CONST_2to12_RAMADDR;
   --     when others => null;

   --     end case;
   --   when CALC_AVSZ3  =>
   --   when CALC_AVSZ4  =>
   --   when CALC_RTPT   =>
   --      case(calcStep) is
   --      -- step 0:  mac1 = RT11 * V0X + TR0
   --      --          mac2 = RT21 * V0X
   --      --          mac3 = RT31 * V0X
   --      -- step 1:  mac1 += RT12 * V0Y + TR1
   --      --          mac2 += RT22 * V0Y
   --      --          mac3 += RT32 * V0Y
   --      -- step 2:  mac1 += RT13 * V0Z + TR2
   --      --          mac2 += RT23 * V0Z
   --      --          mac3 += RT33 * V0Z
   --      -- step 3:  mac1 = RT11 * V1X + TR0
   --      --          mac2 = RT21 * V1X
   --      --          mac3 = RT31 * V1X
   --      -- step 4:  mac1 += RT12 * V1Y + TR1
   --      --          mac2 += RT22 * V1Y
   --      --          mac3 += RT32 * V1Y
   --      -- step 5:  mac1 += RT13 * V1Z + TR2
   --      --          mac2 += RT23 * V1Z
   --      --          mac3 += RT33 * V1Z
   --      -- step 6:  mac1 = RT11 * V2X + TR0
   --      --          mac2 = RT21 * V2X
   --      --          mac3 = RT31 * V2X
   --      -- step 7:  mac1 += RT12 * V2Y + TR1
   --      --          mac2 += RT22 * V2Y
   --      --          mac3 += RT32 * V2Y
   --      -- step 8:  mac1 += RT13 * V2Z + TR2
   --      --          mac2 += RT23 * V2Z
   --      --          mac3 += RT33 * V2Z
   --      -- other steps are MAC0 only
   --     when 0 =>
   --         m11_reg_ra <= RT11_RAMADDR;
   --         m12_reg_ra <= V0X_RAMADDR;
   --         m21_reg_ra <= RT21_RAMADDR;
   --         m22_reg_ra <= V0X_RAMADDR;
   --         m31_reg_ra <= RT31_RAMADDR;
   --         m32_reg_ra <= V0X_RAMADDR;
   --     when 1 =>
   --         m11_reg_ra <= RT12_RAMADDR;
   --         m12_reg_ra <= V0Y_RAMADDR;
   --         m21_reg_ra <= RT22_RAMADDR;
   --         m22_reg_ra <= V0Y_RAMADDR;
   --         m31_reg_ra <= RT32_RAMADDR;
   --         m32_reg_ra <= V0Y_RAMADDR;
   --     when 2 =>
   --         m11_reg_ra <= RT13_RAMADDR;
   --         m12_reg_ra <= V0Z_RAMADDR;
   --         m21_reg_ra <= RT23_RAMADDR;
   --         m22_reg_ra <= V0Z_RAMADDR;
   --         m31_reg_ra <= RT33_RAMADDR;
   --         m32_reg_ra <= V0Z_RAMADDR;
   --     when 3 =>
   --         m11_reg_ra <= RT11_RAMADDR;
   --         m12_reg_ra <= V1X_RAMADDR;
   --         m21_reg_ra <= RT21_RAMADDR;
   --         m22_reg_ra <= V1X_RAMADDR;
   --         m31_reg_ra <= RT31_RAMADDR;
   --         m32_reg_ra <= V1X_RAMADDR;
   --     when 4 =>
   --         m11_reg_ra <= RT12_RAMADDR;
   --         m12_reg_ra <= V1Y_RAMADDR;
   --         m21_reg_ra <= RT22_RAMADDR;
   --         m22_reg_ra <= V1Y_RAMADDR;
   --         m31_reg_ra <= RT32_RAMADDR;
   --         m32_reg_ra <= V1Y_RAMADDR;
   --     when 5 =>
   --         m11_reg_ra <= RT13_RAMADDR;
   --         m12_reg_ra <= V1Z_RAMADDR;
   --         m21_reg_ra <= RT23_RAMADDR;
   --         m22_reg_ra <= V1Z_RAMADDR;
   --         m31_reg_ra <= RT33_RAMADDR;
   --         m32_reg_ra <= V1Z_RAMADDR;
   --     when 6 =>
   --         m11_reg_ra <= RT11_RAMADDR;
   --         m12_reg_ra <= V2X_RAMADDR;
   --         m21_reg_ra <= RT21_RAMADDR;
   --         m22_reg_ra <= V2X_RAMADDR;
   --         m31_reg_ra <= RT31_RAMADDR;
   --         m32_reg_ra <= V2X_RAMADDR;
   --     when 7 =>
   --         m11_reg_ra <= RT12_RAMADDR;
   --         m12_reg_ra <= V2Y_RAMADDR;
   --         m21_reg_ra <= RT22_RAMADDR;
   --         m22_reg_ra <= V2Y_RAMADDR;
   --         m31_reg_ra <= RT32_RAMADDR;
   --         m32_reg_ra <= V2Y_RAMADDR;
   --     when 8 =>
   --         m11_reg_ra <= RT13_RAMADDR;
   --         m12_reg_ra <= V2Z_RAMADDR;
   --         m21_reg_ra <= RT23_RAMADDR;
   --         m22_reg_ra <= V2Z_RAMADDR;
   --         m31_reg_ra <= RT33_RAMADDR;
   --         m32_reg_ra <= V2Z_RAMADDR;
   --      when others => null;
   --      end case;
   --   when CALC_GPF    => null;
   --   -- all IRs for this calculation
   --   when CALC_GPL    =>
   --     case(calcStep) is
   --     -- step 0:  mac1 = MAC1*shiftvalue (2^12 if cmdShift = 1, 2^0 if cmdShift = 0)
   --     --          mac2 = MAC2*shiftvalue
   --     --          mac3 = MAC3*shiftvalue
   --     -- step 1:  mac1 += IR1*IR0
   --     --          mac2 += IR2*IR0
   --     --          mac3 += IR3*IR0
   --     when 0 =>
   --         if (cmdShift = '1') then
   --             m12_reg_ra <= CONST_2to12_RAMADDR;
   --             m22_reg_ra <= CONST_2to12_RAMADDR;
   --             m32_reg_ra <= CONST_2to12_RAMADDR;
   --         else
   --             m12_reg_ra <= CONST_2to0_RAMADDR;
   --             m22_reg_ra <= CONST_2to0_RAMADDR;
   --             m32_reg_ra <= CONST_2to0_RAMADDR;
   --         end if;
   --     when others => null;
   --     end case;
   --   when others => null;
   --   end case;
   --end process;


   process (clk2x)
      variable leadCountData : unsigned(31 downto 0);
      variable colorNewR     : unsigned(7 downto 0);
      variable colorNewG     : unsigned(7 downto 0);
      variable colorNewB     : unsigned(7 downto 0);
   begin
      if rising_edge(clk2x) then

         m11_reg_wen <= '0';
         m12_reg_wen <= '0';
         m21_reg_wen <= '0';
         m22_reg_wen <= '0';
         m31_reg_wen <= '0';
         m32_reg_wen <= '0';

         case (WIDESCREEN) is
            when "01"   => IR1aspect <= resize((resize(REG_IR1 & "000", 21)  + resize(REG_IR1 & "00", 21)  + resize(REG_IR1 & '0', 21) ) / 16, 17);   -- * (8 + 4 + 2) / 16 -> ~3:2
            when "10"   => IR1aspect <= resize((resize(REG_IR1 & "000", 21)  + resize(REG_IR1 & "00", 21)  + resize(REG_IR1      , 21) ) / 16, 17);   -- * (8 + 4 + 1) / 16 -> ~5:3
            when "11"   => IR1aspect <= resize((resize(REG_IR1 & "000", 21)  + resize(REG_IR1 & "00", 21)                              ) / 16, 17);   -- * (8 + 4)     / 16 -> 16:9
            when others => IR1aspect <= resize(REG_IR1, 17);
         end case;

         turbomode <= TURBO;

         if (reset = '1' and loading_savestate = '0') then

            state    <= IDLE;

            gte_busy <= '0';

            debugCnt <= (others => '0');

            REG_V0X  <= (others => '0');
            REG_V0Y  <= (others => '0');
            REG_V0Z  <= (others => '0');
            REG_V1X  <= (others => '0');
            REG_V1Y  <= (others => '0');
            REG_V1Z  <= (others => '0');
            REG_V2X  <= (others => '0');
            REG_V2Y  <= (others => '0');
            REG_V2Z  <= (others => '0');
            REG_RGBC <= (others => '0');
            REG_OTZ  <= (others => '0');
            REG_IR0  <= (others => '0');
            REG_IR1  <= (others => '0');
            REG_IR2  <= (others => '0');
            REG_IR3  <= (others => '0');
            REG_SX0  <= (others => '0');
            REG_SY0  <= (others => '0');
            REG_SX1  <= (others => '0');
            REG_SY1  <= (others => '0');
            REG_SX2  <= (others => '0');
            REG_SY2  <= (others => '0');
            REG_SZ0  <= (others => '0');
            REG_SZ1  <= (others => '0');
            REG_SZ2  <= (others => '0');
            REG_SZ3  <= (others => '0');
            REG_RGB0 <= (others => '0');
            REG_RGB1 <= (others => '0');
            REG_RGB2 <= (others => '0');
            REG_RES1 <= (others => '0');
            REG_MAC0 <= (others => '0');
            REG_MAC1 <= (others => '0');
            REG_MAC2 <= (others => '0');
            REG_MAC3 <= (others => '0');
            REG_IRGB <= (others => '0');
            REG_ORGB <= (others => '0');
            REG_LZCS <= (others => '0');
            REG_LZCR <= (others => '0');

            REG_RT11 <= (others => '0');
            REG_RT12 <= (others => '0');
            REG_RT13 <= (others => '0');
            REG_RT21 <= (others => '0');
            REG_RT22 <= (others => '0');
            REG_RT23 <= (others => '0');
            REG_RT31 <= (others => '0');
            REG_RT32 <= (others => '0');
            REG_RT33 <= (others => '0');
            REG_TR0  <= (others => '0');
            REG_TR1  <= (others => '0');
            REG_TR2  <= (others => '0');
            REG_LL11 <= (others => '0');
            REG_LL12 <= (others => '0');
            REG_LL13 <= (others => '0');
            REG_LL21 <= (others => '0');
            REG_LL22 <= (others => '0');
            REG_LL23 <= (others => '0');
            REG_LL31 <= (others => '0');
            REG_LL32 <= (others => '0');
            REG_LL33 <= (others => '0');
            REG_BK0  <= (others => '0');
            REG_BK1  <= (others => '0');
            REG_BK2  <= (others => '0');
            REG_LC11 <= (others => '0');
            REG_LC12 <= (others => '0');
            REG_LC13 <= (others => '0');
            REG_LC21 <= (others => '0');
            REG_LC22 <= (others => '0');
            REG_LC23 <= (others => '0');
            REG_LC31 <= (others => '0');
            REG_LC32 <= (others => '0');
            REG_LC33 <= (others => '0');
            REG_FC0  <= (others => '0');
            REG_FC1  <= (others => '0');
            REG_FC2  <= (others => '0');
            REG_OFX  <= (others => '0');
            REG_OFY  <= (others => '0');
            REG_H    <= (others => '0');
            REG_DQA  <= (others => '0');
            REG_DQB  <= (others => '0');
            REG_ZSF3 <= (others => '0');
            REG_ZSF4 <= (others => '0');
            REG_FLAG <= (others => '0');

            m11_reg_ra <= (others => '0');
            m11_reg_wa <= (others => '0');
            m21_reg_ra <= (others => '0');
            m21_reg_wa <= (others => '0');
            m31_reg_ra <= (others => '0');
            m31_reg_wa <= (others => '0');
            m12_reg_ra <= (others => '0');
            m12_reg_wa <= (others => '0');
            m22_reg_ra <= (others => '0');
            m22_reg_wa <= (others => '0');
            m32_reg_ra <= (others => '0');
            m32_reg_wa <= (others => '0');
            m11_upper_reg_ra <= (others => '0');
            m11_upper_reg_wa <= (others => '0');
            m21_upper_reg_ra <= (others => '0');
            m21_upper_reg_wa <= (others => '0');
            m31_upper_reg_ra <= (others => '0');
            m31_upper_reg_wa <= (others => '0');

         elsif (ce = '1' or loading_savestate = '1') then

            MAC0req.trigger <= '0';
            MAC1req.trigger <= '0';
            MAC2req.trigger <= '0';
            MAC3req.trigger <= '0';

            div_trigger     <= '0';
            pushRGBfromMAC  <= '0';
            setOTZ          <= '0';
            pushSZandDivide <= '0';
            pushSXY         <= '0';

            if (gte_readEna = '1' and clk2xIndex = '1') then
               case (to_integer(gte_readAddr)) is
                  when 00 => gte_readData <= unsigned(REG_V0Y & REG_V0X);
                  when 01 => gte_readData <= unsigned(resize(REG_V0Z, 32));
                  when 02 => gte_readData <= unsigned(REG_V1Y & REG_V1X);
                  when 03 => gte_readData <= unsigned(resize(REG_V1Z, 32));
                  when 04 => gte_readData <= unsigned(REG_V2Y & REG_V2X);
                  when 05 => gte_readData <= unsigned(resize(REG_V2Z, 32));
                  when 06 => gte_readData <= REG_RGBC;
                  when 07 => gte_readData <= x"0000" & REG_OTZ;
                  when 08 => gte_readData <= unsigned(resize(REG_IR0, 32));
                  when 09 => gte_readData <= unsigned(resize(REG_IR1, 32));
                  when 10 => gte_readData <= unsigned(resize(REG_IR2, 32));
                  when 11 => gte_readData <= unsigned(resize(REG_IR3, 32));
                  when 12 => gte_readData <= unsigned(REG_SY0 & REG_SX0);
                  when 13 => gte_readData <= unsigned(REG_SY1 & REG_SX1);
                  when 14 => gte_readData <= unsigned(REG_SY2 & REG_SX2);
                  when 15 => gte_readData <= unsigned(REG_SY2 & REG_SX2);
                  when 16 => gte_readData <= x"0000" & REG_SZ0;
                  when 17 => gte_readData <= x"0000" & REG_SZ1;
                  when 18 => gte_readData <= x"0000" & REG_SZ2;
                  when 19 => gte_readData <= x"0000" & REG_SZ3;
                  when 20 => gte_readData <= REG_RGB0;
                  when 21 => gte_readData <= REG_RGB1;
                  when 22 => gte_readData <= REG_RGB2;
                  when 23 => gte_readData <= REG_RES1;
                  when 24 => gte_readData <= unsigned(REG_MAC0);
                  when 25 => gte_readData <= unsigned(REG_MAC1);
                  when 26 => gte_readData <= unsigned(REG_MAC2);
                  when 27 => gte_readData <= unsigned(REG_MAC3);
                  when 28 | 29 =>
                     gte_readData(31 downto 15) <= (others => '0');
                     if (REG_IR1 < 0) then gte_readData( 4 downto  0) <= "00000"; elsif (REG_IR1(15 downto 7) > 31) then gte_readData( 4 downto  0) <= "11111"; else gte_readData( 4 downto  0) <= unsigned(REG_IR1(11 downto 7)); end if;
                     if (REG_IR2 < 0) then gte_readData( 9 downto  5) <= "00000"; elsif (REG_IR2(15 downto 7) > 31) then gte_readData( 9 downto  5) <= "11111"; else gte_readData( 9 downto  5) <= unsigned(REG_IR2(11 downto 7)); end if;
                     if (REG_IR3 < 0) then gte_readData(14 downto 10) <= "00000"; elsif (REG_IR3(15 downto 7) > 31) then gte_readData(14 downto 10) <= "11111"; else gte_readData(14 downto 10) <= unsigned(REG_IR3(11 downto 7)); end if;

                  when 30 => gte_readData <= unsigned(REG_LZCS);
                  when 31 => gte_readData <= unsigned(REG_LZCR);
                  when 32 => gte_readData <= unsigned(REG_RT12 & REG_RT11);
                  when 33 => gte_readData <= unsigned(REG_RT21 & REG_RT13);
                  when 34 => gte_readData <= unsigned(REG_RT23 & REG_RT22);
                  when 35 => gte_readData <= unsigned(REG_RT32 & REG_RT31);
                  when 36 => gte_readData <= unsigned(resize(REG_RT33, 32));
                  when 37 => gte_readData <= REG_TR0;
                  when 38 => gte_readData <= REG_TR1;
                  when 39 => gte_readData <= REG_TR2;
                  when 40 => gte_readData <= unsigned(REG_LL12 & REG_LL11);
                  when 41 => gte_readData <= unsigned(REG_LL21 & REG_LL13);
                  when 42 => gte_readData <= unsigned(REG_LL23 & REG_LL22);
                  when 43 => gte_readData <= unsigned(REG_LL32 & REG_LL31);
                  when 44 => gte_readData <= unsigned(resize(REG_LL33, 32));
                  when 45 => gte_readData <= REG_BK0;
                  when 46 => gte_readData <= REG_BK1;
                  when 47 => gte_readData <= REG_BK2;
                  when 48 => gte_readData <= unsigned(REG_LC12 & REG_LC11);
                  when 49 => gte_readData <= unsigned(REG_LC21 & REG_LC13);
                  when 50 => gte_readData <= unsigned(REG_LC23 & REG_LC22);
                  when 51 => gte_readData <= unsigned(REG_LC32 & REG_LC31);
                  when 52 => gte_readData <= unsigned(resize(REG_LC33, 32));
                  when 53 => gte_readData <= REG_FC0;
                  when 54 => gte_readData <= REG_FC1;
                  when 55 => gte_readData <= REG_FC2;
                  when 56 => gte_readData <= REG_OFX;
                  when 57 => gte_readData <= REG_OFY;
                  when 58 => gte_readData <= unsigned(resize(REG_H, 32));
                  when 59 => gte_readData <= unsigned(resize(REG_DQA, 32));
                  when 60 => gte_readData <= REG_DQB;
                  when 61 => gte_readData <= unsigned(resize(REG_ZSF3, 32));
                  when 62 => gte_readData <= unsigned(resize(REG_ZSF4, 32));
                  when 63 => gte_readData <= REG_FLAG;
                  when others => null;
               end case;
            end if;

            if (gte_writeEna = '1' and clk2xIndex = '1') then

               case (to_integer(gte_writeAddr)) is
                  when 00 =>
                    m12_reg_wd <= signed(gte_writeData(15 downto 0));
                    m12_reg_wa <= V0X_RAMADDR;
                    m12_reg_wen <= '1';
                    m22_reg_wd <= signed(gte_writeData(15 downto 0));
                    m22_reg_wa <= V0X_RAMADDR;
                    m22_reg_wen <= '1';
                    m32_reg_wd <= signed(gte_writeData(15 downto 0));
                    m32_reg_wa <= V0X_RAMADDR;
                    m32_reg_wen <= '1';
                    next_write_addr <= V0Y_RAMADDR;
                    next_write_ram <= MACn_MUL2;
                    REG_V0X <= signed(gte_writeData(15 downto 0)); REG_V0Y <= signed(gte_writeData(31 downto 16));
                  when 01 =>
                    m12_reg_wd <= signed(gte_writeData(15 downto 0));
                    m12_reg_wa <= V0Z_RAMADDR;
                    m12_reg_wen <= '1';
                    m22_reg_wd <= signed(gte_writeData(15 downto 0));
                    m22_reg_wa <= V0Z_RAMADDR;
                    m22_reg_wen <= '1';
                    m32_reg_wd <= signed(gte_writeData(15 downto 0));
                    m32_reg_wa <= V0Z_RAMADDR;
                    m32_reg_wen <= '1';
                    REG_V0Z <= signed(gte_writeData(15 downto 0));
                  when 02 =>
                    m12_reg_wd <= signed(gte_writeData(15 downto 0));
                    m12_reg_wa <= V1X_RAMADDR;
                    m12_reg_wen <= '1';
                    m22_reg_wd <= signed(gte_writeData(15 downto 0));
                    m22_reg_wa <= V1X_RAMADDR;
                    m22_reg_wen <= '1';
                    m32_reg_wd <= signed(gte_writeData(15 downto 0));
                    m32_reg_wa <= V1X_RAMADDR;
                    m32_reg_wen <= '1';
                    next_write_addr <= V1Y_RAMADDR;
                    next_write_ram <= MACn_MUL2;
                    REG_V1X <= signed(gte_writeData(15 downto 0)); REG_V1Y <= signed(gte_writeData(31 downto 16));
                  when 03 =>
                    m12_reg_wd <= signed(gte_writeData(15 downto 0));
                    m12_reg_wa <= V1Z_RAMADDR;
                    m12_reg_wen <= '1';
                    m22_reg_wd <= signed(gte_writeData(15 downto 0));
                    m22_reg_wa <= V1Z_RAMADDR;
                    m22_reg_wen <= '1';
                    m32_reg_wd <= signed(gte_writeData(15 downto 0));
                    m32_reg_wa <= V1Z_RAMADDR;
                    m32_reg_wen <= '1';
                    REG_V1Z <= signed(gte_writeData(15 downto 0));
                  when 04 =>
                    m12_reg_wd <= signed(gte_writeData(15 downto 0));
                    m12_reg_wa <= V2X_RAMADDR;
                    m12_reg_wen <= '1';
                    m22_reg_wd <= signed(gte_writeData(15 downto 0));
                    m22_reg_wa <= V2X_RAMADDR;
                    m22_reg_wen <= '1';
                    m32_reg_wd <= signed(gte_writeData(15 downto 0));
                    m32_reg_wa <= V2X_RAMADDR;
                    m32_reg_wen <= '1';
                    next_write_addr <= V2Y_RAMADDR;
                    next_write_ram <= MACn_MUL2;
                    REG_V2X <= signed(gte_writeData(15 downto 0)); REG_V2Y <= signed(gte_writeData(31 downto 16));
                  when 05 =>
                    m12_reg_wd <= signed(gte_writeData(15 downto 0));
                    m12_reg_wa <= V2Z_RAMADDR;
                    m12_reg_wen <= '1';
                    m22_reg_wd <= signed(gte_writeData(15 downto 0));
                    m22_reg_wa <= V2Z_RAMADDR;
                    m22_reg_wen <= '1';
                    m32_reg_wd <= signed(gte_writeData(15 downto 0));
                    m32_reg_wa <= V2Z_RAMADDR;
                    m32_reg_wen <= '1';
                    REG_V2Z <= signed(gte_writeData(15 downto 0));
                  when 06 =>
                    m11_reg_wd <= signed(x"00" & gte_writeData( 7 downto  0));
                    m21_reg_wd <= signed(x"00" & gte_writeData(15 downto  8));
                    m31_reg_wd <= signed(x"00" & gte_writeData(23 downto 16));
                    m11_reg_wen <= '1';
                    m21_reg_wen <= '1';
                    m31_reg_wen <= '1';
                    m11_reg_wa <= RGBC_RAMADDR;
                    m21_reg_wa <= RGBC_RAMADDR;
                    m31_reg_wa <= RGBC_RAMADDR;
                    m12_reg_wd <= signed(x"00" & gte_writeData( 7 downto  0));
                    m22_reg_wd <= signed(x"00" & gte_writeData(15 downto  8));
                    m32_reg_wd <= signed(x"00" & gte_writeData(23 downto 16));
                    m12_reg_wen <= '1';
                    m22_reg_wen <= '1';
                    m32_reg_wen <= '1';
                    m12_reg_wa <= MUL2_RGBC_RAMADDR;
                    m22_reg_wa <= MUL2_RGBC_RAMADDR;
                    m32_reg_wa <= MUL2_RGBC_RAMADDR;
                    REG_RGBC <= gte_writeData;
                  when 07 => REG_OTZ  <= gte_writeData(15 downto 0);
                  when 08 => REG_IR0  <= signed(gte_writeData(15 downto 0));
                  when 09 => REG_IR1  <= signed(gte_writeData(15 downto 0));
                  when 10 => REG_IR2  <= signed(gte_writeData(15 downto 0));
                  when 11 => REG_IR3  <= signed(gte_writeData(15 downto 0));
                  when 12 => REG_SX0  <= signed(gte_writeData(15 downto 0)); REG_SY0 <= signed(gte_writeData(31 downto 16));
                  when 13 => REG_SX1  <= signed(gte_writeData(15 downto 0)); REG_SY1 <= signed(gte_writeData(31 downto 16));
                  when 14 => REG_SX2  <= signed(gte_writeData(15 downto 0)); REG_SY2 <= signed(gte_writeData(31 downto 16));
                  when 15 =>
                     if (loading_savestate = '0') then
                        REG_SX2  <= signed(gte_writeData(15 downto 0)); REG_SY2 <= signed(gte_writeData(31 downto 16));
                        REG_SX1  <= REG_SX2; REG_SY1 <= REG_SY2;
                        REG_SX0  <= REG_SX1; REG_SY0 <= REG_SY1;
                     end if;
                  when 16 => REG_SZ0  <= gte_writeData(15 downto 0);
                  when 17 => REG_SZ1  <= gte_writeData(15 downto 0);
                  when 18 => REG_SZ2  <= gte_writeData(15 downto 0);
                  when 19 => REG_SZ3  <= gte_writeData(15 downto 0);
                  when 20 =>
                    m11_reg_wd <= signed(x"00" & gte_writeData( 7 downto  0));
                    m21_reg_wd <= signed(x"00" & gte_writeData(15 downto  8));
                    m31_reg_wd <= signed(x"00" & gte_writeData(23 downto 16));
                    m11_reg_wen <= '1';
                    m21_reg_wen <= '1';
                    m31_reg_wen <= '1';
                    m11_reg_wa <= RGB0_RAMADDR;
                    m21_reg_wa <= RGB0_RAMADDR;
                    m31_reg_wa <= RGB0_RAMADDR;
                    REG_RGB0 <= gte_writeData;
                  when 21 => REG_RGB1 <= gte_writeData;
                  when 22 => REG_RGB2 <= gte_writeData;
                  when 23 => REG_RES1 <= gte_writeData;
                  when 24 => REG_MAC0 <= signed(gte_writeData);
                  when 25 => REG_MAC1 <= signed(gte_writeData);
                  when 26 => REG_MAC2 <= signed(gte_writeData);
                  when 27 => REG_MAC3 <= signed(gte_writeData);
                  when 28 =>
                     REG_IRGB <= gte_writeData(14 downto 0);
                     if (loading_savestate = '0') then
                        REG_IR1  <= signed("0000" & gte_writeData( 4 downto  0) & "0000000");
                        REG_IR2  <= signed("0000" & gte_writeData( 9 downto  5) & "0000000");
                        REG_IR3  <= signed("0000" & gte_writeData(14 downto 10) & "0000000");
                     end if;
                  when 29 => -- read only
                  when 30 =>
                     REG_LZCS <= signed(gte_writeData);
                     leadCountData := gte_writeData;
                     if (gte_writeData(31) = '1') then
                        leadCountData := not gte_writeData;
                     end if;
                     REG_LZCR <= signed(to_unsigned(32, 32));
                     for i in 0 to 31 loop
                        if (leadCountData(i) = '1') then
                           REG_LZCR <= signed(to_unsigned(31 - i, 32));
                        end if;
                     end loop;

                  when 31 => -- read only
                  when 32 =>
                    m11_reg_wd <= signed(gte_writeData(15 downto 0));
                    m11_reg_wa <= RT11_RAMADDR;
                    m11_reg_wen <= '1';
                    m21_reg_wd <= signed(gte_writeData(15 downto 0));
                    m21_reg_wa <= MAC2_RT11_RAMADDR;
                    m21_reg_wen <= '1';
                    m31_reg_wd <= signed(gte_writeData(15 downto 0));
                    m31_reg_wa <= MAC3_RT11_RAMADDR;
                    m31_reg_wen <= '1';
                    next_write_addr <= RT12_RAMADDR;
                    next_write_ram <= MAC1_MUL1;
                    REG_RT11 <= signed(gte_writeData(15 downto 0)); REG_RT12 <= signed(gte_writeData(31 downto 16));
                  when 33 =>
                    m11_reg_wd <= signed(gte_writeData(15 downto 0));
                    m11_reg_wa <= RT13_RAMADDR;
                    m11_reg_wen <= '1';
                    m21_reg_wd <= signed(gte_writeData(31 downto 16));
                    m21_reg_wa <= RT21_RAMADDR;
                    m21_reg_wen <= '1';
                    REG_RT13 <= signed(gte_writeData(15 downto 0)); REG_RT21 <= signed(gte_writeData(31 downto 16));
                  when 34 =>
                    m21_reg_wd <= signed(gte_writeData(15 downto 0));
                    m21_reg_wa <= RT22_RAMADDR;
                    m21_reg_wen <= '1';
                    m11_reg_wd <= signed(gte_writeData(15 downto 0));
                    m11_reg_wa <= MAC1_RT22_RAMADDR;
                    m11_reg_wen <= '1';
                    m31_reg_wd <= signed(gte_writeData(15 downto 0));
                    m31_reg_wa <= MAC3_RT22_RAMADDR;
                    m31_reg_wen <= '1';
                    next_write_addr <= RT23_RAMADDR;
                    next_write_ram <= MAC2_MUL1;
                    REG_RT22 <= signed(gte_writeData(15 downto 0)); REG_RT23 <= signed(gte_writeData(31 downto 16));
                  when 35 =>
                    m31_reg_wd <= signed(gte_writeData(15 downto 0));
                    m31_reg_wa <= RT31_RAMADDR;
                    m31_reg_wen <= '1';
                    next_write_addr <= RT32_RAMADDR;
                    next_write_ram <= MAC3_MUL1;
                    REG_RT31 <= signed(gte_writeData(15 downto 0)); REG_RT32 <= signed(gte_writeData(31 downto 16));
                  when 36 =>
                    m31_reg_wd <= signed(gte_writeData(15 downto 0));
                    m31_reg_wa <= RT33_RAMADDR;
                    m31_reg_wen <= '1';
                    m11_reg_wd <= signed(gte_writeData(15 downto 0));
                    m11_reg_wa <= MAC1_RT33_RAMADDR;
                    m11_reg_wen <= '1';
                    m21_reg_wd <= signed(gte_writeData(15 downto 0));
                    m21_reg_wa <= MAC2_RT33_RAMADDR;
                    m21_reg_wen <= '1';
                    REG_RT33 <= signed(gte_writeData(15 downto 0));
                  when 37 =>
                    m11_reg_wd <= signed(gte_writeData(15 downto 0));
                    m11_reg_wa <= TR0_RAMADDR;
                    m11_reg_wen <= '1';
                    m11_upper_reg_wd <= signed(gte_writeData(31 downto 16));
                    m11_upper_reg_wa <= TR0_UPPER_RAMADDR;
                    m11_upper_reg_wen <= '1';
                    REG_TR0  <= gte_writeData;
                  when 38 =>
                    m21_reg_wd <= signed(gte_writeData(15 downto 0));
                    m21_reg_wa <= TR1_RAMADDR;
                    m21_reg_wen <= '1';
                    m21_upper_reg_wd <= signed(gte_writeData(31 downto 16));
                    m21_upper_reg_wa <= TR1_UPPER_RAMADDR;
                    m21_upper_reg_wen <= '1';
                    REG_TR1  <= gte_writeData;
                  when 39 =>
                    m31_reg_wd <= signed(gte_writeData(15 downto 0));
                    m31_reg_wa <= TR2_RAMADDR;
                    m31_reg_wen <= '1';
                    m31_upper_reg_wd <= signed(gte_writeData(31 downto 16));
                    m31_upper_reg_wa <= TR2_UPPER_RAMADDR;
                    m31_upper_reg_wen <= '1';
                    REG_TR2  <= gte_writeData;
                  when 40 =>
                    m11_reg_wd <= signed(gte_writeData(15 downto 0));
                    m11_reg_wa <= LL11_RAMADDR;
                    m11_reg_wen <= '1';
                    next_write_addr <= LL12_RAMADDR;
                    next_write_ram <= MAC1_MUL1;
                    REG_LL11 <= signed(gte_writeData(15 downto 0)); REG_LL12 <= signed(gte_writeData(31 downto 16));
                  when 41 =>
                    m11_reg_wd <= signed(gte_writeData(15 downto 0));
                    m11_reg_wa <= LL13_RAMADDR;
                    m11_reg_wen <= '1';
                    m21_reg_wd <= signed(gte_writeData(31 downto 16));
                    m21_reg_wa <= LL21_RAMADDR;
                    m21_reg_wen <= '1';
                    REG_LL13 <= signed(gte_writeData(15 downto 0)); REG_LL21 <= signed(gte_writeData(31 downto 16));
                  when 42 =>
                    m21_reg_wd <= signed(gte_writeData(15 downto 0));
                    m21_reg_wa <= LL22_RAMADDR;
                    m21_reg_wen <= '1';
                    next_write_addr <= LL23_RAMADDR;
                    next_write_ram <= MAC2_MUL1;
                    REG_LL22 <= signed(gte_writeData(15 downto 0)); REG_LL23 <= signed(gte_writeData(31 downto 16));
                  when 43 =>
                    m31_reg_wd <= signed(gte_writeData(15 downto 0));
                    m31_reg_wa <= LL31_RAMADDR;
                    m31_reg_wen <= '1';
                    next_write_addr <= LL32_RAMADDR;
                    next_write_ram <= MAC3_MUL1;
                    REG_LL31 <= signed(gte_writeData(15 downto 0)); REG_LL32 <= signed(gte_writeData(31 downto 16));
                  when 44 =>
                    m31_reg_wd <= signed(gte_writeData(15 downto 0));
                    m31_reg_wa <= LL33_RAMADDR;
                    m31_reg_wen <= '1';
                    REG_LL33 <= signed(gte_writeData(15 downto 0));
                  when 45 =>
                    m11_reg_wd <= signed(gte_writeData(15 downto 0));
                    m11_reg_wa <= BK0_RAMADDR;
                    m11_reg_wen <= '1';
                    m11_upper_reg_wd <= signed(gte_writeData(31 downto 16));
                    m11_upper_reg_wa <= BK0_UPPER_RAMADDR;
                    m11_upper_reg_wen <= '1';
                    REG_BK0  <= gte_writeData;
                  when 46 =>
                    m21_reg_wd <= signed(gte_writeData(15 downto 0));
                    m21_reg_wa <= BK1_RAMADDR;
                    m21_reg_wen <= '1';
                    m21_upper_reg_wd <= signed(gte_writeData(31 downto 16));
                    m21_upper_reg_wa <= BK1_UPPER_RAMADDR;
                    m21_upper_reg_wen <= '1';
                    REG_BK1  <= gte_writeData;
                  when 47 =>
                    m31_reg_wd <= signed(gte_writeData(15 downto 0));
                    m31_reg_wa <= BK2_RAMADDR;
                    m31_reg_wen <= '1';
                    m31_upper_reg_wd <= signed(gte_writeData(31 downto 16));
                    m31_upper_reg_wa <= BK2_UPPER_RAMADDR;
                    m31_upper_reg_wen <= '1';
                    REG_BK2  <= gte_writeData;
                  when 48 =>
                    m11_reg_wd <= signed(gte_writeData(15 downto 0));
                    m11_reg_wa <= LC11_RAMADDR;
                    m11_reg_wen <= '1';
                    next_write_addr <= LC12_RAMADDR;
                    next_write_ram <= MAC1_MUL1;
                    REG_LC11 <= signed(gte_writeData(15 downto 0)); REG_LC12 <= signed(gte_writeData(31 downto 16));
                  when 49 =>
                    m11_reg_wd <= signed(gte_writeData(15 downto 0));
                    m11_reg_wa <= LC13_RAMADDR;
                    m11_reg_wen <= '1';
                    m21_reg_wd <= signed(gte_writeData(31 downto 16));
                    m21_reg_wa <= LC21_RAMADDR;
                    m21_reg_wen <= '1';
                    REG_LC13 <= signed(gte_writeData(15 downto 0)); REG_LC21 <= signed(gte_writeData(31 downto 16));
                  when 50 =>
                    m21_reg_wd <= signed(gte_writeData(15 downto 0));
                    m21_reg_wa <= LC22_RAMADDR;
                    m21_reg_wen <= '1';
                    next_write_addr <= LC23_RAMADDR;
                    next_write_ram <= MAC2_MUL1;
                    REG_LC22 <= signed(gte_writeData(15 downto 0)); REG_LC23 <= signed(gte_writeData(31 downto 16));
                  when 51 =>
                    m31_reg_wd <= signed(gte_writeData(15 downto 0));
                    m31_reg_wa <= LC31_RAMADDR;
                    m31_reg_wen <= '1';
                    next_write_addr <= LC32_RAMADDR;
                    next_write_ram <= MAC3_MUL1;
                    REG_LC31 <= signed(gte_writeData(15 downto 0)); REG_LC32 <= signed(gte_writeData(31 downto 16));
                  when 52 =>
                    m31_reg_wd <= signed(gte_writeData(15 downto 0));
                    m31_reg_wa <= LC33_RAMADDR;
                    m31_reg_wen <= '1';
                    REG_LC33 <= signed(gte_writeData(15 downto 0));
                  when 53 =>
                    m11_reg_wd <= signed(gte_writeData(15 downto 0));
                    m11_reg_wa <= FC0_RAMADDR;
                    m11_reg_wen <= '1';
                    m11_upper_reg_wd <= signed(gte_writeData(31 downto 16));
                    m11_upper_reg_wa <= FC0_UPPER_RAMADDR;
                    m11_upper_reg_wen <= '1';
                    REG_FC0  <= gte_writeData;
                  when 54 =>
                    m21_reg_wd <= signed(gte_writeData(15 downto 0));
                    m21_reg_wa <= FC1_RAMADDR;
                    m21_reg_wen <= '1';
                    m21_upper_reg_wd <= signed(gte_writeData(31 downto 16));
                    m21_upper_reg_wa <= FC1_UPPER_RAMADDR;
                    m21_upper_reg_wen <= '1';
                    REG_FC1  <= gte_writeData;
                  when 55 =>
                    m31_reg_wd <= signed(gte_writeData(15 downto 0));
                    m31_reg_wa <= FC2_RAMADDR;
                    m31_reg_wen <= '1';
                    m31_upper_reg_wd <= signed(gte_writeData(31 downto 16));
                    m31_upper_reg_wa <= FC2_UPPER_RAMADDR;
                    m31_upper_reg_wen <= '1';
                    REG_FC2  <= gte_writeData;
                  when 56 => REG_OFX  <= gte_writeData;
                  when 57 => REG_OFY  <= gte_writeData;
                  when 58 => REG_H    <= signed(gte_writeData(15 downto 0));
                  when 59 => REG_DQA  <= signed(gte_writeData(15 downto 0));
                  when 60 => REG_DQB  <= gte_writeData;
                  when 61 => REG_ZSF3 <= signed(gte_writeData(15 downto 0));
                  when 62 => REG_ZSF4 <= signed(gte_writeData(15 downto 0));
                  when 63 =>
                     REG_FLAG(30 downto 12) <= gte_writeData(30 downto 12);
                     REG_FLAG(31) <= '0';
                     if ((gte_writeData(30 downto 12) and to_unsigned(16#7F87E#, 19)) > 0) then  -- bit 30..23 and 18..13
                        REG_FLAG(31) <= '1';
                     end if;
                  when others => null;
               end case;

            end if;
            if (clk2xIndex = '0') then

               case (next_write_ram) is
                  when MAC1_MUL1 =>
                     m11_reg_wa <= next_write_addr;
                     m11_reg_wen <= '1';
                     m11_reg_wd <= signed(gte_writeData(31 downto 16));
                     next_write_ram <= RAM_IDLE;
                  when MAC1_MUL2 =>
                     m12_reg_wa <= next_write_addr;
                     m12_reg_wen <= '1';
                     m12_reg_wd <= signed(gte_writeData(31 downto 16));
                     next_write_ram <= RAM_IDLE;
                  when MAC2_MUL1 =>
                     m21_reg_wa <= next_write_addr;
                     m21_reg_wen <= '1';
                     m21_reg_wd <= signed(gte_writeData(31 downto 16));
                     next_write_ram <= RAM_IDLE;
                  when MAC2_MUL2 =>
                     m22_reg_wa <= next_write_addr;
                     m22_reg_wen <= '1';
                     m22_reg_wd <= signed(gte_writeData(31 downto 16));
                     next_write_ram <= RAM_IDLE;
                  when MAC3_MUL1 =>
                     m31_reg_wa <= next_write_addr;
                     m31_reg_wen <= '1';
                     m31_reg_wd <= signed(gte_writeData(31 downto 16));
                     next_write_ram <= RAM_IDLE;
                  when MAC3_MUL2 =>
                     m32_reg_wa <= next_write_addr;
                     m32_reg_wen <= '1';
                     m32_reg_wd <= signed(gte_writeData(31 downto 16));
                     next_write_ram <= RAM_IDLE;
                  when MACn_MUL2 =>
                    m12_reg_wa <= next_write_addr;
                    m12_reg_wen <= '1';
                    m12_reg_wd <= signed(gte_writeData(31 downto 16));
                    m22_reg_wa <= next_write_addr;
                    m22_reg_wen <= '1';
                    m22_reg_wd <= signed(gte_writeData(31 downto 16));
                    m32_reg_wa <= next_write_addr;
                    m32_reg_wen <= '1';
                    m32_reg_wd <= signed(gte_writeData(31 downto 16));
                    next_write_ram <= RAM_IDLE;
                  when others =>
                     next_write_ram <= RAM_IDLE;
               end case;
            end if;

            -- calculation
            calcStep <= calcStep + 1;

            debug_firstGTE <= '0';

            case (state) is

               when IDLE =>
                  calcStep   <= 0;
                  batchCount <= 0;
                  if (gte_cmdEna = '1' and clk2xIndex = '1') then
                     gte_busy <= '1';
                     REG_FLAG <= (others => '0');
                     cmdShift <= gte_cmdData(19);
                     cmdsatIR <= gte_cmdData(10);
                     cmdMM    <= gte_cmdData(18 downto 17);
                     cmdMV    <= gte_cmdData(16 downto 15);
                     cmdTV    <= gte_cmdData(14 downto 13);
                     case (to_integer(gte_cmdData(5 downto 0))) is
                        when 16#01# => state <= CALC_RTPS;
                            m11_reg_ra <= RT11_RAMADDR;
                            m12_reg_ra <= V0X_RAMADDR;
                            m21_reg_ra <= RT21_RAMADDR;
                            m22_reg_ra <= V0X_RAMADDR;
                            m31_reg_ra <= RT31_RAMADDR;
                            m32_reg_ra <= V0X_RAMADDR;
                        when 16#06# => state <= CALC_NCLIP;
                        when 16#0C# => state <= CALC_OP;
                            m11_reg_ra <= MAC1_RT22_RAMADDR;
                            m21_reg_ra <= MAC2_RT33_RAMADDR;
                            m31_reg_ra <= MAC3_RT11_RAMADDR;
                        when 16#10# => state <= CALC_DPCS; --calcColor <= REG_RGBC(23 downto 0);
                            m11_reg_ra <= RGBC_RAMADDR;
                            m21_reg_ra <= RGBC_RAMADDR;
                            m31_reg_ra <= RGBC_RAMADDR;
                        when 16#11# => state <= CALC_INTPL;
                            m12_reg_ra <= CONST_2to12_RAMADDR;
                            m22_reg_ra <= CONST_2to12_RAMADDR;
                            m32_reg_ra <= CONST_2to12_RAMADDR;
                        when 16#12# => state <= CALC_MVMVA;
                            m12_reg_ra <= CONST_2to12_RAMADDR;
                            m22_reg_ra <= CONST_2to12_RAMADDR;
                            m32_reg_ra <= CONST_2to12_RAMADDR;
                        when 16#13# => state <= CALC_NCDS;
                        when 16#14# => state <= CALC_CDP;
                            m11_upper_reg_ra <= BK0_UPPER_RAMADDR;
                            m11_reg_ra <= BK0_RAMADDR;
                            m21_upper_reg_ra <= BK1_UPPER_RAMADDR;
                            m21_reg_ra <= BK1_RAMADDR;
                            m31_upper_reg_ra <= BK2_UPPER_RAMADDR;
                            m31_reg_ra <= BK2_RAMADDR;
                            m12_reg_ra <= CONST_2to12_RAMADDR;
                            m22_reg_ra <= CONST_2to12_RAMADDR;
                            m32_reg_ra <= CONST_2to12_RAMADDR;
                        when 16#16# => state <= CALC_NCDT;
                        when 16#1B# => state <= CALC_NCCS;
                        when 16#1C# => state <= CALC_CC;
                            m11_upper_reg_ra <= BK0_UPPER_RAMADDR;
                            m11_reg_ra <= BK0_RAMADDR;
                            m21_upper_reg_ra <= BK1_UPPER_RAMADDR;
                            m21_reg_ra <= BK1_RAMADDR;
                            m31_upper_reg_ra <= BK2_UPPER_RAMADDR;
                            m31_reg_ra <= BK2_RAMADDR;
                            m12_reg_ra <= CONST_2to12_RAMADDR;
                            m22_reg_ra <= CONST_2to12_RAMADDR;
                            m32_reg_ra <= CONST_2to12_RAMADDR;
                        when 16#1E# => state <= CALC_NCS;
                        when 16#20# => state <= CALC_NCT;
                        when 16#28# => state <= CALC_SQR;
                        when 16#29# => state <= CALC_DPCL;
                            m12_reg_ra <= MUL2_RGBC_RAMADDR;
                            m22_reg_ra <= MUL2_RGBC_RAMADDR;
                            m32_reg_ra <= MUL2_RGBC_RAMADDR;
                        when 16#2A# => state <= CALC_DPCT; --calcColor <= REG_RGB0(23 downto 0);
                            m11_reg_ra <= RGB0_RAMADDR;
                            m21_reg_ra <= RGB0_RAMADDR;
                            m31_reg_ra <= RGB0_RAMADDR;
                        when 16#2D# => state <= CALC_AVSZ3;
                        when 16#2E# => state <= CALC_AVSZ4;
                        when 16#30# => state <= CALC_RTPT;
                            m11_reg_ra <= RT11_RAMADDR;
                            m12_reg_ra <= V0X_RAMADDR;
                            m21_reg_ra <= RT21_RAMADDR;
                            m22_reg_ra <= V0X_RAMADDR;
                            m31_reg_ra <= RT31_RAMADDR;
                            m32_reg_ra <= V0X_RAMADDR;
                        when 16#3D# => state <= CALC_GPF;
                        when 16#3E# => state <= CALC_GPL;
                        when 16#3F# => state <= CALC_NCCT;
                        when others => gte_busy <= '0';
                     end case;

                     debugCnt <= debugCnt + 1;
                     if (debugCnt = 0) then
                        debug_firstGTE <= '1';
                     end if;

                  elsif (clk2xIndex = '0') then
                     gte_busy <= '0';
                  end if;

               when CALC_RTPS =>
                  case (calcStep) is
                     --            mul1                               mul2                              add                                   sub  swap    svSh  useIR    IRs    IRsF        satIR     satIRF  uRes trigger
                     when 0 =>
                        MAC1req <= (resize(m11_reg_rd, 32), resize(m12_reg_rd, 32), resize(signed(REG_TR0), 33) & x"000", '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32), resize(m22_reg_rd, 32), resize(signed(REG_TR1), 33) & x"000", '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32), resize(m32_reg_rd, 32), resize(signed(REG_TR2), 33) & x"000", '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m11_reg_ra <= RT12_RAMADDR;
                        m12_reg_ra <= V0Y_RAMADDR;
                        m21_reg_ra <= RT22_RAMADDR;
                        m22_reg_ra <= V0Y_RAMADDR;
                        m31_reg_ra <= RT32_RAMADDR;
                        m32_reg_ra <= V0Y_RAMADDR;
                     when 1 =>
                        MAC1req <= (resize(m11_reg_rd, 32), resize(m12_reg_rd, 32), to_signed(0, 45),                     '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32), resize(m22_reg_rd, 32), to_signed(0, 45),                     '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32), resize(m32_reg_rd, 32), to_signed(0, 45),                     '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');

                        m11_reg_ra <= RT13_RAMADDR;
                        m12_reg_ra <= V0Z_RAMADDR;
                        m21_reg_ra <= RT23_RAMADDR;
                        m22_reg_ra <= V0Z_RAMADDR;
                        m31_reg_ra <= RT33_RAMADDR;
                        m32_reg_ra <= V0Z_RAMADDR;
                     when 2 =>
                        MAC1req <= (resize(m11_reg_rd, 32), resize(m12_reg_rd, 32), to_signed(0, 45),                     '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32), resize(m22_reg_rd, 32), to_signed(0, 45),                     '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32), resize(m32_reg_rd, 32), to_signed(0, 45),                     '0', '0', cmdShift, '1', cmdShift,      '1', cmdsatIR,      '0',  '1',  '1');

                     when 3 => pushSZandDivide <= '1';

                              --             mul1                       mul2                    add         sub  swap useIR IRs cOvf uRes trigger
                     when 12 => MAC0req <= (          IR1aspect, '0' & signed(div_result), signed(REG_OFX), '0', '0', '0', '0', '1', '0', '1');
                     when 13 => MAC0req <= (resize(REG_IR2, 17), '0' & signed(div_result), signed(REG_OFY), '0', '0', '0', '0', '1', '0', '1');
                     when 14 => pushSXY <= '1';
                     when 15 => MAC0req <= (resize(REG_DQA, 17), '0' & signed(div_result), signed(REG_DQB), '0', '0', '1', '1', '1', '0', '1');

                     when 17 => if (turbomode = '1') then state <= IDLE; end if;
                     when 25 => state <= IDLE;
                     when others => null;
                  end case;

               when CALC_RTPT =>
                  case (calcStep) is
                     --                     mul1                        mul2                  add                           sub  swap    svSh  useIR    IRs    IRsF        satIR     satIRF  uRes trigger
                              -- first round
                     when 0 =>
                        MAC1req <= (resize(m11_reg_rd, 32), resize(m12_reg_rd, 32), resize(signed(REG_TR0), 33) & x"000", '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32), resize(m22_reg_rd, 32), resize(signed(REG_TR1), 33) & x"000", '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32), resize(m32_reg_rd, 32), resize(signed(REG_TR2), 33) & x"000", '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m11_reg_ra <= RT12_RAMADDR;
                        m12_reg_ra <= V0Y_RAMADDR;
                        m21_reg_ra <= RT22_RAMADDR;
                        m22_reg_ra <= V0Y_RAMADDR;
                        m31_reg_ra <= RT32_RAMADDR;
                        m32_reg_ra <= V0Y_RAMADDR;
                     when 1 =>
                        MAC1req <= (resize(m11_reg_rd, 32), resize(m12_reg_rd, 32), to_signed(0, 45),                     '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32), resize(m22_reg_rd, 32), to_signed(0, 45),                     '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32), resize(m32_reg_rd, 32), to_signed(0, 45),                     '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');

                        m11_reg_ra <= RT13_RAMADDR;
                        m12_reg_ra <= V0Z_RAMADDR;
                        m21_reg_ra <= RT23_RAMADDR;
                        m22_reg_ra <= V0Z_RAMADDR;
                        m31_reg_ra <= RT33_RAMADDR;
                        m32_reg_ra <= V0Z_RAMADDR;
                     when 2 =>
                        MAC1req <= (resize(m11_reg_rd, 32), resize(m12_reg_rd, 32), to_signed(0, 45),                     '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32), resize(m22_reg_rd, 32), to_signed(0, 45),                     '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32), resize(m32_reg_rd, 32), to_signed(0, 45),                     '0', '0', cmdShift, '1', cmdShift,      '1', cmdsatIR,      '0',  '1',  '1');

                        m11_reg_ra <= RT11_RAMADDR;
                        m12_reg_ra <= V1X_RAMADDR;
                        m21_reg_ra <= RT21_RAMADDR;
                        m22_reg_ra <= V1X_RAMADDR;
                        m31_reg_ra <= RT31_RAMADDR;
                        m32_reg_ra <= V1X_RAMADDR;
                     when 3 => pushSZandDivide <= '1';
                               -- second round
                        MAC1req <= (resize(m11_reg_rd, 32), resize(m12_reg_rd, 32), resize(signed(REG_TR0), 33) & x"000", '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32), resize(m22_reg_rd, 32), resize(signed(REG_TR1), 33) & x"000", '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32), resize(m32_reg_rd, 32), resize(signed(REG_TR2), 33) & x"000", '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m11_reg_ra <= RT12_RAMADDR;
                        m12_reg_ra <= V1Y_RAMADDR;
                        m21_reg_ra <= RT22_RAMADDR;
                        m22_reg_ra <= V1Y_RAMADDR;
                        m31_reg_ra <= RT32_RAMADDR;
                        m32_reg_ra <= V1Y_RAMADDR;
                     when 4 =>
                        MAC1req <= (resize(m11_reg_rd, 32), resize(m12_reg_rd, 32), to_signed(0, 45),                     '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32), resize(m22_reg_rd, 32), to_signed(0, 45),                     '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32), resize(m32_reg_rd, 32), to_signed(0, 45),                     '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');

                        m11_reg_ra <= RT13_RAMADDR;
                        m12_reg_ra <= V1Z_RAMADDR;
                        m21_reg_ra <= RT23_RAMADDR;
                        m22_reg_ra <= V1Z_RAMADDR;
                        m31_reg_ra <= RT33_RAMADDR;
                        m32_reg_ra <= V1Z_RAMADDR;
                     when 5 =>
                        MAC1req <= (resize(m11_reg_rd, 32), resize(m12_reg_rd, 32), to_signed(0, 45),                     '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32), resize(m22_reg_rd, 32), to_signed(0, 45),                     '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32), resize(m32_reg_rd, 32), to_signed(0, 45),                     '0', '0', cmdShift, '1', cmdShift,      '1', cmdsatIR,      '0',  '1',  '1');

                        m11_reg_ra <= RT11_RAMADDR;
                        m12_reg_ra <= V2X_RAMADDR;
                        m21_reg_ra <= RT21_RAMADDR;
                        m22_reg_ra <= V2X_RAMADDR;
                        m31_reg_ra <= RT31_RAMADDR;
                        m32_reg_ra <= V2X_RAMADDR;
                     when 6 => pushSZandDivide <= '1'; IR1aspect_1 <= IR1aspect; REG_IR2_1 <= REG_IR2;
                        -- third round
                        MAC1req <= (resize(m11_reg_rd, 32), resize(m12_reg_rd, 32), resize(signed(REG_TR0), 33) & x"000", '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32), resize(m22_reg_rd, 32), resize(signed(REG_TR1), 33) & x"000", '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32), resize(m32_reg_rd, 32), resize(signed(REG_TR2), 33) & x"000", '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m11_reg_ra <= RT12_RAMADDR;
                        m12_reg_ra <= V2Y_RAMADDR;
                        m21_reg_ra <= RT22_RAMADDR;
                        m22_reg_ra <= V2Y_RAMADDR;
                        m31_reg_ra <= RT32_RAMADDR;
                        m32_reg_ra <= V2Y_RAMADDR;
                     when 7 =>
                        MAC1req <= (resize(m11_reg_rd, 32), resize(m12_reg_rd, 32), to_signed(0, 45),                     '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32), resize(m22_reg_rd, 32), to_signed(0, 45),                     '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32), resize(m32_reg_rd, 32), to_signed(0, 45),                     '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');

                        m11_reg_ra <= RT13_RAMADDR;
                        m12_reg_ra <= V2Z_RAMADDR;
                        m21_reg_ra <= RT23_RAMADDR;
                        m22_reg_ra <= V2Z_RAMADDR;
                        m31_reg_ra <= RT33_RAMADDR;
                        m32_reg_ra <= V2Z_RAMADDR;
                     when 8 =>
                        MAC1req <= (resize(m11_reg_rd, 32), resize(m12_reg_rd, 32), to_signed(0, 45),                     '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32), resize(m22_reg_rd, 32), to_signed(0, 45),                     '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32), resize(m32_reg_rd, 32), to_signed(0, 45),                     '0', '0', cmdShift, '1', cmdShift,      '1', cmdsatIR,      '0',  '1',  '1');
                     when 9 => pushSZandDivide <= '1'; IR1aspect_2 <= IR1aspect; REG_IR2_2 <= REG_IR2;

                              --             mul1                       mul2                    add         sub  swap useIR IRs cOvf uRes trigger
                              -- first round
                     when 12 => MAC0req <= (          IR1aspect_1, '0' & signed(div_result), signed(REG_OFX), '0', '0', '0', '0', '1', '0', '1');
                     when 13 => MAC0req <= (resize(REG_IR2_1, 17), '0' & signed(div_result), signed(REG_OFY), '0', '0', '0', '0', '1', '0', '1');
                     when 14 => pushSXY <= '1';

                              -- second round
                     when 15 => MAC0req <= (          IR1aspect_2, '0' & signed(div_result), signed(REG_OFX), '0', '0', '0', '0', '1', '0', '1');
                     when 16 => MAC0req <= (resize(REG_IR2_2, 17), '0' & signed(div_result), signed(REG_OFY), '0', '0', '0', '0', '1', '0', '1');
                     when 17 => pushSXY <= '1';

                              -- third round
                     when 18 => MAC0req <= (          IR1aspect, '0' & signed(div_result), signed(REG_OFX), '0', '0', '0', '0', '1', '0', '1');
                     when 19 => MAC0req <= (resize(REG_IR2, 17), '0' & signed(div_result), signed(REG_OFY), '0', '0', '0', '0', '1', '0', '1');
                     when 20 => pushSXY <= '1';

                     -- only for third round
                     when 21 =>  MAC0req <= (resize(REG_DQA, 17), '0' & signed(div_result), signed(REG_DQB), '0', '0', '1', '1', '1', '0', '1');

                     when 23 => if (turbomode = '1') then state <= IDLE; end if;
                     when 41 => state <= IDLE;
                     when others => null;
                  end case;

               when CALC_NCLIP =>
                  case (calcStep) is
                     --                                  mul1              mul2           add     sub  swap useIR IRs cOvf uRes trigger
                     when 0  => MAC0req <= (resize(REG_SX0, 17), resize(REG_SY1,18), x"00000000", '0', '0', '0', '0', '0', '0', '1');
                     when 1  => MAC0req <= (resize(REG_SX1, 17), resize(REG_SY2,18), x"00000000", '0', '0', '0', '0', '0', '1', '1');
                     when 2  => MAC0req <= (resize(REG_SX2, 17), resize(REG_SY0,18), x"00000000", '0', '0', '0', '0', '0', '1', '1');
                     when 3  => MAC0req <= (resize(REG_SX0, 17), resize(REG_SY2,18), x"00000000", '1', '0', '0', '0', '0', '1', '1');
                     when 4  => MAC0req <= (resize(REG_SX1, 17), resize(REG_SY0,18), x"00000000", '1', '0', '0', '0', '0', '1', '1');
                     when 5  => MAC0req <= (resize(REG_SX2, 17), resize(REG_SY1,18), x"00000000", '1', '0', '0', '0', '1', '1', '1');
                     when 7  => if (turbomode = '1') then state <= IDLE; end if;
                     when 11 => state <= IDLE;
                     when others => null;
                  end case;

               when CALC_OP =>
                  case (calcStep) is
                     --             mul1                              mul2                 add               sub  swap    svSh  useIR    IRs    IRsF        satIR     satIRF  uRes trigger
                     when 0 =>
                        MAC1req <= (resize(m11_reg_rd, 32), resize(REG_IR3, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32), resize(REG_IR1, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32), resize(REG_IR2, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m11_reg_ra <= MAC1_RT33_RAMADDR;
                        m21_reg_ra <= MAC2_RT11_RAMADDR;
                        m31_reg_ra <= MAC3_RT22_RAMADDR;
                     when 1 =>
                        MAC1req <= (resize(m11_reg_rd, 32), resize(REG_IR2, 32), to_signed(0, 45), '1', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32), resize(REG_IR3, 32), to_signed(0, 45), '1', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32), resize(REG_IR1, 32), to_signed(0, 45), '1', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');

                     when 3 => if (turbomode = '1') then state <= IDLE; end if;
                     when 7 => state <= IDLE;
                     when others => null;
                  end case;

               when CALC_DPCS | CALC_DPCT =>
                  case (calcStep) is
                     --             mul1                                   mul2                    add               sub  swap    svSh  useIR    IRs    IRsF        satIR     satIRF  uRes trigger
                     when 0 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                x"00010000",            to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                x"00010000",            to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                x"00010000",            to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m11_reg_ra <= FC0_RAMADDR;
                        m21_reg_ra <= FC1_RAMADDR;
                        m31_reg_ra <= FC2_RAMADDR;
                        m11_upper_reg_ra <= FC0_UPPER_RAMADDR;
                        m21_upper_reg_ra <= FC1_UPPER_RAMADDR;
                        m31_upper_reg_ra <= FC2_UPPER_RAMADDR;
                        m12_reg_ra <= CONST_2to12_RAMADDR;
                        m22_reg_ra <= CONST_2to12_RAMADDR;
                        m32_reg_ra <= CONST_2to12_RAMADDR;
                     when 1 =>
                        MAC1req <= (signed(m11_upper_reg_rd & m11_reg_rd), resize(m12_reg_rd, 32), to_signed(0, 45), '1', '1', cmdShift, '1', cmdShift, cmdShift,      '0',      '0',  '1',  '1');
                        MAC2req <= (signed(m21_upper_reg_rd & m21_reg_rd), resize(m22_reg_rd, 32), to_signed(0, 45), '1', '1', cmdShift, '1', cmdShift, cmdShift,      '0',      '0',  '1',  '1');
                        MAC3req <= (signed(m31_upper_reg_rd & m31_reg_rd), resize(m32_reg_rd, 32), to_signed(0, 45), '1', '1', cmdShift, '1', cmdShift, cmdShift,      '0',      '0',  '1',  '1');

                     when 4 =>
                        MAC1req <= (resize(REG_IR1, 32),                   resize(REG_IR0, 32),    mac1Last,         '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                        MAC2req <= (resize(REG_IR2, 32),                   resize(REG_IR0, 32),    mac2Last,         '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                        MAC3req <= (resize(REG_IR3, 32),                   resize(REG_IR0, 32),    mac3Last,         '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');

                     when 5 => pushRGBfromMAC <= '1';

                     when 8 =>
                        if (state = CALC_DPCS or batchCount = 2) then
                           if (turbomode = '1') then
                              state <= IDLE;
                           end if;
                        else
                           calcStep   <= 0;
                           batchCount <= batchCount + 1;
                           --calcColor  <= REG_RGB0(23 downto 0);
                           m11_reg_ra <= RGB0_RAMADDR;
                           m21_reg_ra <= RGB0_RAMADDR;
                           m31_reg_ra <= RGB0_RAMADDR;
                        end if;

                     when 10 => state <= IDLE;
                     when others => null;
                  end case;

               when CALC_INTPL =>
                  case (calcStep) is
                     --                     mul1                    mul2                    add        sub  swap    svSh  useIR    IRs    IRsF        satIR     satIRF  uRes trigger
                     when 0 =>
                        MAC1req <= (resize(REG_IR1, 32), resize(m12_reg_rd, 32),         to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (resize(REG_IR2, 32), resize(m22_reg_rd, 32),         to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (resize(REG_IR3, 32), resize(m32_reg_rd, 32),         to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m11_reg_ra <= FC0_RAMADDR;
                        m11_upper_reg_ra <= FC0_UPPER_RAMADDR;
                        m21_reg_ra <= FC1_RAMADDR;
                        m21_upper_reg_ra <= FC1_UPPER_RAMADDR;
                        m31_reg_ra <= FC2_RAMADDR;
                        m31_upper_reg_ra <= FC2_UPPER_RAMADDR;
                        m12_reg_ra <= CONST_2to12_RAMADDR;
                        m22_reg_ra <= CONST_2to12_RAMADDR;
                        m32_reg_ra <= CONST_2to12_RAMADDR;
                     when 1 =>
                        MAC1req <= (signed(m11_upper_reg_rd & m11_reg_rd),     resize(m12_reg_rd, 32),         to_signed(0, 45), '1', '1', cmdShift, '1', cmdShift, cmdShift,      '0',      '0',  '1',  '1');
                        MAC2req <= (signed(m21_upper_reg_rd & m21_reg_rd),     resize(m22_reg_rd, 32),         to_signed(0, 45), '1', '1', cmdShift, '1', cmdShift, cmdShift,      '0',      '0',  '1',  '1');
                        MAC3req <= (signed(m31_upper_reg_rd & m31_reg_rd),     resize(m32_reg_rd, 32),         to_signed(0, 45), '1', '1', cmdShift, '1', cmdShift, cmdShift,      '0',      '0',  '1',  '1');

                     when 4 =>
                        MAC1req <= (resize(REG_IR1, 32), resize(REG_IR0, 32), mac1Last,         '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                        MAC2req <= (resize(REG_IR2, 32), resize(REG_IR0, 32), mac2Last,         '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                        MAC3req <= (resize(REG_IR3, 32), resize(REG_IR0, 32), mac3Last,         '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');

                     when 5 => pushRGBfromMAC <= '1';

                     when 8 => if (turbomode = '1') then state <= IDLE; end if;
                     when 10 => state <= IDLE;
                     when others => null;
                  end case;

               when CALC_MVMVA =>
                  case (calcStep) is
                     when 0 =>
                        case(cmdTV) is
                            when "00" =>
                                m11_upper_reg_ra <= TR0_UPPER_RAMADDR;
                                m11_reg_ra <= TR0_RAMADDR;
                                m21_upper_reg_ra <= TR1_UPPER_RAMADDR;
                                m21_reg_ra <= TR1_RAMADDR;
                                m31_upper_reg_ra <= TR2_UPPER_RAMADDR;
                                m31_reg_ra <= TR2_RAMADDR;
                            when "01" =>
                                m11_upper_reg_ra <= BK0_UPPER_RAMADDR;
                                m11_reg_ra <= BK0_RAMADDR;
                                m21_upper_reg_ra <= BK1_UPPER_RAMADDR;
                                m21_reg_ra <= BK1_RAMADDR;
                                m31_upper_reg_ra <= BK2_UPPER_RAMADDR;
                                m31_reg_ra <= BK2_RAMADDR;
                            when "10" =>
                                m11_upper_reg_ra <= FC0_UPPER_RAMADDR;
                                m11_reg_ra <= FC0_RAMADDR;
                                m21_upper_reg_ra <= FC1_UPPER_RAMADDR;
                                m21_reg_ra <= FC1_RAMADDR;
                                m31_upper_reg_ra <= FC2_UPPER_RAMADDR;
                                m31_reg_ra <= FC2_RAMADDR;
                            when "11" => null; -- zero is assigned in the function below
                            when others => null;
                        end case;
                        m12_reg_ra <= CONST_2to12_RAMADDR;
                        m22_reg_ra <= CONST_2to12_RAMADDR;
                        m32_reg_ra <= CONST_2to12_RAMADDR;

                     --                     mul1                    mul2                     add        sub  swap    svSh  useIR    IRs    IRsF        satIR     satIRF  uRes trigger
                     when 1 =>
                        MAC1req <= (signed(m11_upper_reg_rd & m11_reg_rd), resize(m12_reg_rd, 32),         to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (signed(m21_upper_reg_rd & m21_reg_rd), resize(m12_reg_rd, 32),         to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (signed(m31_upper_reg_rd & m31_reg_rd), resize(m12_reg_rd, 32),         to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        if(cmdTV = "11") then
                            MAC1req.mul1 <= x"00000000";
                            MAC2req.mul1 <= x"00000000";
                            MAC3req.mul1 <= x"00000000";
                        end if;

                        case(cmdMM) is
                            when "00" =>
                                m11_reg_ra <= RT11_RAMADDR;
                                m21_reg_ra <= RT21_RAMADDR;
                                m31_reg_ra <= RT31_RAMADDR;
                            when "01" =>
                                m11_reg_ra <= LL11_RAMADDR;
                                m21_reg_ra <= LL21_RAMADDR;
                                m31_reg_ra <= LL31_RAMADDR;
                            when "10" =>
                                m11_reg_ra <= LC11_RAMADDR;
                                m21_reg_ra <= LC21_RAMADDR;
                                m31_reg_ra <= LC31_RAMADDR;
                            when "11" => m31_reg_ra <= MAC3_RT22_RAMADDR;-- rest of this buggy thing assigned below
                            when others => null;
                        end case;
                        case(cmdMV) is
                            when "00" =>
                                m12_reg_ra <= V0X_RAMADDR;
                                m22_reg_ra <= V0X_RAMADDR;
                                m32_reg_ra <= V0X_RAMADDR;
                            when "01" =>
                                m12_reg_ra <= V1X_RAMADDR;
                                m22_reg_ra <= V1X_RAMADDR;
                                m32_reg_ra <= V1X_RAMADDR;
                            when "10" =>
                                m12_reg_ra <= V2X_RAMADDR;
                                m22_reg_ra <= V2X_RAMADDR;
                                m32_reg_ra <= V2X_RAMADDR;
                            when "11" => null; -- IRs assigned instead
                            when others => null;
                        end case;
                     when 2 =>
                        if (cmdTV = "10") then -- buggy
                            MAC1req <= (resize(m11_reg_rd, 32), resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '1', cmdShift, cmdShift,      '0',      '0',  '1',  '1');
                            MAC2req <= (resize(m21_reg_rd, 32), resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '1', cmdShift, cmdShift,      '0',      '0',  '1',  '1');
                            MAC3req <= (resize(m31_reg_rd, 32), resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '1', cmdShift, cmdShift,      '0',      '0',  '1',  '1');
                        else
                            MAC1req <= (resize(m11_reg_rd, 32), resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                            MAC2req <= (resize(m21_reg_rd, 32), resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                            MAC3req <= (resize(m31_reg_rd, 32), resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        end if;
                        if(cmdMM = "11") then
                            MAC1req.mul1 <= resize(to_signed(0, 16) - signed((x"0" & REG_RGBC(7 downto 0) & x"0")), 32);
                            MAC2req.mul1 <= resize(REG_RT13, 32);
                        end if;
                        if(cmdMV = "11") then
                            MAC1req.mul2 <= resize(REG_IR1, 32);
                            MAC2req.mul2 <= resize(REG_IR1, 32);
                            MAC3req.mul2 <= resize(REG_IR1, 32);
                        end if;
                        case(cmdMM) is
                            when "00" =>
                                m11_reg_ra <= RT12_RAMADDR;
                                m21_reg_ra <= RT22_RAMADDR;
                                m31_reg_ra <= RT32_RAMADDR;
                            when "01" =>
                                m11_reg_ra <= LL12_RAMADDR;
                                m21_reg_ra <= LL22_RAMADDR;
                                m31_reg_ra <= LL32_RAMADDR;
                            when "10" =>
                                m11_reg_ra <= LC12_RAMADDR;
                                m21_reg_ra <= LC22_RAMADDR;
                                m31_reg_ra <= LC32_RAMADDR;
                            when "11" => m31_reg_ra <= MAC3_RT22_RAMADDR;-- rest of this buggy thing assigned below
                            when others => null;
                        end case;
                        case(cmdMV) is
                            when "00" =>
                                m12_reg_ra <= V0Y_RAMADDR;
                                m22_reg_ra <= V0Y_RAMADDR;
                                m32_reg_ra <= V0Y_RAMADDR;
                            when "01" =>
                                m12_reg_ra <= V1Y_RAMADDR;
                                m22_reg_ra <= V1Y_RAMADDR;
                                m32_reg_ra <= V1Y_RAMADDR;
                            when "10" =>
                                m12_reg_ra <= V2Y_RAMADDR;
                                m22_reg_ra <= V2Y_RAMADDR;
                                m32_reg_ra <= V2Y_RAMADDR;
                            when "11" => -- IRs assigned instead
                            when others => null;
                        end case;
                     when 3 =>
                        if (cmdTV = "10") then -- buggy
                               MAC1req <= (resize(m11_reg_rd, 32), resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                               MAC2req <= (resize(m21_reg_rd, 32), resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                               MAC3req <= (resize(m31_reg_rd, 32), resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        else
                               MAC1req <= (resize(m11_reg_rd, 32), resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                               MAC2req <= (resize(m21_reg_rd, 32), resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                               MAC3req <= (resize(m31_reg_rd, 32), resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        end if;
                        if(cmdMM = "11") then
                            MAC1req.mul1 <= resize(signed(x"0" & REG_RGBC(7 downto 0) & x"0"), 32);
                            MAC2req.mul1 <= resize(REG_RT13, 32);
                        end if;
                        if(cmdMV = "11") then
                            MAC1req.mul2 <= resize(REG_IR2, 32);
                            MAC2req.mul2 <= resize(REG_IR2, 32);
                            MAC3req.mul2 <= resize(REG_IR2, 32);
                        end if;

                        case(cmdMM) is
                            when "00" =>
                                m11_reg_ra <= RT13_RAMADDR;
                                m21_reg_ra <= RT23_RAMADDR;
                                m31_reg_ra <= RT33_RAMADDR;
                            when "01" =>
                                m11_reg_ra <= LL13_RAMADDR;
                                m21_reg_ra <= LL23_RAMADDR;
                                m31_reg_ra <= LL33_RAMADDR;
                            when "10" =>
                                m11_reg_ra <= LC13_RAMADDR;
                                m21_reg_ra <= LC23_RAMADDR;
                                m31_reg_ra <= LC33_RAMADDR;
                            when "11" => m31_reg_ra <= MAC3_RT22_RAMADDR;-- rest of this buggy thing assigned below
                            when others => null;
                        end case;
                        case(cmdMV) is
                            when "00" =>
                                m12_reg_ra <= V0Z_RAMADDR;
                                m22_reg_ra <= V0Z_RAMADDR;
                                m32_reg_ra <= V0Z_RAMADDR;
                            when "01" =>
                                m12_reg_ra <= V1Z_RAMADDR;
                                m22_reg_ra <= V1Z_RAMADDR;
                                m32_reg_ra <= V1Z_RAMADDR;
                            when "10" =>
                                m12_reg_ra <= V2Z_RAMADDR;
                                m22_reg_ra <= V2Z_RAMADDR;
                                m32_reg_ra <= V2Z_RAMADDR;
                            when "11" => null;-- IRs assigned instead
                            when others => null;
                        end case;
                     when 4 =>
                        MAC1req <= (resize(m11_reg_rd, 32), resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32), resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32), resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        if(cmdMM = "11") then
                            MAC1req.mul1 <= resize(REG_IR0, 32);
                            MAC2req.mul1 <= resize(REG_RT13, 32);
                        end if;
                        if(cmdMV = "11") then
                            MAC1req.mul2 <= resize(REG_IR3, 32);
                            MAC2req.mul2 <= resize(REG_IR3, 32);
                            MAC3req.mul2 <= resize(REG_IR3, 32);
                        end if;
                     when 6 => if (turbomode = '1') then state <= IDLE; end if;
                     when 10 => state <= IDLE;
                     when others => null;
                  end case;

               when CALC_NCDS | CALC_NCDT =>
                  case (calcStep) is
                    when 0 =>
                        case (batchCount) is
                        when 0 =>
                            m12_reg_ra <= V0X_RAMADDR;
                            m22_reg_ra <= V0X_RAMADDR;
                            m32_reg_ra <= V0X_RAMADDR;
                        when 1 =>
                            m12_reg_ra <= V1X_RAMADDR;
                            m22_reg_ra <= V1X_RAMADDR;
                            m32_reg_ra <= V1X_RAMADDR;
                        when 2 =>
                            m12_reg_ra <= V2X_RAMADDR;
                            m22_reg_ra <= V2X_RAMADDR;
                            m32_reg_ra <= V2X_RAMADDR;
                        when others => null;
                        end case;
                        m11_reg_ra <= LL11_RAMADDR;
                        m21_reg_ra <= LL21_RAMADDR;
                        m31_reg_ra <= LL31_RAMADDR;
                     --             mul1                                   mul2                    add               sub  swap    svSh  useIR    IRs    IRsF        satIR     satIRF  uRes trigger
                     when 1 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        case(batchCount) is
                            when 0 =>
                                m12_reg_ra <= V0Y_RAMADDR;
                                m22_reg_ra <= V0Y_RAMADDR;
                                m32_reg_ra <= V0Y_RAMADDR;
                            when 1 =>
                                m12_reg_ra <= V1Y_RAMADDR;
                                m22_reg_ra <= V1Y_RAMADDR;
                                m32_reg_ra <= V1Y_RAMADDR;
                            when 2 =>
                                m12_reg_ra <= V2Y_RAMADDR;
                                m22_reg_ra <= V2Y_RAMADDR;
                                m32_reg_ra <= V2Y_RAMADDR;
                            when others => null;
                        end case;
                        m11_reg_ra <= LL12_RAMADDR;
                        m21_reg_ra <= LL22_RAMADDR;
                        m31_reg_ra <= LL32_RAMADDR;
                     when 2 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');

                        case(batchCount) is
                            when 0 =>
                                m12_reg_ra <= V0Z_RAMADDR;
                                m22_reg_ra <= V0Z_RAMADDR;
                                m32_reg_ra <= V0Z_RAMADDR;
                            when 1 =>
                                m12_reg_ra <= V1Z_RAMADDR;
                                m22_reg_ra <= V1Z_RAMADDR;
                                m32_reg_ra <= V1Z_RAMADDR;
                            when 2 =>
                                m12_reg_ra <= V2Z_RAMADDR;
                                m22_reg_ra <= V2Z_RAMADDR;
                                m32_reg_ra <= V2Z_RAMADDR;
                            when others => null;
                        end case;
                        m11_reg_ra <= LL13_RAMADDR;
                        m21_reg_ra <= LL23_RAMADDR;
                        m31_reg_ra <= LL33_RAMADDR;
                     when 3 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');

                        m11_upper_reg_ra <= BK0_UPPER_RAMADDR;
                        m11_reg_ra <= BK0_RAMADDR;
                        m21_upper_reg_ra <= BK1_UPPER_RAMADDR;
                        m21_reg_ra <= BK1_RAMADDR;
                        m31_upper_reg_ra <= BK2_UPPER_RAMADDR;
                        m31_reg_ra <= BK2_RAMADDR;
                        m12_reg_ra <= CONST_2to12_RAMADDR;
                        m22_reg_ra <= CONST_2to12_RAMADDR;
                        m32_reg_ra <= CONST_2to12_RAMADDR;
                     --  mat mul with color matrix
                     when 4 =>
                        MAC1req <= (signed(m11_upper_reg_rd & m11_reg_rd), resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (signed(m21_upper_reg_rd & m21_reg_rd), resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (signed(m31_upper_reg_rd & m31_reg_rd), resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m11_reg_ra <= LC11_RAMADDR;
                        m21_reg_ra <= LC21_RAMADDR;
                        m31_reg_ra <= LC31_RAMADDR;
                     when 6 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(REG_IR1, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(REG_IR1, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(REG_IR1, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');

                        m11_reg_ra <= LC12_RAMADDR;
                        m21_reg_ra <= LC22_RAMADDR;
                        m31_reg_ra <= LC32_RAMADDR;
                     when 7 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(REG_IR2, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(REG_IR2, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(REG_IR2, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');

                        m11_reg_ra <= LC13_RAMADDR;
                        m21_reg_ra <= LC23_RAMADDR;
                        m31_reg_ra <= LC33_RAMADDR;
                     when 8 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(REG_IR3, 32),    to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(REG_IR3, 32),    to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(REG_IR3, 32),    to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');

                        m12_reg_ra <= MUL2_RGBC_RAMADDR;
                        m22_reg_ra <= MUL2_RGBC_RAMADDR;
                        m32_reg_ra <= MUL2_RGBC_RAMADDR;
                     -- prepare IR for InterpolateColor
                     when 11 =>
                        MAC1req <= (resize(REG_IR1, 32),                   resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (resize(REG_IR2, 32),                   resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (resize(REG_IR3, 32),                   resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m12_reg_ra <= CONST_2to4_RAMADDR;
                        m22_reg_ra <= CONST_2to4_RAMADDR;
                        m32_reg_ra <= CONST_2to4_RAMADDR;
                     when 13 =>
                        MAC1req <= (mac1_result,                           resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (mac2_result,                           resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (mac3_result,                           resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m11_upper_reg_ra <= FC0_UPPER_RAMADDR;
                        m11_reg_ra <= FC0_RAMADDR;
                        m21_upper_reg_ra <= FC1_UPPER_RAMADDR;
                        m21_reg_ra <= FC1_RAMADDR;
                        m31_upper_reg_ra <= FC2_UPPER_RAMADDR;
                        m31_reg_ra <= FC2_RAMADDR;
                        m12_reg_ra <= CONST_2to12_RAMADDR;
                        m22_reg_ra <= CONST_2to12_RAMADDR;
                        m32_reg_ra <= CONST_2to12_RAMADDR;
                     -- InterpolateColor
                     when 14 =>
                        MAC1req <= (signed(m11_upper_reg_rd & m11_reg_rd), resize(m12_reg_rd, 32), to_signed(0, 45), '1', '1', cmdShift, '1', cmdShift, cmdShift,      '0',      '0',  '1',  '1');
                        MAC2req <= (signed(m21_upper_reg_rd & m21_reg_rd), resize(m12_reg_rd, 32), to_signed(0, 45), '1', '1', cmdShift, '1', cmdShift, cmdShift,      '0',      '0',  '1',  '1');
                        MAC3req <= (signed(m31_upper_reg_rd & m31_reg_rd), resize(m12_reg_rd, 32), to_signed(0, 45), '1', '1', cmdShift, '1', cmdShift, cmdShift,      '0',      '0',  '1',  '1');

                     when 17 =>
                        MAC1req <= (resize(REG_IR1, 32), resize(REG_IR0, 32),                        mac1Last,         '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                        MAC2req <= (resize(REG_IR2, 32), resize(REG_IR0, 32),                        mac2Last,         '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                        MAC3req <= (resize(REG_IR3, 32), resize(REG_IR0, 32),                        mac3Last,         '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');

                     when 18 => pushRGBfromMAC <= '1';

                     when 21 =>
                        if (state = CALC_NCDS or batchCount = 2) then
                           if (turbomode = '1') then
                              state <= IDLE;
                           end if;
                        else
                           calcStep   <= 0;
                           batchCount <= batchCount + 1;

                        end if;

                     when 33 => if (state = CALC_NCDS) then state <= IDLE; end if;
                     when 39 => state <= IDLE;
                     when others => null;
                  end case;

            when CALC_CDP =>
                  case (calcStep) is
                     --  mat mul with color matrix
                     --             mul1                                   mul2                    add               sub  swap    svSh  useIR    IRs    IRsF        satIR     satIRF  uRes trigger
                     when 0 =>
                        MAC1req <= (signed(m11_upper_reg_rd & m11_reg_rd), resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (signed(m21_upper_reg_rd & m21_reg_rd), resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (signed(m31_upper_reg_rd & m31_reg_rd), resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m11_reg_ra <= LC11_RAMADDR;
                        m21_reg_ra <= LC21_RAMADDR;
                        m31_reg_ra <= LC31_RAMADDR;
                     when 1 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(REG_IR1, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(REG_IR1, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(REG_IR1, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');

                        m11_reg_ra <= LC12_RAMADDR;
                        m21_reg_ra <= LC22_RAMADDR;
                        m31_reg_ra <= LC32_RAMADDR;
                     when 2 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(REG_IR2, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(REG_IR2, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(REG_IR2, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');

                        m11_reg_ra <= LC13_RAMADDR;
                        m21_reg_ra <= LC23_RAMADDR;
                        m31_reg_ra <= LC33_RAMADDR;
                     when 3 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(REG_IR3, 32),    to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(REG_IR3, 32),    to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(REG_IR3, 32),    to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');

                        m12_reg_ra <= MUL2_RGBC_RAMADDR;
                        m22_reg_ra <= MUL2_RGBC_RAMADDR;
                        m32_reg_ra <= MUL2_RGBC_RAMADDR;
                     -- prepare IR for InterpolateColor
                     when 6 =>
                        MAC1req <= (resize(REG_IR1, 32),                   resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (resize(REG_IR2, 32),                   resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (resize(REG_IR3, 32),                   resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m12_reg_ra <= CONST_2to4_RAMADDR;
                        m22_reg_ra <= CONST_2to4_RAMADDR;
                        m32_reg_ra <= CONST_2to4_RAMADDR;
                     when 8 =>
                        MAC1req <= (mac1_result,                           resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (mac2_result,                           resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (mac3_result,                           resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m11_upper_reg_ra <= FC0_UPPER_RAMADDR;
                        m11_reg_ra <= FC0_RAMADDR;
                        m21_upper_reg_ra <= FC1_UPPER_RAMADDR;
                        m21_reg_ra <= FC1_RAMADDR;
                        m31_upper_reg_ra <= FC2_UPPER_RAMADDR;
                        m31_reg_ra <= FC2_RAMADDR;
                        m12_reg_ra <= CONST_2to12_RAMADDR;
                        m22_reg_ra <= CONST_2to12_RAMADDR;
                        m32_reg_ra <= CONST_2to12_RAMADDR;
                     -- InterpolateColor
                     when 9 =>
                        MAC1req <= (signed(m11_upper_reg_rd & m11_reg_rd), resize(m12_reg_rd, 32), to_signed(0, 45), '1', '1', cmdShift, '1', cmdShift, cmdShift,      '0',      '0',  '1',  '1');
                        MAC2req <= (signed(m21_upper_reg_rd & m21_reg_rd), resize(m22_reg_rd, 32), to_signed(0, 45), '1', '1', cmdShift, '1', cmdShift, cmdShift,      '0',      '0',  '1',  '1');
                        MAC3req <= (signed(m31_upper_reg_rd & m31_reg_rd), resize(m32_reg_rd, 32), to_signed(0, 45), '1', '1', cmdShift, '1', cmdShift, cmdShift,      '0',      '0',  '1',  '1');

                     when 12 =>
                        MAC1req <= (resize(REG_IR1, 32), resize(REG_IR0, 32),                        mac1Last,         '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                        MAC2req <= (resize(REG_IR2, 32), resize(REG_IR0, 32),                        mac2Last,         '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                        MAC3req <= (resize(REG_IR3, 32), resize(REG_IR0, 32),                        mac3Last,         '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');

                     when 13 => pushRGBfromMAC <= '1';

                     when 16 => if (turbomode = '1') then state <= IDLE; end if;
                     when 20 => state <= IDLE;
                     when others => null;
                  end case;

            when CALC_NCCS | CALC_NCCT =>
                  case (calcStep) is
                    when 0 =>
                    case (batchCount) is
                        when 0 =>
                            m12_reg_ra <= V0X_RAMADDR;
                            m22_reg_ra <= V0X_RAMADDR;
                            m32_reg_ra <= V0X_RAMADDR;
                        when 1 =>
                            m12_reg_ra <= V1X_RAMADDR;
                            m22_reg_ra <= V1X_RAMADDR;
                            m32_reg_ra <= V1X_RAMADDR;
                        when 2 =>
                            m12_reg_ra <= V2X_RAMADDR;
                            m22_reg_ra <= V2X_RAMADDR;
                            m32_reg_ra <= V2X_RAMADDR;
                        when others => null;
                    end case;
                    m11_reg_ra <= LL11_RAMADDR;
                    m21_reg_ra <= LL21_RAMADDR;
                    m31_reg_ra <= LL31_RAMADDR;
                     --             mul1                                   mul2                    add               sub  swap    svSh  useIR    IRs    IRsF        satIR     satIRF  uRes trigger
                     when 1 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        case(batchCount) is
                            when 0 =>
                                m12_reg_ra <= V0Y_RAMADDR;
                                m22_reg_ra <= V0Y_RAMADDR;
                                m32_reg_ra <= V0Y_RAMADDR;
                            when 1 =>
                                m12_reg_ra <= V1Y_RAMADDR;
                                m22_reg_ra <= V1Y_RAMADDR;
                                m32_reg_ra <= V1Y_RAMADDR;
                            when 2 =>
                                m12_reg_ra <= V2Y_RAMADDR;
                                m22_reg_ra <= V2Y_RAMADDR;
                                m32_reg_ra <= V2Y_RAMADDR;
                            when others => null;
                        end case;
                        m11_reg_ra <= LL12_RAMADDR;
                        m21_reg_ra <= LL22_RAMADDR;
                        m31_reg_ra <= LL32_RAMADDR;
                     when 2 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');

                        case(batchCount) is
                            when 0 =>
                                m12_reg_ra <= V0Z_RAMADDR;
                                m22_reg_ra <= V0Z_RAMADDR;
                                m32_reg_ra <= V0Z_RAMADDR;
                            when 1 =>
                                m12_reg_ra <= V1Z_RAMADDR;
                                m22_reg_ra <= V1Z_RAMADDR;
                                m32_reg_ra <= V1Z_RAMADDR;
                            when 2 =>
                                m12_reg_ra <= V2Z_RAMADDR;
                                m22_reg_ra <= V2Z_RAMADDR;
                                m32_reg_ra <= V2Z_RAMADDR;
                            when others => null;
                        end case;
                        m11_reg_ra <= LL13_RAMADDR;
                        m21_reg_ra <= LL23_RAMADDR;
                        m31_reg_ra <= LL33_RAMADDR;
                     when 3 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');

                        m11_upper_reg_ra <= BK0_UPPER_RAMADDR;
                        m11_reg_ra <= BK0_RAMADDR;
                        m21_upper_reg_ra <= BK1_UPPER_RAMADDR;
                        m21_reg_ra <= BK1_RAMADDR;
                        m31_upper_reg_ra <= BK2_UPPER_RAMADDR;
                        m31_reg_ra <= BK2_RAMADDR;
                        m12_reg_ra <= CONST_2to12_RAMADDR;
                        m22_reg_ra <= CONST_2to12_RAMADDR;
                        m32_reg_ra <= CONST_2to12_RAMADDR;
                     --  mat mul with color matrix
                     when 4 =>
                        MAC1req <= (signed(m11_upper_reg_rd & m11_reg_rd), resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (signed(m21_upper_reg_rd & m21_reg_rd), resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (signed(m31_upper_reg_rd & m31_reg_rd), resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m11_reg_ra <= LC11_RAMADDR;
                        m21_reg_ra <= LC21_RAMADDR;
                        m31_reg_ra <= LC31_RAMADDR;
                     when 6 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(REG_IR1, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(REG_IR1, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(REG_IR1, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');

                        m11_reg_ra <= LC12_RAMADDR;
                        m21_reg_ra <= LC22_RAMADDR;
                        m31_reg_ra <= LC32_RAMADDR;
                     when 7 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(REG_IR2, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(REG_IR2, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(REG_IR2, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');

                        m11_reg_ra <= LC13_RAMADDR;
                        m21_reg_ra <= LC23_RAMADDR;
                        m31_reg_ra <= LC33_RAMADDR;
                     when 8 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(REG_IR3, 32),    to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(REG_IR3, 32),    to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(REG_IR3, 32),    to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');

                        m12_reg_ra <= MUL2_RGBC_RAMADDR;
                        m22_reg_ra <= MUL2_RGBC_RAMADDR;
                        m32_reg_ra <= MUL2_RGBC_RAMADDR;
                     -- prepare IR for InterpolateColor
                     when 11 =>
                        MAC1req <= (resize(REG_IR1, 32),                   resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (resize(REG_IR2, 32),                   resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (resize(REG_IR3, 32),                   resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m12_reg_ra <= CONST_2to4_RAMADDR;
                        m22_reg_ra <= CONST_2to4_RAMADDR;
                        m32_reg_ra <= CONST_2to4_RAMADDR;
                     when 13 =>
                        MAC1req <= (mac1_result,                           resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                        MAC2req <= (mac2_result,                           resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                        MAC3req <= (mac3_result,                           resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');

                     when 14 => pushRGBfromMAC <= '1';

                     when 17 =>
                        if (state = CALC_NCCS or batchCount = 2) then
                           if (turbomode = '1') then
                              state <= IDLE;
                           end if;
                        else
                           calcStep   <= 0;
                           batchCount <= batchCount + 1;
                        end if;

                     when 29 => if (state = CALC_NCCS) then state <= IDLE; end if;
                     when 37 => state <= IDLE;
                     when others => null;
                  end case;

               when CALC_CC =>
                  case (calcStep) is
                     --  mat mul with color matrix
                     --             mul1                                   mul2                    add               sub  swap    svSh  useIR    IRs    IRsF        satIR     satIRF  uRes trigger
                     when 0 =>
                        MAC1req <= (signed(m11_upper_reg_rd & m11_reg_rd), resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (signed(m21_upper_reg_rd & m21_reg_rd), resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (signed(m31_upper_reg_rd & m31_reg_rd), resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m11_reg_ra <= LC11_RAMADDR;
                        m21_reg_ra <= LC21_RAMADDR;
                        m31_reg_ra <= LC31_RAMADDR;
                     when 1 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(REG_IR1, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(REG_IR1, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(REG_IR1, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');

                        m11_reg_ra <= LC12_RAMADDR;
                        m21_reg_ra <= LC22_RAMADDR;
                        m31_reg_ra <= LC32_RAMADDR;
                     when 2 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(REG_IR2, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(REG_IR2, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(REG_IR2, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');

                        m11_reg_ra <= LC13_RAMADDR;
                        m21_reg_ra <= LC23_RAMADDR;
                        m31_reg_ra <= LC33_RAMADDR;
                     when 3 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(REG_IR3, 32),    to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(REG_IR3, 32),    to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(REG_IR3, 32),    to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');

                        m12_reg_ra <= MUL2_RGBC_RAMADDR;
                        m22_reg_ra <= MUL2_RGBC_RAMADDR;
                        m32_reg_ra <= MUL2_RGBC_RAMADDR;
                     -- prepare IR for InterpolateColor
                     when 6 =>
                        MAC1req <= (resize(REG_IR1, 32),                   resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (resize(REG_IR2, 32),                   resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (resize(REG_IR3, 32),                   resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m12_reg_ra <= CONST_2to4_RAMADDR;
                        m22_reg_ra <= CONST_2to4_RAMADDR;
                        m32_reg_ra <= CONST_2to4_RAMADDR;
                     when 8 =>
                        MAC1req <= (mac1_result,                           resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                        MAC2req <= (mac2_result,                           resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                        MAC3req <= (mac3_result,                           resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');

                     when 9 => pushRGBfromMAC <= '1';

                     when 12 => if (turbomode = '1') then state <= IDLE; end if;
                     when 16 => state <= IDLE;
                     when others => null;
                  end case;

               when CALC_NCS | CALC_NCT =>
                    case (calcStep) is
                    when 0 =>
                        case (batchCount) is
                            when 0 =>
                                m12_reg_ra <= V0X_RAMADDR;
                                m22_reg_ra <= V0X_RAMADDR;
                                m32_reg_ra <= V0X_RAMADDR;
                            when 1 =>
                                m12_reg_ra <= V1X_RAMADDR;
                                m22_reg_ra <= V1X_RAMADDR;
                                m32_reg_ra <= V1X_RAMADDR;
                            when 2 =>
                                m12_reg_ra <= V2X_RAMADDR;
                                m22_reg_ra <= V2X_RAMADDR;
                                m32_reg_ra <= V2X_RAMADDR;
                            when others => null;
                        end case;
                        m11_reg_ra <= LL11_RAMADDR;
                        m21_reg_ra <= LL21_RAMADDR;
                        m31_reg_ra <= LL31_RAMADDR;
                    --             mul1                                   mul2                    add               sub  swap    svSh  useIR    IRs    IRsF        satIR     satIRF  uRes trigger
                    when 1 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        case(batchCount) is
                            when 0 =>
                                m12_reg_ra <= V0Y_RAMADDR;
                                m22_reg_ra <= V0Y_RAMADDR;
                                m32_reg_ra <= V0Y_RAMADDR;
                            when 1 =>
                                m12_reg_ra <= V1Y_RAMADDR;
                                m22_reg_ra <= V1Y_RAMADDR;
                                m32_reg_ra <= V1Y_RAMADDR;
                            when 2 =>
                                m12_reg_ra <= V2Y_RAMADDR;
                                m22_reg_ra <= V2Y_RAMADDR;
                                m32_reg_ra <= V2Y_RAMADDR;
                            when others => null;
                        end case;
                        m11_reg_ra <= LL12_RAMADDR;
                        m21_reg_ra <= LL22_RAMADDR;
                        m31_reg_ra <= LL32_RAMADDR;
                    when 2 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');

                        case(batchCount) is
                            when 0 =>
                                m12_reg_ra <= V0Z_RAMADDR;
                                m22_reg_ra <= V0Z_RAMADDR;
                                m32_reg_ra <= V0Z_RAMADDR;
                            when 1 =>
                                m12_reg_ra <= V1Z_RAMADDR;
                                m22_reg_ra <= V1Z_RAMADDR;
                                m32_reg_ra <= V1Z_RAMADDR;
                            when 2 =>
                                m12_reg_ra <= V2Z_RAMADDR;
                                m22_reg_ra <= V2Z_RAMADDR;
                                m32_reg_ra <= V2Z_RAMADDR;
                            when others => null;
                        end case;
                        m11_reg_ra <= LL13_RAMADDR;
                        m21_reg_ra <= LL23_RAMADDR;
                        m31_reg_ra <= LL33_RAMADDR;
                    when 3 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');

                        m11_upper_reg_ra <= BK0_UPPER_RAMADDR;
                        m11_reg_ra <= BK0_RAMADDR;
                        m21_upper_reg_ra <= BK1_UPPER_RAMADDR;
                        m21_reg_ra <= BK1_RAMADDR;
                        m31_upper_reg_ra <= BK2_UPPER_RAMADDR;
                        m31_reg_ra <= BK2_RAMADDR;
                        m12_reg_ra <= CONST_2to12_RAMADDR;
                        m22_reg_ra <= CONST_2to12_RAMADDR;
                        m32_reg_ra <= CONST_2to12_RAMADDR;
                     --  mat mul with color matrix
                     when 4 =>
                        MAC1req <= (signed(m11_upper_reg_rd & m11_reg_rd), resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (signed(m21_upper_reg_rd & m21_reg_rd), resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (signed(m31_upper_reg_rd & m31_reg_rd), resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m11_reg_ra <= LC11_RAMADDR;
                        m21_reg_ra <= LC21_RAMADDR;
                        m31_reg_ra <= LC31_RAMADDR;
                    when 6 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(REG_IR1, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(REG_IR1, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(REG_IR1, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');

                        m11_reg_ra <= LC12_RAMADDR;
                        m21_reg_ra <= LC22_RAMADDR;
                        m31_reg_ra <= LC32_RAMADDR;
                    when 7 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(REG_IR2, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(REG_IR2, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(REG_IR2, 32),    to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '1',  '1');

                        m11_reg_ra <= LC13_RAMADDR;
                        m21_reg_ra <= LC23_RAMADDR;
                        m31_reg_ra <= LC33_RAMADDR;
                    when 8 =>
                        MAC1req <= (resize(m11_reg_rd, 32),                resize(REG_IR3, 32),    to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC2req <= (resize(m21_reg_rd, 32),                resize(REG_IR3, 32),    to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC3req <= (resize(m31_reg_rd, 32),                resize(REG_IR3, 32),    to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');


                    when 9 => pushRGBfromMAC <= '1';

                    when 12 =>
                        if (state = CALC_NCS or batchCount = 2) then
                           if (turbomode = '1') then
                              state <= IDLE;
                           end if;
                        else
                           calcStep   <= 0;
                           batchCount <= batchCount + 1;
                        end if;
                     when 22 => if (state = CALC_NCS) then state <= IDLE; end if;
                     when 28 => state <= IDLE;
                     when others => null;
                  end case;

               when CALC_SQR =>
                  case (calcStep) is
                     --                     mul1                       mul2                    add     sub  swap    svSh  useIR    IRs    IRsF        satIR     satIRF  uRes trigger
                     when 0 => MAC1req <= (resize(REG_IR1, 32), resize(REG_IR1, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                               MAC2req <= (resize(REG_IR2, 32), resize(REG_IR2, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                               MAC3req <= (resize(REG_IR3, 32), resize(REG_IR3, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                     when 2 => if (turbomode = '1') then state <= IDLE; end if;
                     when 5 => state <= IDLE;
                     when others => null;
                  end case;

               when CALC_DPCL =>
                  case (calcStep) is
                     --             mul1                                   mul2                    add               sub  swap    svSh  useIR    IRs    IRsF        satIR     satIRF  uRes trigger
                     -- prepare IR for InterpolateColor
                     when 0  =>
                        MAC1req <= (resize(REG_IR1, 32),                   resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (resize(REG_IR2, 32),                   resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (resize(REG_IR3, 32),                   resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m12_reg_ra <= CONST_2to4_RAMADDR;
                        m22_reg_ra <= CONST_2to4_RAMADDR;
                        m32_reg_ra <= CONST_2to4_RAMADDR;
                     when 2  =>
                        MAC1req <= (mac1_result,                           resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (mac2_result,                           resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (mac3_result,                           resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                        m11_upper_reg_ra <= FC0_UPPER_RAMADDR;
                        m11_reg_ra <= FC0_RAMADDR;
                        m21_upper_reg_ra <= FC1_UPPER_RAMADDR;
                        m21_reg_ra <= FC1_RAMADDR;
                        m31_upper_reg_ra <= FC2_UPPER_RAMADDR;
                        m31_reg_ra <= FC2_RAMADDR;
                        m12_reg_ra <= CONST_2to12_RAMADDR;
                        m22_reg_ra <= CONST_2to12_RAMADDR;
                        m32_reg_ra <= CONST_2to12_RAMADDR;
                     -- InterpolateColor
                     when 3  =>
                        MAC1req <= (signed(m11_upper_reg_rd & m11_reg_rd), resize(m12_reg_rd, 32), to_signed(0, 45), '1', '1', cmdShift, '1', cmdShift, cmdShift,      '0',      '0',  '1',  '1');
                        MAC2req <= (signed(m21_upper_reg_rd & m21_reg_rd), resize(m22_reg_rd, 32), to_signed(0, 45), '1', '1', cmdShift, '1', cmdShift, cmdShift,      '0',      '0',  '1',  '1');
                        MAC3req <= (signed(m31_upper_reg_rd & m31_reg_rd), resize(m32_reg_rd, 32), to_signed(0, 45), '1', '1', cmdShift, '1', cmdShift, cmdShift,      '0',      '0',  '1',  '1');

                     when 6  =>
                        MAC1req <= (resize(REG_IR1, 32),                   resize(REG_IR0, 32),    mac1Last,         '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                        MAC2req <= (resize(REG_IR2, 32),                   resize(REG_IR0, 32),    mac2Last,         '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                        MAC3req <= (resize(REG_IR3, 32),                   resize(REG_IR0, 32),    mac3Last,         '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');

                     when 7  => pushRGBfromMAC <= '1';
                     when 10 => state <= IDLE;
                     when others => null;
                  end case;

               when CALC_AVSZ3 =>
                  case (calcStep) is
                     --                     mul1                            mul2            add     sub  swap useIR IRs cOvf uRes trigger
                     when 0 => MAC0req <= ('0' & signed(REG_SZ1), resize(REG_ZSF3,18), x"00000000", '0', '0', '0', '0', '1', '0', '1');
                     when 1 => MAC0req <= ('0' & signed(REG_SZ2), resize(REG_ZSF3,18), x"00000000", '0', '0', '0', '0', '1', '1', '1');
                     when 2 => MAC0req <= ('0' & signed(REG_SZ3), resize(REG_ZSF3,18), x"00000000", '0', '0', '0', '0', '1', '1', '1');
                     when 3 => setOTZ <= '1';
                     when 5 => state <= IDLE;
                     when others => null;
                  end case;

               when CALC_AVSZ4 =>
                  case (calcStep) is
                     --                     mul1                            mul2            add     sub  swap useIR IRs cOvf uRes trigger
                     when 0 => MAC0req <= ('0' & signed(REG_SZ0), resize(REG_ZSF4,18), x"00000000", '0', '0', '0', '0', '1', '0', '1');
                     when 1 => MAC0req <= ('0' & signed(REG_SZ1), resize(REG_ZSF4,18), x"00000000", '0', '0', '0', '0', '1', '1', '1');
                     when 2 => MAC0req <= ('0' & signed(REG_SZ2), resize(REG_ZSF4,18), x"00000000", '0', '0', '0', '0', '1', '1', '1');
                     when 3 => MAC0req <= ('0' & signed(REG_SZ3), resize(REG_ZSF4,18), x"00000000", '0', '0', '0', '0', '1', '1', '1');
                     when 4 => setOTZ <= '1';
                     when 7 => state <= IDLE;
                     when others => null;
                  end case;

               when CALC_GPF =>
                  case (calcStep) is
                     --                    mul1                       mul2                  add        sub  swap    svSh  useIR    IRs    IRsF        satIR     satIRF  uRes trigger
                     when 0 =>
                        MAC1req <= (resize(REG_IR1, 32), resize(REG_IR0, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                        MAC2req <= (resize(REG_IR2, 32), resize(REG_IR0, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');
                        MAC3req <= (resize(REG_IR3, 32), resize(REG_IR0, 32), to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '0',  '1');

                     when 1 => pushRGBfromMAC <= '1';
                     when 4 => state <= IDLE;
                     when others => null;
                  end case;

               when CALC_GPL =>
                  case (calcStep) is
                    when 0 =>
                        if (cmdShift = '1') then
                            m12_reg_ra <= CONST_2to12_RAMADDR;
                            m22_reg_ra <= CONST_2to12_RAMADDR;
                            m32_reg_ra <= CONST_2to12_RAMADDR;
                        else
                            m12_reg_ra <= CONST_2to0_RAMADDR;
                            m22_reg_ra <= CONST_2to0_RAMADDR;
                            m32_reg_ra <= CONST_2to0_RAMADDR;
                        end if;

                     --             mul1                 mul2                    add               sub  swap    svSh  useIR    IRs    IRsF        satIR     satIRF  uRes trigger
                     when 1 =>
                        MAC1req <= (REG_MAC1,            resize(m12_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC2req <= (REG_MAC2,            resize(m22_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');
                        MAC3req <= (REG_MAC3,            resize(m32_reg_rd, 32), to_signed(0, 45), '0', '0',      '0', '0',      '0',      '0',      '0',      '0',  '0',  '1');

                     when 2 =>
                        MAC1req <= (resize(REG_IR1, 32), resize(REG_IR0, 32),    to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC2req <= (resize(REG_IR2, 32), resize(REG_IR0, 32),    to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');
                        MAC3req <= (resize(REG_IR3, 32), resize(REG_IR0, 32),    to_signed(0, 45), '0', '0', cmdShift, '1', cmdShift, cmdShift, cmdsatIR, cmdsatIR,  '1',  '1');

                     when 3 => pushRGBfromMAC <= '1';
                     when 5 => state <= IDLE;
                     when others => null;
                  end case;

            end case;

            -- push RGB from MAC
            if (pushRGBfromMAC = '1') then
               if (mac1_result < 0) then
                  REG_FLAG(21) <= '1';
                  REG_RGB2(7 downto 0) <= (others => '0');
               elsif (unsigned(mac1_result(31 downto 4)) > 255) then
                  REG_FLAG(21) <= '1';
                  REG_RGB2(7 downto 0) <= (others => '1');
               else
                  REG_RGB2(7 downto 0) <= unsigned(mac1_result(11 downto 4));
               end if;

               if (mac2_result < 0) then
                  REG_FLAG(20) <= '1';
                  REG_RGB2(15 downto 8) <= (others => '0');
               elsif (unsigned(mac2_result(31 downto 4)) > 255) then
                  REG_FLAG(20) <= '1';
                  REG_RGB2(15 downto 8) <= (others => '1');
               else
                  REG_RGB2(15 downto 8) <= unsigned(mac2_result(11 downto 4));
               end if;

               if (mac3_result < 0) then
                  REG_FLAG(19) <= '1';
                  REG_RGB2(23 downto 16) <= (others => '0');
               elsif (unsigned(mac3_result(31 downto 4)) > 255) then
                  REG_FLAG(19) <= '1';
                  REG_RGB2(23 downto 16) <= (others => '1');
               else
                  REG_RGB2(23 downto 16) <= unsigned(mac3_result(11 downto 4));
               end if;

               REG_RGB2(31 downto 24) <= REG_RGBC(31 downto 24);
               REG_RGB0 <= REG_RGB1; REG_RGB1 <= REG_RGB2;
               -- write to RGB0 RAM locations as well
               m11_reg_wa <= RGB0_RAMADDR;
               m21_reg_wa <= RGB0_RAMADDR;
               m31_reg_wa <= RGB0_RAMADDR;
               m11_reg_wen <= '1';
               m21_reg_wen <= '1';
               m31_reg_wen <= '1';
               m11_reg_wd <= signed(x"00" & REG_RGB1( 7 downto  0));
               m21_reg_wd <= signed(x"00" & REG_RGB1(15 downto  8));
               m31_reg_wd <= signed(x"00" & REG_RGB1(23 downto 16));

            end if;

            -- set OTZ
            if (setOTZ = '1') then
               if (mac0_result < 0) then
                  REG_OTZ <= (others => '0');
                  REG_FLAG(18) <= '1'; REG_FLAG(31) <= '1';
               elsif (mac0_result(34 downto 12) > 16#FFFF#) then
                  REG_OTZ <= (others => '1');
                  REG_FLAG(18) <= '1'; REG_FLAG(31) <= '1';
               else
                  REG_OTZ <= unsigned(mac0_result(27 downto 12));
               end if;
            end if;

            -- push sz and start divide
            if (pushSZandDivide = '1') then
               div_trigger <= '1';
               div_lhs     <= unsigned(REG_H);
               if (mac3Shifted < 0) then
                  REG_FLAG(18) <= '1'; REG_FLAG(31) <= '1';
                  REG_SZ3      <= x"0000";
                  div_rhs      <= x"0000";
               elsif (mac3Shifted > 16#FFFF#) then
                  REG_FLAG(18) <= '1'; REG_FLAG(31) <= '1';
                  REG_SZ3      <= x"FFFF";
                  div_rhs      <= x"FFFF";
               else
                  REG_SZ3      <= unsigned(mac3Shifted(15 downto 0));
                  div_rhs      <= unsigned(mac3Shifted(15 downto 0));
               end if;
               REG_SZ0 <= REG_SZ1; REG_SZ1 <= REG_SZ2; REG_SZ2 <= REG_SZ3;
            end if;

            -- push SXY
            if (pushSXY = '1') then
               if (mac0Last(34 downto 16) < -1024) then
                  REG_SX2 <= to_signed(-1024, 16);
                  REG_FLAG(14) <= '1'; REG_FLAG(31) <= '1';
               elsif (mac0Last(34 downto 16) > 1023) then
                  REG_SX2 <= to_signed(1023, 16);
                  REG_FLAG(14) <= '1'; REG_FLAG(31) <= '1';
               else
                  REG_SX2 <= mac0Last(31 downto 16);
               end if;
               if (mac0_result(34 downto 16) < -1024) then
                  REG_SY2 <= to_signed(-1024, 16);
                  REG_FLAG(13) <= '1'; REG_FLAG(31) <= '1';
               elsif (mac0_result(34 downto 16) > 1023) then
                  REG_SY2 <= to_signed(1023, 16);
                  REG_FLAG(13) <= '1'; REG_FLAG(31) <= '1';
               else
                  REG_SY2 <= mac0_result(31 downto 16);
               end if;
               REG_SX0 <= REG_SX1; REG_SX1 <= REG_SX2;
               REG_SY0 <= REG_SY1; REG_SY1 <= REG_SY2;
            end if;

            -- writebacks
            if (mac0_writeback = '1') then REG_MAC0 <= mac0_result(31 downto 0); end if;
            if (mac1_writeback = '1') then REG_MAC1 <= mac1_result; end if;
            if (mac2_writeback = '1') then REG_MAC2 <= mac2_result; end if;
            if (mac3_writeback = '1') then REG_MAC3 <= mac3_result; end if;

            if (ir0_writeback = '1') then REG_IR0 <= ir0_result; end if;
            if (ir1_writeback = '1') then REG_IR1 <= ir1_result; end if;
            if (ir2_writeback = '1') then REG_IR2 <= ir2_result; end if;
            if (ir3_writeback = '1') then REG_IR3 <= ir3_result; end if;

            -- flags
            if (flagMac0UF = '1') then REG_FLAG(15) <= '1'; REG_FLAG(31) <= '1'; end if;
            if (flagMac0OF = '1') then REG_FLAG(16) <= '1'; REG_FLAG(31) <= '1'; end if;

            if (flagMac1UF = '1') then REG_FLAG(27) <= '1'; REG_FLAG(31) <= '1'; end if;
            if (flagMac1OF = '1') then REG_FLAG(30) <= '1'; REG_FLAG(31) <= '1'; end if;

            if (flagMac2UF = '1') then REG_FLAG(26) <= '1'; REG_FLAG(31) <= '1'; end if;
            if (flagMac2OF = '1') then REG_FLAG(29) <= '1'; REG_FLAG(31) <= '1'; end if;

            if (flagMac3UF = '1') then REG_FLAG(25) <= '1'; REG_FLAG(31) <= '1'; end if;
            if (flagMac3OF = '1') then REG_FLAG(28) <= '1'; REG_FLAG(31) <= '1'; end if;

            if (flagIR0 = '1') then REG_FLAG(12) <= '1'; end if;
            if (flagIR1 = '1') then REG_FLAG(24) <= '1'; REG_FLAG(31) <= '1'; end if;
            if (flagIR2 = '1') then REG_FLAG(23) <= '1'; REG_FLAG(31) <= '1'; end if;
            if (flagIR3 = '1') then REG_FLAG(22) <= '1'; end if;

            if (div_Error = '1') then REG_FLAG(17) <= '1'; REG_FLAG(31) <= '1'; end if;

         end if;

      end if;
   end process;

   -- processing units
   igte_mac0 : entity work.gte_mac0
   port map
   (
      clk2x          => clk2x,
      MAC0req        => MAC0req,
      mac0_result    => mac0_result,
      mac0_writeback => mac0_writeback,
      ir_result      => ir0_result,
      ir_writeback   => ir0_writeback,
      mac0Last       => mac0Last,
      flagMac0UF     => flagMac0UF,
      flagMac0OF     => flagMac0OF,
      flagIR         => flagIR0
   );

   igte_mac1 : entity work.gte_mac123
   port map
   (
      clk2x          => clk2x,
      MACreq         => MAC1req,
      mac_result     => mac1_result,
      mac_writeback  => mac1_writeback,
      ir_result      => ir1_result,
      ir_writeback   => ir1_writeback,
      macLast        => mac1Last,
      flagMacUF      => flagMac1UF,
      flagMacOF      => flagMac1OF,
      flagIR         => flagIR1
   );

   igte_mac2 : entity work.gte_mac123
   port map
   (
      clk2x          => clk2x,
      MACreq         => MAC2req,
      mac_result     => mac2_result,
      mac_writeback  => mac2_writeback,
      ir_result      => ir2_result,
      ir_writeback   => ir2_writeback,
      macLast        => mac2Last,
      flagMacUF      => flagMac2UF,
      flagMacOF      => flagMac2OF,
      flagIR         => flagIR2
   );

   igte_mac3 : entity work.gte_mac123
   port map
   (
      clk2x          => clk2x,
      MACreq         => MAC3req,
      mac_result     => mac3_result,
      mac_writeback  => mac3_writeback,
      ir_result      => ir3_result,
      ir_writeback   => ir3_writeback,
      macLast        => mac3Last,
      macShifted     => mac3Shifted,
      flagMacUF      => flagMac3UF,
      flagMacOF      => flagMac3OF,
      flagIR         => flagIR3
   );

   igte_UNRDivide : entity work.gte_UNRDivide
   port map
   (
      clk2x          => clk2x,
      trigger        => div_trigger,
      lhs            => div_lhs,
      rhs            => div_rhs,
      result         => div_result,
      divError       => div_Error
   );


   mac1_mul1_regs : entity work.gte_regs_ssram
   port map
   (
      clk2x          => clk2x,
      regs_waddr     => m11_reg_wa,
      regs_wen       => m11_reg_wen,
      regs_wdata     => m11_reg_wd,
      regs_raddr     => m11_reg_ra,
      regs_rdata     => m11_reg_rd
   );

   mac1_mul1_regs_upper : entity work.gte_regs_ssram
   port map
   (
      clk2x          => clk2x,
      regs_waddr     => m11_upper_reg_wa,
      regs_wen       => m11_upper_reg_wen,
      regs_wdata     => m11_upper_reg_wd,
      regs_raddr     => m11_upper_reg_ra,
      regs_rdata     => m11_upper_reg_rd
   );

   mac1_mul2_regs : entity work.gte_regs_ssram
   generic map
   (
      INIT_A         => x"1000",
      INIT_B         => x"0010",
      INIT_C         => x"0001"
   )
   port map
   (
      clk2x          => clk2x,
      regs_waddr     => m12_reg_wa,
      regs_wen       => m12_reg_wen,
      regs_wdata     => m12_reg_wd,
      regs_raddr     => m12_reg_ra,
      regs_rdata     => m12_reg_rd
   );

   mac2_mul1_regs : entity work.gte_regs_ssram
   port map
   (
      clk2x          => clk2x,
      regs_waddr     => m21_reg_wa,
      regs_wen       => m21_reg_wen,
      regs_wdata     => m21_reg_wd,
      regs_raddr     => m21_reg_ra,
      regs_rdata     => m21_reg_rd
   );

   mac2_mul1_regs_upper : entity work.gte_regs_ssram
   port map
   (
      clk2x          => clk2x,
      regs_waddr     => m21_upper_reg_wa,
      regs_wen       => m21_upper_reg_wen,
      regs_wdata     => m21_upper_reg_wd,
      regs_raddr     => m21_upper_reg_ra,
      regs_rdata     => m21_upper_reg_rd
   );

   mac2_mul2_regs : entity work.gte_regs_ssram
   generic map
   (
      INIT_A         => x"1000",
      INIT_B         => x"0010",
      INIT_C         => x"0001"
   )
   port map
   (
      clk2x          => clk2x,
      regs_waddr     => m22_reg_wa,
      regs_wen       => m22_reg_wen,
      regs_wdata     => m22_reg_wd,
      regs_raddr     => m22_reg_ra,
      regs_rdata     => m22_reg_rd
   );

   mac3_mul1_regs : entity work.gte_regs_ssram
   port map
   (
      clk2x          => clk2x,
      regs_waddr     => m31_reg_wa,
      regs_wen       => m31_reg_wen,
      regs_wdata     => m31_reg_wd,
      regs_raddr     => m31_reg_ra,
      regs_rdata     => m31_reg_rd
   );

   mac3_mul1_regs_upper : entity work.gte_regs_ssram
   port map
   (
      clk2x          => clk2x,
      regs_waddr     => m31_upper_reg_wa,
      regs_wen       => m31_upper_reg_wen,
      regs_wdata     => m31_upper_reg_wd,
      regs_raddr     => m31_upper_reg_ra,
      regs_rdata     => m31_upper_reg_rd
   );

   mac3_mul2_regs : entity work.gte_regs_ssram
   generic map
   (
      INIT_A         => x"1000",
      INIT_B         => x"0010",
      INIT_C         => x"0001"
   )
   port map
   (
      clk2x          => clk2x,
      regs_waddr     => m32_reg_wa,
      regs_wen       => m32_reg_wen,
      regs_wdata     => m32_reg_wd,
      regs_raddr     => m32_reg_ra,
      regs_rdata     => m32_reg_rd
   );

--##############################################################
--############################### savestates
--##############################################################

   process (clk2x)
   begin
      if (rising_edge(clk2x)) then

         SSreadAddr <= SS_Adr;

         case (to_integer(SSreadAddr)) is
            when 00 => SS_readData <= std_logic_vector(REG_V0Y & REG_V0X);
            when 01 => SS_readData <= std_logic_vector(resize(REG_V0Z, 32));
            when 02 => SS_readData <= std_logic_vector(REG_V1Y & REG_V1X);
            when 03 => SS_readData <= std_logic_vector(resize(REG_V1Z, 32));
            when 04 => SS_readData <= std_logic_vector(REG_V2Y & REG_V2X);
            when 05 => SS_readData <= std_logic_vector(resize(REG_V2Z, 32));
            when 06 => SS_readData <= std_logic_vector(REG_RGBC);
            when 07 => SS_readData <= std_logic_vector(x"0000" & REG_OTZ);
            when 08 => SS_readData <= std_logic_vector(resize(REG_IR0, 32));
            when 09 => SS_readData <= std_logic_vector(resize(REG_IR1, 32));
            when 10 => SS_readData <= std_logic_vector(resize(REG_IR2, 32));
            when 11 => SS_readData <= std_logic_vector(resize(REG_IR3, 32));
            when 12 => SS_readData <= std_logic_vector(REG_SY0 & REG_SX0);
            when 13 => SS_readData <= std_logic_vector(REG_SY1 & REG_SX1);
            when 14 => SS_readData <= std_logic_vector(REG_SY2 & REG_SX2);
            when 15 => SS_readData <= x"00000000";
            when 16 => SS_readData <= std_logic_vector(x"0000" & REG_SZ0);
            when 17 => SS_readData <= std_logic_vector(x"0000" & REG_SZ1);
            when 18 => SS_readData <= std_logic_vector(x"0000" & REG_SZ2);
            when 19 => SS_readData <= std_logic_vector(x"0000" & REG_SZ3);
            when 20 => SS_readData <= std_logic_vector(REG_RGB0);
            when 21 => SS_readData <= std_logic_vector(REG_RGB1);
            when 22 => SS_readData <= std_logic_vector(REG_RGB2);
            when 23 => SS_readData <= std_logic_vector(REG_RES1);
            when 24 => SS_readData <= std_logic_vector(REG_MAC0);
            when 25 => SS_readData <= std_logic_vector(REG_MAC1);
            when 26 => SS_readData <= std_logic_vector(REG_MAC2);
            when 27 => SS_readData <= std_logic_vector(REG_MAC3);
            when 28 => SS_readData <= std_logic_vector(x"0000" & '0' & REG_IRGB);
            when 29 => SS_readData <= std_logic_vector(x"0000" & '0' & REG_ORGB);
            when 30 => SS_readData <= std_logic_vector(REG_LZCS);
            when 31 => SS_readData <= std_logic_vector(REG_LZCR);
            when 32 => SS_readData <= std_logic_vector(REG_RT12 & REG_RT11);
            when 33 => SS_readData <= std_logic_vector(REG_RT21 & REG_RT13);
            when 34 => SS_readData <= std_logic_vector(REG_RT23 & REG_RT22);
            when 35 => SS_readData <= std_logic_vector(REG_RT32 & REG_RT31);
            when 36 => SS_readData <= std_logic_vector(resize(REG_RT33, 32));
            when 37 => SS_readData <= std_logic_vector(REG_TR0);
            when 38 => SS_readData <= std_logic_vector(REG_TR1);
            when 39 => SS_readData <= std_logic_vector(REG_TR2);
            when 40 => SS_readData <= std_logic_vector(REG_LL12 & REG_LL11);
            when 41 => SS_readData <= std_logic_vector(REG_LL21 & REG_LL13);
            when 42 => SS_readData <= std_logic_vector(REG_LL23 & REG_LL22);
            when 43 => SS_readData <= std_logic_vector(REG_LL32 & REG_LL31);
            when 44 => SS_readData <= std_logic_vector(resize(REG_LL33, 32));
            when 45 => SS_readData <= std_logic_vector(REG_BK0);
            when 46 => SS_readData <= std_logic_vector(REG_BK1);
            when 47 => SS_readData <= std_logic_vector(REG_BK2);
            when 48 => SS_readData <= std_logic_vector(REG_LC12 & REG_LC11);
            when 49 => SS_readData <= std_logic_vector(REG_LC21 & REG_LC13);
            when 50 => SS_readData <= std_logic_vector(REG_LC23 & REG_LC22);
            when 51 => SS_readData <= std_logic_vector(REG_LC32 & REG_LC31);
            when 52 => SS_readData <= std_logic_vector(resize(REG_LC33, 32));
            when 53 => SS_readData <= std_logic_vector(REG_FC0);
            when 54 => SS_readData <= std_logic_vector(REG_FC1);
            when 55 => SS_readData <= std_logic_vector(REG_FC2);
            when 56 => SS_readData <= std_logic_vector(REG_OFX);
            when 57 => SS_readData <= std_logic_vector(REG_OFY);
            when 58 => SS_readData <= std_logic_vector(resize(REG_H, 32));
            when 59 => SS_readData <= std_logic_vector(resize(REG_DQA, 32));
            when 60 => SS_readData <= std_logic_vector(REG_DQB);
            when 61 => SS_readData <= std_logic_vector(resize(REG_ZSF3, 32));
            when 62 => SS_readData <= std_logic_vector(resize(REG_ZSF4, 32));
            when 63 => SS_readData <= std_logic_vector(REG_FLAG);
            when others => null;
         end case;

      end if;
   end process;

   process (clk1x)
   begin
      if (rising_edge(clk1x)) then

         SS_idle <= '0';
         if (gte_busy = '0' and gte_cmdEna = '0' and gte_readEna = '0' and gte_writeEna_in = '0') then
            SS_idle <= '1';
         end if;

         SSrden <= SS_rden;
         if (SSrden = '1') then
            SS_DataRead <= SS_readData;
         end if;

      end if;
   end process;


end architecture;
