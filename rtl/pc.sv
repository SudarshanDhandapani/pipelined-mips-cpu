// program counter
module pc
  #(
   parameter BITS=32,
    // default number of BITS per word
   parameter EXCEPT_ADDR=32'h0000_0200
   )
   (

   output logic [BITS-1:0] pc_addr,      // current instruction address

   input                clk,             // system clock
   input  [BITS-7:0]    addr,            // jump address
   input                rst_,            // system reset
   input                exception,
   input                jmp,             // take a jump
   input                load_instr,      // load the next address

   // HW08: freeze the PC while an unresolved pipeline hazard
   // is being handled so the current instruction is not lost.
   input                stall_pipe,
   input                cache_stall,   // HW10: instruction cache miss stall

   input  [BITS-1:0]    sign_ext_imm,    // branch address
   input                equal,           // values equal for branch
   input                breq,            // doing branch on equal
   input                not_equal,       // values not equal for branch
   input                brne,            // doing branch on not equal
   input                jreg,            // jumping to register value

   // HW08: JR forwarding controls and forwarded values.
   // A pending result can be used as the JR target instead of
   // the stale value currently read from the register file.
   input                j_fwd_s4,         // JR target comes from Stage 4
   input                j_fwd_s5,         // JR target comes from Stage 5
   input  [BITS-1:0]    alu_out_s4,       // Stage-4 ALU result
   input  [BITS-1:0]    reg_wdata,        // Stage-5 write-back value

   input  [BITS-1:0]    r1_data          // value read from register file for jreg
   );

   localparam ZERO = { BITS { 1'b0 } };
   localparam ONE  = { { ( BITS - 1 ) { 1'b0 } }, 1'b1 };


   //---------------------------------------------------------
   // Current PC register
   //---------------------------------------------------------

   logic [BITS-1:0] pc_reg;


   //---------------------------------------------------------
   // Next sequential address
   //---------------------------------------------------------

   logic [BITS-1:0] p1_addr;


   //---------------------------------------------------------
   // Possible next addresses
   //---------------------------------------------------------

   logic [BITS-1:0] jump_addr;
   logic [BITS-1:0] jreg_addr;
   logic [BITS-1:0] jreg_data;  // final JR target after forwarding
   logic [BITS-1:0] beq_addr;
   logic [BITS-1:0] bne_addr;
   logic [BITS-1:0] next_addr;
   logic [BITS-1:0] seq_addr;


   //---------------------------------------------------------
   // Current PC
   //---------------------------------------------------------

   assign pc_addr = pc_reg;


   //---------------------------------------------------------
   // Sequential PC
   //---------------------------------------------------------

   assign p1_addr = pc_reg + ONE;


   //---------------------------------------------------------
   // Jump address from instruction
   //---------------------------------------------------------

   assign jump_addr =
      jmp
      ? { pc_reg[BITS-1:BITS-4], 2'b0, addr }
      : ZERO;


   //---------------------------------------------------------
   // HW08: JR forwarding
   //
   // JR normally uses r1_data as its target. If the register
   // value is still being produced by an older instruction,
   // use the forwarded value instead.
   //
   // Stage 4 has priority over Stage 5 because it contains the
   // newer result if both stages target the same register.
   //---------------------------------------------------------

   assign jreg_data =
      j_fwd_s4 ? alu_out_s4 :
      j_fwd_s5 ? reg_wdata  :
                  r1_data;

   assign jreg_addr =
      jreg
      ? jreg_data
      :  ZERO;


   //---------------------------------------------------------
   // Branch on equal
   //---------------------------------------------------------

   assign beq_addr =
      (breq && equal)
      ? (pc_reg + sign_ext_imm)
      : ZERO;


   //---------------------------------------------------------
   // Branch on not equal
   //---------------------------------------------------------

   assign bne_addr =
      (brne && not_equal)
      ? (pc_reg + sign_ext_imm)
      : ZERO;


   //---------------------------------------------------------
   // Normal sequential execution
   //---------------------------------------------------------

   assign seq_addr =
      (!jmp &&
       !jreg &&
       !(breq && equal) &&
       !(brne && not_equal))
      ? p1_addr
      : ZERO;


   //---------------------------------------------------------
   // Select next PC
   //
   // Only one of the possible next-address sources is active
   // for a given instruction, allowing them to be combined.
   //---------------------------------------------------------

   assign next_addr =
      seq_addr |
      jump_addr |
      jreg_addr |
      beq_addr |
      bne_addr;


   //---------------------------------------------------------
   // PC register
   //
   // HW08:
   // When stall_pipe is asserted, do not update pc_reg.
   // This keeps the current instruction address unchanged
   // while the hazard is being resolved.
   //---------------------------------------------------------

   always_ff @(posedge clk or negedge rst_)
begin
   if (!rst_)
      pc_reg <= ZERO;

   else if (exception)
      pc_reg <= EXCEPT_ADDR;

   else if (load_instr &&
            !stall_pipe &&
            (!cache_stall || jmp || jreg ||
             (breq && equal) || (brne && not_equal)))
      pc_reg <= next_addr;
end


endmodule
