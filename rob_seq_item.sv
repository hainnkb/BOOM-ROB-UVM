//==============================================================================
// ROB Sequence Item (Transaction)
// Represents a single stimulus transaction to the ROB
//==============================================================================

class rob_seq_item extends uvm_sequence_item;

  import rob_pkg::*;

  //============================================================================
  // Transaction type
  //============================================================================
  rand rob_txn_type_e txn_type;

  //============================================================================
  // Dispatch fields
  //============================================================================
  rand logic [CORE_WIDTH-1:0] enq_valids;
  rand logic [ROB_ADDR_SZ-1:0] enq_rob_idx     [CORE_WIDTH];
  rand logic [BR_TAG_SZ-1:0]   enq_br_mask     [CORE_WIDTH];
  rand logic [$clog2(FTQ_SZ)-1:0] enq_ftq_idx  [CORE_WIDTH];
  rand logic                    enq_is_fencei   [CORE_WIDTH];
  rand logic                    enq_uses_ldq    [CORE_WIDTH];
  rand logic                    enq_uses_stq    [CORE_WIDTH];
  rand logic [1:0]              enq_dst_rtype   [CORE_WIDTH];
  rand logic [LREG_SZ-1:0]     enq_ldst        [CORE_WIDTH];
  rand logic [MAX_PREG_SZ-1:0] enq_pdst        [CORE_WIDTH];
  rand logic [MAX_PREG_SZ-1:0] enq_stale_pdst  [CORE_WIDTH];
  rand logic                    enq_starts_bsy  [CORE_WIDTH];
  rand logic                    enq_starts_unsafe[CORE_WIDTH];
  rand logic                    enq_exception   [CORE_WIDTH];
  rand logic                    enq_is_unique   [CORE_WIDTH];
  rand logic                    enq_fp_val      [CORE_WIDTH];
  rand logic                    enq_partial_stall;
  rand logic [VADDR_BITS_EXT-1:0] xcpt_fetch_pc;

  //============================================================================
  // Writeback fields
  //============================================================================
  rand int unsigned             wb_port_idx;  // Which wakeup port
  rand logic [ROB_ADDR_SZ-1:0] wb_rob_idx;
  rand logic [XLEN-1:0]        wb_data;
  rand logic                    wb_predicated;
  rand logic                    wb_fflags_valid;
  rand logic [FP_FLAGS_SZ-1:0] wb_fflags_bits;

  //============================================================================
  // Branch Update fields
  //============================================================================
  rand logic                    br_mispredict;
  rand logic                    br_taken;
  rand logic [ROB_ADDR_SZ-1:0] br_rob_idx;
  rand logic [BR_TAG_SZ-1:0]   br_resolve_mask;
  rand logic [BR_TAG_SZ-1:0]   br_mispredict_mask;

  //============================================================================
  // LSU Clear fields
  //============================================================================
  rand int unsigned             lsu_clr_port;
  rand logic [ROB_ADDR_SZ-1:0] lsu_clr_rob_idx;

  //============================================================================
  // Exception fields
  //============================================================================
  rand logic [ROB_ADDR_SZ-1:0] xcpt_rob_idx;
  rand logic [XLEN-1:0]        xcpt_cause;
  rand logic [XLEN-1:0]        xcpt_badvaddr;

  //============================================================================
  // Response fields (from monitor)
  //============================================================================
  logic [ROB_ADDR_SZ-1:0]      resp_rob_head_idx;
  logic [ROB_ADDR_SZ-1:0]      resp_rob_tail_idx;
  logic [ROB_ADDR_SZ-1:0]      resp_rob_pnr_idx;
  logic [CORE_WIDTH-1:0]       resp_commit_valids;
  logic [CORE_WIDTH-1:0]       resp_commit_arch_valids;
  logic                        resp_empty;
  logic                        resp_ready;
  logic                        resp_flush_valid;
  logic [2:0]                  resp_flush_typ;
  logic                        resp_com_xcpt_valid;
  logic                        resp_rollback;
  logic                        resp_flush_frontend;

  //============================================================================
  // UVM Automation Macros
  //============================================================================
  `uvm_object_utils_begin(rob_seq_item)
    `uvm_field_enum(rob_txn_type_e, txn_type, UVM_ALL_ON)
    `uvm_field_int(enq_valids, UVM_ALL_ON)
    `uvm_field_int(enq_partial_stall, UVM_ALL_ON)
    `uvm_field_int(wb_port_idx, UVM_ALL_ON)
    `uvm_field_int(wb_rob_idx, UVM_ALL_ON)
    `uvm_field_int(br_mispredict, UVM_ALL_ON)
    `uvm_field_int(br_rob_idx, UVM_ALL_ON)
    `uvm_field_int(resp_empty, UVM_ALL_ON)
    `uvm_field_int(resp_ready, UVM_ALL_ON)
  `uvm_object_utils_end

  //============================================================================
  // Constraints
  //============================================================================

  // Writeback port must be valid
  constraint c_wb_port {
    wb_port_idx < NUM_WAKEUP_PORTS;
  }

  // LSU clear port must be valid
  constraint c_lsu_port {
    lsu_clr_port < CORE_WIDTH;
  }

  // Default: instructions start busy and unsafe
  constraint c_default_bsy {
    foreach (enq_starts_bsy[i]) {
      enq_starts_bsy[i] == 1'b1;
    }
  }

  constraint c_default_unsafe {
    foreach (enq_starts_unsafe[i]) {
      enq_starts_unsafe[i] == 1'b1;
    }
  }

  // Most instructions are not exceptions at dispatch
  constraint c_enq_no_exception {
    foreach (enq_exception[i]) {
      enq_exception[i] dist { 0 := 95, 1 := 5 };
    }
  }

  // Most instructions are not unique (fences, etc)
  constraint c_enq_not_unique {
    foreach (enq_is_unique[i]) {
      enq_is_unique[i] dist { 0 := 90, 1 := 10 };
    }
  }

  // Partial stall is rare
  constraint c_partial_stall {
    enq_partial_stall dist { 0 := 80, 1 := 20 };
  }

  // Transaction type distribution
  constraint c_txn_type_dist {
    txn_type dist {
      ROB_TXN_DISPATCH     := 30,
      ROB_TXN_WRITEBACK    := 30,
      ROB_TXN_BRANCH_UPDATE := 5,
      ROB_TXN_LSU_CLR_BSY  := 10,
      ROB_TXN_LSU_CLR_UNSAFE := 5,
      ROB_TXN_EXCEPTION    := 3,
      ROB_TXN_CSR_REPLAY   := 2,
      ROB_TXN_CSR_STALL    := 2,
      ROB_TXN_IDLE         := 13
    };
  }

  // Mispredictions are rare
  constraint c_br_mispredict {
    br_mispredict dist { 0 := 85, 1 := 15 };
  }

  //============================================================================
  // Constructor
  //============================================================================
  function new(string name = "rob_seq_item");
    super.new(name);
  endfunction

  //============================================================================
  // Convert to string for debug
  //============================================================================
  virtual function string convert2string();
    string s;
    s = $sformatf("TXN: %s", txn_type.name());
    case (txn_type)
      ROB_TXN_DISPATCH:     s = {s, $sformatf(" enq_valids=0b%0b partial_stall=%0b", enq_valids, enq_partial_stall)};
      ROB_TXN_WRITEBACK:    s = {s, $sformatf(" port=%0d rob_idx=%0d", wb_port_idx, wb_rob_idx)};
      ROB_TXN_BRANCH_UPDATE: s = {s, $sformatf(" mispredict=%0b rob_idx=%0d", br_mispredict, br_rob_idx)};
      ROB_TXN_LSU_CLR_BSY:  s = {s, $sformatf(" port=%0d rob_idx=%0d", lsu_clr_port, lsu_clr_rob_idx)};
      ROB_TXN_EXCEPTION:    s = {s, $sformatf(" rob_idx=%0d cause=0x%0h", xcpt_rob_idx, xcpt_cause)};
      default: ;
    endcase
    return s;
  endfunction

endclass : rob_seq_item
