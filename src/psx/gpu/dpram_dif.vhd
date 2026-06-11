library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all; 

entity dpram_dif is
generic (
    data_width_a : integer := 32;
    data_width_b : integer := 32;
    addr_width_a : integer := 14;
    addr_width_b : integer := 14;
    RESET_MODE : string := "async"; -- "async" or "sync"
    READ_MODE_B : string := "bypass" -- "bypass" or "pipeline"
);
port (
    clka    : in  std_logic;
    ada     : in  std_logic_vector(addr_width_a-1 downto 0);
    din     : in  std_logic_vector(data_width_a-1 downto 0);
    cea     : in  std_logic;
    clkb    : in  std_logic;
    adb     : in  std_logic_vector(addr_width_b-1 downto 0);
    ceb     : in  std_logic;
    oce    : in  std_logic;
    reset  : in  std_logic;
    dout    : out std_logic_vector(data_width_b-1 downto 0)
);
end entity;

architecture arch of dpram_dif is
    signal dout_r  : std_logic_vector(data_width_b-1 downto 0) := (others => '0');
    signal dout_rr : std_logic_vector(data_width_b-1 downto 0) := (others => '0');
begin

EQUAL: if (data_width_a = data_width_b) generate
    type mem_array is array (0 to 2**addr_width_a-1) of std_logic_vector(data_width_a-1 downto 0);
    signal mem : mem_array := (others => (others => '0'));
        attribute syn_ramstyle: string;
        attribute syn_ramstyle of mem: signal is "block_ram";
begin
    -- PORT A
    process(clka) begin
        if rising_edge(clka) then
            if (cea = '1') then
                mem(to_integer(unsigned(ada))) <= din;
            end if;
        end if;
    end process;

    -- PORT B
    reset_async: if(RESET_MODE = "async") generate
        process(clkb, reset)
        begin
            if (reset = '1') then 
                dout_rr <= (others => '0');
                dout_r  <= (others => '0');
            elsif (rising_edge(clkb)) then
                if (oce = '1') then dout_rr <= dout_r;  end if;
                if (ceb = '1')  then dout_r  <= mem(to_integer(unsigned(adb))); end if;
            end if;
        end process;
    end generate reset_async;

    reset_sync: if(RESET_MODE = "sync") generate
        process(clkb)
        begin
            if (rising_edge(clkb)) then
                if (reset = '1') then
                    dout_rr <= (others => '0');
                    dout_r  <= (others => '0');
                else
                    if (oce = '1') then dout_rr <= dout_r;  end if;
                    if (ceb = '1')  then dout_r  <= mem(to_integer(unsigned(adb))); end if;
                end if;
            end if;
        end process;
    end generate reset_sync;

    portb_rd_mode_bypass: if (READ_MODE_B = "bypass") generate
        dout <= dout_r;
    end generate portb_rd_mode_bypass;

    portb_rd_mode_pipeline: if (READ_MODE_B = "pipeline") generate
        dout <= dout_rr;
    end generate portb_rd_mode_pipeline;

end generate EQUAL;

B_LARGER: if (data_width_a < data_width_b) generate
    constant m : integer := data_width_b / data_width_a;
    constant n : integer := addr_width_a - addr_width_b;

    type mem_array is array (0 to 2**addr_width_a-1) of std_logic_vector(data_width_a-1 downto 0);
    signal mem : mem_array := (others => (others => '0'));
        attribute syn_ramstyle: string;
        attribute syn_ramstyle of mem: signal is "block_ram";
begin
    -- PORT A
    process(clka) begin
        if rising_edge(clka) then
            if (cea = '1') then
                mem(to_integer(unsigned(ada))) <= din;
            end if;
        end if;
    end process;

        -- PORT B
    reset_async: if(RESET_MODE = "async") generate
        process(clkb, reset)
        begin
            if (reset = '1') then 
                dout_rr <= (others => '0');
                dout_r  <= (others => '0');
            elsif (rising_edge(clkb)) then
                if (oce = '1') then dout_rr <= dout_r;  end if;
                if (ceb = '1')  then 
                    for i in 0 to m-1 loop
                        dout_r((i+1)*data_width_a - 1 downto i*data_width_a) <= mem(to_integer(unsigned(adb))*m+i);
                    end loop;
                end if;
            end if;
        end process;
    end generate reset_async;

    reset_sync: if(RESET_MODE = "sync") generate
        process(clkb)
        begin
            if (rising_edge(clkb)) then
                if (reset = '1') then
                    dout_rr <= (others => '0');
                    dout_r  <= (others => '0');
                else
                    if (oce = '1') then dout_rr <= dout_r; end if;
                    if (ceb = '1') then
                        for i in 0 to m-1 loop
                            dout_r((i+1)*data_width_a - 1 downto i*data_width_a) <= mem(to_integer(unsigned(adb))*m+i);
                        end loop;
                    end if;
                end if;
            end if;
        end process;
    end generate reset_sync;

    portb_rd_mode_bypass: if (READ_MODE_B = "bypass") generate
        dout <= dout_r;
    end generate portb_rd_mode_bypass;

    portb_rd_mode_pipeline: if (READ_MODE_B = "pipeline") generate
        dout <= dout_rr;
    end generate portb_rd_mode_pipeline;

end generate B_LARGER;

A_LARGER: if (data_width_b < data_width_a) generate
    constant m : integer := data_width_a / data_width_b;
    constant n : integer := addr_width_b - addr_width_a;
    type mem_array is array (0 to 2**addr_width_b-1) of std_logic_vector(data_width_b-1 downto 0);
    signal mem: mem_array := (others => (others => '0'));
        attribute syn_ramstyle: string;
        attribute syn_ramstyle of mem: signal is "block_ram";
    
begin
    -- PORT A
    -- PORT A
    process(clka) begin
        if (rising_edge(clka)) then
            if (cea = '1') then
                for i in 0 to m-1 loop
                    mem(to_integer( unsigned(ada))*m+i) <= din(((i+1)*data_width_b - 1) downto (i*data_width_b));
                end loop;
            end if;
        end if;
    end process;

    -- PORT B
    reset_async: if(RESET_MODE = "async") generate
        process(clkb, reset)
        begin
            if (reset = '1') then 
                dout_rr <= (others => '0');
                dout_r  <= (others => '0');
            elsif (rising_edge(clkb)) then
                if (oce = '1') then dout_rr <= dout_r;  end if;
                if (ceb = '1')  then dout_r  <= mem(to_integer(unsigned(adb))); end if;
            end if;
        end process;
    end generate reset_async;

    reset_sync: if(RESET_MODE = "sync") generate
        process(clkb)
        begin
            if (rising_edge(clkb)) then
                if (reset = '1') then
                    dout_rr <= (others => '0');
                    dout_r  <= (others => '0');
                else
                    if (oce = '1') then dout_rr <= dout_r;  end if;
                    if (ceb = '1')  then dout_r  <= mem(to_integer(unsigned(adb))); end if;
                end if;
            end if;
        end process;
    end generate reset_sync;

    portb_rd_mode_bypass: if (READ_MODE_B = "bypass") generate
        dout <= dout_r;
    end generate portb_rd_mode_bypass;

    portb_rd_mode_pipeline: if (READ_MODE_B = "pipeline") generate
        dout <= dout_rr;
    end generate portb_rd_mode_pipeline;


end generate A_LARGER;

end architecture;


