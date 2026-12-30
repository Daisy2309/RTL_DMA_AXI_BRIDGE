# bd_axi_dmac_bram.tcl
#
# Block Design: AXI DMA + BRAM loopback tren ZedBoard (Zynq-7020 / xc7z020clg484-1)
# Khong dung DDR / HP port → chay duoc ngay ca khi chua cau hinh DDR preset.
#
# Topology:
#   PS7 M_AXI_GP0   ─┐
#   dma/M_AXI_MM2S  ─┤── main_ic (3SI/3MI) ── dma/S_AXIL      @ 0x43C0_0000 (4 KB)
#   dma/M_AXI_S2MM  ─┘                     ── bram_ctrl_src    @ 0x4000_0000 (16 KB)
#                                           ── bram_ctrl_dst    @ 0x4001_0000 (16 KB)
#   dma/M_AXIS_MM2S ──loopback──▶ dma/S_AXIS_S2MM
#   dma/irq ──▶ ps7/IRQ_F2P[0]
#   FCLK_CLK0 100 MHz (PLL tu 33.333 MHz ZedBoard crystal) → tat ca clock
#   FCLK_RESET0_N → proc_sys_reset → rst_n active-low
#
# ZedBoard DDR: MT41J256M8HX-15E  512 MB  DDR3  16-bit  533 MHz
#
# Test flow (SDK / Vitis bare-metal):
#   1. Ghi test pattern vao  BRAM_src @ 0x4000_0000
#   2. MM2S_SA=0x40000000  MM2S_HSIZE=<bytes>  MM2S_VSIZE=1  MM2S_DMACR[RS]=1
#   3. S2MM_DA=0x40010000  S2MM_HSIZE=<bytes>  S2MM_VSIZE=1  S2MM_DMACR[RS]=1
#   4. Cho IRQ (hoac poll DMASR[IOC])
#   5. Doc BRAM_dst @ 0x4001_0000 de xac nhan du lieu khop
#
# Chay trong Vivado Tcl Console:
#   source {D:/LVTN_DMA/DMA_MM_S_BRIGDE/DMA_MM_S_BRIGDE.srcs/tcl/bd_axi_dmac_bram.tcl}

# ---- Guard: phai co project dang mo ---------------------------------------
if {[catch {current_project} _cp] || $_cp eq ""} {
    error "Chua mo project. Hay mo DMA_MM_S_BRIGDE.xpr trong Vivado truoc khi chay script."
}

set proj_dir [get_property DIRECTORY [current_project]]
set repo_dir [file join $proj_dir "ip_repo"]
set bd_name  "design_bram"

# ---- 0. Dat board_part ZedBoard (neu board file da cai) ----------------------
set zed_part ""
foreach candidate [get_board_parts -quiet *zedboard*] {
    # Uu tien Avnet board file chinh thuc
    if {[string match "*avnet*" $candidate] || [string match "*em.avnet*" $candidate]} {
        set zed_part $candidate
        break
    }
    set zed_part $candidate
}
if {$zed_part ne ""} {
    set_property board_part $zed_part [current_project]
    puts "INFO: board_part = $zed_part"
} else {
    puts "INFO: Board file ZedBoard chua cai → se dung manual PS7 config"
    puts "      (cai tu Vivado > Tools > Board Repository hoac Avnet board store)"
}

# ---- 1. Kiem tra IP da package -----------------------------------------------
if {![file exists [file join $repo_dir "axi_dmac_top_1.0" "component.xml"]]} {
    error "Chua package IP. Chay package_axi_dmac_ip.tcl truoc."
}
set cur_paths [get_property ip_repo_paths [current_project]]
if {[lsearch $cur_paths $repo_dir] < 0} {
    set_property ip_repo_paths [concat $cur_paths $repo_dir] [current_project]
    update_ip_catalog -rebuild
}
set dmac_vlnv [lindex [get_ipdefs -quiet -filter {NAME == axi_dmac_top && VENDOR == LVTN}] 0]
if {$dmac_vlnv eq ""} { error "IP axi_dmac_top chua co trong catalog." }
puts "INFO: DMA IP : $dmac_vlnv"

