//Copyright (C)2014-2026 GOWIN Semiconductor Corporation.
//All rights reserved.
//File Title: Timing Constraints file
//Tool Version: V1.9.12.02 (64-bit) 
//Created Time: 2026-05-31 21:49:28
create_clock -name sysclk -period 20 -waveform {0 10} [get_ports {CLK}]
create_generated_clock -name ddr_clk -source [get_ports {CLK}] -master_clock sysclk -divide_by 1 -multiply_by 1 [get_pins {u_Gowin_PLL_AE350/u_pll/PLL_inst/CLKOUT0}]
create_generated_clock -name core_clk -source [get_ports {CLK}] -master_clock sysclk -divide_by 1 -multiply_by 16 [get_pins {u_Gowin_PLL_AE350/u_pll/PLL_inst/CLKOUT1}]
create_generated_clock -name ahb_clk -source [get_ports {CLK}] -master_clock sysclk -divide_by 1 -multiply_by 1 [get_pins {u_Gowin_PLL_AE350/u_pll/PLL_inst/CLKOUT2}]
create_generated_clock -name apb_clk -source [get_ports {CLK}] -master_clock sysclk -divide_by 1 -multiply_by 1 [get_pins {u_Gowin_PLL_AE350/u_pll/PLL_inst/CLKOUT3}]
create_generated_clock -name rtc_clk -source [get_ports {CLK}] -master_clock sysclk -divide_by 5 -multiply_by 1 [get_pins {u_Gowin_PLL_AE350/u_pll/PLL_inst/CLKOUT4}]
create_generated_clock -name ddr_init_clk -source [get_ports {CLK}] -master_clock sysclk -divide_by 1 -multiply_by 1 [get_pins {u_Gowin_PLL_DDR3/u_pll/PLL_inst/CLKOUT0}]
create_generated_clock -name ddr_mem_clk -source [get_ports {CLK}] -master_clock sysclk -divide_by 1 -multiply_by 7 [get_pins {u_Gowin_PLL_DDR3/u_pll/PLL_inst/CLKOUT2}]
create_generated_clock -name psx_clk1x -source [get_ports {CLK}] -master_clock sysclk -divide_by 96 -multiply_by 65 [get_pins {u_Gowin_PLL_PSX/u_pll/PLL_inst/CLKOUT0}]
create_generated_clock -name psx_clk2x -source [get_pins {u_Gowin_PLL_PSX/u_pll/PLL_inst/CLKOUT0}] -master_clock psx_clk1x -divide_by 1 -multiply_by 2 [get_pins {u_Gowin_PLL_PSX/u_pll/PLL_inst/CLKOUT1}]
create_generated_clock -name psx_clk3x -source [get_pins {u_Gowin_PLL_PSX/u_pll/PLL_inst/CLKOUT0}] -master_clock psx_clk1x -divide_by 1 -multiply_by 3 [get_pins {u_Gowin_PLL_PSX/u_pll/PLL_inst/CLKOUT2}]
create_generated_clock -name ddr_intf_clk -source [get_pins {u_Gowin_PLL_DDR3/u_pll/PLL_inst/CLKOUT2}] -master_clock ddr_mem_clk -divide_by 4 -multiply_by 1 [get_pins {u_ddr3/gw3_top/u_ddr_phy_top/fclkdiv/CLKOUT}]
create_generated_clock -name psx_clkvid -source [get_ports {CLK}] -master_clock sysclk -divide_by 40 -multiply_by 43 [get_pins {u_pll_clkvid/u_pll/PLL_inst/CLKOUT0}]
create_generated_clock -name clkhdmi -source [get_ports {CLK}] -master_clock sysclk -divide_by 200 -multiply_by 297 [get_pins {u_pll_hdmi/u_pll/PLL_inst/CLKOUT0}]
create_generated_clock -name clkhdmix5 -source [get_ports {CLK}] -master_clock sysclk -divide_by 40 -multiply_by 297 [get_pins {u_pll_hdmi/u_pll/PLL_inst/CLKOUT1}]
set_clock_groups -asynchronous -group [get_clocks {sysclk}] -group [get_clocks {ddr_clk ahb_clk apb_clk}] -group [get_clocks {core_clk}] -group [get_clocks {rtc_clk}] -group [get_clocks {ddr_init_clk}] -group [get_clocks {ddr_mem_clk}] -group [get_clocks {ddr_intf_clk}] -group [get_clocks {psx_clk1x}] -group [get_clocks {psx_clk2x}] -group [get_clocks {psx_clk3x}] -group [get_clocks {psx_clkvid}] -group [get_clocks {clkhdmi}] -group [get_clocks {clkhdmix5}]
