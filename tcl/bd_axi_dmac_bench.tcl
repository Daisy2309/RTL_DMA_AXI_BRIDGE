# bd_axi_dmac_bench.tcl
#
# Tao Block Design bench do hieu nang axi_dmac_top tren ZedBoard (Zynq-7020).
#
# Topology:
#   PS7 M_AXI_GP0 --> ctrl_ic (AXI Interconnect) --> dma/S_AXIL  (CSR, 0x43C0_0000)
#   dma/M_AXI_MM2S --> sc_mm2s (SmartConnect)     --> PS7 S_AXI_HP0 (doc DDR)
#   dma/M_AXI_S2MM --> sc_s2mm (SmartConnect)     --> PS7 S_AXI_HP1 (ghi DDR)
#   dma/M_AXIS_MM2S ----loopback----> dma/S_AXIS_S2MM
#   dma/irq  --> PS7 IRQ_F2P[0]
#   FCLK_CLK0 100 MHz --> tat ca clock
#   FCLK_RESET0_N --> proc_sys_reset --> rst_n (active-low)
#
# Chay trong Vivado Tcl Console (project phai dang mo):
#   source {D:/LVTN_DMA/DMA_MM_S_BRIGDE/DMA_MM_S_BRIGDE.srcs/tcl/bd_axi_dmac_bench.tcl}
#
# Luu y ve ten bus interface cua dma:
#   Script gia dinh ipx::infer_bus_interfaces dat ten theo quy tac:
#   uppercase(prefix_bo_trailing_underscore):
#     s_axil_*     -> S_AXIL
#     m_axi_mm2s_* -> M_AXI_MM2S
#     m_axi_s2mm_* -> M_AXI_S2MM
#     m_axis_mm2s_ -> M_AXIS_MM2S
#     s_axis_s2mm_ -> S_AXIS_S2MM
#   Neu loi "object not found" tren cac dong connect_bd_intf_net, kiem tra
#   IP Packager (Ports and Interfaces) de biet ten thuc te roi chinh lai.

# ---- Guard: phai co project dang mo ---------------------------------------
if {[catch {current_project} _cp] || $_cp eq ""} {
    error "Chua mo project. Hay mo DMA_MM_S_BRIGDE.xpr trong Vivado truoc khi chay script."
}

set proj_dir [get_property DIRECTORY [current_project]]
set repo_dir [file join $proj_dir "ip_repo"]
set bd_name  "design_1"

# ---- 0. Kiem tra IP da duoc package ---------------------------------------
if {![file exists [file join $repo_dir "axi_dmac_top_1.0" "component.xml"]]} {
    error "Khong tim thay ip_repo/axi_dmac_top_1.0/component.xml.\
           Hay chay tcl/package_axi_dmac_ip.tcl truoc."
}
# Dang ky ip_repo
set cur_paths [get_property ip_repo_paths [current_project]]
if {[lsearch $cur_paths $repo_dir] < 0} {
    set_property ip_repo_paths [concat $cur_paths $repo_dir] [current_project]
    update_ip_catalog -rebuild
    puts "INFO: ip_repo da duoc dang ky vao project."
}

# Tim VLNV cua IP da dong goi
set dmac_vlnv [lindex \
    [get_ipdefs -quiet -filter {NAME == axi_dmac_top && VENDOR == LVTN}] 0]
if {$dmac_vlnv eq ""} {
    error "IP 'axi_dmac_top' (vendor LVTN) chua co trong IP Catalog.\
           Kiem tra ip_repo_paths va chay lai package_axi_dmac_ip.tcl."
}
puts "INFO: Su dung IP: $dmac_vlnv"

# ---- 1. Tao/reset Block Design --------------------------------------------
# Khong co lenh "remove_bd_design" trong Vivado. De tao lai sach:
#   1) dong BD neu dang mo trong memory
#   2) go file .bd khoi fileset
#   3) xoa thu muc BD tren disk de create_bd_design khong bao trung ten
if {[llength [get_bd_designs -quiet $bd_name]] > 0} {
    catch { close_bd_design [get_bd_designs $bd_name] }
}
set old_bd [get_files -quiet "${bd_name}.bd"]
if {[llength $old_bd] > 0} {
    catch { remove_files $old_bd }
    puts "INFO: Block Design '$bd_name' cu da go khoi project."
}
set bd_dir [file join $proj_dir "[file tail $proj_dir].srcs" "sources_1" "bd" $bd_name]
if {[file exists $bd_dir]} { catch { file delete -force $bd_dir } }
# Xoa ca cache output-products trong .gen de IP instance duoc regenerate sach
# (tranh dung lai XDC/HDL cu da cache cua design_1_dma_0).
set gen_dir [file join $proj_dir "[file tail $proj_dir].gen" "sources_1" "bd" $bd_name]
if {[file exists $gen_dir]} { catch { file delete -force $gen_dir } }

