//==============================================================================
// ROB UVM Environment
// Top-level environment connecting agent, scoreboard, and coverage
//==============================================================================

class rob_env extends uvm_env;

  `uvm_component_utils(rob_env)

  import rob_pkg::*;

  //============================================================================
  // Components
  //============================================================================
  rob_agent      agt;
  rob_scoreboard scb;
  rob_coverage   cov;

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

    agt = rob_agent::type_id::create("agt", this);
    agt.is_active = UVM_ACTIVE;

    scb = rob_scoreboard::type_id::create("scb", this);
    cov = rob_coverage::type_id::create("cov", this);
  endfunction

  //============================================================================
  // Connect Phase
  //============================================================================
  virtual function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);

    // Connect monitor analysis ports to scoreboard
    agt.mon.dispatch_ap.connect(scb.dispatch_imp);
    agt.mon.commit_ap.connect(scb.commit_imp);
    agt.mon.writeback_ap.connect(scb.writeback_imp);
    agt.mon.flush_ap.connect(scb.flush_imp);
    agt.mon.status_ap.connect(scb.status_imp);

    // Connect monitor to coverage (use dispatch for transaction-based coverage)
    agt.mon.dispatch_ap.connect(cov.analysis_export);
  endfunction

endclass : rob_env
