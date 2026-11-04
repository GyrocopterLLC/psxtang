//Copyright (C)2014-2026 GOWIN Semiconductor Corporation.
//All rights reserved.
//File Title: Timing Constraints file
//Tool Version: V1.9.12.03 (64-bit) 
//Created Time: 2026-09-16 10:41:14
create_clock -name sysclk -period 20 -waveform {0 10} [get_ports {CLK}]
create_generated_clock -name ahb_clk -source [get_ports {CLK}] -master_clock sysclk -divide_by 1 -multiply_by 1 [get_pins {u_Gowin_PLL_AE350/u_pll/PLL_inst/CLKOUT0}]
create_generated_clock -name core_clk -source [get_ports {CLK}] -master_clock sysclk -divide_by 1 -multiply_by 4 [get_pins {u_Gowin_PLL_AE350/u_pll/PLL_inst/CLKOUT1}]
//create_generated_clock -name ahb_clk -source [get_ports {CLK}] -master_clock sysclk -divide_by 1 -multiply_by 1 [get_pins {u_Gowin_PLL_AE350/u_pll/PLL_inst/CLKOUT2}]
//create_generated_clock -name apb_clk -source [get_ports {CLK}] -master_clock sysclk -divide_by 1 -multiply_by 1 [get_pins {u_Gowin_PLL_AE350/u_pll/PLL_inst/CLKOUT3}]
create_generated_clock -name rtc_clk -source [get_ports {CLK}] -master_clock sysclk -divide_by 5 -multiply_by 1 [get_pins {u_Gowin_PLL_AE350/u_pll/PLL_inst/CLKOUT4}]
create_generated_clock -name ddr_init_clk -source [get_ports {CLK}] -master_clock sysclk -divide_by 1 -multiply_by 1 [get_pins {u_Gowin_PLL_DDR3/u_pll/PLL_inst/CLKOUT0}]
create_generated_clock -name ddr_mem_clk -source [get_ports {CLK}] -master_clock sysclk -divide_by 1 -multiply_by 7 [get_pins {u_Gowin_PLL_DDR3/u_pll/PLL_inst/CLKOUT2}]
create_generated_clock -name psx_clk1x -source [get_ports {CLK}] -master_clock sysclk -divide_by 96 -multiply_by 65 [get_pins {u_Gowin_PLL_PSX/u_pll/PLL_inst/CLKOUT0}]
// All PSX PLL outputs are sourced from the CLK port, same as psx_clk1x. Using CLKOUT0 as the -source
// drops the CLK pad -> PLL CLKIN latency (~1.8ns) from clk2x/clk3x only, which shows up as fake
// skew: phantom hold violations into clk1x and optimistic setup on clk3x/clk2x -> clk1x paths.
//create_generated_clock -name psx_clk2x -source [get_pins {u_Gowin_PLL_PSX/u_pll/PLL_inst/CLKOUT0}] -master_clock psx_clk1x -divide_by 1 -multiply_by 2 [get_pins {u_Gowin_PLL_PSX/u_pll/PLL_inst/CLKOUT1}]
//create_generated_clock -name psx_clk3x -source [get_pins {u_Gowin_PLL_PSX/u_pll/PLL_inst/CLKOUT0}] -master_clock psx_clk1x -divide_by 1 -multiply_by 3 [get_pins {u_Gowin_PLL_PSX/u_pll/PLL_inst/CLKOUT2}]
//create_generated_clock -name psx_clk3x_p -source [get_pins {u_Gowin_PLL_PSX/u_pll/PLL_inst/CLKOUT0}] -master_clock psx_clk1x -divide_by 1 -multiply_by 3 -phase 270 [get_pins {u_Gowin_PLL_PSX/u_pll/PLL_inst/CLKOUT3}]
create_generated_clock -name psx_clk2x -source [get_ports {CLK}] -master_clock sysclk -divide_by 48 -multiply_by 65 [get_pins {u_Gowin_PLL_PSX/u_pll/PLL_inst/CLKOUT1}]
create_generated_clock -name psx_clk3x -source [get_ports {CLK}] -master_clock sysclk -divide_by 32 -multiply_by 65 [get_pins {u_Gowin_PLL_PSX/u_pll/PLL_inst/CLKOUT2}]
create_generated_clock -name psx_clk3x_p -source [get_ports {CLK}] -master_clock sysclk -divide_by 32 -multiply_by 65 -phase 90 [get_pins {u_Gowin_PLL_PSX/u_pll/PLL_inst/CLKOUT3}]
// SDRAM clock as seen at the SDRAM_CLK pin: psx_clk3x forwarded through ODDR u_sdram/u_SDRAM_CLK.
// Sourced from the CLK port so its latency includes the full CLK -> PLL -> ODDR -> OBUF path
create_generated_clock -name sdram_clk -source [get_ports {CLK}] -master_clock sysclk -divide_by 32 -multiply_by 65 [get_ports {SDRAM_CLK}]
// Gowin gives a generated clock on a port zero latency (and drops the SDRAM_CLK OBUF arc from the
// SDF), so set the real CLK pad -> PLL -> ODDR -> SDRAM_CLK pad latency by hand. Measured from the
// SDF with sdram_io_timing.py: 9.92ns slow corner, 5.85ns fast corner. Gowin applies one value to
// both corners, so this is the slow corner value (setup is checked at the slow corner) and the
// 4.07ns difference is folded into the -min I/O delays below (hold is checked at the fast corner).
// Re-measure if the PLL, the ODDR or the CLK input placement changes.
set_clock_latency -source 9.92 [get_clocks {sdram_clk}]
create_generated_clock -name ddr_intf_clk -source [get_pins {u_Gowin_PLL_DDR3/u_pll/PLL_inst/CLKOUT2}] -master_clock ddr_mem_clk -divide_by 4 -multiply_by 1 [get_pins {u_ddr3/gw3_top/u_ddr_phy_top/fclkdiv/CLKOUT}]
create_generated_clock -name psx_clkvid -source [get_ports {CLK}] -master_clock sysclk -divide_by 40 -multiply_by 43 [get_pins {u_pll_clkvid/u_pll/PLL_inst/CLKOUT0}]
create_generated_clock -name clkhdmi -source [get_ports {CLK}] -master_clock sysclk -divide_by 200 -multiply_by 297 [get_pins {u_pll_hdmi/u_pll/PLL_inst/CLKOUT0}]
create_generated_clock -name clkhdmix5 -source [get_ports {CLK}] -master_clock sysclk -divide_by 40 -multiply_by 297 [get_pins {u_pll_hdmi/u_pll/PLL_inst/CLKOUT1}]
// USB host PHY clock: 50 MHz * 24 / 25 = 48 MHz
create_generated_clock -name usb_clk -source [get_ports {CLK}] -master_clock sysclk -divide_by 25 -multiply_by 24 [get_pins {u_pll_usb/u_pll/PLL_inst/CLKOUT0}]
set_clock_uncertainty 0.3 -setup -to [get_clocks {psx_clk1x psx_clk2x psx_clk3x}]

