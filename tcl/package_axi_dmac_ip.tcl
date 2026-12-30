# package_axi_dmac_ip.tcl
#
# Packages axi_dmac_top (+ dmac_csr, mm2s_engine, s2mm_engine, axi_stream_fifo,
# addr_prep_4kb) as a reusable Vivado IP so it can be dropped into a Block
# Design next to a Zynq PS7 and Xilinx's axi_dma / axi_vdma for benchmarking.
#
# Usage: open DMA_MM_S_BRIGDE.xpr in Vivado, then in the Tcl Console run:
#   source {D:/LVTN_DMA/DMA_MM_S_BRIGDE/DMA_MM_S_BRIGDE.srcs/tcl/package_axi_dmac_ip.tcl}
#
# Safe to re-run: uses -force and overwrites the previous package.

# ---- Guard: phai co project dang mo ----
if {[catch {current_project} _cp] || $_cp eq ""} {
    error "Chua mo project. Hay mo DMA_MM_S_BRIGDE.xpr trong Vivado truoc khi chay script."
}

set proj_dir [get_property DIRECTORY [current_project]]
set repo_dir [file join $proj_dir "ip_repo"]
set ip_root  [file join $repo_dir "axi_dmac_top_1.0"]

# --- 0. Board part: project is currently ZC702, hardware is ZedBoard ----
set zed_candidates [get_board_parts -quiet *zedboard*]
if {[llength $zed_candidates] > 0} {
    set zed_board [lindex $zed_candidates 0]
    set_property board_part $zed_board [current_project]
    puts "INFO: board_part set to $zed_board"
} else {
    puts "WARNING: no ZedBoard board file installed in this Vivado --"
    puts "         board_part left as-is (xilinx.com:zc702:part0:1.4)."
    puts "         Install the ZedBoard board file (Avnet/Digilent board store)"
    puts "         and re-run this script before building the benchmark"
    puts "         block designs in Phase 2, since PS7 presets depend on it."
}

# --- 1. Sanity check: axi_dmac_top must be top of the design sources ----
set top [get_property TOP [current_fileset]]
if {$top ne "axi_dmac_top"} {
    error "package_axi_dmac_ip.tcl: expected 'axi_dmac_top' as top of sources_1, found '$top'."
}

# --- 1b. Close + remove any existing Block Design from fileset -----------
# ipx::package_project -import_files triggers HDL generation for all sources_1
# files. A stale design_1.bd with an outdated IP instance would fail that step.
# bd_axi_dmac_bench.tcl always recreates the BD from scratch, so removing it
# here is safe.
foreach bd [get_bd_designs -quiet] {
    close_bd_design $bd
}
set bd_files [get_files -quiet -of_objects [get_filesets sources_1] {*.bd}]
if {[llength $bd_files] > 0} {
    remove_files -fileset sources_1 $bd_files
    puts "INFO: Removed [llength $bd_files] BD file(s) from sources_1 before packaging."
    puts "INFO: Run bd_axi_dmac_bench.tcl after packaging to rebuild the Block Design."
}

# --- 2. Package the project as an IP -------------------------------------
file mkdir $repo_dir
ipx::package_project -root_dir $ip_root -vendor LVTN -library dma -taxonomy /UserIP \
    -force -import_files -set_current true

set core [ipx::current_core]
set_property display_name        "AXI DMA Controller (MM2S/S2MM, 2D frame)" $core
set_property description         "Custom AXI4 DMA bridge with memory-mapped-to-stream (MM2S) and stream-to-memory-mapped (S2MM) engines, AXI4-Lite CSR, 2D frame (hsize/vsize/stride) addressing." $core
set_property version             1.0    $core
set_property vendor_display_name "LVTN" $core
set_property supported_families  {zynq Production} $core

