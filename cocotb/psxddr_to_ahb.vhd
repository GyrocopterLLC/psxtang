library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all; 

entity psxddr_to_ahb is
    port
    (
        RESETN                  : in  std_logic;

        DDRAM_CLK               : in  std_logic;
        DDRAM_BUSY              : out std_logic;
        DDRAM_BURSTCNT          : in  std_logic_vector(7 downto 0) := (others => '0'); 
        DDRAM_ADDR              : in  std_logic_vector(28 downto 0) := (others => '0');                       
        DDRAM_DIN               : in  std_logic_vector(63 downto 0) := (others => '0');
        DDRAM_BE                : in  std_logic_vector(7 downto 0) := (others => '0'); 
        DDRAM_WE                : in  std_logic := '0';
        DDRAM_RD                : in  std_logic := '0';
        DDRAM_DOUT              : out std_logic_vector(63 downto 0);
        DDRAM_DOUT_READY        : out std_logic;

        HCLK                    : out std_logic;
        HADDR                   : out std_logic_vector(31 downto 0);
        HTRANS                  : out std_logic_vector(1 downto 0);
        HWRITE                  : out std_logic;
        HSIZE                   : out std_logic_vector(2 downto 0);
        HBURST                  : out std_logic_vector(2 downto 0);
        HWSTRB                  : out std_logic_vector(7 downto 0);
        HWDATA                  : out std_logic_vector(63 downto 0);
        HRDATA                  : in  std_logic_vector(63 downto 0);
        HREADY                  : in  std_logic;
        HRESP                   : in  std_logic_vector(1 downto 0)
    );
end entity;

architecture arch of psxddr_to_ahb is

    signal haddr_out            : std_logic_vector(28 downto 0) := (others => '0');
    signal hwrite_out           : std_logic := '0';
    signal htrans_out           : std_logic := '0';
    signal hwdata_r             : std_logic_vector(63 downto 0) := (others => '0');
    signal hwdata_out           : std_logic_vector(63 downto 0) := (others => '0');
    signal hwstrb_r             : std_logic_vector(7 downto 0) := (others => '0');
    signal hwstrb_out           : std_logic_vector(7 downto 0) := (others => '0');
    signal burstcnt_r           : std_logic_vector(7 downto 0) := (others => '0');

    type tDDRtoAHBState is
    (
        DTA_IDLE,
        DTA_WRITE_ADDR,
        DTA_WRITE_DATA,
        DTA_READ_ADDR,
        DTA_READ_DATA
    );

    signal c_s                  : tDDRtoAHBState := DTA_IDLE;
begin

    HCLK <= DDRAM_CLK;
    HADDR <= "000" & haddr_out; -- upper bits are ignored since they can't be addressed anyway
    HSIZE <= "011"; -- fixed to 64 bit
    HBURST <= "000"; -- burst is not supported
    HWRITE <= hwrite_out;
    HTRANS <= htrans_out & '0';
    HWDATA <= hwdata_out;
    HWSTRB <= hwstrb_out;

    DDRAM_BUSY <= '1' when ((c_s = DTA_WRITE_ADDR) or (c_s = DTA_WRITE_DATA)) else '0';
    DDRAM_DOUT <= HRDATA; -- direct path for reads, not registered. 
    DDRAM_DOUT_READY <= '1' when ((c_s = DTA_READ_DATA) and (HREADY = '1')) else '0';

    process(DDRAM_CLK, RESETN)
    begin
        if (RESETN = '0') then
            c_s <= DTA_IDLE;
            htrans_out <= '0';
            hwrite_out <= '0';
        elsif rising_edge(DDRAM_CLK) then
            case(c_s) is
                when DTA_IDLE => 
                    if (DDRAM_WE = '1') then
                        c_s <= DTA_WRITE_ADDR;
                        haddr_out <= DDRAM_ADDR;
                        hwrite_out <= '1';
                        htrans_out <= '1';
                        hwdata_r <= DDRAM_DIN;
                        hwstrb_r <= DDRAM_BE;
                    elsif (DDRAM_RD = '1') then
                        c_s <= DTA_READ_ADDR;
                        haddr_out <= DDRAM_ADDR;
                        hwrite_out <= '0';
                        htrans_out <= '1';
                        burstcnt_r <= DDRAM_BURSTCNT;
                    end if;

                when DTA_WRITE_ADDR => 
                    if (HREADY = '1') then
                        c_s <= DTA_WRITE_DATA;
                        hwrite_out <= '0';
                        htrans_out <= '0';
                        hwdata_out <= hwdata_r;
                        hwstrb_out <= hwstrb_r;
                    end if;

                when DTA_WRITE_DATA => 
                    if (HREADY = '1') then
                        c_s <= DTA_IDLE;
                    end if;

                when DTA_READ_ADDR => 
                    if (HREADY = '1') then
                        c_s <= DTA_READ_DATA;
                        if (unsigned(burstcnt_r) = 1) then
                -- only need to stop transaction if this is the last of the burst
                -- or if it was just a single non-burst read
                            htrans_out <= '0';
                        else
                            haddr_out <= std_logic_vector(unsigned(haddr_out) + 8);
                        end if;
                    end if;

                when DTA_READ_DATA => 
                    if (HREADY = '1') then
                        burstcnt_r <= std_logic_vector(unsigned(burstcnt_r) - 1);
                        if (unsigned(burstcnt_r) = 1) then
                            -- received final data
                            c_s <= DTA_IDLE;
                        elsif (unsigned(burstcnt_r) = 2) then
                            -- final read request, trans should go to zero now
                            c_s <= DTA_READ_DATA;
                            htrans_out <= '0';
                        else
                            -- more reads to follow
                            c_s <= DTA_READ_DATA;
                            haddr_out <= std_logic_vector(unsigned(haddr_out) + 8);
                        end if;
                    end if;
                when others =>
                    c_s <= DTA_IDLE;
                    hwrite_out <= '0';
                    htrans_out <= '0';
            end case;

        end if;
    end process;
end architecture;
