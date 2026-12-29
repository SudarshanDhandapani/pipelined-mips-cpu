"""Build the CPU with Verilator and run one program on it."""
import subprocess
import tempfile
from functools import lru_cache
from pathlib import Path

from asm import assemble

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build"


@lru_cache(maxsize=1)
def build():
    cmd = ["verilator", "--binary", "--timing", "-Wno-fatal", "-Wno-lint", "-Wno-style",
           f"-I{ROOT / 'rtl'}", "--top-module", "tb_cpu", "--Mdir", str(BUILD),
           *map(str, sorted((ROOT / "rtl").glob("*.sv"))), str(ROOT / "tb" / "tb_cpu.sv")]
    done = subprocess.run(cmd, capture_output=True, text=True)
    if done.returncode:
        raise RuntimeError(done.stderr)
    return BUILD / "Vtb_cpu"


def run(source):
    """Return (halted, registers, data_memory, cycles) after running assembly source."""
    exe = build()
    with tempfile.TemporaryDirectory() as tmp:
        words = assemble(source)
        words += [0] * (1024 - len(words))
        Path(tmp, "program.hex").write_text("".join(f"{w:08x}\n" for w in words))
        out = subprocess.run([str(exe)], cwd=tmp, capture_output=True, text=True, timeout=60).stdout
    regs, mem, halted, cycles = [0] * 32, [0] * 16, False, 0
    for f in (line.split() for line in out.splitlines()):
        if f[:1] == ["halted"]:
            halted, cycles = f[1] == "1", int(f[3])
        elif f[:1] in (["r"], ["m"]):
            (regs if f[0] == "r" else mem)[int(f[1])] = int(f[2], 16) if "x" not in f[2] else None
    return halted, regs, mem, cycles