# --- 3. Infer AXI4 / AXI4-Lite / AXI4-Stream bus interfaces --------------
# Signal suffixes already follow standard AXI conventions per prefix
# (s_axil_*, m_axi_mm2s_*, m_axi_s2mm_*, m_axis_mm2s_*, s_axis_s2mm_*),
# so Vivado's generic inference should find all 5 without any RTL changes.
ipx::infer_bus_interfaces $core

set axi_busifs {}
foreach bif [ipx::get_bus_interfaces -of_objects $core] {
    set vlnv [get_property ABSTRACTION_TYPE_VLNV $bif]
    if {[string match "*aximm_rtl*" $vlnv] || [string match "*axis_rtl*" $vlnv]} {
        lappend axi_busifs [get_property NAME $bif]
    }
}
puts "INFO: inferred AXI/AXI-Lite/AXI-Stream interfaces: $axi_busifs"
if {[llength $axi_busifs] != 5} {
    puts "WARNING: expected 5 AXI-family interfaces (S_AXI_LITE/CSR, M_AXI_MM2S,"
    puts "         M_AXI_S2MM, M_AXIS_MM2S, S_AXIS_S2MM) but found [llength $axi_busifs]."
    puts "         Open the IP Packager GUI (Ports and Interfaces tab) to fix manually"
    puts "         before saving -- this script will still proceed and save the core."
}

# --- 4. Explicit clock / reset interfaces + associations -----------------
if {[lsearch [ipx::get_bus_interfaces -of_objects $core] clk] < 0} {
    ipx::infer_bus_interface clk xilinx.com:signal:clock_rtl:1.0 $core
}
if {[lsearch [ipx::get_bus_interfaces -of_objects $core] rst_n] < 0} {
    ipx::infer_bus_interface rst_n xilinx.com:signal:reset_rtl:1.0 $core
    set_property value ACTIVE_LOW \
        [ipx::get_bus_parameters POLARITY \
            -of_objects [ipx::get_bus_interfaces rst_n -of_objects $core]]
}

set clk_if [ipx::get_bus_interfaces clk -of_objects $core]
set_property value [join $axi_busifs ":"] \
    [ipx::get_bus_parameters ASSOCIATED_BUSIF -of_objects $clk_if]
set_property value rst_n \
    [ipx::get_bus_parameters ASSOCIATED_RESET -of_objects $clk_if]

# Fix [IP_Flow 19-11770]: Vivado cannot infer FREQ_HZ from RTL alone.
# 100 MHz = FCLK_CLK0 on ZedBoard (matches bd_axi_dmac_bench.tcl topology).
ipx::add_bus_parameter -quiet FREQ_HZ $clk_if
set_property value           100000000 \
    [ipx::get_bus_parameters FREQ_HZ -of_objects $clk_if]
set_property value_resolve_type user \
    [ipx::get_bus_parameters FREQ_HZ -of_objects $clk_if]

# --- 5. Save the core ------------------------------------------------------
# Luu y: axi_dmac_top.xdc duoc dong goi kem IP nhung da TU BAO VE bang guard
# (kiem tra clock da ton tai tren port 'clk'): khi IP nam trong Block Design,
# clock den tu PS7 nen file tu bo qua create_clock/PACKAGE_PIN/IO-delay, tranh
# tao primary clock 'sys_clk' trung -> het methodology TIMING-4/6/7/27.
ipx::create_xgui_files $core
ipx::update_checksums $core
catch {ipx::check_integrity -quiet $core} integrity_msg
if {$integrity_msg ne ""} {
    puts "INFO: ipx::check_integrity output:"
    puts $integrity_msg
}
ipx::save_core $core

# --- 6. Register the ip_repo with the project and refresh the catalog ----
set existing_paths [get_property ip_repo_paths [current_project]]
if {[lsearch $existing_paths $repo_dir] < 0} {
    set_property ip_repo_paths [concat $existing_paths $repo_dir] [current_project]
}
update_ip_catalog -rebuild

puts "INFO: axi_dmac_top packaged at $ip_root"
puts "INFO: search for it in the IP Catalog under library 'dma', vendor 'LVTN'."