create_bd_design $bd_name
current_bd_design $bd_name

# ---- 2. Zynq PS7 ----------------------------------------------------------
create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7 ps7

set_property -dict [list \
    CONFIG.PCW_USE_M_AXI_GP0             {1} \
    CONFIG.PCW_USE_S_AXI_HP0             {1} \
    CONFIG.PCW_USE_S_AXI_HP1             {1} \
    CONFIG.PCW_S_AXI_HP0_DATA_WIDTH      {32} \
    CONFIG.PCW_S_AXI_HP1_DATA_WIDTH      {32} \
    CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ  {100} \
    CONFIG.PCW_USE_FABRIC_INTERRUPT      {1} \
    CONFIG.PCW_IRQ_F2P_INTR              {1} \
] [get_bd_cells ps7]

# Apply ZedBoard preset neu board file da cai dat
catch {
    if {[get_property board_part [current_project]] ne ""} {
        apply_bd_automation \
            -rule xilinx.com:bd_rule:processing_system7 \
            -config {make_external "FIXED_IO, DDR" apply_board_preset "1"} \
            [get_bd_cells ps7]
    }
}
# Tao DDR/FIXED_IO external port thu cong neu automation chua tao
if {[llength [get_bd_intf_ports -quiet DDR]] == 0} {
    make_bd_intf_pins_external [get_bd_intf_pins ps7/DDR]
    make_bd_intf_pins_external [get_bd_intf_pins ps7/FIXED_IO]
}

# ---- 3. Processor System Reset --------------------------------------------
create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 rst_ps7

# ---- 4. Custom DMA IP -----------------------------------------------------
create_bd_cell -type ip -vlnv $dmac_vlnv dma

# ---- 5. SmartConnect (control: GP0 -> CSR 1 master -> 1 slave) ------------
# Dung SmartConnect thay axi_interconnect: trong Vivado 2025.1 axi_interconnect
# (ban cu) khong instantiate duoc o top BD. SmartConnect la IP duoc khuyen nghi.
create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect:1.0 ctrl_ic
set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_MI {1} CONFIG.NUM_CLKS {1}] \
    [get_bd_cells ctrl_ic]

# ---- 6. SmartConnect (data: MM2S -> HP0, S2MM -> HP1) ---------------------
create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect:1.0 sc_mm2s
set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_CLKS {1}] \
    [get_bd_cells sc_mm2s]

create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect:1.0 sc_s2mm
set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_CLKS {1}] \
    [get_bd_cells sc_s2mm]

# ---- 7. Ket noi Clock (FCLK_CLK0 = 100 MHz cho tat ca) -------------------
set fclk [get_bd_pins ps7/FCLK_CLK0]

connect_bd_net $fclk [get_bd_pins rst_ps7/slowest_sync_clk]
connect_bd_net $fclk [get_bd_pins ps7/M_AXI_GP0_ACLK]
connect_bd_net $fclk [get_bd_pins ps7/S_AXI_HP0_ACLK]
connect_bd_net $fclk [get_bd_pins ps7/S_AXI_HP1_ACLK]
connect_bd_net $fclk [get_bd_pins dma/clk]
connect_bd_net $fclk [get_bd_pins ctrl_ic/aclk]
connect_bd_net $fclk [get_bd_pins sc_mm2s/aclk]
connect_bd_net $fclk [get_bd_pins sc_s2mm/aclk]

# ---- 8. Ket noi Reset -----------------------------------------------------
connect_bd_net [get_bd_pins ps7/FCLK_RESET0_N] \
               [get_bd_pins rst_ps7/ext_reset_in]

set p_rstn [get_bd_pins rst_ps7/peripheral_aresetn]

connect_bd_net $p_rstn [get_bd_pins dma/rst_n]
connect_bd_net $p_rstn [get_bd_pins ctrl_ic/aresetn]
connect_bd_net $p_rstn [get_bd_pins sc_mm2s/aresetn]
connect_bd_net $p_rstn [get_bd_pins sc_s2mm/aresetn]

