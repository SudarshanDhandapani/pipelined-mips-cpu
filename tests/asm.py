"""Small assembler for the instruction set this CPU decodes (word-addressed)."""

R3 = {"add": 0x20, "addu": 0x21, "sub": 0x22, "subu": 0x23, "and": 0x24, "or": 0x25,
      "xor": 0x26, "nor": 0x27, "slt": 0x2A, "sltu": 0x2B}
SHIFT = {"sll": 0x00, "srl": 0x02, "sra": 0x03}
UNARY = {"brev": 0x30, "bswp": 0x33}
IMM = {"addi": 0x08, "addiu": 0x09, "slti": 0x0A, "sltiu": 0x0B, "andi": 0x0C,
       "ori": 0x0D, "xori": 0x0E}
MEM = {"lw": 0x23, "lbu": 0x24, "lhu": 0x25, "sb": 0x28, "sh": 0x29, "sw": 0x2B,
       "ll": 0x30, "sc": 0x38}
HALT = 0xFC000000


def assemble(source):
    lines, labels = [], {}
    for raw in source.splitlines():
        line = raw.split("#")[0].strip()
        while ":" in line:
            label, line = line.split(":", 1)
            labels[label.strip()] = len(lines)
            line = line.strip()
        if line:
            lines.append(line)
    return [encode(line, pc, labels) for pc, line in enumerate(lines)]


def encode(line, pc, labels):
    op, _, rest = line.partition(" ")
    a = [x.strip() for x in rest.split(",") if x.strip()]
    reg = lambda s: int(s.lstrip("$"))
    val = lambda s: labels[s] if s in labels else int(s, 0)
    i = lambda o, rs, rt, imm: o << 26 | rs << 21 | rt << 16 | (imm & 0xFFFF)
    r = lambda rs, rt, rd, sh, fn: rs << 21 | rt << 16 | rd << 11 | sh << 6 | fn
    if op in R3:
        return r(reg(a[1]), reg(a[2]), reg(a[0]), 0, R3[op])
    if op in SHIFT:
        return r(0, reg(a[1]), reg(a[0]), val(a[2]), SHIFT[op])
    if op in UNARY:
        return r(0, reg(a[1]), reg(a[0]), 0, UNARY[op])
    if op in IMM:
        return i(IMM[op], reg(a[1]), reg(a[0]), val(a[2]))
    if op in MEM:
        off, base = a[1].rstrip(")").split("(")
        return i(MEM[op], reg(base), reg(a[0]), val(off))
    if op in ("beq", "bne"):
        return i(4 if op == "beq" else 5, reg(a[0]), reg(a[1]), val(a[2]) - (pc + 1))
    if op in ("j", "jal"):
        return (2 if op == "j" else 3) << 26 | val(a[0])
    if op == "lui":
        return i(0x0F, 0, reg(a[0]), val(a[1]))
    if op == "jr":
        return r(reg(a[0]), 0, 0, 0, 0x08)
    if op in ("mfc0", "mtc0"):
        return 0x10 << 26 | (4 if op == "mtc0" else 0) << 21 | reg(a[0]) << 16 | reg(a[1]) << 11
    if op == "nop":
        return 0
    if op == "halt":
        return HALT
    if op == ".word":
        return val(a[0])
    raise ValueError(f"unknown instruction: {line}")
