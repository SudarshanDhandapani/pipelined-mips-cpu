import unittest

from sim import run


class CpuTest(unittest.TestCase):
    def check(self, source, regs=None, mem=None):
        halted, got_r, got_m, _ = run(source)
        self.assertTrue(halted, "program did not halt")
        for n, v in (regs or {}).items():
            self.assertEqual(got_r[n], v & 0xFFFFFFFF, f"register ${n} = {got_r[n]:#x}")
        for n, v in (mem or {}).items():
            self.assertEqual(got_m[n], v & 0xFFFFFFFF, f"memory[{n}] = {got_m[n]:#x}")

    def test_alu(self):
        self.check("""
            addi $1, $0, 12
            addi $2, $0, -5
            add $3, $1, $2
            sub $4, $1, $2
            and $5, $1, $2
            or  $6, $1, $2
            xor $7, $1, $2
            nor $8, $1, $2
            slt $9, $2, $1
            sltu $10, $2, $1
            slti $11, $2, 0
            sltiu $12, $1, 13
            andi $13, $2, 0xF0F0
            ori  $14, $1, 0x8000
            xori $15, $1, 0xFFFF
            halt
        """, {3: 7, 4: 17, 5: 8, 6: -1, 7: -9, 8: 0, 9: 1, 10: 0, 11: 1, 12: 1,
              13: 0xF0F0, 14: 0x800C, 15: 0xFFF3})

    def test_shifts_and_bit_operations(self):
        self.check("""
            lui $1, 0x8123
            ori $1, $1, 0x4567
            sll $2, $1, 4
            srl $3, $1, 4
            sra $4, $1, 4
            brev $5, $1
            bswp $6, $1
            halt
        """, {2: 0x12345670, 3: 0x08123456, 4: 0xF8123456, 5: 0xE6A2C481, 6: 0x67452381})

    def test_forwarding_chain(self):
        self.check("""
            addi $1, $0, 1
            add $2, $1, $1
            add $3, $2, $1
            add $4, $3, $2
            add $5, $4, $3
            add $6, $5, $1
            halt
        """, {2: 2, 3: 3, 4: 5, 5: 8, 6: 9})

    def test_register_zero_is_constant(self):
        self.check("""
            addi $0, $0, 9
            add $1, $0, $0
            halt
        """, {0: 0, 1: 0})

    def test_load_store_and_load_use(self):
        self.check("""
            lui $10, 0x4000
            addi $1, $0, 321
            sw $1, 0($10)
            lw $2, 0($10)
            add $3, $2, $2
            sw $3, 1($10)
            lw $4, 1($10)
            sw $4, 2($10)
            halt
        """, {2: 321, 3: 642, 4: 642}, {0: 321, 1: 642, 2: 642})

    def test_byte_and_halfword(self):
        self.check("""
            lui $10, 0x4000
            lui $1, 0x1234
            ori $1, $1, 0xABCD
            sw $0, 0($10)
            sb $1, 0($10)
            sw $0, 1($10)
            sh $1, 1($10)
            sw $1, 2($10)
            lbu $2, 2($10)
            lhu $3, 2($10)
            halt
        """, {2: 0xCD, 3: 0xABCD}, {0: 0xCD, 1: 0xABCD})

    def test_branches_in_a_loop(self):
        self.check("""
            addi $1, $0, 10
            addi $2, $0, 0
        loop:
            add $2, $2, $1
            addi $1, $1, -1
            bne $1, $0, loop
            beq $1, $0, done
            addi $3, $0, 99
        done:
            halt
        """, {1: 0, 2: 55, 3: 0})

    def test_branch_after_load(self):
        self.check("""
            lui $10, 0x4000
            addi $1, $0, 7
            sw $1, 0($10)
            lw $2, 0($10)
            beq $2, $1, ok
            addi $3, $0, 1
        ok:
            halt
        """, {2: 7, 3: 0})

    def test_jump(self):
        self.check("""
            j over
            addi $1, $0, 1
        over:
            addi $2, $0, 2
            halt
        """, {1: 0, 2: 2})

    def test_call_and_return(self):
        self.check("""
            addi $4, $0, 6
            jal double
            nop
            addi $6, $5, 1
            halt
        double:
            add $5, $4, $4
            jr $31
        """, {5: 12, 6: 13})

    def test_call_in_a_loop(self):
        self.check("""
            addi $1, $0, 4
        loop:
            jal inc
            nop
            addi $1, $1, -1
            bne $1, $0, loop
            halt
        inc:
            addi $2, $2, 3
            jr $31
        """, {2: 12})

    def test_load_linked_store_conditional(self):
        self.check("""
            lui $10, 0x4000
            addi $1, $0, 5
            sw $1, 0($10)
            ll $2, 0($10)
            addi $3, $0, 8
            sc $3, 0($10)
            addi $4, $0, 9
            sc $4, 0($10)
            halt
        """, {2: 5, 3: 1, 4: 0}, {0: 8})

    def test_store_breaks_link(self):
        self.check("""
            lui $10, 0x4000
            ll $2, 0($10)
            addi $1, $0, 5
            sw $1, 0($10)
            addi $3, $0, 8
            sc $3, 0($10)
            halt
        """, {3: 0}, {0: 5})

    def test_cp0_moves(self):
        self.check("""
            addi $1, $0, 77
            mtc0 $1, $14
            mfc0 $2, $14
            nop
            nop
            nop
            mfc0 $3, $14
            halt
        """, {2: 77, 3: 77})

    def test_reserved_instruction_exception(self):
        source = """
            addi $1, $0, 1
            .word 0xF4000000
            addi $2, $0, 2
            halt
        """ + "nop\n" * 508 + """
            mfc0 $3, $13
            mfc0 $4, $14
            halt
        """
        self.check(source, {1: 1, 2: 0, 3: 0x28, 4: 1})


if __name__ == "__main__":
    unittest.main()
