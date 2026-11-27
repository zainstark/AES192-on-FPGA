SHELL       := /bin/bash
.SHELLFLAGS := -eo pipefail -c
.DEFAULT_GOAL := help

# ---------------- Configuration (override on the command line) ----------------
TOP         ?= aes192_core
SRC_DIR     := src
TB_DIR      := tb
SIM_DIR     := sims
SCRIPT_DIR  := scripts
REPORT_DIR  ?= reports
SIM_RPT     := $(REPORT_DIR)/sim
SYN_OUT     ?= $(REPORT_DIR)/synth
SWEEP_DIR   := $(REPORT_DIR)/sweep

LIB         ?= lib/NangateOpenCellLibrary_typical.lib
# um^2 of a NAND2_X1 in LIB (for gate equivalents)
NAND2_AREA  ?= 0.798
# target clock period in ns (also passed to abc as -D in ps)
PERIOD      ?= 3.0
# periods used by `make sweep`
PERIODS     ?= 6 5 4 3.5 3 2.5
# assumed clk-to-q + setup added to the ABC delay (ns); 0 = raw ABC number
FLOP_OVERHEAD ?= 0.0
# STA only: input/output delay as % of period
IO_PCT      ?= 20
# STA only: clock uncertainty in ns
UNCERT      ?= 0.1
# Optional extra Yosys commands run just before write_verilog (must end with ';')
NETLIST_FIXUPS ?=

IVERILOG  ?= iverilog
VVP       ?= vvp
YOSYS     ?= yosys
STA       ?= sta
PYTHON    ?= python3
VERILATOR ?= verilator

ABC_D      := $(shell awk 'BEGIN{printf "%d", $(PERIOD)*1000}')
NETLIST    := $(SYN_OUT)/$(TOP)_netlist.v
SDC        := $(SYN_OUT)/$(TOP).sdc
ABC_SCRIPT := $(SYN_OUT)/abc.script

SRCS := $(addprefix $(SRC_DIR)/,aes.v key_expansion.v ShiftRows.v SubBytes.v \
          MixColumns.v InvShiftRows.v InvSubBytes.v InvMixColumns.v sbox.v isbox.v)

# ---------------- Testbench table: name -> testbench file + DUT sources ----------------
TESTS := sbox isbox sub isub sr isr mc imc ke core

TB_sbox   := tb_sbox.v
DUT_sbox  := sbox.v
TB_isbox  := tb_isbox.v
DUT_isbox := isbox.v
TB_sub    := tb_SubBytes.v
DUT_sub   := SubBytes.v sbox.v
TB_isub   := tb_InvSubBytes.v
DUT_isub  := InvSubBytes.v isbox.v
TB_sr     := tb_ShiftRows.v
DUT_sr    := ShiftRows.v
TB_isr    := tb_InvShiftRows.v
DUT_isr   := InvShiftRows.v ShiftRows.v
TB_mc     := tb_MixColumns.v
DUT_mc    := MixColumns.v InvMixColumns.v
TB_imc    := tb_InvMixColumns.v
DUT_imc   := InvMixColumns.v MixColumns.v
TB_ke     := tb_key_expansion.v
DUT_ke    := key_expansion.v sbox.v
TB_core   := tb_aes192_core.v
DUT_core  := aes.v key_expansion.v ShiftRows.v SubBytes.v MixColumns.v \
             InvShiftRows.v InvSubBytes.v InvMixColumns.v sbox.v isbox.v

define TEST_template
$(SIM_DIR)/t_$(1): $(TB_DIR)/$$(TB_$(1)) $$(addprefix $(SRC_DIR)/,$$(DUT_$(1))) $(TB_DIR)/aes_ref.vh | $(SIM_DIR)
	$(IVERILOG) -g2012 -I $(TB_DIR) -o $$@ $$(filter %.v,$$^)
endef
$(foreach t,$(TESTS),$(eval $(call TEST_template,$(t))))

.PHONY: help all test lint synth sta info summary sweep clean

