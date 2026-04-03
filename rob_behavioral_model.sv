//==============================================================================
// ROB Behavioral Model
// A simplified behavioral model of BOOM's ROB for testbench development
// Replace with actual Chisel-generated Verilog for real verification
//==============================================================================

module rob_behavioral_model #(
  parameter int CORE_WIDTH      = 2,
  parameter int NUM_ROB_ROWS    = 32,
  parameter int NUM_WAKEUP_PORTS = 4,
  parameter int ROB_ADDR_SZ     = 6
) (
  rob_if.DUT vif
);

  import rob_pkg::*;

  //============================================================================
  // Internal State
  //============================================================================
  typedef struct {
    logic valid;
    logic busy;
    logic unsafe;
    logic exception;
    logic predicated;
  } rob_entry_t;

  rob_entry_t entries [CORE_WIDTH][NUM_ROB_ROWS];

  // FSM
  rob_state_e state, next_state;

  // Pointers
  logic [$clog2(NUM_ROB_ROWS)-1:0] rob_head, rob_tail, rob_pnr;
  logic [$clog2(CORE_WIDTH)-1:0]   rob_head_lsb, rob_tail_lsb, rob_pnr_lsb;

  logic full, empty_r;
  logic exception_thrown, exception_thrown_d1, exception_thrown_d2;

  // Exception tracking
  logic        r_xcpt_val;
  logic [ROB_ADDR_SZ-1:0] r_xcpt_rob_idx;
  logic [XLEN-1:0] r_xcpt_cause;
  logic [XLEN-1:0] r_xcpt_badvaddr;

  // Commit logic
  logic [CORE_WIDTH-1:0] can_commit;
  logic [CORE_WIDTH-1:0] can_throw_exception;
  logic [CORE_WIDTH-1:0] will_commit;

  logic r_partial_row;

  //============================================================================
  // Pointer index calculation
  //============================================================================
  wire [ROB_ADDR_SZ-1:0] rob_head_idx = (CORE_WIDTH == 1) ? rob_head : {rob_head, rob_head_lsb};
  wire [ROB_ADDR_SZ-1:0] rob_tail_idx = (CORE_WIDTH == 1) ? rob_tail : {rob_tail, rob_tail_lsb};
  wire [ROB_ADDR_SZ-1:0] rob_pnr_idx  = (CORE_WIDTH == 1) ? rob_pnr  : {rob_pnr, rob_pnr_lsb};

  //============================================================================
  // Helper functions
  //============================================================================
  function automatic int GetRowIdx(logic [ROB_ADDR_SZ-1:0] idx);
    return idx >> $clog2(CORE_WIDTH);
  endfunction

  function automatic int GetBankIdx(logic [ROB_ADDR_SZ-1:0] idx);
    if (CORE_WIDTH == 1) return 0;
    return idx[$clog2(CORE_WIDTH)-1:0];
  endfunction

  //============================================================================
  // Reset
  //============================================================================
  always_ff @(posedge vif.clk or negedge vif.rst_n) begin
    if (!vif.rst_n) begin
      int w, r;
      for (w = 0; w < CORE_WIDTH; w++)
        for (r = 0; r < NUM_ROB_ROWS; r++) begin
          entries[w][r].valid     <= 1'b0;
          entries[w][r].busy      <= 1'b0;
          entries[w][r].unsafe    <= 1'b0;
          entries[w][r].exception <= 1'b0;
          entries[w][r].predicated <= 1'b0;
        end

      state         <= ROB_STATE_RESET;
      rob_head      <= 0;
      rob_tail      <= 0;
      rob_pnr       <= 0;
      rob_head_lsb  <= 0;
      rob_tail_lsb  <= 0;
      rob_pnr_lsb   <= 0;
      r_xcpt_val    <= 1'b0;
      r_partial_row <= 1'b0;
      exception_thrown <= 1'b0;
      exception_thrown_d1 <= 1'b0;
      exception_thrown_d2 <= 1'b0;
    end else begin
      exception_thrown_d1 <= exception_thrown;
      exception_thrown_d2 <= exception_thrown_d1;

      //========================================================================
      // Dispatch: Write entries to ROB
      //========================================================================
      for (int w = 0; w < CORE_WIDTH; w++) begin
        if (vif.enq_valids[w]) begin
          entries[w][rob_tail].valid     <= 1'b1;
          entries[w][rob_tail].busy      <= vif.enq_uops[w].starts_bsy;
          entries[w][rob_tail].unsafe    <= vif.enq_uops[w].starts_unsafe;
          entries[w][rob_tail].exception <= vif.enq_uops[w].exception;
          entries[w][rob_tail].predicated <= 1'b0;
        end
      end

      //========================================================================
      // Writeback
      //========================================================================
      for (int i = 0; i < NUM_WAKEUP_PORTS; i++) begin
        if (vif.wb_resps[i].valid) begin
          int row = GetRowIdx(vif.wb_resps[i].uop.rob_idx);
          int bank = GetBankIdx(vif.wb_resps[i].uop.rob_idx);
          entries[bank][row].busy      <= 1'b0;
          entries[bank][row].unsafe    <= 1'b0;
          entries[bank][row].predicated <= vif.wb_resps[i].predicated;
        end
      end

      //========================================================================
      // LSU Clear Busy
      //========================================================================
      for (int i = 0; i < CORE_WIDTH; i++) begin
        if (vif.lsu_clr_bsy[i].valid) begin
          int row = GetRowIdx(vif.lsu_clr_bsy[i].bits);
          int bank = GetBankIdx(vif.lsu_clr_bsy[i].bits);
          entries[bank][row].busy   <= 1'b0;
          entries[bank][row].unsafe <= 1'b0;
        end
      end

      //========================================================================
      // LSU Clear Unsafe
      //========================================================================
      for (int i = 0; i < LSU_WIDTH; i++) begin
        if (vif.lsu_clr_unsafe[i].valid) begin
          int row = GetRowIdx(vif.lsu_clr_unsafe[i].bits);
          int bank = GetBankIdx(vif.lsu_clr_unsafe[i].bits);
          entries[bank][row].unsafe <= 1'b0;
        end
      end

      //========================================================================
      // Exception from LSU
      //========================================================================
      if (vif.lxcpt.valid) begin
        int row = GetRowIdx(vif.lxcpt.uop.rob_idx);
        int bank = GetBankIdx(vif.lxcpt.uop.rob_idx);
        entries[bank][row].exception <= 1'b1;

        if (!r_xcpt_val) begin
          r_xcpt_val     <= 1'b1;
          r_xcpt_rob_idx <= vif.lxcpt.uop.rob_idx;
          r_xcpt_cause   <= vif.lxcpt.cause;
          r_xcpt_badvaddr <= vif.lxcpt.badvaddr;
        end
      end

      //========================================================================
      // CSR Replay
      //========================================================================
      if (vif.csr_replay.valid) begin
        int row = GetRowIdx(vif.csr_replay.uop.rob_idx);
        int bank = GetBankIdx(vif.csr_replay.uop.rob_idx);
        entries[bank][row].exception <= 1'b1;
      end

      //========================================================================
      // Commit
      //========================================================================
      for (int w = 0; w < CORE_WIDTH; w++) begin
        if (will_commit[w]) begin
          entries[w][rob_head].valid <= 1'b0;
        end
      end

      //========================================================================
      // Branch mispredict: kill younger entries
      //========================================================================
      if (vif.brupdate.b2.mispredict) begin
        int br_row = GetRowIdx(vif.brupdate.b2.uop.rob_idx);
        // Kill all entries after the mispredicted branch
        for (int w = 0; w < CORE_WIDTH; w++) begin
          for (int r = 0; r < NUM_ROB_ROWS; r++) begin
            // Simple younger check (wrap-aware)
            if (is_younger(r, w, br_row, GetBankIdx(vif.brupdate.b2.uop.rob_idx))) begin
              entries[w][r].valid <= 1'b0;
            end
          end
        end
      end

      //========================================================================
      // Rollback state: clear all entries
      //========================================================================
      if (state == ROB_STATE_ROLLBACK) begin
        for (int w = 0; w < CORE_WIDTH; w++)
          for (int r = 0; r < NUM_ROB_ROWS; r++) begin
            entries[w][r].valid <= 1'b0;
            entries[w][r].busy  <= 1'b0;
          end
      end

      //========================================================================
      // Head pointer update
      //========================================================================
      if (|will_commit) begin
        // Check if we committed the entire row
        logic all_done;
        all_done = 1'b1;
        for (int w = 0; w < CORE_WIDTH; w++) begin
          if (entries[w][rob_head].valid && !will_commit[w])
            all_done = 1'b0;
        end
        if (all_done && !(r_partial_row && rob_head == rob_tail && !vif.brupdate.b2.mispredict)) begin
          rob_head <= (rob_head + 1) % NUM_ROB_ROWS;
          rob_head_lsb <= 0;
        end
      end else if (state == ROB_STATE_ROLLBACK) begin
        rob_head_lsb <= 0;
      end

      //========================================================================
      // Tail pointer update
      //========================================================================
      if (vif.brupdate.b2.mispredict) begin
        rob_tail <= (GetRowIdx(vif.brupdate.b2.uop.rob_idx) + 1) % NUM_ROB_ROWS;
        rob_tail_lsb <= 0;
        r_partial_row <= 1'b0;
      end else if (|vif.enq_valids && !vif.enq_partial_stall) begin
        rob_tail <= (rob_tail + 1) % NUM_ROB_ROWS;
        rob_tail_lsb <= 0;
        r_partial_row <= 1'b0;
      end else if (|vif.enq_valids && vif.enq_partial_stall) begin
        r_partial_row <= 1'b1;
      end

      //========================================================================
      // PNR pointer update (simplified)
      //========================================================================
      if (state == ROB_STATE_ROLLBACK) begin
        rob_pnr <= rob_head;
        rob_pnr_lsb <= 0;
      end else if (state == ROB_STATE_NORMAL || state == ROB_STATE_WAIT_TILL_EMPTY) begin
        // Advance PNR if current entry is safe
        logic pnr_safe;
        pnr_safe = 1'b1;
        for (int w = 0; w < CORE_WIDTH; w++) begin
          if (entries[w][rob_pnr].valid && (entries[w][rob_pnr].unsafe || entries[w][rob_pnr].exception))
            pnr_safe = 1'b0;
        end
        if (pnr_safe && rob_pnr != rob_tail)
          rob_pnr <= (rob_pnr + 1) % NUM_ROB_ROWS;
      end

      //========================================================================
      // FSM
      //========================================================================
      case (state)
        ROB_STATE_RESET: begin
          state <= ROB_STATE_NORMAL;
        end
        ROB_STATE_NORMAL: begin
          if (exception_thrown_d2) begin
            state <= ROB_STATE_ROLLBACK;
          end else begin
            for (int w = 0; w < CORE_WIDTH; w++) begin
              if (vif.enq_valids[w] && vif.enq_uops[w].is_unique)
                state <= ROB_STATE_WAIT_TILL_EMPTY;
            end
          end
        end
        ROB_STATE_ROLLBACK: begin
          rob_tail <= rob_head;
          rob_tail_lsb <= 0;
          state <= ROB_STATE_NORMAL;
          r_xcpt_val <= 1'b0;
        end
        ROB_STATE_WAIT_TILL_EMPTY: begin
          if (exception_thrown_d2)
            state <= ROB_STATE_ROLLBACK;
          else if (empty_r)
            state <= ROB_STATE_NORMAL;
        end
      endcase

      //========================================================================
      // Clear exception on flush
      //========================================================================
      if (exception_thrown) begin
        // Will be handled by rollback
      end
    end
  end

  //============================================================================
  // Combinational commit logic
  //============================================================================
  always_comb begin
    logic block_commit;
    logic will_throw_exception;
    logic block_xcpt;

    block_commit = (state != ROB_STATE_NORMAL && state != ROB_STATE_WAIT_TILL_EMPTY) ||
                   exception_thrown_d1 || exception_thrown_d2;

    will_throw_exception = 1'b0;
    block_xcpt = 1'b0;

    for (int w = 0; w < CORE_WIDTH; w++) begin
      can_commit[w] = entries[w][rob_head].valid &&
                      !entries[w][rob_head].busy &&
                      !vif.csr_stall &&
                      !vif.brupdate.b2.mispredict &&
                      !vif.trace_stall;

      can_throw_exception[w] = entries[w][rob_head].valid &&
                               entries[w][rob_head].exception;

      if (can_throw_exception[w] && !block_commit && !block_xcpt)
        will_throw_exception = 1'b1;

      will_commit[w] = can_commit[w] && !can_throw_exception[w] && !block_commit;

      block_commit = block_commit || (entries[w][rob_head].valid &&
                     (!can_commit[w] || can_throw_exception[w]));
      block_xcpt = block_xcpt || will_commit[w];
    end

    exception_thrown = will_throw_exception;
  end

  //============================================================================
  // Full/Empty
  //============================================================================
  always_comb begin
    logic [$clog2(NUM_ROB_ROWS)-1:0] next_tail;
    logic any_head_valid;

    next_tail = (rob_tail + 1) % NUM_ROB_ROWS;
    full = (next_tail == rob_head);

    any_head_valid = 1'b0;
    for (int w = 0; w < CORE_WIDTH; w++)
      if (entries[w][rob_head].valid) any_head_valid = 1'b1;

    empty_r = (rob_head == rob_tail) && !any_head_valid;
  end

  //============================================================================
  // Helper: Is (row, bank) younger than branch?
  //============================================================================
  function automatic logic is_younger(int row, int bank, int br_row, int br_bank);
    // Simplified: check if entry is strictly after the branch in circular order
    if (row == br_row)
      return (bank > br_bank);
    else if (rob_head <= br_row)
      return (row > br_row) || (row < rob_head);
    else
      return (row > br_row) && (row < rob_head);
  endfunction

  //============================================================================
  // Output assignments
  //============================================================================
  assign vif.rob_head_idx = rob_head_idx;
  assign vif.rob_tail_idx = rob_tail_idx;
  assign vif.rob_pnr_idx  = rob_pnr_idx;
  assign vif.empty         = empty_r;
  assign vif.ready         = (state == ROB_STATE_NORMAL) && !full && !r_xcpt_val;
  assign vif.rollback      = (state == ROB_STATE_ROLLBACK);
  assign vif.flush_frontend = r_xcpt_val;

  // Commit outputs
  assign vif.commit.valids     = will_commit;
  assign vif.commit.fflags_valid = 1'b0; // Simplified
  assign vif.commit.fflags_bits  = '0;

  // Simplified: arch_valids = valids & ~predicated
  always_comb begin
    for (int w = 0; w < CORE_WIDTH; w++) begin
      vif.commit.arch_valids[w] = will_commit[w] && !entries[w][rob_head].predicated;
      // UOP fields would come from stored data - simplified here
      vif.commit.uops[w] = '0;
      vif.commit.debug_insts[w] = '0;
      vif.commit.debug_wdata[w] = '0;
    end
  end

  // Flush/exception outputs
  always_comb begin
    vif.flush.valid = exception_thrown;
    vif.flush.flush_typ = exception_thrown ? FLUSH_XCPT : FLUSH_NONE;
    vif.flush.ftq_idx = '0;
    vif.flush.edge_inst = 1'b0;
    vif.flush.is_rvc = 1'b0;
    vif.flush.pc_lob = '0;
    vif.flush.badvaddr = '0;
    vif.flush.cause = '0;

    vif.com_xcpt.valid = exception_thrown &&
                         !(r_xcpt_cause == MINI_EXCEPTION_MEM_ORDERING ||
                           r_xcpt_cause == MINI_EXCEPTION_CSR_REPLAY);
    vif.com_xcpt.cause = r_xcpt_cause;
    vif.com_xcpt.badvaddr = r_xcpt_badvaddr;
    vif.com_xcpt.ftq_idx = '0;
    vif.com_xcpt.edge_inst = 1'b0;
    vif.com_xcpt.is_rvc = 1'b0;
    vif.com_xcpt.pc_lob = '0;
    vif.com_xcpt.flush_typ = FLUSH_XCPT;
  end

  assign vif.com_load_is_at_rob_head = entries[0][rob_head].valid; // Simplified

endmodule : rob_behavioral_model
