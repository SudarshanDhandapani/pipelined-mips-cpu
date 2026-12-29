# 32-bit Pipelined MIPS CPU

A five-stage pipelined CPU in SystemVerilog that runs a MIPS subset. Developed as a course project at Arizona State University.

## Features

- Stages: fetch, decode, execute, memory, write-back
- Forwarding to the execute stage, branch comparison and `jr`
- Stalls for load-use, branch and `jr` dependencies
- 8-entry fully associative instruction cache (CAM) with its controller
- Byte, halfword and word loads and stores
- `ll` / `sc` atomic pair
- Reserved-instruction exception with Cause and EPC registers, `mfc0` / `mtc0`
- Two extra instructions: bit reverse (`brev`) and byte swap (`bswp`)

## Instructions

| Group | Instructions |
|---|---|
| Arithmetic and logic | `add addu addi addiu sub subu and andi or ori xor xori nor lui` |
| Compare and shift | `slt sltu slti sltiu sll srl sra brev bswp` |
| Memory | `lw lbu lhu sw sb sh ll sc` |
| Control | `beq bne j jal jr halt` |
| System | `mfc0 mtc0` |

## Differences from standard MIPS

- Memory is word-addressed: the PC and load/store offsets count words.
- Data memory starts at `0x40000000`.
- `sb` / `sh` / `lbu` / `lhu` use the low byte or halfword of the addressed word.
- The instruction after a jump or taken branch is not executed. `jal` saves PC + 2, so put a `nop` after it.
- `add`, `addi` and `sub` do not trap on overflow.
- Exceptions vector to word address `0x200`. There is no `eret`.

## Layout

- `rtl/`: the CPU
- `tb/`: testbench
- `tests/`: a small assembler, directed tests and randomized tests

## Run the tests

Needs Python 3.10+ and [Verilator](https://www.veripool.org/verilator/) 5.

```bash
python3 -m unittest discover -s tests -v
```

The directed tests cover each feature. The randomized test runs 300 generated programs (arithmetic, logic, shifts, loads, stores and forward branches) and compares registers and data memory with a Python reference model.
