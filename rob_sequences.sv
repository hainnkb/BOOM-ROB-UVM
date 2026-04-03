//==============================================================================
// ROB Test Sequences
// Various stimulus patterns for verifying ROB behavior
//==============================================================================

//==============================================================================
// Base Sequence - provides common utilities
//==============================================================================
class rob_base_sequence extends uvm_sequence #(rob_seq_item);

  `uvm_object_utils(rob_base_sequence)

  import rob_pkg::*;

  // Tracking state for intelligent stimulus generation
  int unsigned dispatched_count;
  int unsigned committed_count;
  int unsigned inflight_count;
  logic [ROB_ADDR_SZ-1:0] next_rob_idx;
  logic [ROB_ADDR_SZ-1:0] dispatched_rob_idxs[$]; // Queue of inflight rob_idx

  function new(string name = "rob_base_sequence");
    super.new(name);
    dispatched_count = 0;
    committed_count  = 0;
    inflight_count   = 0;
    next_rob_idx     = 0;
  endfunction

  // Helper: Create a dispatch transaction with valid rob_idx assignment
  virtual task dispatch_row(logic [CORE_WIDTH-1:0] valids = '1,
                            logic partial_stall = 1'b0,
                            logic has_exception = 1'b0);
    rob_seq_item txn;
    int w;

    txn = rob_seq_item::type_id::create("dispatch_txn");
    start_item(txn);

    txn.txn_type = ROB_TXN_DISPATCH;
    txn.enq_valids = valids;
    txn.enq_partial_stall = partial_stall;

    for (w = 0; w < CORE_WIDTH; w++) begin
      if (valids[w]) begin
        txn.enq_rob_idx[w] = next_rob_idx + w;
        txn.enq_exception[w] = has_exception && (w == 0);
        assert(txn.randomize() with {
          enq_valids == valids;
          enq_partial_stall == partial_stall;
          enq_rob_idx[w] == next_rob_idx + w;
          enq_exception[w] == (has_exception && (w == 0));
        });
        dispatched_rob_idxs.push_back(next_rob_idx + w);
        inflight_count++;
      end
    end

    if (!partial_stall)
      next_rob_idx = next_rob_idx + CORE_WIDTH;

    finish_item(txn);
    dispatched_count++;
  endtask

  // Helper: Writeback a specific rob_idx
  virtual task writeback(logic [ROB_ADDR_SZ-1:0] rob_idx, int port = 0);
    rob_seq_item txn;

    txn = rob_seq_item::type_id::create("wb_txn");
    start_item(txn);
    assert(txn.randomize() with {
      txn_type == ROB_TXN_WRITEBACK;
      wb_rob_idx == rob_idx;
      wb_port_idx == port;
    });
    finish_item(txn);
  endtask

  // Helper: Send idle cycles
  virtual task idle(int cycles = 1);
    rob_seq_item txn;
    repeat(cycles) begin
      txn = rob_seq_item::type_id::create("idle_txn");
      start_item(txn);
      txn.txn_type = ROB_TXN_IDLE;
      finish_item(txn);
    end
  endtask

endclass : rob_base_sequence

//==============================================================================
// Sequence 1: Basic Dispatch and Commit
// Dispatch instructions, writeback, and verify in-order commit
//==============================================================================
class rob_basic_dispatch_commit_seq extends rob_base_sequence;

  `uvm_object_utils(rob_basic_dispatch_commit_seq)

  int num_rows;

  function new(string name = "rob_basic_dispatch_commit_seq");
    super.new(name);
    num_rows = 10;
  endfunction

  virtual task body();
    int i;
    logic [ROB_ADDR_SZ-1:0] wb_idx;

    `uvm_info("SEQ", $sformatf("Starting basic dispatch-commit sequence (%0d rows)", num_rows), UVM_MEDIUM)

    // Phase 1: Dispatch several rows
    for (i = 0; i < num_rows; i++) begin
      dispatch_row(.valids('1));
    end

    idle(2);

    // Phase 2: Writeback all dispatched instructions (in order)
    for (i = 0; i < dispatched_rob_idxs.size(); i++) begin
      wb_idx = dispatched_rob_idxs[i];
      writeback(wb_idx, i % NUM_WAKEUP_PORTS);
    end

    // Phase 3: Wait for commits to complete
    idle(num_rows + 5);

    `uvm_info("SEQ", "Basic dispatch-commit sequence complete", UVM_MEDIUM)
  endtask

endclass

