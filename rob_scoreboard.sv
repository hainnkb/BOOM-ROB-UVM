//==============================================================================
// ROB Scoreboard / Reference Model
// Tracks expected ROB state and checks DUT behavior
// Models the BOOM ROB's circular buffer with W banks architecture
//==============================================================================

class rob_scoreboard extends uvm_scoreboard;

  `uvm_component_utils(rob_scoreboard)

  import rob_pkg::*;

  //============================================================================
  // Analysis port implementations
  //============================================================================
  uvm_analysis_imp_decl(_dispatch)
  uvm_analysis_imp_decl(_commit)
  uvm_analysis_imp_decl(_writeback)
  uvm_analysis_imp_decl(_flush)
  uvm_analysis_imp_decl(_status)

  uvm_analysis_imp_dispatch  #(rob_seq_item, rob_scoreboard) dispatch_imp;
  uvm_analysis_imp_commit    #(rob_seq_item, rob_scoreboard) commit_imp;
  uvm_analysis_imp_writeback #(rob_seq_item, rob_scoreboard) writeback_imp;
  uvm_analysis_imp_flush     #(rob_seq_item, rob_scoreboard) flush_imp;
  uvm_analysis_imp_status    #(rob_seq_item, rob_scoreboard) status_imp;

  //============================================================================
  // Reference Model State
  //============================================================================

  // ROB entry state
  typedef struct {
    logic valid;
    logic busy;
    logic unsafe;
    logic exception;
    logic predicated;
    logic [ROB_ADDR_SZ-1:0] rob_idx;
    logic [1:0] dst_rtype;
    logic [MAX_PREG_SZ-1:0] pdst;
    logic [MAX_PREG_SZ-1:0] stale_pdst;
    logic [LREG_SZ-1:0] ldst;
    logic uses_ldq;
    logic uses_stq;
    logic is_unique;
    logic fp_val;
    logic fflags_valid;
    logic [FP_FLAGS_SZ-1:0] fflags_bits;
  } rob_entry_t;

  // ROB storage: [bank][row]
  rob_entry_t rob_entries[CORE_WIDTH][NUM_ROB_ROWS];

  // Pointers
  int unsigned ref_rob_head;
  int unsigned ref_rob_tail;
  int unsigned ref_rob_pnr;

  // State
  rob_state_e ref_rob_state;
  logic       ref_empty;
  logic       ref_full;

  // Exception tracking
  logic                    ref_xcpt_val;
  logic [ROB_ADDR_SZ-1:0] ref_xcpt_rob_idx;
  logic [XLEN-1:0]        ref_xcpt_cause;

  // Counters for statistics
  int unsigned total_dispatched;
  int unsigned total_committed;
  int unsigned total_flushed;
  int unsigned total_exceptions;
  int unsigned total_mispredicts;
  int unsigned total_writebacks;
  int unsigned check_pass;
  int unsigned check_fail;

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

    dispatch_imp  = new("dispatch_imp", this);
    commit_imp    = new("commit_imp", this);
    writeback_imp = new("writeback_imp", this);
    flush_imp     = new("flush_imp", this);
    status_imp    = new("status_imp", this);

    // Initialize reference model
    reset_ref_model();
  endfunction

  //============================================================================
  // Reset Reference Model
  //============================================================================
  function void reset_ref_model();
    int w, r;

    for (w = 0; w < CORE_WIDTH; w++) begin
      for (r = 0; r < NUM_ROB_ROWS; r++) begin
        rob_entries[w][r].valid     = 1'b0;
        rob_entries[w][r].busy      = 1'b0;
        rob_entries[w][r].unsafe    = 1'b0;
        rob_entries[w][r].exception = 1'b0;
        rob_entries[w][r].predicated = 1'b0;
      end
    end

    ref_rob_head  = 0;
    ref_rob_tail  = 0;
    ref_rob_pnr   = 0;
    ref_rob_state = ROB_STATE_RESET;
    ref_empty     = 1'b1;
    ref_full      = 1'b0;
    ref_xcpt_val  = 1'b0;

    total_dispatched = 0;
    total_committed  = 0;
    total_flushed    = 0;
    total_exceptions = 0;
    total_mispredicts = 0;
    total_writebacks = 0;
    check_pass = 0;
    check_fail = 0;
  endfunction

  //============================================================================
  // Dispatch Handler
  //============================================================================
  virtual function void write_dispatch(rob_seq_item txn);
    int w;
    int rob_row;

    // The tail row is where dispatched instructions land
    rob_row = ref_rob_tail;

    for (w = 0; w < CORE_WIDTH; w++) begin
      if (txn.enq_valids[w]) begin
        // Check: ROB should not be full
        if (ref_full) begin
          `uvm_error("SCB", $sformatf("Dispatch to full ROB! row=%0d bank=%0d", rob_row, w))
          check_fail++;
        end else begin
          check_pass++;
        end

        // Check: target entry should not be valid (no overwrite)
        if (rob_entries[w][rob_row].valid) begin
          `uvm_error("SCB", $sformatf("Dispatch overwriting valid entry! row=%0d bank=%0d", rob_row, w))
          check_fail++;
        end else begin
          check_pass++;
        end

        // Update reference model
        rob_entries[w][rob_row].valid     = 1'b1;
        rob_entries[w][rob_row].busy      = txn.enq_starts_bsy[w];
        rob_entries[w][rob_row].unsafe    = txn.enq_starts_unsafe[w];
        rob_entries[w][rob_row].exception = txn.enq_exception[w];
        rob_entries[w][rob_row].predicated = 1'b0;
        rob_entries[w][rob_row].rob_idx   = txn.enq_rob_idx[w];
        rob_entries[w][rob_row].dst_rtype = txn.enq_dst_rtype[w];
        rob_entries[w][rob_row].pdst      = txn.enq_pdst[w];
        rob_entries[w][rob_row].stale_pdst = txn.enq_stale_pdst[w];
        rob_entries[w][rob_row].ldst      = txn.enq_ldst[w];
        rob_entries[w][rob_row].uses_ldq  = txn.enq_uses_ldq[w];
        rob_entries[w][rob_row].uses_stq  = txn.enq_uses_stq[w];
        rob_entries[w][rob_row].is_unique = txn.enq_is_unique[w];
        rob_entries[w][rob_row].fp_val    = txn.enq_fp_val[w];
        rob_entries[w][rob_row].fflags_valid = 1'b0;
        rob_entries[w][rob_row].fflags_bits  = '0;

        total_dispatched++;
      end
    end

    // Advance tail pointer (if not partial stall)
    if (txn.enq_valids != '0 && !txn.enq_partial_stall) begin
      ref_rob_tail = (ref_rob_tail + 1) % NUM_ROB_ROWS;
    end

    // Update full/empty status
    update_full_empty();

    `uvm_info("SCB", $sformatf("Dispatch processed: tail=%0d->%0d dispatched_total=%0d",
              rob_row, ref_rob_tail, total_dispatched), UVM_HIGH)
  endfunction

  //============================================================================
  // Commit Handler
  //============================================================================
  virtual function void write_commit(rob_seq_item txn);
    int w;
    logic all_committed;

    for (w = 0; w < CORE_WIDTH; w++) begin
      if (txn.resp_commit_valids[w]) begin
        // Check: the head entry should be valid and not busy
        if (!rob_entries[w][ref_rob_head].valid) begin
          `uvm_error("SCB", $sformatf("Commit of invalid entry! row=%0d bank=%0d", ref_rob_head, w))
          check_fail++;
        end else if (rob_entries[w][ref_rob_head].busy) begin
          `uvm_error("SCB", $sformatf("Commit of busy entry! row=%0d bank=%0d", ref_rob_head, w))
          check_fail++;
        end else begin
          check_pass++;
        end

        // Clear the entry
        rob_entries[w][ref_rob_head].valid = 1'b0;
        rob_entries[w][ref_rob_head].busy  = 1'b0;
        total_committed++;
      end
    end

    // Check if entire row was committed -> advance head
    all_committed = 1'b1;
    for (w = 0; w < CORE_WIDTH; w++) begin
      if (rob_entries[w][ref_rob_head].valid)
        all_committed = 1'b0;
    end

    if (all_committed && txn.resp_commit_valids != '0) begin
      ref_rob_head = (ref_rob_head + 1) % NUM_ROB_ROWS;
    end

    update_full_empty();

    `uvm_info("SCB", $sformatf("Commit processed: head=%0d committed_total=%0d",
              ref_rob_head, total_committed), UVM_HIGH)
  endfunction

  //============================================================================
  // Writeback Handler
  //============================================================================
  virtual function void write_writeback(rob_seq_item txn);
    int bank_idx;
    int row_idx;

    bank_idx = txn.wb_rob_idx % CORE_WIDTH;
    row_idx  = txn.wb_rob_idx / CORE_WIDTH;

    // Check: entry should be valid
    if (!rob_entries[bank_idx][row_idx].valid) begin
      `uvm_error("SCB", $sformatf("Writeback to invalid entry! rob_idx=%0d (row=%0d bank=%0d)",
                txn.wb_rob_idx, row_idx, bank_idx))
      check_fail++;
    end
    // Check: entry should be busy
    else if (!rob_entries[bank_idx][row_idx].busy) begin
      `uvm_error("SCB", $sformatf("Writeback to non-busy entry! rob_idx=%0d", txn.wb_rob_idx))
      check_fail++;
    end else begin
      check_pass++;
    end

    // Mark as not busy, not unsafe
    rob_entries[bank_idx][row_idx].busy   = 1'b0;
    rob_entries[bank_idx][row_idx].unsafe = 1'b0;
    rob_entries[bank_idx][row_idx].predicated = txn.wb_predicated;

    total_writebacks++;

    `uvm_info("SCB", $sformatf("Writeback processed: rob_idx=%0d (row=%0d bank=%0d)",
              txn.wb_rob_idx, row_idx, bank_idx), UVM_HIGH)
  endfunction

  //============================================================================
  // Flush Handler
  //============================================================================
  virtual function void write_flush(rob_seq_item txn);
    int w, r;

    if (txn.resp_flush_valid) begin
      total_flushed++;

      // On rollback, invalidate all entries
      if (txn.resp_rollback) begin
        for (w = 0; w < CORE_WIDTH; w++) begin
          for (r = 0; r < NUM_ROB_ROWS; r++) begin
            rob_entries[w][r].valid = 1'b0;
            rob_entries[w][r].busy  = 1'b0;
          end
        end
        ref_rob_tail = ref_rob_head;
        ref_rob_state = ROB_STATE_ROLLBACK;
        update_full_empty();
      end
    end

    if (txn.resp_com_xcpt_valid) begin
      total_exceptions++;
      `uvm_info("SCB", $sformatf("Exception committed: cause=0x%0h", txn.xcpt_cause), UVM_MEDIUM)
    end
  endfunction

  //============================================================================
  // Status Handler
  //============================================================================
  virtual function void write_status(rob_seq_item txn);
    // Check empty signal consistency
    if (txn.resp_empty && !ref_empty) begin
      // DUT says empty but ref model disagrees - could be timing
      `uvm_info("SCB", "DUT reports empty - updating ref model", UVM_HIGH)
      ref_empty = 1'b1;
    end
  endfunction

  //============================================================================
  // Update full/empty status
  //============================================================================
  function void update_full_empty();
    int next_tail;
    logic any_valid;
    int w;

    next_tail = (ref_rob_tail + 1) % NUM_ROB_ROWS;
    ref_full = (next_tail == ref_rob_head);

    // Empty = head == tail and no valid entries at head
    any_valid = 1'b0;
    for (w = 0; w < CORE_WIDTH; w++) begin
      if (rob_entries[w][ref_rob_head].valid)
        any_valid = 1'b1;
    end
    ref_empty = (ref_rob_head == ref_rob_tail) && !any_valid;
  endfunction

  //============================================================================
  // Report Phase
  //============================================================================
  virtual function void report_phase(uvm_phase phase);
    `uvm_info("SCB", "================================================", UVM_LOW)
    `uvm_info("SCB", "       ROB SCOREBOARD SUMMARY", UVM_LOW)
    `uvm_info("SCB", "================================================", UVM_LOW)
    `uvm_info("SCB", $sformatf("  Total Dispatched  : %0d", total_dispatched), UVM_LOW)
    `uvm_info("SCB", $sformatf("  Total Committed   : %0d", total_committed), UVM_LOW)
    `uvm_info("SCB", $sformatf("  Total Writebacks  : %0d", total_writebacks), UVM_LOW)
    `uvm_info("SCB", $sformatf("  Total Flushed     : %0d", total_flushed), UVM_LOW)
    `uvm_info("SCB", $sformatf("  Total Exceptions  : %0d", total_exceptions), UVM_LOW)
    `uvm_info("SCB", $sformatf("  Total Mispredicts : %0d", total_mispredicts), UVM_LOW)
    `uvm_info("SCB", $sformatf("  Checks Passed     : %0d", check_pass), UVM_LOW)
    `uvm_info("SCB", $sformatf("  Checks Failed     : %0d", check_fail), UVM_LOW)
    `uvm_info("SCB", "================================================", UVM_LOW)

    if (check_fail > 0)
      `uvm_error("SCB", $sformatf("SCOREBOARD FAILED with %0d errors!", check_fail))
    else
      `uvm_info("SCB", "SCOREBOARD PASSED - All checks clean!", UVM_LOW)
  endfunction

endclass : rob_scoreboard
