//==============================================================================
// ROB Agent
// Contains driver, monitor, and sequencer for the ROB
//==============================================================================

class rob_agent extends uvm_agent;

  `uvm_component_utils(rob_agent)

  rob_driver    drv;
  rob_monitor   mon;
  uvm_sequencer #(rob_seq_item) sqr;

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

    mon = rob_monitor::type_id::create("mon", this);

    if (get_is_active() == UVM_ACTIVE) begin
      drv = rob_driver::type_id::create("drv", this);
      sqr = uvm_sequencer#(rob_seq_item)::type_id::create("sqr", this);
    end
  endfunction

  //============================================================================
  // Connect Phase
  //============================================================================
  virtual function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    if (get_is_active() == UVM_ACTIVE) begin
      drv.seq_item_port.connect(sqr.seq_item_export);
    end
  endfunction

endclass : rob_agent