# ---- 9. Ket noi AXI interfaces --------------------------------------------
puts "\nINFO: Bus interface pins hien co cua 'dma':"
foreach p [get_bd_intf_pins -of_objects [get_bd_cells dma]] { puts "  $p" }
puts ""

# Control: GP0 -> ctrl_ic -> dma CSR
connect_bd_intf_net [get_bd_intf_pins ps7/M_AXI_GP0] \
                    [get_bd_intf_pins ctrl_ic/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins ctrl_ic/M00_AXI] \
                    [get_bd_intf_pins dma/S_AXIL]

# Data read: dma MM2S -> sc_mm2s -> PS7 HP0
connect_bd_intf_net [get_bd_intf_pins dma/M_AXI_MM2S] \
                    [get_bd_intf_pins sc_mm2s/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins sc_mm2s/M00_AXI] \
                    [get_bd_intf_pins ps7/S_AXI_HP0]

# Data write: dma S2MM -> sc_s2mm -> PS7 HP1
connect_bd_intf_net [get_bd_intf_pins dma/M_AXI_S2MM] \
                    [get_bd_intf_pins sc_s2mm/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins sc_s2mm/M00_AXI] \
                    [get_bd_intf_pins ps7/S_AXI_HP1]

# AXI-Stream loopback (MM2S -> S2MM): mach khep kin trong PL de do throughput
connect_bd_intf_net [get_bd_intf_pins dma/M_AXIS_MM2S] \
                    [get_bd_intf_pins dma/S_AXIS_S2MM]

# Interrupt qua xlconcat (chuan cho IRQ_F2P; de mo rong them nguon ngat sau nay
# ma khong vo connection khi IRQ_F2P doi do rong)
create_bd_cell -type ip -vlnv xilinx.com:ip:xlconcat irq_concat
set_property -dict [list CONFIG.NUM_PORTS {1}] [get_bd_cells irq_concat]
connect_bd_net [get_bd_pins dma/irq]          [get_bd_pins irq_concat/In0]
connect_bd_net [get_bd_pins irq_concat/dout]  [get_bd_pins ps7/IRQ_F2P]

# ---- 10. Address mapping --------------------------------------------------
# Auto-assign cho DDR (DMA master -> HP0/HP1 thay toan bo DDR la dung).
assign_bd_address
# Co dinh CSR @ 0x43C0_0000 (vung GP0 chuan tren Zynq-7000) de phan mem
# bare-metal khong phai tra cuu lai Address Editor moi lan build.
foreach seg [get_bd_addr_segs -quiet -of_objects [get_bd_addr_spaces /ps7/Data]] {
    if {[string match -nocase "*s_axil*" $seg]} {
        set_property offset 0x43C00000 $seg
        set_property range  4K          $seg
    }
}

# ---- 11. Validate, save ---------------------------------------------------
validate_bd_design
save_bd_design

# ---- 12. Tao wrapper va dat lam Top module --------------------------------
# Vivado 2021.1+ ghi wrapper vao thu muc .gen (KHONG phai .srcs). Neu chi glob
# .srcs se khong thay -> wrapper khong vao fileset -> set top that bai ->
# CRITICAL WARNING [filemgmt 20-742] va Vivado tu doi top. Tim ca 2 noi.
make_wrapper -files [get_files ${bd_name}.bd] -top
if {[llength [get_files -quiet "${bd_name}_wrapper.v"]] == 0} {
    set wf [glob -nocomplain \
        [file join $proj_dir "[file tail $proj_dir].gen"  "sources_1" "bd" $bd_name "hdl" "*_wrapper.v"] \
        [file join $proj_dir "[file tail $proj_dir].srcs" "sources_1" "bd" $bd_name "hdl" "*_wrapper.v"]]
    if {[llength $wf] > 0} { add_files -norecurse [lindex $wf 0] }
}
update_compile_order -fileset sources_1
set_property top ${bd_name}_wrapper [current_fileset]
update_compile_order -fileset sources_1

puts ""
puts "============================================================"
puts "  Block Design '$bd_name' HOAN TAT"
puts "  Top module  : ${bd_name}_wrapper"
puts "  Buoc tiep   : Run Synthesis -> Implementation -> Bitstream"
puts "  CSR address : xem Address Editor (0x43C0_xxxx vung GP0)"
puts "============================================================"
