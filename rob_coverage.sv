//==============================================================================
// ROB Functional Coverage
// Covers key microarchitectural behaviors of the BOOM ROB
//==============================================================================

class rob_coverage extends uvm_subscriber #(rob_seq_item);

  `uvm_component_utils(rob_coverage)

  import rob_pkg::*;

  // Virtual interface for sampling DUT signals directly
  virtual rob_if vif;

  //============================================================================
  // Covergroups
  //============================================================================

  //--- ROB Pointer State ---
  covergroup cg_rob_pointers @(posedge vif.clk);
    option.per_instance = 1;
    option.name = "cg_rob_pointers";

    cp_head: coverpoint vif.rob_head_idx {
      bins low    = {[0:NUM_ROB_ENTRIES/4-1]};
      bins mid_lo = {[NUM_ROB_ENTRIES/4:NUM_ROB_ENTRIES/2-1]};
      bins mid_hi = {[NUM_ROB_ENTRIES/2:3*NUM_ROB_ENTRIES/4-1]};
      bins high   = {[3*NUM_ROB_ENTRIES/4:NUM_ROB_ENTRIES-1]};
    }

    cp_tail: coverpoint vif.rob_tail_idx {
      bins low    = {[0:NUM_ROB_ENTRIES/4-1]};
      bins mid_lo = {[NUM_ROB_ENTRIES/4:NUM_ROB_ENTRIES/2-1]};
      bins mid_hi = {[NUM_ROB_ENTRIES/2:3*NUM_ROB_ENTRIES/4-1]};
      bins high   = {[3*NUM_ROB_ENTRIES/4:NUM_ROB_ENTRIES-1]};
    }

    cp_pnr: coverpoint vif.rob_pnr_idx {
      bins low    = {[0:NUM_ROB_ENTRIES/4-1]};
      bins mid_lo = {[NUM_ROB_ENTRIES/4:NUM_ROB_ENTRIES/2-1]};
      bins mid_hi = {[NUM_ROB_ENTRIES/2:3*NUM_ROB_ENTRIES/4-1]};
      bins high   = {[3*NUM_ROB_ENTRIES/4:NUM_ROB_ENTRIES-1]};
    }

    // Pointer wrap-around
    cx_head_tail: cross cp_head, cp_tail;
  endgroup

  //--- ROB Status Signals ---
  covergroup cg_rob_status @(posedge vif.clk);
    option.per_instance = 1;
    option.name = "cg_rob_status";

    cp_empty: coverpoint vif.empty;
    cp_ready: coverpoint vif.ready;
    cp_flush_frontend: coverpoint vif.flush_frontend;
    cp_rollback: coverpoint vif.rollback;

    cx_empty_ready: cross cp_empty, cp_ready;
  endgroup

  //--- Dispatch Coverage ---
  covergroup cg_dispatch @(posedge vif.clk);
    option.per_instance = 1;
    option.name = "cg_dispatch";

    cp_enq_valids: coverpoint vif.enq_valids {
      bins no_dispatch = {0};
      bins single[CORE_WIDTH] = {[1:2**CORE_WIDTH-2]};
      bins full_dispatch = {2**CORE_WIDTH-1};
    }

    cp_partial_stall: coverpoint vif.enq_partial_stall;

    cx_dispatch_stall: cross cp_enq_valids, cp_partial_stall {
      ignore_bins no_stall_on_no_dispatch = binsof(cp_enq_valids) intersect {0} &&
                                              binsof(cp_partial_stall) intersect {1};
    }
  endgroup

  //--- Commit Coverage ---
  covergroup cg_commit @(posedge vif.clk);
    option.per_instance = 1;
    option.name = "cg_commit";

    cp_commit_valids: coverpoint vif.commit.valids {
      bins no_commit = {0};
      bins partial[CORE_WIDTH] = {[1:2**CORE_WIDTH-2]};
      bins full_commit = {2**CORE_WIDTH-1};
    }

    cp_arch_valids: coverpoint vif.commit.arch_valids;

    cp_fflags_valid: coverpoint vif.commit.fflags_valid;
  endgroup

  //--- Flush/Exception Coverage ---
  covergroup cg_flush @(posedge vif.clk);
    option.per_instance = 1;
    option.name = "cg_flush";

    cp_flush_valid: coverpoint vif.flush.valid;

    cp_flush_typ: coverpoint vif.flush.flush_typ iff (vif.flush.valid) {
      bins typ_none    = {0};
      bins typ_xcpt    = {1};
      bins typ_refetch = {2};
      bins typ_eret    = {3};
      bins typ_next    = {4};
    }

    cp_com_xcpt: coverpoint vif.com_xcpt.valid;
  endgroup

  //--- Branch Resolution Coverage ---
  covergroup cg_branch @(posedge vif.clk);
    option.per_instance = 1;
    option.name = "cg_branch";

    cp_br_valid: coverpoint vif.brupdate.b2.valid;

    cp_br_mispredict: coverpoint vif.brupdate.b2.mispredict iff (vif.brupdate.b2.valid) {
      bins correct    = {0};
      bins mispredict = {1};
    }

    cp_br_taken: coverpoint vif.brupdate.b2.taken iff (vif.brupdate.b2.valid);
  endgroup

  //--- Writeback Coverage ---
  covergroup cg_writeback @(posedge vif.clk);
    option.per_instance = 1;
    option.name = "cg_writeback";

    cp_wb_count: coverpoint count_active_wb() {
      bins zero   = {0};
      bins one    = {1};
      bins two    = {2};
      bins multi  = {[3:NUM_WAKEUP_PORTS]};
    }
  endgroup

  //--- CSR/LSU Interaction ---
  covergroup cg_interactions @(posedge vif.clk);
    option.per_instance = 1;
    option.name = "cg_interactions";

    cp_csr_stall: coverpoint vif.csr_stall;
    cp_trace_stall: coverpoint vif.trace_stall;
    cp_lxcpt: coverpoint vif.lxcpt.valid;
    cp_csr_replay: coverpoint vif.csr_replay.valid;
    cp_load_at_head: coverpoint vif.com_load_is_at_rob_head;

    // Important: stall during commit attempt
    cx_stall_commit: cross cp_csr_stall, cp_csr_replay;
  endgroup

  //--- Corner Cases ---
  covergroup cg_corner_cases @(posedge vif.clk);
    option.per_instance = 1;
    option.name = "cg_corner_cases";

    // Dispatch and commit in same cycle
    cp_simultaneous: coverpoint (vif.enq_valids != '0 && vif.commit.valids != '0) {
      bins no_simultaneous  = {0};
      bins yes_simultaneous = {1};
    }

    // Dispatch when ROB is near full
    cp_near_full: coverpoint (
      (vif.rob_tail_idx > vif.rob_head_idx) ?
        (NUM_ROB_ENTRIES - (vif.rob_tail_idx - vif.rob_head_idx)) :
        (vif.rob_head_idx - vif.rob_tail_idx)
    ) iff (vif.enq_valids != '0) {
      bins plenty    = {[NUM_ROB_ENTRIES/2:NUM_ROB_ENTRIES-1]};
      bins moderate  = {[CORE_WIDTH*2:NUM_ROB_ENTRIES/2-1]};
      bins tight     = {[1:CORE_WIDTH*2-1]};
    }

    // Branch mispredict with pending exceptions
    cp_mispredict_with_xcpt: coverpoint (
      vif.brupdate.b2.mispredict && vif.flush_frontend
    ) {
      bins normal = {0};
      bins stress = {1};
    }
  endgroup

  //============================================================================
  // Helper function
  //============================================================================
  function int count_active_wb();
    int cnt = 0;
    for (int i = 0; i < NUM_WAKEUP_PORTS; i++)
      if (vif.wb_resps[i].valid) cnt++;
    return cnt;
  endfunction

  //============================================================================
  // Constructor
  //============================================================================
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  //============================================================================
  // Build Phase
  //============================================================================
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual rob_if)::get(this, "", "vif", vif))
      `uvm_fatal("NOVIF", "Virtual interface not set for rob_coverage")

    cg_rob_pointers  = new();
    cg_rob_status    = new();
    cg_dispatch      = new();
    cg_commit        = new();
    cg_flush         = new();
    cg_branch        = new();
    cg_writeback     = new();
    cg_interactions  = new();
    cg_corner_cases  = new();
  endfunction

  //============================================================================
  // Write (from analysis port - required by uvm_subscriber)
  //============================================================================
  virtual function void write(rob_seq_item t);
    // Covergroups are sampled by clock edge, not by transaction
    // This function can be used for transaction-based coverage if needed
  endfunction

  //============================================================================
  // Report Phase
  //============================================================================
  virtual function void report_phase(uvm_phase phase);
    `uvm_info("COV", "================================================", UVM_LOW)
    `uvm_info("COV", "       ROB COVERAGE SUMMARY", UVM_LOW)
    `uvm_info("COV", "================================================", UVM_LOW)
    `uvm_info("COV", $sformatf("  Pointers     : %.1f%%", cg_rob_pointers.get_coverage()), UVM_LOW)
    `uvm_info("COV", $sformatf("  Status       : %.1f%%", cg_rob_status.get_coverage()), UVM_LOW)
    `uvm_info("COV", $sformatf("  Dispatch     : %.1f%%", cg_dispatch.get_coverage()), UVM_LOW)
    `uvm_info("COV", $sformatf("  Commit       : %.1f%%", cg_commit.get_coverage()), UVM_LOW)
    `uvm_info("COV", $sformatf("  Flush        : %.1f%%", cg_flush.get_coverage()), UVM_LOW)
    `uvm_info("COV", $sformatf("  Branch       : %.1f%%", cg_branch.get_coverage()), UVM_LOW)
    `uvm_info("COV", $sformatf("  Writeback    : %.1f%%", cg_writeback.get_coverage()), UVM_LOW)
    `uvm_info("COV", $sformatf("  Interactions : %.1f%%", cg_interactions.get_coverage()), UVM_LOW)
    `uvm_info("COV", $sformatf("  Corner Cases : %.1f%%", cg_corner_cases.get_coverage()), UVM_LOW)
    `uvm_info("COV", "================================================", UVM_LOW)
  endfunction

endclass : rob_coverage
