library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity frame_buffer_top is
port (
    rstn_i                  : in  std_logic;

    vin_clk_i               : in  std_logic;
    vin_hsync_i             : in  std_logic;
    vin_vsync_i             : in  std_logic;
    vin_de_i                : in  std_logic;
    vin_ce_i                : in  std_logic;
    vin_r_i                 : in  std_logic_vector (7 downto 0);
    vin_g_i                 : in  std_logic_vector (7 downto 0);
    vin_b_i                 : in  std_logic_vector (7 downto 0);

    vin_width_i             : in  std_logic_vector (9 downto 0);
    vin_height_i            : in  std_logic_vector (8 downto 0);


    vout_clk_i              : in  std_logic;
    vout_width_i            : in  std_logic_vector (10 downto 0);
    vout_height_i           : in  std_logic_vector (9 downto 0);

    vout_bg_color_i         : in  std_logic_vector (23 downto 0);
    vout_hsync_o            : out std_logic;
    vout_vsync_o            : out std_logic;
    vout_de_o               : out std_logic;
    vout_r_o                : out std_logic_vector (7 downto 0);
    vout_g_o                : out std_logic_vector (7 downto 0);
    vout_b_o                : out std_logic_vector (7 downto 0);
    vout_h_count_o          : out std_logic_vector (10 downto 0);
    vout_v_count_o          : out std_logic_vector (9 downto 0);


    mem_clk_i               : in  std_logic;
    mem_busy_i              : in  std_logic;
    mem_wr_en_o             : out std_logic;
    mem_rd_en_o             : out std_logic;
    mem_addr_o              : out std_logic_vector (31 downto 0);
    mem_wr_data_o           : out std_logic_vector (127 downto 0);
    mem_rd_data_i           : in  std_logic_vector (127 downto 0);
    mem_rd_data_valid_i     : in  std_logic
    );

    end entity;

    architecture arch of frame_buffer_top is

    component frame_buffer_topsv is
    port (
        rstn_i                  : in  std_logic;

        vin_clk_i               : in  std_logic;
        vin_hsync_i             : in  std_logic;
        vin_vsync_i             : in  std_logic;
        vin_de_i                : in  std_logic;
        vin_ce_i                : in  std_logic;
        vin_r_i                 : in  std_logic_vector (7 downto 0);
        vin_g_i                 : in  std_logic_vector (7 downto 0);
        vin_b_i                 : in  std_logic_vector (7 downto 0);

        vin_width_i             : in  std_logic_vector (9 downto 0);
        vin_height_i            : in  std_logic_vector (8 downto 0);


        vout_clk_i              : in  std_logic;
        vout_width_i            : in  std_logic_vector (10 downto 0);
        vout_height_i           : in  std_logic_vector (9 downto 0);

        vout_bg_color_i         : in  std_logic_vector (23 downto 0);
        vout_hsync_o            : out std_logic;
        vout_vsync_o            : out std_logic;
        vout_de_o               : out std_logic;
        vout_r_o                : out std_logic_vector (7 downto 0);
        vout_g_o                : out std_logic_vector (7 downto 0);
        vout_b_o                : out std_logic_vector (7 downto 0);
        vout_h_count_o          : out std_logic_vector (10 downto 0);
        vout_v_count_o          : out std_logic_vector (9 downto 0);


        mem_clk_i               : in  std_logic;
        mem_busy_i              : in  std_logic;
        mem_wr_en_o             : out std_logic;
        mem_rd_en_o             : out std_logic;
        mem_addr_o              : out std_logic_vector (31 downto 0);
        mem_wr_data_o           : out std_logic_vector (127 downto 0);
        mem_rd_data_i           : in  std_logic_vector (127 downto 0);
        mem_rd_data_valid_i     : in  std_logic
    );
    end component;

begin

    fb: component frame_buffer_topsv
    port map (
        rstn_i          => rstn_i,
        vin_clk_i           => vin_clk_i,
        vin_hsync_i             => vin_hsync_i,
        vin_vsync_i             => vin_vsync_i,
        vin_de_i            => vin_de_i,
        vin_ce_i            => vin_ce_i,
        vin_r_i             => vin_r_i,
        vin_g_i             => vin_g_i,
        vin_b_i             => vin_b_i,
        vin_width_i             => vin_width_i,
        vin_height_i            => vin_height_i,
        vout_clk_i          => vout_clk_i,
        vout_width_i            => vout_width_i,
        vout_height_i           => vout_height_i,
        vout_bg_color_i             => vout_bg_color_i,
        vout_hsync_o            => vout_hsync_o,
        vout_vsync_o            => vout_vsync_o,
        vout_de_o           => vout_de_o,
        vout_r_o            => vout_r_o,
        vout_g_o            => vout_g_o,
        vout_b_o            => vout_b_o,
        vout_h_count_o          => vout_h_count_o,
        vout_v_count_o          => vout_v_count_o,
        mem_clk_i           => mem_clk_i,
        mem_busy_i          => mem_busy_i,
        mem_wr_en_o             => mem_wr_en_o,
        mem_rd_en_o             => mem_rd_en_o,
        mem_addr_o          => mem_addr_o,
        mem_wr_data_o           => mem_wr_data_o,
        mem_rd_data_i           => mem_rd_data_i,
        mem_rd_data_valid_i             => mem_rd_data_valid_i
    );

end architecture;