# Tim phien ban IP moi nhat (tuong thich nhieu Vivado)
# Dung SmartConnect thay axi_interconnect: trong Vivado 2025.1 axi_interconnect:1.7
# (ban noi bo cu) khong instantiate duoc o top BD. SmartConnect la IP duoc khuyen nghi.
set ic_vlnv  [lindex [lsort [get_ipdefs -quiet -filter {NAME == smartconnect}]]     end]
if {$ic_vlnv eq ""} { error "Khong tim thay smartconnect trong IP catalog." }
set bc_vlnv  [lindex [lsort [get_ipdefs -quiet -filter {NAME == axi_bram_ctrl}]]    end]
set bm_vlnv  [lindex [lsort [get_ipdefs -quiet -filter {NAME == blk_mem_gen}]]      end]
set rst_vlnv [lindex [lsort [get_ipdefs -quiet -filter {NAME == proc_sys_reset}]]   end]

# ---- 2. Tao / reset Block Design ---------------------------------------------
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
    puts "INFO: Da go BD cu khoi project: $bd_name"
}
set bd_dir [file join $proj_dir "[file tail $proj_dir].srcs" "sources_1" "bd" $bd_name]
if {[file exists $bd_dir]} { catch { file delete -force $bd_dir } }
# Xoa ca cache output-products trong .gen de IP instance duoc regenerate sach
# (tranh dung lai XDC/HDL cu da cache cua design_*_dma_0).
set gen_dir [file join $proj_dir "[file tail $proj_dir].gen" "sources_1" "bd" $bd_name]
if {[file exists $gen_dir]} { catch { file delete -force $gen_dir } }

create_bd_design $bd_name
current_bd_design $bd_name

# ---- 3. Zynq PS7 (ZedBoard: xc7z020clg484-1) ---------------------------------
create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7 ps7

if {$zed_part ne ""} {
    # -- 3a. Co board file: dung automation de apply preset day du ---------------
    apply_bd_automation \
        -rule xilinx.com:bd_rule:processing_system7 \
        -config {make_external "FIXED_IO, DDR" apply_board_preset "1"} \
        [get_bd_cells ps7]
    # Bat buoc cac feature can thiet (preset co the tat chung)
    set_property -dict [list \
        CONFIG.PCW_USE_M_AXI_GP0            {1}   \
        CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {100} \
        CONFIG.PCW_USE_FABRIC_INTERRUPT     {1}   \
        CONFIG.PCW_IRQ_F2P_INTR             {1}   \
        CONFIG.PCW_EN_CLK0_PORT             {1}   \
        CONFIG.PCW_EN_RST0_PORT             {1}   \
    ] [get_bd_cells ps7]
} else {
    # -- 3b. Khong co board file: cau hinh tay ZedBoard -------------------------
    # ZedBoard: Avnet XC7Z020-CLG484-1, DDR3 16-bit 512MB, PS crystal 33.333 MHz
    set_property -dict [list \
        CONFIG.PCW_CRYSTAL_PERIPHERAL_FREQMHZ   {33.333333}           \
        CONFIG.PCW_APU_PERIPHERAL_FREQMHZ       {666.666667}          \
        CONFIG.PCW_UIPARAM_DDR_PARTNO           {MT41J256M8HX-15E}    \
        CONFIG.PCW_UIPARAM_DDR_MEMORY_TYPE      {DDR 3 (Low Voltage)} \
        CONFIG.PCW_UIPARAM_DDR_BUS_WIDTH        {16 Bit}              \
        CONFIG.PCW_UIPARAM_DDR_SPEED_BIN        {DDR3_1066F}          \
        CONFIG.PCW_UIPARAM_DDR_TRAIN_DATA_EYE   {1}                   \
        CONFIG.PCW_UIPARAM_DDR_TRAIN_WRITE_LEVEL {1}                  \
        CONFIG.PCW_UIPARAM_DDR_TRAIN_READ_GATE  {1}                   \
        CONFIG.PCW_UART0_PERIPHERAL_ENABLE      {1}                   \
        CONFIG.PCW_UART0_UART0_IO               {MIO 14 .. 15}        \
        CONFIG.PCW_USE_M_AXI_GP0                {1}                   \
        CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ     {100}                 \
        CONFIG.PCW_USE_FABRIC_INTERRUPT         {1}                   \
        CONFIG.PCW_IRQ_F2P_INTR                 {1}                   \
        CONFIG.PCW_EN_CLK0_PORT                 {1}                   \
        CONFIG.PCW_EN_RST0_PORT                 {1}                   \
    ] [get_bd_cells ps7]
    make_bd_intf_pins_external [get_bd_intf_pins ps7/DDR]
    make_bd_intf_pins_external [get_bd_intf_pins ps7/FIXED_IO]
}

