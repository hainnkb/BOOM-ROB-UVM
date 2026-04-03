# BOOM ROB UVM Verification Environment

## Overview

This is a complete UVM (Universal Verification Methodology) testbench environment for
verifying the **Reorder Buffer (ROB)** module from the
[RISC-V BOOM Core](https://github.com/riscv-boom/riscv-boom) (v4).

The BOOM ROB is a banked circular buffer that tracks all inflight instructions in the
out-of-order pipeline. It supports superscalar dispatch/commit (W banks), branch
speculation and recovery, exception handling, and a Point-of-No-Return (PNR) pointer
for safe speculation tracking.

---

## Directory Structure

```
boom_rob_uvm/
├── rtl/
│   ├── rob_if.sv                  # SystemVerilog interface (DUT port mapping)
│   └── rob_behavioral_model.sv    # Behavioral stand-in model for TB development
├── tb/
│   ├── rob_pkg.sv                 # Package: parameters, types, enums
│   ├── rob_tb_top.sv              # Top-level testbench module
│   ├── agents/
│   │   ├── rob_seq_item.sv        # Transaction (sequence item)
│   │   ├── rob_driver.sv          # Pin-level driver
│   │   ├── rob_monitor.sv         # Passive observer with analysis ports
│   │   └── rob_agent.sv           # Agent (driver + monitor + sequencer)
│   ├── env/
│   │   └── rob_env.sv             # UVM environment
│   ├── sequences/
│   │   └── rob_sequences.sv       # 9 test sequences
│   ├── scoreboard/
│   │   └── rob_scoreboard.sv      # Reference model + checker
│   ├── coverage/
│   │   └── rob_coverage.sv        # Functional coverage (9 covergroups)
│   └── tests/
│       └── rob_tests.sv           # 10 UVM test classes
├── sim/
│   ├── Makefile                   # Build/run for VCS, Questa, Xcelium
│   └── filelist.f                 # Compilation file list
└── docs/
    └── README.md                  # This file
```

---

## Architecture

```
                    ┌─────────────────────────────────────────┐
                    │              rob_tb_top                  │
                    │                                         │
                    │  ┌──────────┐      ┌────────────────┐  │
                    │  │  Clock   │      │   rob_if        │  │
                    │  │  & Reset │─────▶│  (Interface)    │  │
                    │  └──────────┘      └───────┬────────┘  │
                    │                            │           │
                    │         ┌───────────────────┤           │
                    │         │                   │           │
                    │         ▼                   ▼           │
                    │  ┌─────────────┐    ┌──────────────┐   │
                    │  │    DUT      │    │  rob_env      │   │
                    │  │  (Rob.v /   │    │               │   │
                    │  │  behavioral)│    │ ┌───────────┐ │   │
                    │  └─────────────┘    │ │ rob_agent │ │   │
                    │                     │ │  ┌─sqr──┐ │ │   │
                    │                     │ │  ├─drv──┤ │ │   │
                    │                     │ │  └─mon──┘ │ │   │
                    │                     │ └─────┬─────┘ │   │
                    │                     │       │       │   │
                    │                     │  ┌────▼────┐  │   │
                    │                     │  │   scb   │  │   │
                    │                     │  │(refmodel│  │   │
                    │                     │  │+checker)│  │   │
                    │                     │  └─────────┘  │   │
                    │                     │  ┌─────────┐  │   │
                    │                     │  │   cov   │  │   │
                    │                     │  │(coverage│  │   │
                    │                     │  │ groups) │  │   │
                    │                     │  └─────────┘  │   │
                    │                     └───────────────┘   │
                    └─────────────────────────────────────────┘
```

---

## Key Features Verified

| Feature                        | Sequence                           | Coverage Group      |
|-------------------------------|------------------------------------|---------------------|
| Basic dispatch & in-order commit | `rob_basic_dispatch_commit_seq`  | `cg_dispatch`, `cg_commit` |
| Out-of-order writeback         | `rob_ooo_writeback_seq`           | `cg_writeback`      |
| ROB full/empty conditions      | `rob_fill_drain_seq`              | `cg_rob_status`, `cg_corner_cases` |
| Branch mispredict & recovery   | `rob_branch_mispredict_seq`       | `cg_branch`         |
| Exception handling & flush     | `rob_exception_seq`               | `cg_flush`          |
| Partial row dispatch           | `rob_partial_dispatch_seq`        | `cg_dispatch`       |
| CSR stall blocking commit      | `rob_csr_stall_seq`               | `cg_interactions`   |
| Unique instruction (fence.i)   | `rob_unique_instr_seq`            | `cg_rob_status`     |
| Stress / random mixed ops      | `rob_stress_seq`                  | All groups          |
| Pointer wrap-around            | `rob_fill_drain_seq`              | `cg_rob_pointers`   |

---

## Integrating with the Real BOOM ROB RTL

### Step 1: Generate Verilog from Chisel

```bash
cd chipyard
sbt "project boom" "runMain boom.v4.system.Generator \
  --target-dir generated-src \
  --top-module boom.v4.exu.Rob"
```

Or extract `Rob.v` from a full BOOM build in Chipyard.

### Step 2: Create a Verilog Wrapper

The Chisel-generated Verilog will have flattened port names like:

```verilog
module Rob(
  input         clock,
  input         reset,
  input         io_enq_valids_0,
  input         io_enq_valids_1,
  input  [5:0]  io_enq_uops_0_rob_idx,
  ...
  output [5:0]  io_rob_tail_idx,
  output        io_empty,
  ...
);
```

Create `rtl/rob_dut_wrapper.sv` that maps these flat ports to the `rob_if` interface
signals. Then replace the behavioral model instantiation in `rob_tb_top.sv`.

### Step 3: Update the Filelist

Add the generated Verilog and wrapper to `sim/filelist.f`:

```
../rtl/Rob.v
../rtl/rob_dut_wrapper.sv
```

### Step 4: Adjust Parameters

Edit `rob_pkg.sv` to match your BOOM configuration:

```systemverilog
parameter int CORE_WIDTH       = 4;    // For 4-wide BOOM
parameter int NUM_ROB_ROWS     = 64;   // For LargeBoomConfig
parameter int NUM_ROB_ENTRIES  = 256;
parameter int NUM_WAKEUP_PORTS = 6;
```

---

## Running Tests

```bash
cd sim/

# Basic test (VCS)
make run TEST=rob_basic_test SIMULATOR=vcs

# With waveforms
make run TEST=rob_basic_test WAVES=1

# With coverage
make run TEST=rob_regression_test COV=1

# Questa
make run TEST=rob_stress_test SIMULATOR=questa

# Xcelium
make run TEST=rob_exception_test SIMULATOR=xcelium

# Run all tests
make run_all

# Full regression
make test_regression
```

### Available Tests

| Make Target              | UVM Test Class              | Description                    |
|-------------------------|-----------------------------|--------------------------------|
| `test_basic`            | `rob_basic_test`            | Dispatch → writeback → commit  |
| `test_ooo_wb`           | `rob_ooo_wb_test`           | Out-of-order writeback         |
| `test_fill_drain`       | `rob_fill_drain_test`       | Fill ROB to capacity           |
| `test_branch_mispredict`| `rob_branch_mispredict_test`| Branch mispredict recovery     |
| `test_exception`        | `rob_exception_test`        | Exception + flush handling     |
| `test_partial_dispatch` | `rob_partial_dispatch_test` | Partial row dispatch + stall   |
| `test_csr_stall`        | `rob_csr_stall_test`        | CSR stall blocks commit        |
| `test_unique_instr`     | `rob_unique_instr_test`     | Fence.i / wait_till_empty      |
| `test_stress`           | `rob_stress_test`           | 1000 random mixed transactions |
| `test_regression`       | `rob_regression_test`       | All sequences back-to-back     |

---

## Scoreboard Checks

The reference model (`rob_scoreboard`) validates:

- No dispatch to full ROB
- No overwrite of valid ROB entries
- Writeback targets valid, busy entries
- Commit only of valid, non-busy entries
- Proper head/tail pointer tracking
- Exception state consistency
- ROB drains to empty after flush

---

## Coverage Targets

9 covergroups targeting ~95% functional coverage:

- **`cg_rob_pointers`** — Head, tail, PNR across all quadrants + cross coverage
- **`cg_rob_status`** — Empty, ready, flush_frontend, rollback
- **`cg_dispatch`** — Dispatch width patterns + partial stall
- **`cg_commit`** — Commit width + architectural validity + fflags
- **`cg_flush`** — Flush types (exception, refetch, eret, next)
- **`cg_branch`** — Branch resolution: correct vs mispredict
- **`cg_writeback`** — Concurrent writeback port usage
- **`cg_interactions`** — CSR stall, LSU exceptions, load-at-head
- **`cg_corner_cases`** — Simultaneous dispatch+commit, near-full dispatch