// For GAO builds only
// create_clock -name gao_tck -period 50 -waveform {0 25} [get_ports {tck_pad_i}]

// Remove final clock group if not performing a GAO build


// Remove ddr_clk and apb_clk, they are same as ahb_clk now
//set_clock_groups -asynchronous -group [get_clocks {sysclk}] -group [get_clocks {ddr_clk ahb_clk apb_clk}] -group [get_clocks {core_clk}] -group [get_clocks {rtc_clk}] -group [get_clocks {ddr_init_clk}] -group [get_clocks {ddr_mem_clk}] -group [get_clocks {ddr_intf_clk}] -group [get_clocks {psx_clk1x psx_clk2x psx_clk3x}] -group [get_clocks {psx_clkvid}] -group [get_clocks {clkhdmi}] -group [get_clocks {clkhdmix5}] -group [get_clocks {gao_tck}]
set_clock_groups -asynchronous -group [get_clocks {sysclk}] -group [get_clocks {ahb_clk}] -group [get_clocks {core_clk}] -group [get_clocks {rtc_clk}] -group [get_clocks {ddr_init_clk}] -group [get_clocks {ddr_mem_clk}] -group [get_clocks {ddr_intf_clk}] -group [get_clocks {psx_clk1x psx_clk2x psx_clk3x sdram_clk}] -group [get_clocks {psx_clkvid}] -group [get_clocks {clkhdmi}] -group [get_clocks {clkhdmix5}] -group [get_clocks {usb_clk}] // -group [get_clocks {gao_tck}]

