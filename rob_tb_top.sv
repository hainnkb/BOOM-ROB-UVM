//==============================================================================
// ROB UVM Testbench Top
// Top-level module instantiating DUT, interface, and UVM test infrastructure
//==============================================================================

`timescale 1ns/1ps

module rob_tb_top;

  import uvm_pkg::*;
  `include "uvm_macros.svh"
  import rob_pkg::*;

  //============================================================================
  // Clock and Reset Generation
  //============================================================================
  logic clk;
  logic rst_n;

  parameter CLK_PERIOD = 10; // 100MHz

  initial begin
    clk = 0;
    forever #(CLK_PERIOD/2) clk = ~clk;
  end

  initial begin
    rst_n = 0;
    repeat(10) @(posedge clk);
    rst_n = 1;
    `uvm_info("TB_TOP", "Reset released", UVM_LOW)
  end

  //============================================================================
  // Interface Instantiation
  //============================================================================
  rob_if #(
    .CORE_WIDTH     (rob_pkg::CORE_WIDTH),
    .NUM_ROB_ROWS   (rob_pkg::NUM_ROB_ROWS),
    .NUM_ROB_ENTRIES (rob_pkg::NUM_ROB_ENTRIES),
    .NUM_WAKEUP_PORTS(rob_pkg::NUM_WAKEUP_PORTS),
    .ROB_ADDR_SZ    (rob_pkg::ROB_ADDR_SZ),
    .XLEN           (rob_pkg::XLEN),
    .VADDR_BITS_EXT (rob_pkg::VADDR_BITS_EXT),
    .FTQ_SZ         (rob_pkg::FTQ_SZ),
    .MAX_PREG_SZ    (rob_pkg::MAX_PREG_SZ),
    .LREG_SZ        (rob_pkg::LREG_SZ),
    .BR_TAG_SZ      (rob_pkg::BR_TAG_SZ),
    .IC_BLOCK_BYTES (rob_pkg::IC_BLOCK_BYTES),
    .LSU_WIDTH      (rob_pkg::LSU_WIDTH),
    .RETIRE_WIDTH   (rob_pkg::RETIRE_WIDTH),
    .FP_FLAGS_SZ    (rob_pkg::FP_FLAGS_SZ)
  ) rob_vif (
    .clk   (clk),
    .rst_n (rst_n)
  );

  //============================================================================
  // DUT Instantiation
  //============================================================================
  // NOTE: Replace this with the actual Chisel-generated Verilog module
  // after running BOOM through the Chisel/FIRRTL compilation flow.
  //
  // The Chisel ROB module generates a Verilog file named something like:
  //   Rob.v or Rob_2wide.v
  //
  // Connect it here:
  //
  // Rob dut (
  //   .clock                    (clk),
  //   .reset                    (~rst_n),
  //   .io_enq_valids_0          (rob_vif.enq_valids[0]),
  //   .io_enq_valids_1          (rob_vif.enq_valids[1]),
  //   .io_enq_uops_0_rob_idx   (rob_vif.enq_uops[0].rob_idx),
  //   ... (map all ports)
  //   .io_rob_tail_idx          (rob_vif.rob_tail_idx),
  //   .io_rob_head_idx          (rob_vif.rob_head_idx),
  //   .io_empty                 (rob_vif.empty),
  //   .io_ready                 (rob_vif.ready),
  //   ... etc
  // );

  //============================================================================
  // Behavioral ROB Model (Stand-in for DUT during TB development)
  // This provides basic ROB behavior for testbench development/debug
  // Replace with actual Chisel-generated Verilog for real verification
  //============================================================================
  rob_behavioral_model #(
    .CORE_WIDTH     (rob_pkg::CORE_WIDTH),
    .NUM_ROB_ROWS   (rob_pkg::NUM_ROB_ROWS),
    .NUM_WAKEUP_PORTS(rob_pkg::NUM_WAKEUP_PORTS),
    .ROB_ADDR_SZ    (rob_pkg::ROB_ADDR_SZ)
  ) dut_model (
    .vif (rob_vif)
  );

  //============================================================================
  // UVM Configuration and Test Launch
  //============================================================================
  initial begin
    // Set virtual interface in config DB
    uvm_config_db#(virtual rob_if)::set(null, "*", "vif", rob_vif);

    // Enable waveform dumping
    `ifdef DUMP_WAVES
      $dumpfile("rob_tb.vcd");
      $dumpvars(0, rob_tb_top);
    `endif

    // Run UVM test
    run_test();
  end

  //============================================================================
  // Watchdog Timer
  //============================================================================
  initial begin
    #1_000_000ns;
    `uvm_fatal("TB_TOP", "Simulation timeout! Watchdog timer expired.")
  end

endmodule : rob_tb_top
