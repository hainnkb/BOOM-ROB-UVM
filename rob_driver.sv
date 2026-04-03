//==============================================================================
// ROB Driver
// Converts sequence items into pin-level activity on the ROB interface
//==============================================================================

class rob_driver extends uvm_driver #(rob_seq_item);

  `uvm_component_utils(rob_driver)

  import rob_pkg::*;

  // Virtual interface handle
  virtual rob_if vif;

  // Internal tracking
  logic [ROB_ADDR_SZ-1:0] next_expected_rob_idx;

  //============================================================================
  // Constructor
  //============================================================================
  function new(string name, uvm_component parent);
    super.new(name, parent);
    next_expected_rob_idx = 0;
  endfunction

  //============================================================================
  // Build Phase
  //============================================================================
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual rob_if)::get(this, "", "vif", vif))
      `uvm_fatal("NOVIF", "Virtual interface not set for rob_driver")
  endfunction

  //============================================================================
  // Run Phase
  //============================================================================
  virtual task run_phase(uvm_phase phase);
    rob_seq_item req;

    // Initialize all inputs to idle state
    reset_signals();

    // Wait for reset to complete
    @(posedge vif.rst_n);
    repeat(2) @(posedge vif.clk);

    forever begin
      seq_item_port.get_next_item(req);
      drive_transaction(req);
      seq_item_port.item_done();
    end
  endtask

  //============================================================================
  // Reset all input signals to safe defaults
  //============================================================================
  virtual task reset_signals();
    int i;

    @(posedge vif.clk);
    vif.enq_valids       <= '0;
    vif.enq_partial_stall <= 1'b0;
    vif.xcpt_fetch_pc    <= '0;

    // Clear branch update
    vif.brupdate.b2.valid      <= 1'b0;
    vif.brupdate.b2.mispredict <= 1'b0;
    vif.brupdate.b2.taken      <= 1'b0;
    vif.brupdate.resolve_mask  <= '0;
    vif.brupdate.mispredict_mask <= '0;

    // Clear writeback ports
    for (i = 0; i < NUM_WAKEUP_PORTS; i++) begin
      vif.wb_resps[i].valid <= 1'b0;
    end

    // Clear LSU signals
    for (i = 0; i < CORE_WIDTH; i++) begin
      vif.lsu_clr_bsy[i].valid <= 1'b0;
    end
    for (i = 0; i < LSU_WIDTH; i++) begin
      vif.lsu_clr_unsafe[i].valid <= 1'b0;
    end

    // Clear exceptions
    vif.lxcpt.valid     <= 1'b0;
    vif.csr_replay.valid <= 1'b0;

    // No stalls
    vif.csr_stall   <= 1'b0;
    vif.trace_stall <= 1'b0;

    vif.debug_tsc <= '0;
  endtask

  //============================================================================
  // Drive a single transaction
  //============================================================================
  virtual task drive_transaction(rob_seq_item txn);
    // First clear all one-shot signals
    clear_pulse_signals();

    case (txn.txn_type)
      ROB_TXN_DISPATCH:      drive_dispatch(txn);
      ROB_TXN_WRITEBACK:     drive_writeback(txn);
      ROB_TXN_BRANCH_UPDATE: drive_branch_update(txn);
      ROB_TXN_LSU_CLR_BSY:   drive_lsu_clr_bsy(txn);
      ROB_TXN_LSU_CLR_UNSAFE: drive_lsu_clr_unsafe(txn);
      ROB_TXN_EXCEPTION:     drive_exception(txn);
      ROB_TXN_CSR_REPLAY:    drive_csr_replay(txn);
      ROB_TXN_CSR_STALL:     drive_csr_stall(txn);
      ROB_TXN_IDLE:          drive_idle(txn);
      default: begin
        `uvm_warning("DRV", $sformatf("Unknown transaction type: %s", txn.txn_type.name()))
        @(posedge vif.clk);
      end
    endcase
  endtask

  //============================================================================
  // Clear one-shot signals
  //============================================================================
  virtual task clear_pulse_signals();
    int i;

    vif.enq_valids <= '0;
    vif.enq_partial_stall <= 1'b0;

    vif.brupdate.b2.valid      <= 1'b0;
    vif.brupdate.b2.mispredict <= 1'b0;

    for (i = 0; i < NUM_WAKEUP_PORTS; i++)
      vif.wb_resps[i].valid <= 1'b0;

    for (i = 0; i < CORE_WIDTH; i++)
      vif.lsu_clr_bsy[i].valid <= 1'b0;

    for (i = 0; i < LSU_WIDTH; i++)
      vif.lsu_clr_unsafe[i].valid <= 1'b0;

    vif.lxcpt.valid      <= 1'b0;
    vif.csr_replay.valid <= 1'b0;
  endtask

  //============================================================================
  // Drive Dispatch
  //============================================================================
  virtual task drive_dispatch(rob_seq_item txn);
    int w;

    @(posedge vif.clk);

    vif.enq_valids        <= txn.enq_valids;
    vif.enq_partial_stall <= txn.enq_partial_stall;
    vif.xcpt_fetch_pc     <= txn.xcpt_fetch_pc;

    for (w = 0; w < CORE_WIDTH; w++) begin
      if (txn.enq_valids[w]) begin
        vif.enq_uops[w].rob_idx        <= txn.enq_rob_idx[w];
        vif.enq_uops[w].br_mask        <= txn.enq_br_mask[w];
        vif.enq_uops[w].ftq_idx        <= txn.enq_ftq_idx[w];
        vif.enq_uops[w].is_fencei      <= txn.enq_is_fencei[w];
        vif.enq_uops[w].uses_ldq       <= txn.enq_uses_ldq[w];
        vif.enq_uops[w].uses_stq       <= txn.enq_uses_stq[w];
        vif.enq_uops[w].dst_rtype      <= txn.enq_dst_rtype[w];
        vif.enq_uops[w].ldst           <= txn.enq_ldst[w];
        vif.enq_uops[w].pdst           <= txn.enq_pdst[w];
        vif.enq_uops[w].stale_pdst     <= txn.enq_stale_pdst[w];
        vif.enq_uops[w].starts_bsy     <= txn.enq_starts_bsy[w];
        vif.enq_uops[w].starts_unsafe  <= txn.enq_starts_unsafe[w];
        vif.enq_uops[w].exception      <= txn.enq_exception[w];
        vif.enq_uops[w].is_unique      <= txn.enq_is_unique[w];
        vif.enq_uops[w].fp_val         <= txn.enq_fp_val[w];
      end
    end

    `uvm_info("DRV", $sformatf("Dispatch: enq_valids=0b%0b partial_stall=%0b",
              txn.enq_valids, txn.enq_partial_stall), UVM_HIGH)
  endtask

  //============================================================================
  // Drive Writeback
  //============================================================================
  virtual task drive_writeback(rob_seq_item txn);
    @(posedge vif.clk);

    vif.wb_resps[txn.wb_port_idx].valid           <= 1'b1;
    vif.wb_resps[txn.wb_port_idx].uop.rob_idx     <= txn.wb_rob_idx;
    vif.wb_resps[txn.wb_port_idx].data             <= txn.wb_data;
    vif.wb_resps[txn.wb_port_idx].predicated       <= txn.wb_predicated;
    vif.wb_resps[txn.wb_port_idx].fflags_valid     <= txn.wb_fflags_valid;
    vif.wb_resps[txn.wb_port_idx].fflags_bits      <= txn.wb_fflags_bits;

    `uvm_info("DRV", $sformatf("Writeback: port=%0d rob_idx=%0d",
              txn.wb_port_idx, txn.wb_rob_idx), UVM_HIGH)
  endtask

  //============================================================================
  // Drive Branch Update (mispredict/resolution)
  //============================================================================
  virtual task drive_branch_update(rob_seq_item txn);
    @(posedge vif.clk);

    vif.brupdate.b2.valid          <= 1'b1;
    vif.brupdate.b2.mispredict     <= txn.br_mispredict;
    vif.brupdate.b2.taken          <= txn.br_taken;
    vif.brupdate.b2.uop.rob_idx   <= txn.br_rob_idx;
    vif.brupdate.b2.uop.br_mask   <= txn.enq_br_mask[0];
    vif.brupdate.resolve_mask      <= txn.br_resolve_mask;
    vif.brupdate.mispredict_mask   <= txn.br_mispredict_mask;

    `uvm_info("DRV", $sformatf("Branch Update: mispredict=%0b rob_idx=%0d",
              txn.br_mispredict, txn.br_rob_idx), UVM_HIGH)
  endtask

  //============================================================================
  // Drive LSU Clear Busy
  //============================================================================
  virtual task drive_lsu_clr_bsy(rob_seq_item txn);
    @(posedge vif.clk);

    vif.lsu_clr_bsy[txn.lsu_clr_port].valid <= 1'b1;
    vif.lsu_clr_bsy[txn.lsu_clr_port].bits  <= txn.lsu_clr_rob_idx;

    `uvm_info("DRV", $sformatf("LSU Clr Busy: port=%0d rob_idx=%0d",
              txn.lsu_clr_port, txn.lsu_clr_rob_idx), UVM_HIGH)
  endtask

  //============================================================================
  // Drive LSU Clear Unsafe
  //============================================================================
  virtual task drive_lsu_clr_unsafe(rob_seq_item txn);
    @(posedge vif.clk);

    vif.lsu_clr_unsafe[0].valid <= 1'b1;
    vif.lsu_clr_unsafe[0].bits  <= txn.lsu_clr_rob_idx;

    `uvm_info("DRV", $sformatf("LSU Clr Unsafe: rob_idx=%0d", txn.lsu_clr_rob_idx), UVM_HIGH)
  endtask

  //============================================================================
  // Drive Exception from LSU
  //============================================================================
  virtual task drive_exception(rob_seq_item txn);
    @(posedge vif.clk);

    vif.lxcpt.valid         <= 1'b1;
    vif.lxcpt.uop.rob_idx  <= txn.xcpt_rob_idx;
    vif.lxcpt.cause         <= txn.xcpt_cause;
    vif.lxcpt.badvaddr      <= txn.xcpt_badvaddr;

    `uvm_info("DRV", $sformatf("Exception: rob_idx=%0d cause=0x%0h",
              txn.xcpt_rob_idx, txn.xcpt_cause), UVM_HIGH)
  endtask

  //============================================================================
  // Drive CSR Replay
  //============================================================================
  virtual task drive_csr_replay(rob_seq_item txn);
    @(posedge vif.clk);

    vif.csr_replay.valid        <= 1'b1;
    vif.csr_replay.uop.rob_idx <= txn.xcpt_rob_idx;
    vif.csr_replay.cause        <= MINI_EXCEPTION_CSR_REPLAY;
    vif.csr_replay.badvaddr     <= '0;

    `uvm_info("DRV", $sformatf("CSR Replay: rob_idx=%0d", txn.xcpt_rob_idx), UVM_HIGH)
  endtask

  //============================================================================
  // Drive CSR Stall
  //============================================================================
  virtual task drive_csr_stall(rob_seq_item txn);
    @(posedge vif.clk);
    vif.csr_stall <= 1'b1;

    // Stall for a few cycles then release
    repeat($urandom_range(1, 5)) @(posedge vif.clk);
    vif.csr_stall <= 1'b0;

    `uvm_info("DRV", "CSR Stall asserted/deasserted", UVM_HIGH)
  endtask

  //============================================================================
  // Idle cycle
  //============================================================================
  virtual task drive_idle(rob_seq_item txn);
    @(posedge vif.clk);
    // All signals already cleared by clear_pulse_signals
    `uvm_info("DRV", "Idle cycle", UVM_DEBUG)
  endtask

endclass : rob_driver