# Dam bao DDR/FIXED_IO da ra ngoai (truong hop board preset khong lam)
if {[llength [get_bd_intf_ports -quiet DDR]] == 0} {
    make_bd_intf_pins_external [get_bd_intf_pins ps7/DDR]
}
if {[llength [get_bd_intf_ports -quiet FIXED_IO]] == 0} {
    make_bd_intf_pins_external [get_bd_intf_pins ps7/FIXED_IO]
}

# ---- 4. Processor System Reset -----------------------------------------------
create_bd_cell -type ip -vlnv $rst_vlnv rst_ps7

# ---- 5. AXI DMA Controller (custom IP) ---------------------------------------
create_bd_cell -type ip -vlnv $dmac_vlnv dma

# ---- 6. AXI SmartConnect 3SI / 3MI (dinh tuyen theo dia chi) -----------------
# SI0 = PS7 GP0   → control (DMA CSR + BRAM init/readback)
# SI1 = DMA MM2S  → AXI4 burst read  tu BRAM_src
# SI2 = DMA S2MM  → AXI4 burst write vao BRAM_dst
# MI0 = dma/S_AXIL     0x43C0_0000  4 KB
# MI1 = bram_ctrl_src  0x4000_0000  16 KB
# MI2 = bram_ctrl_dst  0x4001_0000  16 KB
create_bd_cell -type ip -vlnv $ic_vlnv main_ic
set_property -dict [list CONFIG.NUM_SI {3} CONFIG.NUM_MI {3}] [get_bd_cells main_ic]

# ---- 7. AXI BRAM Controllers -------------------------------------------------
create_bd_cell -type ip -vlnv $bc_vlnv bram_ctrl_src
set_property -dict [list \
    CONFIG.DATA_WIDTH       {32} \
    CONFIG.SINGLE_PORT_BRAM {1}  \
] [get_bd_cells bram_ctrl_src]

create_bd_cell -type ip -vlnv $bc_vlnv bram_ctrl_dst
set_property -dict [list \
    CONFIG.DATA_WIDTH       {32} \
    CONFIG.SINGLE_PORT_BRAM {1}  \
] [get_bd_cells bram_ctrl_dst]

# ---- 8. Block Memory Generators (32-bit × 4096 words = 16 KB moi bo) ---------
# ZedBoard co 140 BRAM36K (BRAM18K = 280). 2×16KB chi dung 4×BRAM18K.
create_bd_cell -type ip -vlnv $bm_vlnv bram_src
set_property -dict [list \
    CONFIG.Memory_Type    {Single_Port_RAM} \
    CONFIG.Write_Width_A  {32}              \
    CONFIG.Write_Depth_A  {4096}            \
    CONFIG.use_bram_block {BRAM_Controller} \
    CONFIG.EN_SAFETY_CKT  {false}           \
] [get_bd_cells bram_src]

