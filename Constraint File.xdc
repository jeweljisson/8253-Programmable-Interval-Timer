
## 100 MHz clock
set_property -dict { PACKAGE_PIN Y9 IOSTANDARD LVCMOS33 } [get_ports { CLK_50MHZ }]
create_clock -add -name sys_clk_pin -period 10.000 -waveform {0 5} [get_ports { CLK_50MHZ }]

## Switches SW0-SW3
set_property -dict { PACKAGE_PIN F22 IOSTANDARD LVCMOS33 } [get_ports { SW[0] }]
set_property -dict { PACKAGE_PIN G22 IOSTANDARD LVCMOS33 } [get_ports { SW[1] }]
set_property -dict { PACKAGE_PIN H22 IOSTANDARD LVCMOS33 } [get_ports { SW[2] }]
set_property -dict { PACKAGE_PIN F21 IOSTANDARD LVCMOS33 } [get_ports { SW[3] }]

## Push buttons
## BTN_NORTH - digit entry
set_property -dict { PACKAGE_PIN T18 IOSTANDARD LVCMOS33 } [get_ports { BTN_NORTH }]

## BTN_SOUTH - program/start
set_property -dict { PACKAGE_PIN R16 IOSTANDARD LVCMOS33 } [get_ports { BTN_SOUTH }]

## BTN_WEST - shared GATE input
set_property -dict { PACKAGE_PIN N15 IOSTANDARD LVCMOS33 } [get_ports { BTN_WEST }]

## ROT_CENTER - reset
set_property -dict { PACKAGE_PIN P16 IOSTANDARD LVCMOS33 } [get_ports { ROT_CENTER }]

## LEDs LD0-LD7
set_property -dict { PACKAGE_PIN T22 IOSTANDARD LVCMOS33 } [get_ports { LED[0] }]
set_property -dict { PACKAGE_PIN T21 IOSTANDARD LVCMOS33 } [get_ports { LED[1] }]
set_property -dict { PACKAGE_PIN U22 IOSTANDARD LVCMOS33 } [get_ports { LED[2] }]
set_property -dict { PACKAGE_PIN U21 IOSTANDARD LVCMOS33 } [get_ports { LED[3] }]
set_property -dict { PACKAGE_PIN V22 IOSTANDARD LVCMOS33 } [get_ports { LED[4] }]
set_property -dict { PACKAGE_PIN W22 IOSTANDARD LVCMOS33 } [get_ports { LED[5] }]
set_property -dict { PACKAGE_PIN U19 IOSTANDARD LVCMOS33 } [get_ports { LED[6] }]
set_property -dict { PACKAGE_PIN U14 IOSTANDARD LVCMOS33 } [get_ports { LED[7] }]
