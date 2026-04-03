//==============================================================================
// ROB Interface Definition
// Maps to BOOM v4 ROB Chisel-generated Verilog port interface
// This interface is parameterized to match BOOM's configurable ROB
//==============================================================================

interface rob_if #(
  parameter int CORE_WIDTH     = 2,      // Dispatch/commit width (W banks)
  parameter int NUM_ROB_ROWS   = 32,     // Number of ROB rows
  parameter int NUM_ROB_ENTRIES = 64,    // CORE_WIDTH * NUM_ROB_ROWS
  parameter int NUM_WAKEUP_PORTS = 4,    // Writeback ports
  parameter int ROB_ADDR_SZ    = 6,      // log2(NUM_ROB_ENTRIES)
  parameter int XLEN           = 64,
  parameter int VADDR_BITS_EXT = 40,
  parameter int FTQ_SZ         = 16,
  parameter int MAX_PREG_SZ    = 7,
  parameter int LREG_SZ        = 5,
  parameter int BR_TAG_SZ      = 4,
  parameter int IC_BLOCK_BYTES = 16,
  parameter int LSU_WIDTH      = 1,
  parameter int RETIRE_WIDTH   = 2,     // == CORE_WIDTH typically
  parameter int FP_FLAGS_SZ    = 5
) (
  input logic clk,
  input logic rst_n
);

  //============================================================================
  // MicroOp - simplified representation matching BOOM's MicroOp bundle
  //============================================================================
  typedef struct packed {
    logic [ROB_ADDR_SZ-1:0]   rob_idx;
    logic [BR_TAG_SZ-1:0]     br_mask;
    logic [$clog2(FTQ_SZ)-1:0] ftq_idx;
    logic                      is_fencei;
    logic                      uses_ldq;
    logic                      uses_stq;
    logic [1:0]                dst_rtype;
    logic [LREG_SZ-1:0]       ldst;
    logic [MAX_PREG_SZ-1:0]   pdst;
    logic [MAX_PREG_SZ-1:0]   stale_pdst;
    logic                      starts_bsy;
    logic                      starts_unsafe;
    logic                      exception;
    logic                      is_unique;
    logic                      is_sys_pc2epc;
    logic                      is_eret;
    logic                      flush_on_commit;
    logic                      fp_val;
    logic                      edge_inst;
    logic                      is_rvc;
    logic [$clog2(IC_BLOCK_BYTES)-1:0] pc_lob;
    logic [XLEN-1:0]          exc_cause;
    logic                      taken;
    logic [2:0]                debug_fsrc;
    logic [31:0]               debug_inst;
  } uop_t;

  //============================================================================
  // Branch Update Info
  //============================================================================
  typedef struct packed {
    logic                      valid;        // b2 valid
    logic                      mispredict;
    logic                      taken;
    uop_t                      uop;
  } br_update_b2_t;

  typedef struct packed {
    logic [BR_TAG_SZ-1:0]     resolve_mask; // b1 resolve mask
    logic [BR_TAG_SZ-1:0]     mispredict_mask; // b1 mispredict mask
    br_update_b2_t             b2;
  } br_update_info_t;

  //============================================================================
  // Writeback Response
  //============================================================================
  typedef struct packed {
    logic                      valid;
    uop_t                      uop;
    logic [XLEN-1:0]          data;
    logic                      predicated;
    logic                      fflags_valid;
    logic [FP_FLAGS_SZ-1:0]   fflags_bits;
  } wb_resp_t;

  //============================================================================
  // Exception bundle
  //============================================================================
  typedef struct packed {
    logic                      valid;
    uop_t                      uop;
    logic [XLEN-1:0]          cause;
    logic [XLEN-1:0]          badvaddr;
  } exception_t;

  //============================================================================
  // Commit Signals
  //============================================================================
  typedef struct packed {
    logic [CORE_WIDTH-1:0]     valids;
    logic [CORE_WIDTH-1:0]     arch_valids;
    uop_t                      uops [CORE_WIDTH];
    logic                      fflags_valid;
    logic [FP_FLAGS_SZ-1:0]   fflags_bits;
    logic [31:0]               debug_insts [CORE_WIDTH];
    logic [XLEN-1:0]          debug_wdata [CORE_WIDTH];
  } commit_signals_t;

  //============================================================================
  // Commit Exception Signals
  //============================================================================
  typedef struct packed {
    logic                      valid;
    logic [$clog2(FTQ_SZ)-1:0] ftq_idx;
    logic                      edge_inst;
    logic                      is_rvc;
    logic [$clog2(IC_BLOCK_BYTES)-1:0] pc_lob;
    logic [XLEN-1:0]          cause;
    logic [XLEN-1:0]          badvaddr;
    logic [2:0]                flush_typ;
  } com_xcpt_t;

  //============================================================================
  // LSU Clear signals
  //============================================================================
  typedef struct packed {
    logic                      valid;
    logic [ROB_ADDR_SZ-1:0]   bits;
  } lsu_clr_t;

  //============================================================================
  // Flush signal
  //============================================================================
  typedef struct packed {
    logic                      valid;
    logic [$clog2(FTQ_SZ)-1:0] ftq_idx;
    logic                      edge_inst;
    logic                      is_rvc;
    logic [$clog2(IC_BLOCK_BYTES)-1:0] pc_lob;
    logic [XLEN-1:0]          badvaddr;
    logic [XLEN-1:0]          cause;
    logic [2:0]                flush_typ;
  } flush_t;

  //============================================================================
  // Signal declarations - Input side (driven by testbench)
  //============================================================================

  // Dispatch / Enqueue
  logic [CORE_WIDTH-1:0]      enq_valids;
  uop_t                       enq_uops [CORE_WIDTH];
  logic                       enq_partial_stall;
  logic [VADDR_BITS_EXT-1:0]  xcpt_fetch_pc;

  // Branch Update
  br_update_info_t            brupdate;

  // Writeback
  wb_resp_t                   wb_resps [NUM_WAKEUP_PORTS];

  // LSU
  lsu_clr_t                   lsu_clr_bsy [CORE_WIDTH];
  lsu_clr_t                   lsu_clr_unsafe [LSU_WIDTH];
  exception_t                 lxcpt;
  exception_t                 csr_replay;

  // Stalls
  logic                       csr_stall;
  logic                       trace_stall;

  // Debug
  logic [XLEN-1:0]            debug_tsc;

  //============================================================================
  // Signal declarations - Output side (driven by DUT)
  //============================================================================

  // ROB pointers
  logic [ROB_ADDR_SZ-1:0]     rob_tail_idx;
  logic [ROB_ADDR_SZ-1:0]     rob_pnr_idx;
  logic [ROB_ADDR_SZ-1:0]     rob_head_idx;

  // Commit
  commit_signals_t            commit;

  // Exception / flush
  com_xcpt_t                  com_xcpt;
  flush_t                     flush;
  logic                       rollback;

  // Status
  logic                       com_load_is_at_rob_head;
  logic                       empty;
  logic                       ready;
  logic                       flush_frontend;

  //============================================================================
  // Clocking blocks
  //============================================================================
  clocking drv_cb @(posedge clk);
    default input #1 output #1;
    // Inputs to DUT
    output enq_valids, enq_uops, enq_partial_stall, xcpt_fetch_pc;
    output brupdate;
    output wb_resps;
    output lsu_clr_bsy, lsu_clr_unsafe, lxcpt, csr_replay;
    output csr_stall, trace_stall;
    output debug_tsc;
    // Outputs from DUT
    input rob_tail_idx, rob_pnr_idx, rob_head_idx;
    input commit, com_xcpt, flush, rollback;
    input com_load_is_at_rob_head, empty, ready, flush_frontend;
  endclocking

  clocking mon_cb @(posedge clk);
    default input #0;
    input enq_valids, enq_uops, enq_partial_stall, xcpt_fetch_pc;
    input brupdate;
    input wb_resps;
    input lsu_clr_bsy, lsu_clr_unsafe, lxcpt, csr_replay;
    input csr_stall, trace_stall;
    input rob_tail_idx, rob_pnr_idx, rob_head_idx;
    input commit, com_xcpt, flush, rollback;
    input com_load_is_at_rob_head, empty, ready, flush_frontend;
  endclocking

  //============================================================================
  // Modports
  //============================================================================
  modport DRV (clocking drv_cb, input clk, rst_n);
  modport MON (clocking mon_cb, input clk, rst_n);
  modport DUT (
    input  clk, rst_n,
    input  enq_valids, enq_uops, enq_partial_stall, xcpt_fetch_pc,
    input  brupdate,
    input  wb_resps,
    input  lsu_clr_bsy, lsu_clr_unsafe, lxcpt, csr_replay,
    input  csr_stall, trace_stall,
    input  debug_tsc,
    output rob_tail_idx, rob_pnr_idx, rob_head_idx,
    output commit, com_xcpt, flush, rollback,
    output com_load_is_at_rob_head, empty, ready, flush_frontend
  );

endinterface : rob_if