help:
	@echo "make test      run all testbenches             -> $(SIM_RPT)/"
	@echo "make lint      verilator lint (optional)       -> $(REPORT_DIR)/lint.txt"
	@echo "make synth     yosys flat + hierarchical       -> $(SYN_OUT)/"
	@echo "make summary   collect everything              -> $(REPORT_DIR)/summary.md, metrics.csv"
	@echo "make all       test + synth + summary"
	@echo "make sweep     synth at each of PERIODS        -> $(REPORT_DIR)/sweep.{csv,md}"
	@echo "make sta       OPTIONAL, needs OpenSTA         -> $(SYN_OUT)/sta.rpt"
	@echo "Vars: LIB=... PERIOD=... NAND2_AREA=... PERIODS='...' FLOP_OVERHEAD=..."

all: test synth summary

$(SIM_DIR) $(SIM_RPT) $(SYN_OUT) $(REPORT_DIR):
	mkdir -p $@

# ---------------- Simulation ----------------
test: $(foreach t,$(TESTS),$(SIM_DIR)/t_$(t)) | $(SIM_RPT)
	@rm -f $(SIM_RPT)/*.log
	@for t in $(TESTS); do \
	  echo "=== $$t ==="; \
	  $(VVP) $(SIM_DIR)/t_$$t | tee $(SIM_RPT)/$$t.log; \
	done
	@cat $(SIM_RPT)/*.log | grep -E ": (PASS|FAIL)" | tee $(SIM_RPT)/summary.txt
	@if grep -q FAIL $(SIM_RPT)/summary.txt; then echo "*** TESTS FAILED"; exit 1; fi
	@test $$(grep -c PASS $(SIM_RPT)/summary.txt) -eq $(words $(TESTS)) \
	  || { echo "*** missing PASS lines"; exit 1; }
	@echo "*** ALL $(words $(TESTS)) TESTBENCHES PASSED"

lint: | $(REPORT_DIR)
	$(VERILATOR) --lint-only -Wall -Wno-fatal --top-module $(TOP) $(SRCS) 2> $(REPORT_DIR)/lint.txt || true
	@echo "lint report: $(REPORT_DIR)/lint.txt"

# ---------------- Synthesis ----------------
synth: $(SYN_OUT)/synth_flat.stamp $(SYN_OUT)/synth_hier.stamp

# ABC script with the target delay (ps) substituted
$(ABC_SCRIPT): $(SCRIPT_DIR)/abc_timing.script Makefile | $(SYN_OUT)
	sed 's/{D}/$(ABC_D)/g' $< > $@

# Flat run: netlist, mapped cell stats, generic stats, longest topological path
$(SYN_OUT)/synth_flat.stamp: $(SRCS) $(LIB) $(ABC_SCRIPT) Makefile | $(SYN_OUT)
	$(YOSYS) -q -l $(SYN_OUT)/yosys_flat.log -p "\
	  read_verilog -sv $(SRCS); \
	  read_liberty -overwrite -setattr liberty_cell -lib $(LIB); \
	  hierarchy -check -top $(TOP); \
	  synth -top $(TOP) -flatten; \
	  tee -o $(SYN_OUT)/stat_generic.txt stat; \
	  tee -o $(SYN_OUT)/ltp_generic.txt ltp -noff; \
	  dfflibmap -liberty $(LIB); \
	  abc -D $(ABC_D) -liberty $(LIB) -script $(abspath $(ABC_SCRIPT)); \
	  opt_clean -purge; \
	  check; \
	  tee -o $(SYN_OUT)/stat_mapped.txt stat -liberty $(LIB); \
	  tee -o $(SYN_OUT)/stat_mapped.json stat -liberty $(LIB) -json; \
	  $(NETLIST_FIXUPS) \
	  write_verilog -noattr -noexpr -nohex -nodec $(NETLIST)"
	@touch $@

# Hierarchical run: per-module area breakdown
$(SYN_OUT)/synth_hier.stamp: $(SRCS) $(LIB) $(ABC_SCRIPT) Makefile | $(SYN_OUT)
	$(YOSYS) -q -l $(SYN_OUT)/yosys_hier.log -p "\
	  read_verilog -sv $(SRCS); \
	  read_liberty -overwrite -setattr liberty_cell -lib $(LIB); \
	  hierarchy -check -top $(TOP); \
	  synth -top $(TOP); \
	  dfflibmap -liberty $(LIB); \
	  abc -D $(ABC_D) -liberty $(LIB) -script $(abspath $(ABC_SCRIPT)); \
	  opt_clean -purge; \
	  tee -o $(SYN_OUT)/stat_hier.txt stat -liberty $(LIB) -top $(TOP); \
	  tee -o $(SYN_OUT)/stat_hier.json stat -liberty $(LIB) -top $(TOP) -json"
	@touch $@

# ---------------- Optional: OpenSTA timing/power ----------------
$(SDC): Makefile | $(SYN_OUT)
	{ echo 'set P $(PERIOD)'; \
	  echo 'create_clock -name clk -period $$P [get_ports clk]'; \
	  echo 'set_clock_uncertainty $(UNCERT) [get_clocks clk]'; \
	  echo 'set_false_path -from [get_ports rst_n]'; \
	  echo 'set ins [remove_from_collection [all_inputs] [get_ports {clk rst_n}]]'; \
	  echo 'set_input_delay [expr {$$P * $(IO_PCT) / 100.0}] -clock clk $$ins'; \
	  echo 'set_output_delay [expr {$$P * $(IO_PCT) / 100.0}] -clock clk [all_outputs]'; \
	} > $@

sta: $(SYN_OUT)/sta.rpt
$(SYN_OUT)/sta.rpt: $(SYN_OUT)/synth_flat.stamp $(SDC) $(SCRIPT_DIR)/sta.tcl
	LIB=$(LIB) NETLIST=$(NETLIST) SDC=$(SDC) TOP=$(TOP) \
	  $(STA) -no_splash -exit $(SCRIPT_DIR)/sta.tcl | tee $@

# ---------------- Tool/version info ----------------
info: $(SYN_OUT)/tool_info.txt
$(SYN_OUT)/tool_info.txt: Makefile | $(SYN_OUT)
	{ echo "date:     $$(date -u +%FT%TZ)"; \
	  echo "git:      $$(git rev-parse --short HEAD 2>/dev/null || echo n/a)"; \
	  echo "top:      $(TOP)"; \
	  echo "liberty:  $(LIB)"; \
	  echo "period:   $(PERIOD) ns (abc -D $(ABC_D) ps)"; \
	  echo "flop overhead assumed: $(FLOP_OVERHEAD) ns"; \
	  echo "iverilog: $$($(IVERILOG) -V 2>&1 | head -1)"; \
	  echo "yosys:    $$($(YOSYS) -V 2>&1 | head -1)"; \
	  if command -v $(STA) >/dev/null 2>&1; then \
	    echo "sta:      $$($(STA) -version 2>&1 | head -1)"; \
	  else echo "sta:      not used"; fi; \
	} > $@

# ---------------- Summary ----------------
summary: info
	$(PYTHON) $(SCRIPT_DIR)/summarize.py --top $(TOP) --period $(PERIOD) \
	  --syn-dir $(SYN_OUT) --sim-dir $(SIM_RPT) --lib $(LIB) --nand2-area $(NAND2_AREA) \
	  --flop-overhead $(FLOP_OVERHEAD) \
	  --out-md $(REPORT_DIR)/summary.md --out-csv $(REPORT_DIR)/metrics.csv

# ---------------- Clock-period sweep (synthesis only) ----------------
sweep:
	@for p in $(PERIODS); do \
	  echo "### sweep: period $$p ns"; \
	  $(MAKE) --no-print-directory synth PERIOD=$$p SYN_OUT=$(SWEEP_DIR)/T$$p || exit 1; \
	done
	$(PYTHON) $(SCRIPT_DIR)/summarize.py --top $(TOP) --sweep $(SWEEP_DIR) \
	  --nand2-area $(NAND2_AREA) --flop-overhead $(FLOP_OVERHEAD) \
	  --out-csv $(REPORT_DIR)/sweep.csv --out-md $(REPORT_DIR)/sweep.md

clean:
	rm -rf $(SIM_DIR) $(REPORT_DIR)