// instruction register and instruction decode
module instr_reg
  #(
   parameter BITS=32,                   // default number of bits per word
   parameter REG_WORDS=32,              // default number of words in the regfile
   parameter ADDR_LEFT=$clog2(REG_WORDS)-1, // log base 2 of the number of words
                                        // which is # of bits needed to address
                                        // the memory for read and write
   parameter OP_BITS=4,                 // bits needed to define operations
   parameter SHIFT_BITS=5,              // bits needed to define shift amount
   parameter JMP_LEFT=25,               // left bit of the jump target
   parameter IMM_LEFT=BITS/2            // number of bits in immediate field
   )
   (

   output logic [ADDR_LEFT:0]     r1_addr,      // reg file read address 1
   output logic [ADDR_LEFT:0]     r2_addr,      // reg file read address 2
   output logic [ADDR_LEFT:0]     waddr,        // reg file write address
   output logic [ADDR_LEFT:0]     cp0_addr,
   output logic [BITS-1:0]        instr_pc,
   output logic [SHIFT_BITS-1:0]  shamt,        // shift amount for alu
   output logic [OP_BITS-1:0]     alu_op,       // alu operation
   output logic [IMM_LEFT-1:0]    imm,          // use immediate value
   output logic [JMP_LEFT:0]      addr,         // jump address
   output logic                   rw_,          // register file read/write
   output logic                   mem_rw_,      // data memory read/write
   output logic                   sel_mem,      // use data from memory
   output logic                   alu_imm,      // use immediate data for alu
   output logic                   signed_ext,   // do sign extension
   output logic [3:0]             byte_en,      // byte enables
   output logic                   halt,         // stop the program
   output logic                   load_link_,   // load link register
   output logic                   check_link,   // check if link register same as addr
   output logic                   atomic,       // atomic operation
   output logic                   do_mfc0,
   output logic                   do_mtc0,
   output logic                   jmp,          // jump
   output logic                   breq,         // branch on equal
   output logic                   brne,         // branch on not equal
   output logic                   jal,          // jump and link
   output logic                   jreg,         // jump to register value
   output logic                   exception,    // take exception

   input                         clk,          // system clock
   input                         load_instr,   // load a new instruction when asserted

   // HW08: hold the current Stage-2 instruction while an
   // unresolved pipeline dependency is being handled.
   input                         stall_pipe,
   input                         cache_stall,   // HW10: instruction cache miss stall

   input  [BITS-1:0]             mem_data, // instruction from instruction memory
   input  [BITS-1:0]             pc_addr,
   input                         rst_,         // system reset
   input                         equal,        // alu inputs were equal for branches
   input                         not_equal     // alu inputs were not equal for branches
   );

   `include "common.vh"               // common constants
   `include "instr_reg_params.vh"     // instruction register constants

   localparam CODE_BITS = 6;          // instruction op code bits
   localparam FUNC_BITS = 6;          // instruction function bits

   localparam OP_LEFT = 31;
   localparam RS_LEFT = 25;
   localparam RT_LEFT = 20;
   localparam RD_LEFT = 15;
   localparam SH_LEFT = 10;
   localparam FU_LEFT = 5;

   localparam NUM_REG_BITS = 5;

   localparam OP_RTYPE  = 6'h00;
   localparam OP_JTYPE1 = 6'h02;
   localparam OP_JTYPE2 = 6'h03;

   localparam NOP = 32'h0000_0020;             // ADD $0 = $0 + $0

   logic [BITS-1:0]      instr;                 // current decoded instruction
   logic [CODE_BITS-1:0] opcode;                // instruction opcode
   logic [FUNC_BITS-1:0] funct;                 // R-type function field

   logic [ADDR_LEFT:0]   rs;                    // encoded RS field
   logic [ADDR_LEFT:0]   rt;                    // encoded RT field
   logic [ADDR_LEFT:0]   rd;                    // encoded RD field

   // These helper signals identify which encoded instruction
   // fields are actually used by the current instruction.
   // Driving unused addresses/fields to zero prevents false
   // dependencies from being detected by the HW08 forwarding unit.
   logic                 rt_is_src;             // RT is a source register
   logic                 rs_is_src;             // RS is a source register
   logic                 writes_reg;            // instruction writes a register
   logic                 uses_imm;              // instruction uses immediate field
   logic                 uses_shamt;            // instruction uses shift amount
   logic                 uses_jump_addr;        // instruction uses jump target

   logic                 stall;                 // existing control-hazard NOP request
   logic                 r_type;                // R-type instruction
   logic                 j_type;                // J-type instruction
   logic                 i_type;                // I-type instruction

   //always @ ( * )         // here for debugging
   //   $display("instruction reg is %h",instr);


   //---------------------------------------------------------
   // Instruction register
   //
   // HW08 separates a data-hazard stall from the existing
   // control-hazard behavior:
   //   stall_pipe -> hold the current Stage-2 instruction.
   //   stall      -> replace it with a NOP for control flow.
   //---------------------------------------------------------

   always_ff @(posedge clk or negedge rst_)
