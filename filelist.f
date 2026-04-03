// ROB UVM Testbench File List
// Compile order matters - packages and interfaces first

// RTL
../rtl/rob_if.sv
../rtl/rob_behavioral_model.sv

// Package
../tb/rob_pkg.sv

// Agent components
../tb/agents/rob_seq_item.sv
../tb/agents/rob_driver.sv
../tb/agents/rob_monitor.sv
../tb/agents/rob_agent.sv

// Scoreboard
../tb/scoreboard/rob_scoreboard.sv

// Coverage
../tb/coverage/rob_coverage.sv

// Sequences
../tb/sequences/rob_sequences.sv

// Environment
../tb/env/rob_env.sv

// Tests
../tb/tests/rob_tests.sv

// Top
../tb/rob_tb_top.sv