//set_clock_groups -asynchronous -group [get_clocks {sysclk}] -group [get_clocks {ddr_clk ahb_clk apb_clk}] -group [get_clocks {core_clk}] -group [get_clocks {rtc_clk}] -group [get_clocks {ddr_init_clk}] -group [get_clocks {ddr_mem_clk}] -group [get_clocks {ddr_intf_clk}] -group [get_clocks {psx_clk1x}] -group [get_clocks {psx_clk2x}] -group [get_clocks {psx_clk3x}] -group [get_clocks {psx_clkvid}] -group [get_clocks {clkhdmi}] -group [get_clocks {clkhdmix5}]
//set_output_delay -clock psx_clk3x 2 -rise [get_ports {SDRAM_DQ[15] SDRAM_DQ[14] SDRAM_DQ[13] SDRAM_DQ[12] SDRAM_DQ[11] SDRAM_DQ[10] SDRAM_DQ[9] SDRAM_DQ[8] SDRAM_DQ[7] SDRAM_DQ[6] SDRAM_DQ[5] SDRAM_DQ[4] SDRAM_DQ[3] SDRAM_DQ[2] SDRAM_DQ[1] SDRAM_DQ[0]}]
set_multicycle_path -from [get_clocks {psx_clk1x}] -to [get_clocks {psx_clk2x}]  -setup -end 2
set_multicycle_path -from [get_clocks {psx_clk1x}] -to [get_clocks {psx_clk2x}]  -hold -end 1
set_multicycle_path -from [get_clocks {psx_clk1x}] -to [get_clocks {psx_clk3x}]  -setup -end 3
set_multicycle_path -from [get_clocks {psx_clk1x}] -to [get_clocks {psx_clk3x}]  -hold -end 2
//set_multicycle_path -from [get_clocks {psx_clk2x}] -to [get_clocks {psx_clk1x}]  -setup -start 2
//set_multicycle_path -from [get_clocks {psx_clk2x}] -to [get_clocks {psx_clk1x}]  -hold -end 1
//set_multicycle_path -from [get_clocks {psx_clk3x}] -to [get_clocks {psx_clk1x}]  -setup -start 3
//set_multicycle_path -from [get_clocks {psx_clk3x}] -to [get_clocks {psx_clk1x}]  -hold -end 2

//report_timing -setup -from_clock [get_clocks {psx_clk2x}] -to_clock [get_clocks {psx_clk1x}] -max_paths 25
//report_timing -hold -from_clock [get_clocks {psx_clk2x}] -to_clock [get_clocks {psx_clk1x}] -max_paths 25

// Remove ddr_clk and apb_clk, they are same as ahb_clk now
//set_max_delay -from [get_clocks {ahb_clk apb_clk}] -to [get_clocks {psx_clk1x psx_clk2x psx_clk3x}] 20
//set_max_delay -from [get_clocks {psx_clk1x psx_clk2x psx_clk3x}] -to [get_clocks {ahb_clk apb_clk}] 20
set_max_delay -from [get_clocks {ahb_clk}] -to [get_clocks {psx_clk1x psx_clk2x psx_clk3x}] 20
set_max_delay -from [get_clocks {psx_clk1x psx_clk2x psx_clk3x}] -to [get_clocks {ahb_clk}] 20

// Remove ddr_clk and apb_clk, they are same as ahb_clk now
//set_max_delay -from [get_clocks {ahb_clk apb_clk}] -to [get_clocks {ddr_intf_clk}] 15
//set_max_delay -from [get_clocks {ddr_intf_clk}] -to [get_clocks {ahb_clk apb_clk}] 15
set_max_delay -from [get_clocks {ahb_clk}] -to [get_clocks {ddr_intf_clk}] 15
set_max_delay -from [get_clocks {ddr_intf_clk}] -to [get_clocks {ahb_clk}] 15

