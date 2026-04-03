//==============================================================================
// ROB UVM Tests
// Each test class runs a specific verification scenario
//==============================================================================

//==============================================================================
// Base Test
//==============================================================================
class rob_base_test extends uvm_test;

  `uvm_component_utils(rob_base_test)

  import rob_pkg::*;

  rob_env env;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = rob_env::type_id::create("env", this);
  endfunction

  virtual function void end_of_elaboration_phase(uvm_phase phase);
    super.end_of_elaboration_phase(phase);
    uvm_top.print_topology();
  endfunction

  virtual task run_phase(uvm_phase phase);
    phase.raise_objection(this, "rob_base_test");
    `uvm_info("TEST", "Base test - no sequence run", UVM_LOW)
    #100ns;
    phase.drop_objection(this, "rob_base_test");
  endtask

endclass

//==============================================================================
// Test 1: Basic Dispatch and Commit
//==============================================================================
class rob_basic_test extends rob_base_test;

  `uvm_component_utils(rob_basic_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual task run_phase(uvm_phase phase);
    rob_basic_dispatch_commit_seq seq;

    phase.raise_objection(this, "rob_basic_test");
    `uvm_info("TEST", "========== Running Basic Dispatch/Commit Test ==========", UVM_LOW)

    seq = rob_basic_dispatch_commit_seq::type_id::create("seq");
    seq.num_rows = 15;
    seq.start(env.agt.sqr);

    #200ns;
    phase.drop_objection(this, "rob_basic_test");
  endtask

endclass

//==============================================================================
// Test 2: Out-of-Order Writeback
//==============================================================================
class rob_ooo_wb_test extends rob_base_test;

  `uvm_component_utils(rob_ooo_wb_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual task run_phase(uvm_phase phase);
    rob_ooo_writeback_seq seq;

    phase.raise_objection(this, "rob_ooo_wb_test");
    `uvm_info("TEST", "========== Running OoO Writeback Test ==========", UVM_LOW)

    seq = rob_ooo_writeback_seq::type_id::create("seq");
    seq.start(env.agt.sqr);

    #200ns;
    phase.drop_objection(this, "rob_ooo_wb_test");
  endtask

endclass

//==============================================================================
// Test 3: ROB Full/Empty
//==============================================================================
class rob_fill_drain_test extends rob_base_test;

  `uvm_component_utils(rob_fill_drain_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual task run_phase(uvm_phase phase);
    rob_fill_drain_seq seq;

    phase.raise_objection(this, "rob_fill_drain_test");
    `uvm_info("TEST", "========== Running Fill/Drain Test ==========", UVM_LOW)

    seq = rob_fill_drain_seq::type_id::create("seq");
    seq.start(env.agt.sqr);

    #500ns;
    phase.drop_objection(this, "rob_fill_drain_test");
  endtask

endclass

//==============================================================================
// Test 4: Branch Mispredict
//==============================================================================
class rob_branch_mispredict_test extends rob_base_test;

  `uvm_component_utils(rob_branch_mispredict_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual task run_phase(uvm_phase phase);
    rob_branch_mispredict_seq seq;

    phase.raise_objection(this, "rob_branch_mispredict_test");
    `uvm_info("TEST", "========== Running Branch Mispredict Test ==========", UVM_LOW)

    seq = rob_branch_mispredict_seq::type_id::create("seq");
    seq.start(env.agt.sqr);

    #500ns;
    phase.drop_objection(this, "rob_branch_mispredict_test");
  endtask

endclass

//==============================================================================
// Test 5: Exception Handling
//==============================================================================
class rob_exception_test extends rob_base_test;

  `uvm_component_utils(rob_exception_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual task run_phase(uvm_phase phase);
    rob_exception_seq seq;

    phase.raise_objection(this, "rob_exception_test");
    `uvm_info("TEST", "========== Running Exception Test ==========", UVM_LOW)

    seq = rob_exception_seq::type_id::create("seq");
    seq.start(env.agt.sqr);

    #500ns;
    phase.drop_objection(this, "rob_exception_test");
  endtask

endclass

//==============================================================================
// Test 6: Partial Dispatch
//==============================================================================
class rob_partial_dispatch_test extends rob_base_test;

  `uvm_component_utils(rob_partial_dispatch_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual task run_phase(uvm_phase phase);
    rob_partial_dispatch_seq seq;

    phase.raise_objection(this, "rob_partial_dispatch_test");
    `uvm_info("TEST", "========== Running Partial Dispatch Test ==========", UVM_LOW)

    seq = rob_partial_dispatch_seq::type_id::create("seq");
    seq.start(env.agt.sqr);

    #300ns;
    phase.drop_objection(this, "rob_partial_dispatch_test");
  endtask

