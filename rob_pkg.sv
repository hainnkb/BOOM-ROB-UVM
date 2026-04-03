//==============================================================================
// ROB UVM Testbench Package
// Common definitions, parameters, and types for BOOM ROB verification
//==============================================================================

package rob_pkg;

  import uvm_pkg::*;
  `include "uvm_macros.svh"

  //============================================================================
  // Parameters (matching BOOM default configuration)
  //============================================================================
  parameter int CORE_WIDTH       = 2;
  parameter int NUM_ROB_ROWS     = 32;
  parameter int NUM_ROB_ENTRIES  = CORE_WIDTH * NUM_ROB_ROWS; // 64
  parameter int NUM_WAKEUP_PORTS = 4;
  parameter int ROB_ADDR_SZ     = $clog2(NUM_ROB_ENTRIES);    // 6
  parameter int XLEN            = 64;
  parameter int VADDR_BITS_EXT  = 40;
  parameter int FTQ_SZ          = 16;
  parameter int MAX_PREG_SZ     = 7;
  parameter int LREG_SZ         = 5;
  parameter int BR_TAG_SZ       = 4;
  parameter int IC_BLOCK_BYTES  = 16;
  parameter int LSU_WIDTH       = 1;
  parameter int RETIRE_WIDTH    = CORE_WIDTH;
  parameter int FP_FLAGS_SZ     = 5;

  //============================================================================
  // ROB FSM States (matching Chisel Enum)
  //============================================================================
  typedef enum logic [1:0] {
    ROB_STATE_RESET          = 2'b00,
    ROB_STATE_NORMAL         = 2'b01,
    ROB_STATE_WAIT_TILL_EMPTY = 2'b10,
    ROB_STATE_ROLLBACK       = 2'b11
  } rob_state_e;

  //============================================================================
  // Flush Types (matching FlushTypes object in Chisel)
  //============================================================================
  typedef enum logic [2:0] {
    FLUSH_NONE    = 3'd0,
    FLUSH_XCPT    = 3'd1,  // Exception occurred
    FLUSH_REFETCH = 3'd2,  // Flush and refetch head instruction
    FLUSH_ERET    = 3'd3,  // Environment return (2+1)
    FLUSH_NEXT    = 3'd4   // Flush and fetch next instruction
  } flush_type_e;

  //============================================================================
  // Register Types
  //============================================================================
  typedef enum logic [1:0] {
    RT_FIX = 2'b00,
    RT_FLT = 2'b01,
    RT_X   = 2'b10
  } reg_type_e;

  //============================================================================
  // Mini Exception Causes
  //============================================================================
  parameter logic [XLEN-1:0] MINI_EXCEPTION_MEM_ORDERING = 64'h10;
  parameter logic [XLEN-1:0] MINI_EXCEPTION_CSR_REPLAY   = 64'h11;

  //============================================================================
  // Transaction types for sequencer
  //============================================================================
  typedef enum {
    ROB_TXN_DISPATCH,
    ROB_TXN_WRITEBACK,
    ROB_TXN_BRANCH_UPDATE,
    ROB_TXN_LSU_CLR_BSY,
    ROB_TXN_LSU_CLR_UNSAFE,
    ROB_TXN_EXCEPTION,
    ROB_TXN_CSR_REPLAY,
    ROB_TXN_CSR_STALL,
    ROB_TXN_IDLE
  } rob_txn_type_e;

endpackage : rob_pkg
