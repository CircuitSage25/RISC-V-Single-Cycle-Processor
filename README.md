# Single-cycle RISC-V processor

[![Verification](https://github.com/CircuitSage25/RISC-V-Single-Cycle-Processor/actions/workflows/verify.yml/badge.svg)](https://github.com/CircuitSage25/RISC-V-Single-Cycle-Processor/actions/workflows/verify.yml) · [Engineering portfolio](https://github.com/CircuitSage25/ECE-Engineering-Portfolio) · [RISC-V-Pipelined-Processor](https://github.com/CircuitSage25/RISC-V-Pipelined-Processor)

This 32-bit core executes a 31-instruction subset of RV32I. A separate Python interpreter checks program order, register writes and memory side effects against a GNU-assembled test program.

## Architecture

```mermaid
flowchart LR
    PC[PC] --> ROM[Instruction memory]
    ROM --> RF[Register read]
    RF --> EX[ALU and control]
    EX --> MEM[Data memory]
    EX --> WB[Writeback mux]
    MEM --> WB
    WB --> RF
    EX -->|Next PC| PC
```

The [core](rtl/core.v) starts at PC 0 after synchronous reset. Separate instruction and data ports require combinational reads and rising-edge stores. Addresses are byte addresses. Register x0 always reads zero. Only use `rd` and `value` when `write_rd` is high. `commit_pc` identifies the instruction retiring when `commit` is high.

A valid instruction retires on each active edge. A taken branch selects a new PC directly. The signal `flush` is the redirect indication shared with the pipeline interface. `stall` is tied low. The load path includes instruction fetch, register read, address generation, memory read and writeback in the same cycle.

### Supported instructions

The [execution unit](rtl/execute.v) implements these operations.

- Register ALU — `ADD SUB SLL SLT SLTU XOR SRL SRA OR AND`
- Immediate ALU — `ADDI SLTI SLTIU XORI ORI ANDI SLLI SRLI SRAI`
- Upper immediates and jumps — `LUI AUIPC JAL JALR`
- Branches — `BEQ BNE BLT BGE BLTU BGEU`
- Aligned word access — `LW SW`

Unsupported instructions and misaligned data or taken control transfers stop the core until reset. The faulting instruction cannot retire or write memory.

### Verification

The [directed assembly](tb/directed.S) tests dependencies, signed and unsigned comparisons, a backward loop and odd JALR target masking. The [reference model](scripts/oracle.py) adds 768 seeded instructions, invokes GNU binutils and independently decodes the binary. Each run checks **814 retirements, 99 stores, 13 redirects and all 64 final memory words**. All 31 operations execute.

Icarus 12.0, Verilator 5.020 and an Icarus replay of the Yosys 0.33 netlist each ran five terminal cases. The program ends with an illegal opcode, a misaligned load, store or jump, or an unsupported multiply. Each run took **815 cycles** through halt with **0 stalls**. The checker also rejected a corrupted first writeback expectation. [Trace excerpt](results/retirement.txt) · [Generic synthesis report](results/synthesis.txt) · 6,451 generic cells.

## Reproduce the run

From a clean checkout on Ubuntu 24.04 with Python 3 and GNU Make, install the following dependencies.

```bash
sudo apt-get update
sudo apt-get install -y make iverilog yosys verilator g++ binutils-riscv64-linux-gnu gtkwave xvfb xauth xdotool imagemagick python3-pil fonts-dejavu-core
make verify
make evidence
```

The build directory contains the complete cycle trace, generated assembly, expected writes and synthesized Verilog. The [workflow](.github/workflows/verify.yml) saves the VCD and generated reports as artifacts. Compare [the test log](results/summary.txt) with the output in `build/report/`. Open the [saved signal list](waves/view.gtkw) with `gtkwave -r waves/view.rc build/trace.vcd waves/view.gtkw`.

## Simulation Results (Required)

The store at PC 0C hex writes 18 hex to address zero. LW must return that value and the next SUB must write 0C hex to x4. The following BEQ must skip the store at PC 1C hex.

![Annotated waveform from the checked simulation](results/simulation.png)

## Simulation Results (Observed)

At 71 ns the SUB at PC 14 hex presents 0C hex for x4. The next committed PCs are 18 and 24 hex, so the wrong-path store never retires.

![Native GTKWave capture with the saved marker](results/gtkwave.png)

## Scope and next steps

This educational subset excludes byte and halfword accesses, fences, system instructions, interrupts and wait states. The cycle count includes fault handling. It gives no clock-frequency estimate. Next, add subword loads and stores with signed extension and lane enables.

## Interview question

**What limits the clock period?** The longest combinational path between registers sets the minimum period. A load can cross both memories in this design.

[MIT license](LICENSE) · [Testbench](tb/bench.sv) · [Build targets](Makefile)