create_bd_cell -type ip -vlnv $bm_vlnv bram_dst
set_property -dict [list \
    CONFIG.Memory_Type    {Single_Port_RAM} \
    CONFIG.Write_Width_A  {32}              \
    CONFIG.Write_Depth_A  {4096}            \
    CONFIG.use_bram_block {BRAM_Controller} \
    CONFIG.EN_SAFETY_CKT  {false}           \
] [get_bd_cells bram_dst]

# ---- 9. Clock connections (FCLK_CLK0 = 100 MHz) ------------------------------
set fclk [get_bd_pins ps7/FCLK_CLK0]

connect_bd_net $fclk [get_bd_pins rst_ps7/slowest_sync_clk]
connect_bd_net $fclk [get_bd_pins ps7/M_AXI_GP0_ACLK]
connect_bd_net $fclk [get_bd_pins dma/clk]
connect_bd_net $fclk [get_bd_pins main_ic/aclk]
connect_bd_net $fclk [get_bd_pins bram_ctrl_src/s_axi_aclk]
connect_bd_net $fclk [get_bd_pins bram_ctrl_dst/s_axi_aclk]

# ---- 10. Reset connections ---------------------------------------------------
connect_bd_net [get_bd_pins ps7/FCLK_RESET0_N] [get_bd_pins rst_ps7/ext_reset_in]

set p_rstn [get_bd_pins rst_ps7/peripheral_aresetn]

connect_bd_net $p_rstn [get_bd_pins dma/rst_n]
connect_bd_net $p_rstn [get_bd_pins main_ic/aresetn]
connect_bd_net $p_rstn [get_bd_pins bram_ctrl_src/s_axi_aresetn]
connect_bd_net $p_rstn [get_bd_pins bram_ctrl_dst/s_axi_aresetn]

# ---- 11. AXI interface connections ------------------------------------------
# Control: PS7 → main_ic SI0 → MI0 → DMA CSR
connect_bd_intf_net [get_bd_intf_pins ps7/M_AXI_GP0]   [get_bd_intf_pins main_ic/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins main_ic/M00_AXI] [get_bd_intf_pins dma/S_AXIL]

# DMA MM2S read: SI1 → MI1 → bram_ctrl_src
connect_bd_intf_net [get_bd_intf_pins dma/M_AXI_MM2S]  [get_bd_intf_pins main_ic/S01_AXI]
connect_bd_intf_net [get_bd_intf_pins main_ic/M01_AXI] [get_bd_intf_pins bram_ctrl_src/S_AXI]

# DMA S2MM write: SI2 → MI2 → bram_ctrl_dst
connect_bd_intf_net [get_bd_intf_pins dma/M_AXI_S2MM]  [get_bd_intf_pins main_ic/S02_AXI]
connect_bd_intf_net [get_bd_intf_pins main_ic/M02_AXI] [get_bd_intf_pins bram_ctrl_dst/S_AXI]

# AXI-Stream loopback
connect_bd_intf_net [get_bd_intf_pins dma/M_AXIS_MM2S] [get_bd_intf_pins dma/S_AXIS_S2MM]

# ---- 12. BRAM native interface -----------------------------------------------
connect_bd_intf_net [get_bd_intf_pins bram_ctrl_src/BRAM_PORTA] \
                    [get_bd_intf_pins bram_src/BRAM_PORTA]
connect_bd_intf_net [get_bd_intf_pins bram_ctrl_dst/BRAM_PORTA] \
                    [get_bd_intf_pins bram_dst/BRAM_PORTA]

# ---- 13. Interrupt -----------------------------------------------------------
# Qua xlconcat (chuan cho IRQ_F2P; de mo rong them nguon ngat sau nay)
create_bd_cell -type ip -vlnv xilinx.com:ip:xlconcat irq_concat
set_property -dict [list CONFIG.NUM_PORTS {1}] [get_bd_cells irq_concat]
connect_bd_net [get_bd_pins dma/irq]          [get_bd_pins irq_concat/In0]
connect_bd_net [get_bd_pins irq_concat/dout]  [get_bd_pins ps7/IRQ_F2P]