set_max_delay -from [get_clocks {psx_clk1x psx_clk2x psx_clk3x}] -to [get_clocks {ddr_intf_clk}] 15
set_max_delay -from [get_clocks {ddr_intf_clk}] -to [get_clocks {psx_clk1x psx_clk2x psx_clk3x}] 15

set_max_delay -from [get_clocks {psx_clkvid}] -to [get_clocks {ddr_intf_clk clkhdmi}] 18.6
set_max_delay -from [get_clocks {clkhdmi}] -to [get_clocks {ddr_intf_clk psx_clkvid}] 18.6
set_max_delay -from [get_clocks {ddr_intf_clk}] -to [get_clocks {clkhdmi psx_clkvid}] 18.6

// ---------------- SDRAM I/O (Winbond W9825G6KH-6, CL3, psx_clk3x = 101.5625MHz) ----------------
// Datasheet: tAC (CL3) 5.0ns max, tOH 3.0ns min, input setup tIS 1.5ns, input hold tIH 0.8ns
// (cmd/addr/DQM/DQ all share tIS/tIH). Board traces assumed matched; ~0.5ns allowed for the
// SDRAM_CLK out + DQ back round trip on reads.
//
// Writes / commands: launched on psx_clk3x, delayed by the ODELAY, latched by the SDRAM on the
// next sdram_clk edge. Default single cycle setup / same edge hold is the intended relationship.
//   max = tIS, min = -tIH + 4.07 (fast corner latency correction, see set_clock_latency)
set_output_delay -clock sdram_clk -max 1.5 [get_ports {SDRAM_A[0] SDRAM_A[1] SDRAM_A[2] SDRAM_A[3] SDRAM_A[4] SDRAM_A[5] SDRAM_A[6] SDRAM_A[7] SDRAM_A[8] SDRAM_A[9] SDRAM_A[10] SDRAM_A[11] SDRAM_A[12] SDRAM_BA[0] SDRAM_BA[1] SDRAM_nCS SDRAM_nWE SDRAM_nRAS SDRAM_nCAS SDRAM_DQML SDRAM_DQMH}]
set_output_delay -clock sdram_clk -min 3.27 [get_ports {SDRAM_A[0] SDRAM_A[1] SDRAM_A[2] SDRAM_A[3] SDRAM_A[4] SDRAM_A[5] SDRAM_A[6] SDRAM_A[7] SDRAM_A[8] SDRAM_A[9] SDRAM_A[10] SDRAM_A[11] SDRAM_A[12] SDRAM_BA[0] SDRAM_BA[1] SDRAM_nCS SDRAM_nWE SDRAM_nRAS SDRAM_nCAS SDRAM_DQML SDRAM_DQMH}]
set_output_delay -clock sdram_clk -max 1.5 [get_ports {SDRAM_DQ[0] SDRAM_DQ[1] SDRAM_DQ[2] SDRAM_DQ[3] SDRAM_DQ[4] SDRAM_DQ[5] SDRAM_DQ[6] SDRAM_DQ[7] SDRAM_DQ[8] SDRAM_DQ[9] SDRAM_DQ[10] SDRAM_DQ[11] SDRAM_DQ[12] SDRAM_DQ[13] SDRAM_DQ[14] SDRAM_DQ[15]}]
set_output_delay -clock sdram_clk -min 3.27 [get_ports {SDRAM_DQ[0] SDRAM_DQ[1] SDRAM_DQ[2] SDRAM_DQ[3] SDRAM_DQ[4] SDRAM_DQ[5] SDRAM_DQ[6] SDRAM_DQ[7] SDRAM_DQ[8] SDRAM_DQ[9] SDRAM_DQ[10] SDRAM_DQ[11] SDRAM_DQ[12] SDRAM_DQ[13] SDRAM_DQ[14] SDRAM_DQ[15]}]
//
// Reads: the SDRAM drives a word tAC after an sdram_clk edge and holds it until tOH after the next.
//   max = tAC + round trip, min = tOH - 4.07 (fast corner latency correction, see set_clock_latency)
set_input_delay -clock sdram_clk -max 5.5 [get_ports {SDRAM_DQ[0] SDRAM_DQ[1] SDRAM_DQ[2] SDRAM_DQ[3] SDRAM_DQ[4] SDRAM_DQ[5] SDRAM_DQ[6] SDRAM_DQ[7] SDRAM_DQ[8] SDRAM_DQ[9] SDRAM_DQ[10] SDRAM_DQ[11] SDRAM_DQ[12] SDRAM_DQ[13] SDRAM_DQ[14] SDRAM_DQ[15]}]
set_input_delay -clock sdram_clk -min -1.07 [get_ports {SDRAM_DQ[0] SDRAM_DQ[1] SDRAM_DQ[2] SDRAM_DQ[3] SDRAM_DQ[4] SDRAM_DQ[5] SDRAM_DQ[6] SDRAM_DQ[7] SDRAM_DQ[8] SDRAM_DQ[9] SDRAM_DQ[10] SDRAM_DQ[11] SDRAM_DQ[12] SDRAM_DQ[13] SDRAM_DQ[14] SDRAM_DQ[15]}]
// The data_ready_delay pipeline samples dq_reg 2 psx_clk3x edges after the sdram_clk edge that
// launched the word (data is "one cycle delayed" per the notes in sdram_iodelays.sv).
// Setup only: the default hold for a 2 cycle setup is checked against the next word arriving
// before capture edge, which is exactly the real hazard since the words change every cycle.
// Do NOT add a matching "-hold -end 1" here like the slow-to-fast PSX clock paths.
// -from must name the ports: Gowin matches no paths for -from [get_clocks {sdram_clk}] on input
// delays (the exceptions report shows "No timing paths to report!" for it).
set_multicycle_path -from [get_ports {SDRAM_DQ[0] SDRAM_DQ[1] SDRAM_DQ[2] SDRAM_DQ[3] SDRAM_DQ[4] SDRAM_DQ[5] SDRAM_DQ[6] SDRAM_DQ[7] SDRAM_DQ[8] SDRAM_DQ[9] SDRAM_DQ[10] SDRAM_DQ[11] SDRAM_DQ[12] SDRAM_DQ[13] SDRAM_DQ[14] SDRAM_DQ[15]}] -to [get_clocks {psx_clk3x}] -setup -end 2
//
// DQ output enable is sdram_dq_out_en | sdram_dq_out_en_hold. When sdram_dq_out_en falls the hold copy
// is still high, so its hold check against the SDRAM latch edge cannot happen. When
// sdram_dq_out_en_hold falls, the last write word was latched one edge earlier and the SDRAM
// latches nothing on this edge, so its hold check is also meaningless.
set_false_path -hold -from [get_regs {u_sdram/sdram_dq_out_en_s0 u_sdram/sdram_dq_out_en_hold_s0}] -to [get_ports {SDRAM_DQ[0] SDRAM_DQ[1] SDRAM_DQ[2] SDRAM_DQ[3] SDRAM_DQ[4] SDRAM_DQ[5] SDRAM_DQ[6] SDRAM_DQ[7] SDRAM_DQ[8] SDRAM_DQ[9] SDRAM_DQ[10] SDRAM_DQ[11] SDRAM_DQ[12] SDRAM_DQ[13] SDRAM_DQ[14] SDRAM_DQ[15]}]


// The default top 25 setup paths are all SDRAM I/O, list the internal ones as well
report_timing -setup -to_clock [get_clocks {psx_clk1x}] -max_paths 50
report_timing -setup -to_clock [get_clocks {psx_clk2x}] -max_paths 25
report_timing -setup -to_clock [get_clocks {psx_clk3x}] -max_paths 25
report_timing -setup -to_clock [get_clocks {clkhdmi}] -max_paths 25
report_timing -setup -to_clock [get_clocks {ddr_intf_clk}] -max_paths 50
// AE350 bus clock (APB / AHB peripherals, loader, ahb_to_mem adapter)
report_timing -setup -to_clock [get_clocks {ahb_clk}] -max_paths 50
report_timing -setup -to_clock [get_clocks {sdram_clk}] -max_paths 25
report_timing -hold -to_clock [get_clocks {sdram_clk}] -max_paths 25
report_timing -hold -from_clock [get_clocks {sdram_clk}] -max_paths 25
