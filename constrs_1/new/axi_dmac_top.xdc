###############################################################################
# ZedBoard - axi_dmac_top
###############################################################################
#
# GUARD: Cac rang buoc duoi day la BOARD-LEVEL (clock, PACKAGE_PIN, I/O delay)
# va chi dung khi axi_dmac_top la TOP cua mot lan synth standalone/OOC.
# Khi IP nay nam trong Block Design, clock den tu PS7 (clk_fpga_0) da duoc lan
# truyen len port 'clk'. Neu van create_clock o day se sinh primary clock
# 'sys_clk' de len clk_fpga_0 (2 clock cung 1 net) -> methodology
# TIMING-4/6/7/27 (Critical) + XDCC-1/-7, "could fail in hardware".
# => Chi ap dung khi: co port 'clk' VA chua co clock nao tren no (= standalone).
#    Bo qua neu: khong co port 'clk' (scope o top BD wrapper) HOAC da co clock
#    tren 'clk' (scope trong IP, clk_fpga_0 da lan truyen len).
if {[llength [get_ports -quiet clk]] == 0 ||
    [llength [get_clocks -quiet -of_objects [get_ports -quiet clk]]] != 0} {
    puts "INFO: axi_dmac_top.xdc: khong phai context standalone -> bo qua rang buoc board-level."
    return
}

##############################
# Clock 100 MHz
##############################
set_property PACKAGE_PIN Y9 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]

create_clock -period 10.000 -name sys_clk -waveform {0.000 5.000} [get_ports clk]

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


set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports {m_axi_mm2s_rdata[*]}]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports {m_axi_mm2s_rdata[*]}]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports {m_axi_mm2s_rresp[*]}]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports {m_axi_mm2s_rresp[*]}]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports {m_axi_s2mm_bresp[*]}]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports {m_axi_s2mm_bresp[*]}]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports {s_axil_araddr[*]}]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports {s_axil_araddr[*]}]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports {s_axil_awaddr[*]}]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports {s_axil_awaddr[*]}]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports {s_axil_wdata[*]}]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports {s_axil_wdata[*]}]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports {s_axil_wstrb[*]}]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports {s_axil_wstrb[*]}]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports {s_axis_s2mm_tdata[*]}]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports {s_axis_s2mm_tdata[*]}]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports m_axi_mm2s_arready]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports m_axi_mm2s_arready]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports m_axi_mm2s_rlast]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports m_axi_mm2s_rlast]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports m_axi_mm2s_rvalid]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports m_axi_mm2s_rvalid]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports m_axi_s2mm_awready]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports m_axi_s2mm_awready]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports m_axi_s2mm_bvalid]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports m_axi_s2mm_bvalid]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports m_axi_s2mm_wready]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports m_axi_s2mm_wready]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports m_axis_mm2s_tready]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports m_axis_mm2s_tready]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports rst_n]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports rst_n]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports s_axil_arvalid]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports s_axil_arvalid]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports s_axil_awvalid]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports s_axil_awvalid]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports s_axil_bready]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports s_axil_bready]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports s_axil_rready]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports s_axil_rready]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports s_axil_wvalid]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports s_axil_wvalid]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports s_axis_s2mm_tlast]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports s_axis_s2mm_tlast]
set_input_delay -clock [get_clocks sys_clk] -min -add_delay 1.100 [get_ports s_axis_s2mm_tvalid]
set_input_delay -clock [get_clocks sys_clk] -max -add_delay 3.400 [get_ports s_axis_s2mm_tvalid]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports {m_axi_mm2s_araddr[*]}]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports {m_axi_mm2s_araddr[*]}]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports {m_axi_mm2s_arlen[*]}]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports {m_axi_mm2s_arlen[*]}]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports {m_axi_mm2s_arsize[*]}]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports {m_axi_mm2s_arsize[*]}]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports {m_axi_s2mm_awaddr[*]}]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports {m_axi_s2mm_awaddr[*]}]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports {m_axi_s2mm_awlen[*]}]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports {m_axi_s2mm_awlen[*]}]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports {m_axi_s2mm_awsize[*]}]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports {m_axi_s2mm_awsize[*]}]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports {m_axi_s2mm_wdata[*]}]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports {m_axi_s2mm_wdata[*]}]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports {m_axi_s2mm_wstrb[*]}]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports {m_axi_s2mm_wstrb[*]}]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports {m_axis_mm2s_tdata[*]}]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports {m_axis_mm2s_tdata[*]}]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports {s_axil_bresp[*]}]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports {s_axil_bresp[*]}]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports {s_axil_rdata[*]}]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports {s_axil_rdata[*]}]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports {s_axil_rresp[*]}]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports {s_axil_rresp[*]}]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports irq]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports irq]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports m_axi_mm2s_arvalid]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports m_axi_mm2s_arvalid]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports m_axi_mm2s_rready]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports m_axi_mm2s_rready]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports m_axi_s2mm_awvalid]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports m_axi_s2mm_awvalid]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports m_axi_s2mm_wlast]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports m_axi_s2mm_wlast]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports m_axi_s2mm_wvalid]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports m_axi_s2mm_wvalid]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports m_axis_mm2s_tlast]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports m_axis_mm2s_tlast]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports m_axis_mm2s_tvalid]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports m_axis_mm2s_tvalid]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports s_axil_arready]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports s_axil_arready]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports s_axil_awready]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports s_axil_awready]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports s_axil_bvalid]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports s_axil_bvalid]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports s_axil_rvalid]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports s_axil_rvalid]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports s_axil_wready]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports s_axil_wready]
set_output_delay -clock [get_clocks sys_clk] -min -add_delay -0.900 [get_ports s_axis_s2mm_tready]
set_output_delay -clock [get_clocks sys_clk] -max -add_delay 2.400 [get_ports s_axis_s2mm_tready]
