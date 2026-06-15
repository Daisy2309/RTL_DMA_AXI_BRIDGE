###############################################################################
# ZedBoard - axi_dmac_top
###############################################################################

##############################
# Clock 100 MHz
##############################
set_property PACKAGE_PIN Y9 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]

create_clock -name sys_clk \
             -period 10.000 \
             -waveform {0.000 5.000} \
             [get_ports clk]

##############################
# Reset (BTN0)
##############################
set_property PACKAGE_PIN T18 [get_ports rst_n]
set_property IOSTANDARD LVCMOS33 [get_ports rst_n]

##############################
# IRQ -> LED0
##############################
set_property PACKAGE_PIN T22 [get_ports irq]
set_property IOSTANDARD LVCMOS33 [get_ports irq]