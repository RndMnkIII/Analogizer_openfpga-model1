# Worst setup paths of the last compile (quartus_sta -t, run in core/src/fpga).
project_open ap_core
create_timing_netlist
read_sdc
foreach_in_collection op [get_available_operating_conditions] {
    set_operating_conditions $op
    update_timing_netlist
    puts "=== $op"
    report_timing -setup -npaths 25 -less_than_slack 0 -detail summary -stdout
    report_timing -setup -npaths 3 -less_than_slack 0 -detail path_only -stdout
}
project_close
