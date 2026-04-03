#==============================================================================
# ROB UVM Testbench Makefile
# Supports VCS, Questa/ModelSim, and Xcelium
#==============================================================================

#--- Default Settings ---
SIMULATOR   ?= vcs
TEST        ?= rob_basic_test
VERBOSITY   ?= UVM_MEDIUM
SEED        ?= random
WAVES       ?= 0
GUI         ?= 0
COV         ?= 0

#--- Directories ---
TB_DIR      = ../tb
RTL_DIR     = ../rtl
SIM_DIR     = .
LOG_DIR     = ./logs
COV_DIR     = ./coverage
WAVE_DIR    = ./waves

#--- File List ---
FILELIST    = filelist.f

#--- UVM Home (adjust for your environment) ---
# UVM_HOME ?= $(VCS_HOME)/etc/uvm-1.2

#--- Common Flags ---
UVM_FLAGS   = +UVM_TESTNAME=$(TEST) +UVM_VERBOSITY=$(VERBOSITY)
ifeq ($(SEED),random)
  SEED_FLAG = +ntb_random_seed_automatic
else
  SEED_FLAG = +ntb_random_seed=$(SEED)
endif

ifeq ($(WAVES),1)
  WAVE_FLAG = +define+DUMP_WAVES
else
  WAVE_FLAG =
endif

#==============================================================================
# VCS
#==============================================================================
ifeq ($(SIMULATOR),vcs)

COMP_FLAGS = -full64 -sverilog -timescale=1ns/1ps \
             -ntb_opts uvm-1.2 \
             +define+UVM_NO_DEPRECATED \
             -f $(FILELIST) \
             $(WAVE_FLAG) \
             -l $(LOG_DIR)/compile.log \
             -debug_access+all \
             -CFLAGS "-DVCS"

ifeq ($(COV),1)
  COMP_FLAGS += -cm line+cond+fsm+tgl+branch -cm_dir $(COV_DIR)/rob_cov
endif

RUN_FLAGS = $(UVM_FLAGS) $(SEED_FLAG) \
            -l $(LOG_DIR)/$(TEST).log

ifeq ($(COV),1)
  RUN_FLAGS += -cm line+cond+fsm+tgl+branch -cm_dir $(COV_DIR)/rob_cov
endif

ifeq ($(GUI),1)
  RUN_FLAGS += -gui
endif

compile:
	@mkdir -p $(LOG_DIR) $(COV_DIR) $(WAVE_DIR)
	vcs $(COMP_FLAGS) -o simv

run: compile
	./simv $(RUN_FLAGS)

endif

#==============================================================================
# Questa / ModelSim
#==============================================================================
ifeq ($(SIMULATOR),questa)

COMP_FLAGS = -sv -timescale "1ns/1ps" \
             +define+UVM_NO_DEPRECATED \
             $(WAVE_FLAG)

RUN_FLAGS  = -sv_seed $(SEED) \
             $(UVM_FLAGS) \
             -l $(LOG_DIR)/$(TEST).log

ifeq ($(COV),1)
  COMP_FLAGS += +cover=bcestf
  RUN_FLAGS  += -coverage
endif

ifeq ($(GUI),1)
  RUN_MODE = -gui
else
  RUN_MODE = -c -do "run -all; quit"
endif

compile:
	@mkdir -p $(LOG_DIR) $(COV_DIR) $(WAVE_DIR) work
	vlib work
	vlog $(COMP_FLAGS) -f $(FILELIST) -l $(LOG_DIR)/compile.log

run: compile
	vsim $(RUN_MODE) $(RUN_FLAGS) rob_tb_top \
	     -L work

endif

#==============================================================================
# Xcelium (Cadence)
#==============================================================================
ifeq ($(SIMULATOR),xcelium)

COMP_FLAGS = -sv -timescale 1ns/1ps \
             -uvm \
             +define+UVM_NO_DEPRECATED \
             -f $(FILELIST) \
             $(WAVE_FLAG) \
             -l $(LOG_DIR)/compile.log

ifeq ($(COV),1)
  COMP_FLAGS += -coverage all -covdut rob_tb_top
endif

RUN_FLAGS = $(UVM_FLAGS) \
            -svseed $(SEED) \
            -l $(LOG_DIR)/$(TEST).log

ifeq ($(COV),1)
  RUN_FLAGS += -coverage all -covdut rob_tb_top -covfile cov_config.ccf
endif

ifeq ($(GUI),1)
  RUN_FLAGS += -gui
else
  RUN_FLAGS += -run -exit
endif

compile:
	@mkdir -p $(LOG_DIR) $(COV_DIR) $(WAVE_DIR)
	xrun -compile $(COMP_FLAGS)

run: compile
	xrun $(COMP_FLAGS) $(RUN_FLAGS) rob_tb_top

endif

#==============================================================================
# Test targets
#==============================================================================
test_basic:
	$(MAKE) run TEST=rob_basic_test

test_ooo_wb:
	$(MAKE) run TEST=rob_ooo_wb_test

test_fill_drain:
	$(MAKE) run TEST=rob_fill_drain_test

test_branch_mispredict:
	$(MAKE) run TEST=rob_branch_mispredict_test

test_exception:
	$(MAKE) run TEST=rob_exception_test

test_partial_dispatch:
	$(MAKE) run TEST=rob_partial_dispatch_test

test_csr_stall:
	$(MAKE) run TEST=rob_csr_stall_test

test_unique_instr:
	$(MAKE) run TEST=rob_unique_instr_test

test_stress:
	$(MAKE) run TEST=rob_stress_test VERBOSITY=UVM_LOW

test_regression:
	$(MAKE) run TEST=rob_regression_test VERBOSITY=UVM_LOW

#--- Run all individual tests ---
run_all: test_basic test_ooo_wb test_fill_drain test_branch_mispredict \
         test_exception test_partial_dispatch test_csr_stall \
         test_unique_instr test_stress

#--- Coverage merge (VCS) ---
ifeq ($(SIMULATOR),vcs)
merge_cov:
	urg -dir $(COV_DIR)/rob_cov.vdb -report $(COV_DIR)/report
endif

#==============================================================================
# Utilities
#==============================================================================
clean:
	rm -rf simv simv.daidir csrc work
	rm -rf $(LOG_DIR) $(COV_DIR) $(WAVE_DIR)
	rm -rf xcelium.d .simvision
	rm -rf transcript modelsim.ini
	rm -rf *.vcd *.vpd *.fsdb *.log
	rm -rf DVEfiles urgReport
	rm -rf INCA_libs

.PHONY: compile run clean run_all merge_cov \
        test_basic test_ooo_wb test_fill_drain test_branch_mispredict \
        test_exception test_partial_dispatch test_csr_stall \
        test_unique_instr test_stress test_regression