//==============================================================================
// Sequence 2: Out-of-Order Writeback
// Dispatch in order, writeback out of order - tests ROB ordering guarantee
//==============================================================================
class rob_ooo_writeback_seq extends rob_base_sequence;

  `uvm_object_utils(rob_ooo_writeback_seq)

  function new(string name = "rob_ooo_writeback_seq");
    super.new(name);
  endfunction

  virtual task body();
    int i, j;
    int num_rows = 8;
    logic [ROB_ADDR_SZ-1:0] wb_order[$];
    logic [ROB_ADDR_SZ-1:0] temp;

    `uvm_info("SEQ", "Starting out-of-order writeback sequence", UVM_MEDIUM)

    // Dispatch
    for (i = 0; i < num_rows; i++) begin
      dispatch_row(.valids('1));
    end

    idle(2);

    // Create shuffled writeback order
    wb_order = dispatched_rob_idxs;

    // Fisher-Yates shuffle
    for (i = wb_order.size() - 1; i > 0; i--) begin
      j = $urandom_range(0, i);
      temp = wb_order[i];
      wb_order[i] = wb_order[j];
      wb_order[j] = temp;
    end

    // Writeback in random order
    for (i = 0; i < wb_order.size(); i++) begin
      writeback(wb_order[i], i % NUM_WAKEUP_PORTS);
      if ($urandom_range(0, 3) == 0) idle(1); // occasional gaps
    end

    // Wait for all commits
    idle(num_rows + 10);

    `uvm_info("SEQ", "OoO writeback sequence complete", UVM_MEDIUM)
  endtask

endclass

//==============================================================================
// Sequence 3: ROB Fill and Drain (Full condition test)
//==============================================================================
class rob_fill_drain_seq extends rob_base_sequence;

  `uvm_object_utils(rob_fill_drain_seq)

  function new(string name = "rob_fill_drain_seq");
    super.new(name);
  endfunction

  virtual task body();
    int i;

    `uvm_info("SEQ", "Starting ROB fill/drain sequence", UVM_MEDIUM)

    // Fill the ROB completely (NUM_ROB_ROWS - 1 to avoid wrap issue)
    for (i = 0; i < NUM_ROB_ROWS - 1; i++) begin
      dispatch_row(.valids('1));
    end

    idle(3);

    // Writeback everything
    for (i = 0; i < dispatched_rob_idxs.size(); i++) begin
      writeback(dispatched_rob_idxs[i], i % NUM_WAKEUP_PORTS);
    end

    // Wait for drain
    idle(NUM_ROB_ROWS + 5);

    // Verify ROB is empty, then fill again
    for (i = 0; i < 5; i++) begin
      dispatch_row(.valids('1));
    end

    idle(2);

    for (i = dispatched_rob_idxs.size() - CORE_WIDTH*5;
         i < dispatched_rob_idxs.size(); i++) begin
      writeback(dispatched_rob_idxs[i], i % NUM_WAKEUP_PORTS);
    end

    idle(10);

    `uvm_info("SEQ", "Fill/drain sequence complete", UVM_MEDIUM)
  endtask

endclass

//==============================================================================
// Sequence 4: Branch Mispredict
// Dispatch, then trigger a mispredict - verify younger instructions are killed
//==============================================================================
class rob_branch_mispredict_seq extends rob_base_sequence;

  `uvm_object_utils(rob_branch_mispredict_seq)

  function new(string name = "rob_branch_mispredict_seq");
    super.new(name);
  endfunction

  virtual task body();
    rob_seq_item txn;
    int i;
    logic [ROB_ADDR_SZ-1:0] br_idx;

    `uvm_info("SEQ", "Starting branch mispredict sequence", UVM_MEDIUM)

    // Dispatch several rows
    for (i = 0; i < 6; i++) begin
      dispatch_row(.valids('1));
    end

    idle(1);

    // Writeback the first 2 rows
    for (i = 0; i < CORE_WIDTH * 2; i++) begin
      writeback(dispatched_rob_idxs[i], i % NUM_WAKEUP_PORTS);
    end

    idle(1);

    // Mispredict at row 3 (instruction index CORE_WIDTH*2)
    br_idx = dispatched_rob_idxs[CORE_WIDTH * 2];

    txn = rob_seq_item::type_id::create("br_txn");
    start_item(txn);
    assert(txn.randomize() with {
      txn_type == ROB_TXN_BRANCH_UPDATE;
      br_mispredict == 1'b1;
      br_rob_idx == br_idx;
    });
    finish_item(txn);

    // Wait for rollback and recovery
    idle(10);

    // Dispatch new instructions after recovery
    for (i = 0; i < 4; i++) begin
      dispatch_row(.valids('1));
    end

    for (i = 0; i < CORE_WIDTH * 4; i++) begin
      writeback(dispatched_rob_idxs[dispatched_rob_idxs.size() - CORE_WIDTH*4 + i],
                i % NUM_WAKEUP_PORTS);
    end

    idle(15);

    `uvm_info("SEQ", "Branch mispredict sequence complete", UVM_MEDIUM)
  endtask

endclass

//==============================================================================
// Sequence 5: Exception Handling
// Dispatch instructions with an exception, verify flush behavior
//==============================================================================
class rob_exception_seq extends rob_base_sequence;

  `uvm_object_utils(rob_exception_seq)

  function new(string name = "rob_exception_seq");
    super.new(name);
  endfunction

  virtual task body();
    rob_seq_item txn;
    int i;

    `uvm_info("SEQ", "Starting exception handling sequence", UVM_MEDIUM)

    // Dispatch some clean instructions
    for (i = 0; i < 3; i++) begin
      dispatch_row(.valids('1));
    end

    // Writeback first 2 rows
    for (i = 0; i < CORE_WIDTH * 2; i++) begin
      writeback(dispatched_rob_idxs[i], i % NUM_WAKEUP_PORTS);
    end

    idle(1);

    // Inject LSU exception on an inflight instruction
    txn = rob_seq_item::type_id::create("xcpt_txn");
    start_item(txn);
    assert(txn.randomize() with {
      txn_type == ROB_TXN_EXCEPTION;
      xcpt_rob_idx == dispatched_rob_idxs[CORE_WIDTH * 2]; // First instruction of row 3
      xcpt_cause == 64'hD; // Load page fault
    });
    finish_item(txn);

    // Writeback the excepting instruction (still needed to unbusy)
    writeback(dispatched_rob_idxs[CORE_WIDTH * 2], 0);

    // Let the exception reach the head and trigger flush
    idle(20);

    // After flush, dispatch new instructions
    for (i = 0; i < 4; i++) begin
      dispatch_row(.valids('1));
    end

    for (i = 0; i < CORE_WIDTH * 4; i++) begin
      int idx = dispatched_rob_idxs.size() - CORE_WIDTH*4 + i;
      writeback(dispatched_rob_idxs[idx], i % NUM_WAKEUP_PORTS);
    end

    idle(15);

    `uvm_info("SEQ", "Exception handling sequence complete", UVM_MEDIUM)
  endtask

endclass

//==============================================================================
// Sequence 6: Partial Dispatch (partial row + stall)
//==============================================================================
class rob_partial_dispatch_seq extends rob_base_sequence;

  `uvm_object_utils(rob_partial_dispatch_seq)

  function new(string name = "rob_partial_dispatch_seq");
    super.new(name);
  endfunction

  virtual task body();
    int i;

    `uvm_info("SEQ", "Starting partial dispatch sequence", UVM_MEDIUM)

    // Full row dispatch
    dispatch_row(.valids('1));

    // Partial dispatch (only bank 0)
    dispatch_row(.valids({{(CORE_WIDTH-1){1'b0}}, 1'b1}), .partial_stall(1'b1));

    idle(1);

    // Complete the partial row
    dispatch_row(.valids({{1'b1}, {(CORE_WIDTH-1){1'b0}}}));

    // More full dispatches
    for (i = 0; i < 3; i++) begin
      dispatch_row(.valids('1));
    end

    // Writeback all
    for (i = 0; i < dispatched_rob_idxs.size(); i++) begin
      writeback(dispatched_rob_idxs[i], i % NUM_WAKEUP_PORTS);
    end

    idle(10);

    `uvm_info("SEQ", "Partial dispatch sequence complete", UVM_MEDIUM)
  endtask

endclass

//==============================================================================
// Sequence 7: CSR Stall
// Test that CSR stall blocks commit
//==============================================================================
class rob_csr_stall_seq extends rob_base_sequence;

  `uvm_object_utils(rob_csr_stall_seq)

  function new(string name = "rob_csr_stall_seq");
    super.new(name);
  endfunction

  virtual task body();
    rob_seq_item txn;
    int i;

    `uvm_info("SEQ", "Starting CSR stall sequence", UVM_MEDIUM)

    // Dispatch and writeback so things are ready to commit
    for (i = 0; i < 4; i++) begin
      dispatch_row(.valids('1));
    end

    for (i = 0; i < dispatched_rob_idxs.size(); i++) begin
      writeback(dispatched_rob_idxs[i], i % NUM_WAKEUP_PORTS);
    end

    idle(1);

    // Assert CSR stall (should block commits)
    txn = rob_seq_item::type_id::create("stall_txn");
    start_item(txn);
    txn.txn_type = ROB_TXN_CSR_STALL;
    finish_item(txn);

    // Wait for stall to release and commits to resume
    idle(10);

    `uvm_info("SEQ", "CSR stall sequence complete", UVM_MEDIUM)
  endtask

endclass

//==============================================================================
// Sequence 8: Stress Test (Random mixed operations)
//==============================================================================
class rob_stress_seq extends rob_base_sequence;

  `uvm_object_utils(rob_stress_seq)

  int num_transactions;

  function new(string name = "rob_stress_seq");
    super.new(name);
    num_transactions = 500;
  endfunction

  virtual task body();
    rob_seq_item txn;
    int i;

    `uvm_info("SEQ", $sformatf("Starting stress sequence (%0d transactions)", num_transactions), UVM_MEDIUM)

    for (i = 0; i < num_transactions; i++) begin
      txn = rob_seq_item::type_id::create($sformatf("stress_txn_%0d", i));
      start_item(txn);

      // Let constraints handle distribution, but override wb_rob_idx
      // to point to valid inflight instructions
      if (!txn.randomize()) begin
        `uvm_error("SEQ", "Randomization failed in stress sequence")
      end

      // Fix up writeback to target valid inflight instructions
      if (txn.txn_type == ROB_TXN_WRITEBACK && dispatched_rob_idxs.size() > 0) begin
        int idx = $urandom_range(0, dispatched_rob_idxs.size() - 1);
        txn.wb_rob_idx = dispatched_rob_idxs[idx];
      end

      // Fix up LSU clear to target valid inflight instructions
      if ((txn.txn_type == ROB_TXN_LSU_CLR_BSY || txn.txn_type == ROB_TXN_LSU_CLR_UNSAFE)
          && dispatched_rob_idxs.size() > 0) begin
        int idx = $urandom_range(0, dispatched_rob_idxs.size() - 1);
        txn.lsu_clr_rob_idx = dispatched_rob_idxs[idx];
      end

      // Track dispatch
      if (txn.txn_type == ROB_TXN_DISPATCH) begin
        for (int w = 0; w < CORE_WIDTH; w++) begin
          if (txn.enq_valids[w]) begin
            txn.enq_rob_idx[w] = next_rob_idx + w;
            dispatched_rob_idxs.push_back(next_rob_idx + w);
          end
        end
        if (!txn.enq_partial_stall)
          next_rob_idx = next_rob_idx + CORE_WIDTH;
      end

      finish_item(txn);
    end

    // Drain
    idle(50);

    `uvm_info("SEQ", "Stress sequence complete", UVM_MEDIUM)
  endtask

endclass

//==============================================================================
// Sequence 9: Unique Instruction (wait_till_empty FSM state)
//==============================================================================
class rob_unique_instr_seq extends rob_base_sequence;

  `uvm_object_utils(rob_unique_instr_seq)

  function new(string name = "rob_unique_instr_seq");
    super.new(name);
  endfunction

  virtual task body();
    rob_seq_item txn;
    int i;

    `uvm_info("SEQ", "Starting unique instruction sequence", UVM_MEDIUM)

    // Dispatch a few normal instructions
    for (i = 0; i < 3; i++) begin
      dispatch_row(.valids('1));
    end

    // Dispatch a unique instruction (e.g., fence.i)
    txn = rob_seq_item::type_id::create("unique_txn");
    start_item(txn);
    assert(txn.randomize() with {
      txn_type == ROB_TXN_DISPATCH;
      enq_valids == {{(CORE_WIDTH-1){1'b0}}, 1'b1}; // Just one instruction
      enq_is_unique[0] == 1'b1;
      enq_is_fencei[0] == 1'b1;
    });
    txn.enq_rob_idx[0] = next_rob_idx;
    dispatched_rob_idxs.push_back(next_rob_idx);
    next_rob_idx += CORE_WIDTH;
    finish_item(txn);

    idle(2);

    // Writeback all instructions including the unique one
    for (i = 0; i < dispatched_rob_idxs.size(); i++) begin
      writeback(dispatched_rob_idxs[i], i % NUM_WAKEUP_PORTS);
    end

    // Wait for ROB to drain (wait_till_empty state)
    idle(20);

    // Now dispatch more after unique completes
    for (i = 0; i < 3; i++) begin
      dispatch_row(.valids('1));
    end

    for (i = dispatched_rob_idxs.size() - CORE_WIDTH*3;
         i < dispatched_rob_idxs.size(); i++) begin
      writeback(dispatched_rob_idxs[i], i % NUM_WAKEUP_PORTS);
    end

    idle(10);

    `uvm_info("SEQ", "Unique instruction sequence complete", UVM_MEDIUM)
  endtask

endclass
