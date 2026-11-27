read_liberty $::env(LIB)
read_verilog $::env(NETLIST)
link_design  $::env(TOP)
read_sdc     $::env(SDC)

puts "==== DESIGN AREA ===="
report_design_area

puts "==== CLOCK MIN PERIOD / FMAX (reg-to-reg) ===="
report_clock_min_period

puts "==== SLACK SUMMARY ===="
report_wns
report_tns
report_worst_slack -max
report_worst_slack -min

puts "==== CRITICAL PATHS (setup) ===="
report_checks -path_delay max -group_path_count 5 -format full_clock_expanded -fields {slew cap fanout}

puts "==== HOLD PATH ===="
report_checks -path_delay min -group_path_count 1

puts "==== DESIGN RULE VIOLATIONS ===="
report_check_types -max_slew -max_capacitance -max_fanout -violators

puts "==== POWER (default switching activity) ===="
report_power