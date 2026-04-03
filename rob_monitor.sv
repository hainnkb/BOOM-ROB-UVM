//==============================================================================
// ROB Monitor
// Passively observes interface signals and broadcasts transactions
//==============================================================================

class rob_monitor extends uvm_monitor;

  `uvm_component_utils(rob_monitor)

  import rob_pkg::*;

  // Virtual interface
  virtual rob_if vif;

  // Analysis ports
  uvm_analysis_port #(rob_seq_item) dispatch_ap;   // Dispatch events
  uvm_analysis_port #(rob_seq_item) commit_ap;      // Commit events
  uvm_analysis_port #(rob_seq_item) writeback_ap;   // Writeback events
  uvm_analysis_port #(rob_seq_item) flush_ap;       // Flush/exception events
  uvm_analysis_port #(rob_seq_item) status_ap;      // Status changes (empty/full/etc)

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
      `uvm_fatal("NOVIF", "Virtual interface not set for rob_monitor")

    dispatch_ap  = new("dispatch_ap", this);
    commit_ap    = new("commit_ap", this);
    writeback_ap = new("writeback_ap", this);
    flush_ap     = new("flush_ap", this);
    status_ap    = new("status_ap", this);
  endfunction

  //============================================================================
  // Run Phase - Fork multiple monitors
  //============================================================================
  virtual task run_phase(uvm_phase phase);
    @(posedge vif.rst_n);
    repeat(2) @(posedge vif.clk);

    fork
      monitor_dispatch();
      monitor_commit();
      monitor_writeback();
      monitor_flush();
      monitor_status();
    join
  endtask

  //============================================================================
  // Monitor Dispatch
  //============================================================================
  virtual task monitor_dispatch();
    rob_seq_item txn;
    int w;

    forever begin
      @(posedge vif.clk);
      if (vif.enq_valids != '0) begin
        txn = rob_seq_item::type_id::create("dispatch_txn");
        txn.txn_type = ROB_TXN_DISPATCH;
        txn.enq_valids = vif.enq_valids;
        txn.enq_partial_stall = vif.enq_partial_stall;
        txn.xcpt_fetch_pc = vif.xcpt_fetch_pc;

        for (w = 0; w < CORE_WIDTH; w++) begin
          if (vif.enq_valids[w]) begin
            txn.enq_rob_idx[w]     = vif.enq_uops[w].rob_idx;
            txn.enq_br_mask[w]     = vif.enq_uops[w].br_mask;
            txn.enq_ftq_idx[w]     = vif.enq_uops[w].ftq_idx;
            txn.enq_uses_ldq[w]    = vif.enq_uops[w].uses_ldq;
            txn.enq_uses_stq[w]    = vif.enq_uops[w].uses_stq;
            txn.enq_starts_bsy[w]  = vif.enq_uops[w].starts_bsy;
            txn.enq_starts_unsafe[w] = vif.enq_uops[w].starts_unsafe;
            txn.enq_exception[w]   = vif.enq_uops[w].exception;
            txn.enq_is_unique[w]   = vif.enq_uops[w].is_unique;
            txn.enq_dst_rtype[w]   = vif.enq_uops[w].dst_rtype;
            txn.enq_pdst[w]        = vif.enq_uops[w].pdst;
            txn.enq_stale_pdst[w]  = vif.enq_uops[w].stale_pdst;
            txn.enq_ldst[w]        = vif.enq_uops[w].ldst;
          end
        end

        // Capture ROB state at this point
        txn.resp_rob_tail_idx = vif.rob_tail_idx;
        txn.resp_rob_head_idx = vif.rob_head_idx;
        txn.resp_rob_pnr_idx  = vif.rob_pnr_idx;
        txn.resp_empty        = vif.empty;
        txn.resp_ready        = vif.ready;

        dispatch_ap.write(txn);
        `uvm_info("MON", $sformatf("Dispatch observed: enq_valids=0b%0b tail_idx=%0d",
                  txn.enq_valids, txn.resp_rob_tail_idx), UVM_HIGH)
      end
    end
  endtask

  //============================================================================
  // Monitor Commit
  //============================================================================
  virtual task monitor_commit();
    rob_seq_item txn;
    int w;

    forever begin
      @(posedge vif.clk);
      if (vif.commit.valids != '0) begin
        txn = rob_seq_item::type_id::create("commit_txn");
        txn.txn_type = ROB_TXN_DISPATCH; // reuse, but distinguish via analysis port

        txn.resp_commit_valids      = vif.commit.valids;
        txn.resp_commit_arch_valids = vif.commit.arch_valids;
        txn.resp_rob_head_idx       = vif.rob_head_idx;
        txn.resp_rob_tail_idx       = vif.rob_tail_idx;

        commit_ap.write(txn);
        `uvm_info("MON", $sformatf("Commit observed: valids=0b%0b head_idx=%0d",
                  vif.commit.valids, vif.rob_head_idx), UVM_HIGH)
      end
    end
  endtask

  //============================================================================
  // Monitor Writeback
  //============================================================================
  virtual task monitor_writeback();
    rob_seq_item txn;
    int i;

    forever begin
      @(posedge vif.clk);
      for (i = 0; i < NUM_WAKEUP_PORTS; i++) begin
        if (vif.wb_resps[i].valid) begin
          txn = rob_seq_item::type_id::create("wb_txn");
          txn.txn_type    = ROB_TXN_WRITEBACK;
          txn.wb_port_idx = i;
          txn.wb_rob_idx  = vif.wb_resps[i].uop.rob_idx;
          txn.wb_data     = vif.wb_resps[i].data;
          txn.wb_predicated = vif.wb_resps[i].predicated;

          writeback_ap.write(txn);
          `uvm_info("MON", $sformatf("Writeback observed: port=%0d rob_idx=%0d",
                    i, txn.wb_rob_idx), UVM_HIGH)
        end
      end
    end
  endtask

  //============================================================================
  // Monitor Flush/Exception
  //============================================================================
  virtual task monitor_flush();
    rob_seq_item txn;

    forever begin
      @(posedge vif.clk);

      // Monitor flush
      if (vif.flush.valid) begin
        txn = rob_seq_item::type_id::create("flush_txn");
        txn.txn_type = ROB_TXN_EXCEPTION;
        txn.resp_flush_valid = 1'b1;
        txn.resp_flush_typ   = vif.flush.flush_typ;
        txn.resp_rollback    = vif.rollback;

        flush_ap.write(txn);
        `uvm_info("MON", $sformatf("Flush observed: typ=%0d rollback=%0b",
                  vif.flush.flush_typ, vif.rollback), UVM_MEDIUM)
      end

      // Monitor com_xcpt
      if (vif.com_xcpt.valid) begin
        txn = rob_seq_item::type_id::create("xcpt_txn");
        txn.txn_type = ROB_TXN_EXCEPTION;
        txn.resp_com_xcpt_valid = 1'b1;
        txn.xcpt_cause = vif.com_xcpt.cause;

        flush_ap.write(txn);
        `uvm_info("MON", $sformatf("Exception committed: cause=0x%0h",
                  vif.com_xcpt.cause), UVM_MEDIUM)
      end
    end
  endtask

  //============================================================================
  // Monitor Status (empty, ready, flush_frontend)
  //============================================================================
  virtual task monitor_status();
    rob_seq_item txn;
    logic prev_empty = 1'b1;
    logic prev_ready = 1'b0;
    logic prev_flush_frontend = 1'b0;

    forever begin
      @(posedge vif.clk);

      // Only broadcast on change
      if (vif.empty !== prev_empty || vif.ready !== prev_ready ||
          vif.flush_frontend !== prev_flush_frontend) begin
        txn = rob_seq_item::type_id::create("status_txn");
        txn.txn_type = ROB_TXN_IDLE;
        txn.resp_empty          = vif.empty;
        txn.resp_ready          = vif.ready;
        txn.resp_flush_frontend = vif.flush_frontend;
        txn.resp_rob_head_idx   = vif.rob_head_idx;
        txn.resp_rob_tail_idx   = vif.rob_tail_idx;
        txn.resp_rob_pnr_idx    = vif.rob_pnr_idx;

        status_ap.write(txn);
      end

      prev_empty          = vif.empty;
      prev_ready          = vif.ready;
      prev_flush_frontend = vif.flush_frontend;
    end
  endtask

endclass : rob_monitor