begin
   if (!rst_)
   begin
      instr    <= NOP;
      instr_pc <= '0;
   end

   else if (stall_pipe)
   begin
      instr    <= instr;
      instr_pc <= instr_pc;
   end

   else if (cache_stall)
   begin
      instr    <= NOP;
      instr_pc <= '0;
   end

   else if (stall)
   begin
      instr    <= NOP;
      instr_pc <= '0;
   end

   else if (load_instr)
   begin
      instr    <= mem_data;
      instr_pc <= pc_addr;
   end
end


   //---------------------------------------------------------
   // Extract instruction fields
   //---------------------------------------------------------

   assign opcode = instr[OP_LEFT -: CODE_BITS];

   assign rs = instr[RS_LEFT -: NUM_REG_BITS];
   assign rt = instr[RT_LEFT -: NUM_REG_BITS];
   assign rd = instr[RD_LEFT -: NUM_REG_BITS];

   // R-type instructions use the function field.
   // Non-R-type instructions use zero for the function field.
   assign funct = r_type ? instr[FU_LEFT:0] : 6'h0;


   //---------------------------------------------------------
   // Determine instruction type
   //---------------------------------------------------------

   assign r_type = (opcode == OP_RTYPE);

   assign j_type =
          (opcode == OP_JTYPE1) ||
          (opcode == OP_JTYPE2);

   assign i_type = !r_type && !j_type;


   //---------------------------------------------------------
   // Determine whether RS is a source register.
   //
   // HW08 hazard detection compares only real source registers
   // against destinations in later pipeline stages. Instructions
   // that do not read RS therefore drive r1_addr to register zero.
   //---------------------------------------------------------

      assign rs_is_src =
          ({opcode, funct} == ADD)   ||
          ({opcode, funct} == ADDU)  ||
          ({opcode, funct} == AND)   ||
          ({opcode, funct} == XOR)   ||
          ({opcode, funct} == NOR)   ||
          ({opcode, funct} == OR)    ||
          ({opcode, funct} == SLT)   ||
          ({opcode, funct} == SLTU)  ||
          ({opcode, funct} == SUB)   ||
          ({opcode, funct} == SUBU)  ||
          ({opcode, funct} == JR)    ||
          ({opcode, funct} == ADDI)  ||
          ({opcode, funct} == ADDIU) ||
          ({opcode, funct} == ANDI)  ||
          ({opcode, funct} == XORI)  ||
          ({opcode, funct} == ORI)   ||
          ({opcode, funct} == SLTI)  ||
          ({opcode, funct} == SLTIU) ||
          ({opcode, funct} == BEQ)   ||
          ({opcode, funct} == BNE)   ||
          ({opcode, funct} == LBU)   ||
          ({opcode, funct} == LHU)   ||
          ({opcode, funct} == LL)    ||
          ({opcode, funct} == LW)    ||
          ({opcode, funct} == SB)    ||
          ({opcode, funct} == SC)    ||
          ({opcode, funct} == SH)    ||
          ({opcode, funct} == SW);


   //---------------------------------------------------------
   // Determine whether RT is a source register.
   //
   // All two-register R-type instructions use RT.
   // Shift instructions use RT as the value being shifted.
   // BEQ and BNE compare RS and RT.
   // SW, SB, SH and SC use RT as the value written to memory.
   // SC also writes its success/failure result back to RT.
   //---------------------------------------------------------

      assign rt_is_src =
          ({opcode, funct} == ADD)   ||
          ({opcode, funct} == ADDU)  ||
          ({opcode, funct} == AND)   ||
          ({opcode, funct} == BREV)  ||
          ({opcode, funct} == XOR)   ||
          ({opcode, funct} == BSWP)  ||
          ({opcode, funct} == NOR)   ||
          ({opcode, funct} == OR)    ||
          ({opcode, funct} == SLT)   ||
          ({opcode, funct} == SLTU)  ||
          ({opcode, funct} == SUB)   ||
          ({opcode, funct} == SUBU)  ||
          ({opcode, funct} == SLL)   ||
          ({opcode, funct} == SRL)   ||
          ({opcode, funct} == SRA)   ||
          ({opcode, funct} == BEQ)   ||
          ({opcode, funct} == BNE)   ||
          ({opcode, funct} == SW)    ||
          ({opcode, funct} == SB)    ||
          ({opcode, funct} == SH)    ||
          ({opcode, funct} == SC);


   //---------------------------------------------------------
   // Determine whether the instruction writes a register.
   //
   // This selects the architectural destination address used
   // by the register file and by HW08 dependency detection.
   //---------------------------------------------------------

      assign writes_reg =
          ({opcode, funct} == ADD)   ||
          ({opcode, funct} == ADDI)  ||
          ({opcode, funct} == ADDIU) ||
          ({opcode, funct} == ADDU)  ||
          ({opcode, funct} == AND)   ||
          ({opcode, funct} == ANDI)  ||
          ({opcode, funct} == BREV)  ||
          ({opcode, funct} == XOR)   ||
          ({opcode, funct} == XORI)  ||
          ({opcode, funct} == BSWP)  ||
          ({opcode, funct} == LBU)   ||
          ({opcode, funct} == LHU)   ||
          ({opcode, funct} == LL)    ||
          ({opcode, funct} == LUI)   ||
          ({opcode, funct} == LW)    ||
          ({opcode, funct} == NOR)   ||
          ({opcode, funct} == OR)    ||
          ({opcode, funct} == ORI)   ||
          ({opcode, funct} == SC)    ||
          ({opcode, funct} == SLL)   ||
          ({opcode, funct} == SLT)   ||
          ({opcode, funct} == SLTI)  ||
          ({opcode, funct} == SLTIU) ||
          ({opcode, funct} == SLTU)  ||
          ({opcode, funct} == SRL)   ||
          ({opcode, funct} == SRA)   ||
          ({opcode, funct} == SUB)   ||
          ({opcode, funct} == SUBU);


   //---------------------------------------------------------
   // Determine whether the immediate field is used.
   //---------------------------------------------------------

   assign uses_imm =
          ({opcode, funct} == ADDI)  ||
          ({opcode, funct} == ADDIU) ||
          ({opcode, funct} == ANDI)  ||
	  ({opcode, funct} == XORI)  ||
          ({opcode, funct} == BEQ)   ||
          ({opcode, funct} == BNE)   ||
          ({opcode, funct} == LBU)   ||
          ({opcode, funct} == LHU)   ||
          ({opcode, funct} == LL)    ||
          ({opcode, funct} == LUI)   ||
          ({opcode, funct} == LW)    ||
          ({opcode, funct} == ORI)   ||
          ({opcode, funct} == SB)    ||
          ({opcode, funct} == SC)    ||
          ({opcode, funct} == SH)    ||
          ({opcode, funct} == SLTI)  ||
          ({opcode, funct} == SLTIU) ||
          ({opcode, funct} == SW);


   //---------------------------------------------------------
   // Determine whether the shift-amount field is used.
   //---------------------------------------------------------

   assign uses_shamt =
          ({opcode, funct} == SLL) ||
          ({opcode, funct} == SRL) ||
          ({opcode, funct} == SRA) ||
          ({opcode, funct} == LUI);


   //---------------------------------------------------------
   // Determine whether the jump-address field is used.
   //---------------------------------------------------------

   assign uses_jump_addr =
          ({opcode, funct} == J) ||
          ({opcode, funct} == JAL);


   //---------------------------------------------------------
   // Extract remaining instruction fields
   //
   // Unused fields are explicitly driven to zero. In addition
   // to keeping the decode outputs deterministic, zeroing unused
   // source addresses prevents false HW08 forwarding hazards.
   //---------------------------------------------------------

   assign r1_addr = rs_is_src ? rs : '0;
   assign cp0_addr = (do_mfc0 || do_mtc0) ? rd : '0;

      // HW11:
   // MFC0 uses RD as the control-register read address.
   // MTC0 uses RT as the GPR source.
   assign r2_addr =
          do_mfc0
          ? rd
          : do_mtc0
            ? rt
            : rt_is_src
              ? rt
              : '0;

   // HW11:
   // MFC0 writes the selected control-register value into RT.
   // MTC0 does not write a normal GPR.
   assign waddr =
          do_mfc0
          ? rt
          : writes_reg
            ? (r_type ? rd : rt)
            : '0;

   // LUI reuses the SLL datapath and shifts the immediate by 16.
   assign shamt =
          ({opcode, funct} == LUI)
          ? 5'd16
          : uses_shamt
            ? instr[SH_LEFT -: SHIFT_BITS]
            : '0;

   assign imm =
          uses_imm
          ? instr[IMM_LEFT-1:0]
          : '0;

   assign addr =
          uses_jump_addr
          ? instr[JMP_LEFT:0]
          : '0;


   //---------------------------------------------------------
   // Instruction decode/control
   //---------------------------------------------------------

   // implement each instruction
   always @(*)
   begin

      //------------------------------------------------------
      // Default values
      //------------------------------------------------------

      rw_        = 1'b1;       // set default values so each instruction just
      mem_rw_    = 1'b1;       // has to override the values which differ

      alu_op     = ALU_PASS1;
      alu_imm    = 1'b0;

      sel_mem    = 1'b0;
      signed_ext = 1'b0;

      halt       = 1'b0;

      byte_en    = 4'hF;

      // load_link_ is active low.
      load_link_ = 1'b1;
      check_link = 1'b0;

      atomic     = 1'b0;
      do_mfc0    = 1'b0;
      do_mtc0    = 1'b0;
      jmp        = 1'b0;
      stall      = 1'b0;

      breq       = 1'b0;
      brne       = 1'b0;

      jal        = 1'b0;
      jreg       = 1'b0;

      exception  = 1'b0;


      //------------------------------------------------------
      // Decode instructions
      //------------------------------------------------------

      case ({opcode, funct})

         //---------------------------------------------------
         // ADD
         //---------------------------------------------------
         ADD:
         begin
            rw_    = 1'b0;
            alu_op = ALU_ADD;
         end


         //---------------------------------------------------
         // ADDI
         //---------------------------------------------------
         ADDI:
         begin
            rw_        = 1'b0;
            alu_op     = ALU_ADD;
            alu_imm    = 1'b1;
            signed_ext = 1'b1;
         end


         //---------------------------------------------------
         // ADDIU
         //---------------------------------------------------
         ADDIU:
         begin
            rw_        = 1'b0;
            alu_op     = ALU_ADD;
            alu_imm    = 1'b1;
            signed_ext = 1'b1;
         end


         //---------------------------------------------------
         // ADDU
         //---------------------------------------------------
         ADDU:
         begin
            rw_    = 1'b0;
            alu_op = ALU_ADD;
         end


         //---------------------------------------------------
         // AND
         //---------------------------------------------------
         AND:
         begin
            rw_    = 1'b0;
            alu_op = ALU_AND;
         end


         //---------------------------------------------------
         // ANDI
         // Logical immediates are zero extended.
         //---------------------------------------------------
         ANDI:
         begin
            rw_        = 1'b0;
            alu_op     = ALU_AND;
            alu_imm    = 1'b1;
            signed_ext = 1'b0;
         end
                  //---------------------------------------------------
         // BREV
         //---------------------------------------------------
         BREV:
         begin
            rw_    = 1'b0;
            alu_op = ALU_BREV;
         end

         //---------------------------------------------------
         // BEQ
         //---------------------------------------------------
         BEQ:
         begin
            breq       = 1'b1;
            signed_ext = 1'b1;
            stall      = equal;
         end


         //---------------------------------------------------
         // BNE
         //---------------------------------------------------
         BNE:
         begin
            brne       = 1'b1;
            signed_ext = 1'b1;
            stall      = not_equal;
         end


         //---------------------------------------------------
         // J
         //---------------------------------------------------
         J:
         begin
            jmp   = 1'b1;
            stall = 1'b1;
         end


         //---------------------------------------------------
         // JAL
         //
         // Unlike J, JAL executes the instruction that
         // immediately follows it. Therefore JAL must not
         // assert stall.
         //---------------------------------------------------
         JAL:
         begin
            jmp = 1'b1;
            jal = 1'b1;
         end


         //---------------------------------------------------
         // JR
         //---------------------------------------------------
         JR:
         begin
            jreg  = 1'b1;
            stall = 1'b1;
         end


         //---------------------------------------------------
         // LBU
         // Load one byte and zero extend it in the regfile.
         //---------------------------------------------------
         LBU:
         begin
            rw_        = 1'b0;
            alu_op     = ALU_ADD;
            alu_imm    = 1'b1;
            signed_ext = 1'b1;
            sel_mem    = 1'b1;
            byte_en    = 4'b0001;
         end


         //---------------------------------------------------
         // LHU
         // Load one halfword and zero extend it in the regfile.
         //---------------------------------------------------
         LHU:
         begin
            rw_        = 1'b0;
            alu_op     = ALU_ADD;
            alu_imm    = 1'b1;
            signed_ext = 1'b1;
            sel_mem    = 1'b1;
            byte_en    = 4'b0011;
         end


         //---------------------------------------------------
         // LL
         // Load a word and establish the link.
         //---------------------------------------------------
         LL:
         begin
            rw_        = 1'b0;
            alu_op     = ALU_ADD;
            alu_imm    = 1'b1;
            signed_ext = 1'b1;
            sel_mem    = 1'b1;
            byte_en    = 4'b1111;
            load_link_ = 1'b0;
         end


         //---------------------------------------------------
         // LUI
         // Shift the zero-extended immediate left by 16.
         //---------------------------------------------------
         LUI:
         begin
            rw_        = 1'b0;
            alu_op     = ALU_SLL;
            alu_imm    = 1'b1;
            signed_ext = 1'b0;
         end


         //---------------------------------------------------
         // LW
         //
         // address = RS + sign-extended immediate
         // memory output is written into RT
         //---------------------------------------------------
         LW:
         begin
            rw_        = 1'b0;
            alu_op     = ALU_ADD;
            alu_imm    = 1'b1;
            signed_ext = 1'b1;
            sel_mem    = 1'b1;
         end

                  //---------------------------------------------------
         // XOR
         //---------------------------------------------------
         XOR:
         begin
            rw_    = 1'b0;
            alu_op = ALU_XOR;
         end


         //---------------------------------------------------
         // XORI
         //---------------------------------------------------
         XORI:
         begin
            rw_        = 1'b0;
            alu_op     = ALU_XOR;
            alu_imm    = 1'b1;
            signed_ext = 1'b0;
         end


         //---------------------------------------------------
         // BSWP
         //---------------------------------------------------
         BSWP:
         begin
            rw_    = 1'b0;
            alu_op = ALU_BSWP;
         end
         //---------------------------------------------------
         // NOR
         //---------------------------------------------------
         NOR:
         begin
            rw_    = 1'b0;
            alu_op = ALU_NOR;
         end


         //---------------------------------------------------
         // OR
         //---------------------------------------------------
         OR:
         begin
            rw_    = 1'b0;
            alu_op = ALU_OR;
         end


         //---------------------------------------------------
         // ORI
         // Logical immediates are zero extended.
         //---------------------------------------------------
         ORI:
         begin
            rw_        = 1'b0;
            alu_op     = ALU_OR;
            alu_imm    = 1'b1;
            signed_ext = 1'b0;
         end


         //---------------------------------------------------
         // SB
         //---------------------------------------------------
         SB:
         begin
            mem_rw_    = 1'b0;
            alu_op     = ALU_ADD;
            alu_imm    = 1'b1;
            signed_ext = 1'b1;
            byte_en    = 4'b0001;
         end


         //---------------------------------------------------
         // SC
         //
         // RT is both the value being conditionally stored
         // and the destination for the success/failure result.
         //---------------------------------------------------
         SC:
         begin
            rw_        = 1'b0;
            mem_rw_    = 1'b0;
            alu_op     = ALU_ADD;
            alu_imm    = 1'b1;
            signed_ext = 1'b1;
            byte_en    = 4'b1111;
            check_link = 1'b1;
            atomic     = 1'b1;
         end


         //---------------------------------------------------
         // SH
         //---------------------------------------------------
         SH:
         begin
            mem_rw_    = 1'b0;
            alu_op     = ALU_ADD;
            alu_imm    = 1'b1;
            signed_ext = 1'b1;
            byte_en    = 4'b0011;
         end


         //---------------------------------------------------
         // SLL
         //---------------------------------------------------
         SLL:
         begin
            rw_    = 1'b0;
            alu_op = ALU_SLL;
         end


         //---------------------------------------------------
         // SLT
         //---------------------------------------------------
         SLT:
         begin
            rw_    = 1'b0;
            alu_op = ALU_LTS;
         end


         //---------------------------------------------------
         // SLTI
         //---------------------------------------------------
         SLTI:
         begin
            rw_        = 1'b0;
            alu_op     = ALU_LTS;
            alu_imm    = 1'b1;
            signed_ext = 1'b1;
         end


         //---------------------------------------------------
         // SLTIU
         //---------------------------------------------------
         SLTIU:
         begin
            rw_        = 1'b0;
            alu_op     = ALU_LTU;
            alu_imm    = 1'b1;
            signed_ext = 1'b1;
         end


         //---------------------------------------------------
         // SLTU
         //---------------------------------------------------
         SLTU:
         begin
            rw_    = 1'b0;
            alu_op = ALU_LTU;
         end


         //---------------------------------------------------
         // SRL
         //---------------------------------------------------
         SRL:
         begin
            rw_ = 1'b0;

            if (rs == 5'd1)
               alu_op = ALU_ROTR;
            else
               alu_op = ALU_SRL;
         end


         //---------------------------------------------------
         // SRA
         //---------------------------------------------------
         SRA:
         begin
            rw_    = 1'b0;
            alu_op = ALU_SRA;
         end


         //---------------------------------------------------
         // SW
         //
         // address = RS + sign-extended immediate
         // RT supplies the data written to memory
         //---------------------------------------------------
         SW:
         begin
            mem_rw_    = 1'b0;
            alu_op     = ALU_ADD;
            alu_imm    = 1'b1;
            signed_ext = 1'b1;
         end


         //---------------------------------------------------
         // SUB
         //---------------------------------------------------
         SUB:
         begin
            rw_    = 1'b0;
            alu_op = ALU_SUB;
         end


         //---------------------------------------------------
         // SUBU
         //---------------------------------------------------
         SUBU:
         begin
            rw_    = 1'b0;
            alu_op = ALU_SUB;
         end

                  //---------------------------------------------------
         // MFC0 / MTC0
         //---------------------------------------------------
         MFC0:
         begin
           if (rs == 5'd0)
           begin
             do_mfc0 = 1'b1;
             rw_     = 1'b0;
             alu_op  = ALU_PASS2;
           end
            else if (rs == 5'd4)
              begin
                 do_mtc0 = 1'b1;
              end
            else
              begin
                 exception = 1'b1;
              end
         end
         //---------------------------------------------------
         // HALT
         //---------------------------------------------------
         HALT:
         begin
            halt = 1'b1;
         end


         //---------------------------------------------------
         // Unsupported instruction
         //---------------------------------------------------
         default:
         begin
            exception = 1'b1;
         end

      endcase
   end

endmodule