# ---- 14. Address assignment (tuong minh) ------------------------------------
# Ten segment/space thuc te (lay tu log validate, KHONG phai SEG_*):
#   CSR slave : dma/s_axil/reg0
#   BRAM src  : bram_ctrl_src/S_AXI/Mem0
#   BRAM dst  : bram_ctrl_dst/S_AXI/Mem0
#   Spaces    : ps7/Data , dma/m_axi_mm2s , dma/m_axi_s2mm
#
# main_ic la SmartConnect full crossbar 3x3 -> assign_bd_address tu dong gan
# loan (CSR vao ca 3 space voi range 1G/4G, BRAM khong gan). Phai gan tay:
#   - PS7 GP0 thay ca 3 slave (cau hinh CSR + ghi src + doc dst)
#   - DMA MM2S chi thay BRAM_src ; DMA S2MM chi thay BRAM_dst
#   - Loai CSR + BRAM cheo khoi space cua DMA master (het CRITICAL 41-1356)

# 1) Go sach moi gan dia chi tu dong truoc do
foreach as [get_bd_addr_spaces -quiet] {
    foreach mseg [get_bd_addr_segs -quiet -of_objects $as] {
        catch { unassign_bd_address $mseg }
    }
}

# 2) Gan tuong minh
assign_bd_address -target_address_space /ps7/Data \
    [get_bd_addr_segs dma/s_axil/reg0]          -offset 0x43C00000 -range 4K
assign_bd_address -target_address_space /ps7/Data \
    [get_bd_addr_segs bram_ctrl_src/S_AXI/Mem0] -offset 0x40000000 -range 16K
assign_bd_address -target_address_space /ps7/Data \
    [get_bd_addr_segs bram_ctrl_dst/S_AXI/Mem0] -offset 0x40010000 -range 16K

assign_bd_address -target_address_space /dma/m_axi_mm2s \
    [get_bd_addr_segs bram_ctrl_src/S_AXI/Mem0] -offset 0x40000000 -range 16K
assign_bd_address -target_address_space /dma/m_axi_s2mm \
    [get_bd_addr_segs bram_ctrl_dst/S_AXI/Mem0] -offset 0x40010000 -range 16K

# 3) Loai tru cac segment khong can trong space cua DMA master
foreach {sp seg} {
    /dma/m_axi_mm2s dma/s_axil/reg0
    /dma/m_axi_mm2s bram_ctrl_dst/S_AXI/Mem0
    /dma/m_axi_s2mm dma/s_axil/reg0
    /dma/m_axi_s2mm bram_ctrl_src/S_AXI/Mem0
} {
    catch { exclude_bd_addr_seg -target_address_space $sp [get_bd_addr_segs $seg] }
}

# ---- 15. Validate & save -----------------------------------------------------
validate_bd_design
save_bd_design

# ---- 16. HDL wrapper ---------------------------------------------------------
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

set board_note [expr {$zed_part ne "" ? $zed_part : "MANUAL CONFIG (cai board file de dung preset)"}]
puts ""
puts "================================================================"
puts "  Block Design  : $bd_name"
puts "  Top module    : ${bd_name}_wrapper"
puts "  Board         : $board_note"
puts "  Part          : xc7z020clg484-1  (ZedBoard)"
puts "----------------------------------------------------------------"
puts "  DMA CSR       : 0x43C0_0000  (4 KB)"
puts "  BRAM_src      : 0x4000_0000  (16 KB)  CPU ghi  | DMA doc"
puts "  BRAM_dst      : 0x4001_0000  (16 KB)  DMA ghi  | CPU doc"
puts "  Loopback      : M_AXIS_MM2S → S_AXIS_S2MM (trong PL)"
puts "----------------------------------------------------------------"
puts "  Buoc tiep:"
puts "    Run Synthesis → Implementation → Generate Bitstream"
puts "    Export Hardware (include bitstream) → SDK / Vitis"
puts "================================================================"
