"""Random programs, checked against a simple one-instruction-at-a-time model."""
import random
import unittest

from sim import run

M = 0xFFFFFFFF
signed = lambda v: v - (1 << 32) if v & 0x80000000 else v

R3 = {"add": lambda a, b: a + b, "sub": lambda a, b: a - b, "and": lambda a, b: a & b,
      "or": lambda a, b: a | b, "xor": lambda a, b: a ^ b, "nor": lambda a, b: ~(a | b),
      "slt": lambda a, b: int(signed(a) < signed(b)), "sltu": lambda a, b: int(a < b)}
SHIFT = {"sll": lambda a, n: a << n, "srl": lambda a, n: a >> n, "sra": lambda a, n: signed(a) >> n}


def generate(seed, length=60):
    """Return (source, expected registers, expected memory). Branches only go forward."""
    rng = random.Random(seed)
    regs, mem = [0] * 32, [0] * 16
    lines, label = ["lui $10, 0x4000"], 0
    regs[10] = 0x40000000
    skip_until, skip = None, 0
    reg = lambda: rng.randint(1, 6)  # few registers, so dependencies are common
    for _ in range(length):
        kind = rng.choice(["r", "r", "r", "shift", "imm", "lw", "sw", "branch"])
        if kind == "branch" and skip_until is None:
            op, a, b = rng.choice(["beq", "bne"]), reg(), rng.choice([0, reg()])
            label, skip, skip_until = label + 1, rng.randint(1, 3), f"L{label + 1}"
            lines.append(f"{op} ${a}, ${b}, {skip_until}")
            if (regs[a] == regs[b]) != (op == "beq"):
                skip = -skip  # not taken: the following instructions still execute
            continue
        taken = skip_until is not None and skip > 0
        d, a, b, off = reg(), reg(), reg(), rng.randint(0, 7)
        if kind in ("r", "branch"):
            op = rng.choice(list(R3))
            line, result = f"{op} ${d}, ${a}, ${b}", R3[op](regs[a], regs[b])
        elif kind == "shift":
            op, n = rng.choice(list(SHIFT)), rng.randint(0, 31)
            line, result = f"{op} ${d}, ${a}, {n}", SHIFT[op](regs[a], n)
        elif kind == "imm":
            n = rng.randint(-32768, 32767)
            line, result = f"addi ${d}, ${a}, {n}", regs[a] + n
        elif kind == "lw":
            line, result = f"lw ${d}, {off}($10)", mem[off]
        else:
            line, result = f"sw ${a}, {off}($10)", None
            if not taken:
                mem[off] = regs[a]
        lines.append(line)
        if result is not None and not taken:
            regs[d] = result & M
        if skip_until is not None:
            skip += -1 if skip > 0 else 1
            if skip == 0:
                lines.append(f"{skip_until}:")
                skip_until = None
    if skip_until is not None:
        lines.append(f"{skip_until}:")
    lines.append("halt")
    return "\n".join(lines), regs, mem


class RandomProgramTest(unittest.TestCase):
    def test_random_programs(self):
        for seed in range(300):
            source, regs, mem = generate(seed)
            with self.subTest(seed=seed):
                halted, got_r, got_m, _ = run(source)
                self.assertTrue(halted)
                self.assertEqual(got_r, regs, source)
                self.assertEqual(got_m, mem, source)


if __name__ == "__main__":
    unittest.main()