endclass

//==============================================================================
// Test 7: CSR Stall
//==============================================================================
class rob_csr_stall_test extends rob_base_test;

  `uvm_component_utils(rob_csr_stall_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual task run_phase(uvm_phase phase);
    rob_csr_stall_seq seq;

    phase.raise_objection(this, "rob_csr_stall_test");
    `uvm_info("TEST", "========== Running CSR Stall Test ==========", UVM_LOW)

    seq = rob_csr_stall_seq::type_id::create("seq");
    seq.start(env.agt.sqr);

    #300ns;
    phase.drop_objection(this, "rob_csr_stall_test");
  endtask

endclass

//==============================================================================
// Test 8: Unique Instruction (wait_till_empty)
//==============================================================================
class rob_unique_instr_test extends rob_base_test;

  `uvm_component_utils(rob_unique_instr_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual task run_phase(uvm_phase phase);
    rob_unique_instr_seq seq;

    phase.raise_objection(this, "rob_unique_instr_test");
    `uvm_info("TEST", "========== Running Unique Instruction Test ==========", UVM_LOW)

    seq = rob_unique_instr_seq::type_id::create("seq");
    seq.start(env.agt.sqr);

    #500ns;
    phase.drop_objection(this, "rob_unique_instr_test");
  endtask

endclass

//==============================================================================
// Test 9: Stress Test
//==============================================================================
class rob_stress_test extends rob_base_test;

  `uvm_component_utils(rob_stress_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual task run_phase(uvm_phase phase);
    rob_stress_seq seq;

    phase.raise_objection(this, "rob_stress_test");
    `uvm_info("TEST", "========== Running Stress Test ==========", UVM_LOW)

    seq = rob_stress_seq::type_id::create("seq");
    seq.num_transactions = 1000;
    seq.start(env.agt.sqr);

    #2000ns;
    phase.drop_objection(this, "rob_stress_test");
  endtask

endclass

//==============================================================================
// Test 10: Regression (runs all sequences back-to-back)
//==============================================================================
class rob_regression_test extends rob_base_test;

  `uvm_component_utils(rob_regression_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  virtual task run_phase(uvm_phase phase);
    rob_basic_dispatch_commit_seq basic_seq;
    rob_ooo_writeback_seq         ooo_seq;
    rob_fill_drain_seq            fill_seq;
    rob_branch_mispredict_seq     br_seq;
    rob_exception_seq             xcpt_seq;
    rob_partial_dispatch_seq      partial_seq;
    rob_csr_stall_seq             stall_seq;
    rob_unique_instr_seq          unique_seq;
    rob_stress_seq                stress_seq;

    phase.raise_objection(this, "rob_regression_test");
    `uvm_info("TEST", "========== Running Full Regression ==========", UVM_LOW)

    basic_seq = rob_basic_dispatch_commit_seq::type_id::create("basic_seq");
    basic_seq.start(env.agt.sqr);
    #100ns;

    ooo_seq = rob_ooo_writeback_seq::type_id::create("ooo_seq");
    ooo_seq.start(env.agt.sqr);
    #100ns;

    fill_seq = rob_fill_drain_seq::type_id::create("fill_seq");
    fill_seq.start(env.agt.sqr);
    #100ns;

    br_seq = rob_branch_mispredict_seq::type_id::create("br_seq");
    br_seq.start(env.agt.sqr);
    #100ns;

    xcpt_seq = rob_exception_seq::type_id::create("xcpt_seq");
    xcpt_seq.start(env.agt.sqr);
    #100ns;

    partial_seq = rob_partial_dispatch_seq::type_id::create("partial_seq");
    partial_seq.start(env.agt.sqr);
    #100ns;

    stall_seq = rob_csr_stall_seq::type_id::create("stall_seq");
    stall_seq.start(env.agt.sqr);
    #100ns;

    unique_seq = rob_unique_instr_seq::type_id::create("unique_seq");
    unique_seq.start(env.agt.sqr);
    #100ns;

    stress_seq = rob_stress_seq::type_id::create("stress_seq");
    stress_seq.num_transactions = 500;
    stress_seq.start(env.agt.sqr);

    #1000ns;
    `uvm_info("TEST", "========== Regression Complete ==========", UVM_LOW)
    phase.drop_objection(this, "rob_regression_test");
  endtask

endclass
