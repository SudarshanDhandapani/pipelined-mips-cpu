// the top level cpu

module cpu6
  #(
    parameter CACHE_ENTRIES = 8,                // how many entries in the cache
    parameter CACHE_TAGSZ = 32,                     // tag bits - entire address
    parameter CACHE_ADDR_LEFT=$clog2(CACHE_ENTRIES)-1,  // log2 of # of entries
    parameter EXCEPT_ADDR = 32'h0000_0200
   )
  (
    output logic      halt,      // halt signal to end simulation

    input             clk,       // system clock
    input             rst_       // system reset
   );

   `include "cpu_params.vh"
   logic                       exception;

   //---------------------------------------------------------
   // Stage 1 / Stage 2 signals
   //---------------------------------------------------------

   logic [BITS-1:0]            pc_addr;
   logic [BITS-1:0]            instr_pc;
   logic [BITS-1:0]            i_mem_rdata;
   logic [BITS-1:0]            d_mem_rdata;
   logic [BITS-1:0]            r1_data;
   logic [BITS-1:0]            r2_data;
   logic [BITS-1:0]            alu_out;
   logic [BITS-1:0]            alu_in_1;
   logic [BITS-1:0]            alu_in_2;

   logic [REG_ADDR_LEFT:0]     r1_addr;
   logic [REG_ADDR_LEFT:0]     r2_addr;
   logic [REG_ADDR_LEFT:0]     waddr;
   logic [REG_ADDR_LEFT:0]     cp0_addr;

   logic [SHIFT_BITS-1:0]      shamt;
   logic [OP_BITS-1:0]         alu_op;
   logic [IMM_LEFT-1:0]        imm;
   logic [JMP_LEFT:0]          addr;

   logic                       rw_;
   logic                       mem_rw_;
   logic                       sel_mem;
   logic                       alu_imm;

   logic [BITS-1:0]            reg_wdata;
   logic [BITS-1:0]            sign_ext_imm;

   logic                       signed_ext;
   logic [3:0]                 byte_en;

   logic                       load_link_;
   logic                       check_link;
   logic                       atomic;
   logic                       do_mfc0;
   logic                       do_mtc0;
   logic                       jmp;
   logic                       equal;
   logic                       breq;
   logic                       not_equal;
   logic                       brne;
   logic                       jal;
   logic                       jreg;

   logic                       halt_s2;


   //---------------------------------------------------------
   // Stage 3 signals - outputs of pipe_id_ex
   //---------------------------------------------------------

   logic                       atomic_s3;
   logic                       do_mtc0_s3;
   logic [REG_ADDR_LEFT:0]     cp0_addr_s3;
   logic                       sel_mem_s3;
   logic                       check_link_s3;
   logic                       mem_rw_s3;
   logic                       rw_s3;

   logic [REG_ADDR_LEFT:0]     waddr_s3;

   // HW08: source register addresses carried into Stage 3
   logic [REG_ADDR_LEFT:0]     r1_addr_s3;
   logic [REG_ADDR_LEFT:0]     r2_addr_s3;

   logic                       load_link_s3;

   logic [BITS-1:0]            r2_data_s3;
   logic [BITS-1:0]            r1_data_s3;

   logic                       alu_imm_s3;
   logic [BITS-1:0]            sign_ext_imm_s3;

   logic [SHIFT_BITS-1:0]      shamt_s3;
   logic [OP_BITS-1:0]         alu_op_s3;

   logic [3:0]                 byte_en_s3;
   logic                       halt_s3;


   //---------------------------------------------------------
   // Stage 4 signals - outputs of pipe_ex_mem
   //---------------------------------------------------------

   logic [BITS-1:0]            alu_out_s4;
   logic                       atomic_s4;
   logic                       do_mtc0_s4;
   logic [REG_ADDR_LEFT:0]     cp0_addr_s4;
   logic                       sel_mem_s4;
   logic                       check_link_s4;
   logic                       mem_rw_s4;
   logic                       rw_s4;

   logic [REG_ADDR_LEFT:0]     waddr_s4;

   logic                       load_link_s4;
   logic [BITS-1:0]            r2_data_s4;

   logic [3:0]                 byte_en_s4;
   logic                       halt_s4;


   //---------------------------------------------------------
   // Stage 5 signals - outputs of pipe_mem_wb
   //---------------------------------------------------------

   logic [BITS-1:0]            alu_out_s5;
   logic                       atomic_s5;
   logic                       do_mtc0_s5;
   logic [REG_ADDR_LEFT:0]     cp0_addr_s5;
   logic [BITS-1:0]            r2_data_s5;
   logic [BITS-1:0]            d_mem_rdata_s5;
   logic                       link_rw_s5;
   logic                       sel_mem_s5;
   logic                       rw_s5;

   logic [REG_ADDR_LEFT:0]     waddr_s5;

   logic [3:0]                 byte_en_s5;
   logic                       halt_s5;


   //---------------------------------------------------------
   // HW08 forwarding / hazard signals
   //---------------------------------------------------------

   // Forward Stage-4 result to Stage-3 source operands.
   logic                       r1_fwd_s4;
   logic                       r2_fwd_s4;

   // Forward Stage-5 write-back result to Stage-3 source operands.
   logic                       r1_fwd_s5;
   logic                       r2_fwd_s5;

   // Forward Stage-5 write-back result to Stage-2 operands
   // before they are captured by pipe_id_ex.
   logic                       r1_fwd_s6;
   logic                       r2_fwd_s6;

   // Freeze fetch/decode and insert a Stage-3 bubble when a
   // dependency cannot be resolved by forwarding.
   logic                       stall_pipe;
      //---------------------------------------------------------
   // HW10 instruction cache signals
   //---------------------------------------------------------

   logic [BITS-1:0]            cache_data;
   logic                       cache_hit;
   logic                       cache_full;

   logic                       cache_read;
   logic                       cache_write_;
   logic [CACHE_ADDR_LEFT:0]   cache_w_addr;
   logic                       cache_new_valid;
   logic                       cache_stall;

   logic                       branch_or_jump;

   assign branch_or_jump =
          jmp ||
          jreg ||
          (breq && equal) ||
          (brne && not_equal) ||
	  halt_s2;

   // Forward pending Stage-4/Stage-5 results to JR target calculation.
   logic                       j_fwd_s4;
   logic                       j_fwd_s5;

   // Forward Stage-4 results to BEQ/BNE comparison operands.
   logic                       b_r1_fwd_s4;
   logic                       b_r2_fwd_s4;

   // Forward Stage-5 results to BEQ/BNE comparison operands.
   logic                       b_r1_fwd_s5;
   logic                       b_r2_fwd_s5;


   //---------------------------------------------------------
   // HW08 forwarded data values
   //---------------------------------------------------------

   // Final Stage-3 operands after Stage-4/Stage-5 forwarding.
   logic [BITS-1:0]            r1_data_fwd_s3;
   logic [BITS-1:0]            r2_data_fwd_s3;

   // Stage-2 register values after Stage-5 write-back forwarding;
   // these values are captured by pipe_id_ex.
   logic [BITS-1:0]            r1_data_to_pipe;
   logic [BITS-1:0]            r2_data_to_pipe;


   //---------------------------------------------------------
   // LL/SC link state
   //---------------------------------------------------------

   logic [BITS-1:0]            link_addr;
   logic                       link_valid;
   logic                       link_match;
   logic                       link_rw_;
   logic                       use_mem_rw_;


   //---------------------------------------------------------
   // Stage 1: Instruction Fetch
   //---------------------------------------------------------

   pc #(
       .BITS(BITS),
       .EXCEPT_ADDR(EXCEPT_ADDR)
   ) pc (
       .pc_addr(pc_addr),
       .clk(clk),
       .addr(addr),
       .rst_(rst_),
       .exception(exception),
       .jmp(jmp),
       .load_instr(!halt_s2),

       // HW08: freeze the PC during a pipeline hazard
       .stall_pipe(stall_pipe),
       .cache_stall(cache_stall),

       .sign_ext_imm(sign_ext_imm),
       .equal(equal),
       .not_equal(not_equal),
       .breq(breq),
       .brne(brne),
       .jreg(jreg),

       // HW08: JR forwarding
       .j_fwd_s4(j_fwd_s4),
       .j_fwd_s5(j_fwd_s5),
       .alu_out_s4(alu_out_s4),
       .reg_wdata(reg_wdata),

       .r1_data(r1_data)
   );


   //---------------------------------------------------------
   // Instruction memory
   //---------------------------------------------------------

   memory #(
       .BASE_ADDR(I_MEM_BASE_ADDR),
       .BITS(BITS),
       .WORDS(I_MEM_WORDS)
   ) i_memory (
       .rdata(i_mem_rdata),
       .clk(clk),
       .wdata(32'b0),
       .rw_(1'b1),
       .addr(pc_addr),
       .byte_en(4'b0)
   );
      //---------------------------------------------------------
   // HW10 instruction cache controller
   //---------------------------------------------------------

   ca_ctrl #(
       .CACHE_ENTRIES(CACHE_ENTRIES)
   ) ca_ctrl (
       .cache_read(cache_read),
       .cache_write_(cache_write_),
       .cache_w_addr(cache_w_addr),
       .new_valid(cache_new_valid),
       .cache_stall(cache_stall),

       .cache_hit(cache_hit),
       .cache_full(cache_full),
       .branch_or_jump(branch_or_jump),
       .clk(clk),
       .rst_(rst_)
   );


   //---------------------------------------------------------
   // HW10 instruction cache
   //---------------------------------------------------------

   cam #(
       .WORDS(CACHE_ENTRIES),
       .BITS(BITS),
       .TAG_SZ(CACHE_TAGSZ)
   ) cam (
       .cache_data(cache_data),
       .cache_hit(cache_hit),
       .cache_full(cache_full),

       .check_tag(pc_addr),
       .read(cache_read),

       .write_(cache_write_),
       .w_addr(cache_w_addr),
       .wdata(i_mem_rdata),
       .new_tag(pc_addr),
       .new_valid(cache_new_valid),

       .clk(clk),
       .rst_(rst_)
   );


   //---------------------------------------------------------
   // Stage 2: Instruction Decode / Register Read
   //---------------------------------------------------------

   instr_reg #(
       .BITS(BITS),
       .REG_WORDS(REG_WORDS),
       .OP_BITS(OP_BITS),
       .SHIFT_BITS(SHIFT_BITS),
       .JMP_LEFT(JMP_LEFT)
   ) instr_reg (
       .r1_addr(r1_addr),
       .r2_addr(r2_addr),
       .waddr(waddr),
       .cp0_addr(cp0_addr),
       .instr_pc(instr_pc),

       .jal(jal),
       .jreg(jreg),

       .exception(exception),

       .shamt(shamt),
       .alu_op(alu_op),
       .imm(imm),
       .addr(addr),

       .rw_(rw_),
       .sel_mem(sel_mem),
       .alu_imm(alu_imm),
       .signed_ext(signed_ext),

       .byte_en(byte_en),

       .halt(halt_s2),

       .clk(clk),
       .load_instr(!halt_s2),
       .stall_pipe(stall_pipe),
              .cache_stall(cache_stall),

       .mem_rw_(mem_rw_),
       .load_link_(load_link_),
       .check_link(check_link),
       .atomic(atomic),

       .do_mfc0(do_mfc0),
       .do_mtc0(do_mtc0),

       .jmp(jmp),
       .breq(breq),
       .equal(equal),
       .brne(brne),
       .not_equal(not_equal),

       .mem_data(cache_data),
       .pc_addr(pc_addr),
       .rst_(rst_)
   );


   //---------------------------------------------------------
   // Immediate extension
   //---------------------------------------------------------

   assign sign_ext_imm =
          signed_ext
          ? {{(BITS-IMM_LEFT){imm[IMM_LEFT-1]}}, imm}
          : {{(BITS-IMM_LEFT){1'b0}}, imm};


   //---------------------------------------------------------
   // HW08 Stage-5 forwarding into pipe_id_ex
   //---------------------------------------------------------

   // If the value required by the Stage-2 instruction is
   // currently being written back in Stage 5, use reg_wdata
   // instead of the stale value read from the register file.

   assign r1_data_to_pipe =
       r1_fwd_s6
       ? reg_wdata
       : r1_data;

   assign r2_data_to_pipe =
          r2_fwd_s6
          ? reg_wdata
          : r2_data;


   //---------------------------------------------------------
   // Stage 2 -> Stage 3 pipeline register
   //---------------------------------------------------------

   pipe_id_ex #(
       .BITS(BITS),
       .REG_ADDR_LEFT(REG_ADDR_LEFT),
       .SHIFT_BITS(SHIFT_BITS),
       .OP_BITS(OP_BITS)
   ) pipe_id_ex (
       .atomic_s3(atomic_s3),
       .do_mtc0_s3(do_mtc0_s3),
       .cp0_addr_s3(cp0_addr_s3),
       .sel_mem_s3(sel_mem_s3),
       .check_link_s3(check_link_s3),

       .mem_rw_s3(mem_rw_s3),
       .rw_s3(rw_s3),

       .waddr_s3(waddr_s3),

       .r1_addr_s3(r1_addr_s3),
       .r2_addr_s3(r2_addr_s3),

       .load_link_s3(load_link_s3),

       .r2_data_s3(r2_data_s3),
       .r1_data_s3(r1_data_s3),

       .alu_imm_s3(alu_imm_s3),
       .sign_ext_imm_s3(sign_ext_imm_s3),

       .shamt_s3(shamt_s3),
       .alu_op_s3(alu_op_s3),

       .byte_en_s3(byte_en_s3),
       .halt_s3(halt_s3),

       .clk(clk),
       .rst_(rst_),
       // HW08: insert bubble into Stage 3 during a pipeline stall
       .stall_pipe(stall_pipe),

       .atomic(atomic),
       .do_mtc0(do_mtc0),
       .cp0_addr(cp0_addr),
       .sel_mem(sel_mem),
       .check_link(check_link),

       .mem_rw_(mem_rw_),
       .rw_(rw_),

       .waddr(waddr),

       .r1_addr(r1_addr),
       .r2_addr(r2_addr),

       .load_link_(load_link_),

       .r2_data(r2_data_to_pipe),
       .r1_data(r1_data_to_pipe),

       .alu_imm(alu_imm),
       .sign_ext_imm(sign_ext_imm),

       .shamt(shamt),
       .alu_op(alu_op),

       .byte_en(byte_en),
       .halt_s2(halt_s2)
   );


   //---------------------------------------------------------
   // HW08 forwarding / hazard detection
   //---------------------------------------------------------

   forward #(
       .REG_ADDR_LEFT(REG_ADDR_LEFT)
   ) forward (
       //------------------------------------------------------
       // Stage 3 source addresses
       //------------------------------------------------------

       .r1_addr_s3(r1_addr_s3),
       .r2_addr_s3(r2_addr_s3),

       //------------------------------------------------------
       // Stage 4 destination
       //------------------------------------------------------

       .rw_s4(rw_s4),
       .waddr_s4(waddr_s4),

       //------------------------------------------------------
       // Stage 5 destination
       //------------------------------------------------------

       .rw_s5(rw_s5),
       .waddr_s5(waddr_s5),

       //------------------------------------------------------
       // Load-use information
       //------------------------------------------------------

       .sel_mem_s3(sel_mem_s3),
       .waddr_s3(waddr_s3),

       //------------------------------------------------------
       // Stage 2 / control-hazard information
       //------------------------------------------------------

       .r1_addr(r1_addr),
       .r2_addr(r2_addr),

       .jreg(jreg),

       .rw_s3(rw_s3),
       .sel_mem_s4(sel_mem_s4),

       .breq(breq),
       .brne(brne),

       //------------------------------------------------------
       // Stage 4 forwarding
       //------------------------------------------------------

       .r1_fwd_s4(r1_fwd_s4),
       .r2_fwd_s4(r2_fwd_s4),

       //------------------------------------------------------
       // Stage 5 forwarding
       //------------------------------------------------------

       .r1_fwd_s5(r1_fwd_s5),
       .r2_fwd_s5(r2_fwd_s5),

       //------------------------------------------------------
       // Pipeline stall
       //------------------------------------------------------

       .stall_pipe(stall_pipe),

       //------------------------------------------------------
       // JR forwarding
       //------------------------------------------------------

       .j_fwd_s4(j_fwd_s4),
       .j_fwd_s5(j_fwd_s5),

       //------------------------------------------------------
       // Branch forwarding
       //------------------------------------------------------

       .b_r1_fwd_s4(b_r1_fwd_s4),
       .b_r2_fwd_s4(b_r2_fwd_s4),

       .b_r1_fwd_s5(b_r1_fwd_s5),
       .b_r2_fwd_s5(b_r2_fwd_s5),

       //------------------------------------------------------
       // Stage 5 -> pipe_id_ex forwarding
       //------------------------------------------------------

       .r1_fwd_s6(r1_fwd_s6),
       .r2_fwd_s6(r2_fwd_s6)
   );


   //---------------------------------------------------------
   // Stage 3: Execute
   //---------------------------------------------------------

   //---------------------------------------------------------
   // HW08 Stage-4 / Stage-5 forwarding muxes
   //
   // Stage 4 has priority over Stage 5.
   //---------------------------------------------------------

   assign r1_data_fwd_s3 =
          r1_fwd_s4
          ? alu_out_s4
          : r1_fwd_s5
            ? reg_wdata
            : r1_data_s3;


   assign r2_data_fwd_s3 =
          r2_fwd_s4
          ? alu_out_s4
          : r2_fwd_s5
            ? reg_wdata
            : r2_data_s3;


   //---------------------------------------------------------
   // ALU inputs
   //---------------------------------------------------------

   assign alu_in_1 = r1_data_fwd_s3;

   // Immediate instructions still use the immediate as ALU
   // operand 2. Otherwise use the forwarded R2 value.
   assign alu_in_2 =
          alu_imm_s3
          ? sign_ext_imm_s3
          : r2_data_fwd_s3;


   //---------------------------------------------------------
   // ALU
   //---------------------------------------------------------

   alu #(
       .NUM_BITS(BITS),
       .OP_BITS(OP_BITS),
       .SHIFT_BITS(SHIFT_BITS)
   ) alu (
       .alu_out(alu_out),
       .data1(alu_in_1),
       .data2(alu_in_2),
       .alu_op(alu_op_s3),
       .shamt(shamt_s3)
   );


   //---------------------------------------------------------
   // Stage 3 -> Stage 4 pipeline register
   //---------------------------------------------------------

   pipe_ex_mem #(
       .BITS(BITS),
       .REG_ADDR_LEFT(REG_ADDR_LEFT)
   ) pipe_ex_mem (
       .alu_out_s4(alu_out_s4),

       .atomic_s4(atomic_s4),
       .do_mtc0_s4(do_mtc0_s4),
       .cp0_addr_s4(cp0_addr_s4),
       .sel_mem_s4(sel_mem_s4),
       .check_link_s4(check_link_s4),

       .mem_rw_s4(mem_rw_s4),
       .rw_s4(rw_s4),

       .waddr_s4(waddr_s4),

       .load_link_s4(load_link_s4),

       .r2_data_s4(r2_data_s4),

       .byte_en_s4(byte_en_s4),
       .halt_s4(halt_s4),

       .clk(clk),
       .rst_(rst_),

       .alu_out(alu_out),

       .atomic_s3(atomic_s3),
       .do_mtc0_s3(do_mtc0_s3),
       .cp0_addr_s3(cp0_addr_s3),
       .sel_mem_s3(sel_mem_s3),
       .check_link_s3(check_link_s3),

       .mem_rw_s3(mem_rw_s3),
       .rw_s3(rw_s3),

       .waddr_s3(waddr_s3),

       .load_link_s3(load_link_s3),

       // Important for stores:
       // send the forwarded R2 value toward data memory.
       .r2_data_s3(r2_data_fwd_s3),

       .byte_en_s3(byte_en_s3),
       .halt_s3(halt_s3)
   );


   //---------------------------------------------------------
   // Stage 4: Memory
   //---------------------------------------------------------

   //---------------------------------------------------------
   // LL/SC link logic
   //---------------------------------------------------------

   assign link_match =
          (link_addr == alu_out_s4);


   // link_rw_ is active low.
   //
   // A successful SC requires:
   //   1. SC is checking the link,
   //   2. a valid link exists,
   //   3. the SC address matches the LL address.

   assign link_rw_ =
          ~(check_link_s4 &&
            link_valid &&
            link_match);


   // Normal memory operations use mem_rw_s4.
   // SC uses the result of the link check.

   assign use_mem_rw_ =
          check_link_s4
          ? link_rw_
          : mem_rw_s4;


   //---------------------------------------------------------
   // LL/SC link registers
   //---------------------------------------------------------

   always_ff @(posedge clk or negedge rst_)
   begin

      if (!rst_)
      begin
         link_addr  <= {BITS{1'b0}};
         link_valid <= 1'b0;
      end

      else
      begin

         //---------------------------------------------------
         // LL establishes a reservation
         //---------------------------------------------------

         if (!load_link_s4)
         begin
            link_addr  <= alu_out_s4;
            link_valid <= 1'b1;
         end

         //---------------------------------------------------
         // SC consumes the reservation
         //---------------------------------------------------

         else if (check_link_s4)
         begin
            link_valid <= 1'b0;
         end

         //---------------------------------------------------
         // A normal store to the linked address destroys
         // the reservation
         //---------------------------------------------------

         else if ((!mem_rw_s4) &&
                  link_valid &&
                  link_match)
         begin
            link_valid <= 1'b0;
         end

      end

   end


   //---------------------------------------------------------
   // Data memory
   //---------------------------------------------------------

   memory #(
       .BASE_ADDR(D_MEM_BASE_ADDR),
       .BITS(BITS),
       .WORDS(D_MEM_WORDS)
   ) d_memory (
       .rdata(d_mem_rdata),
       .clk(clk),
       .wdata(r2_data_s4),
       .rw_(use_mem_rw_),
       .addr(alu_out_s4),
       .byte_en(byte_en_s4)
   );


   //---------------------------------------------------------
   // Stage 4 -> Stage 5 pipeline register
   //---------------------------------------------------------

   pipe_mem_wb #(
       .BITS(BITS),
       .REG_ADDR_LEFT(REG_ADDR_LEFT)
   ) pipe_mem_wb (
       .alu_out_s5(alu_out_s5),
       .atomic_s5(atomic_s5),
       .do_mtc0_s5(do_mtc0_s5),
       .cp0_addr_s5(cp0_addr_s5),
       .r2_data_s5(r2_data_s5),
       .d_mem_rdata_s5(d_mem_rdata_s5),
       .link_rw_s5(link_rw_s5),

       .sel_mem_s5(sel_mem_s5),
       .rw_s5(rw_s5),

       .waddr_s5(waddr_s5),

       .byte_en_s5(byte_en_s5),
       .halt_s5(halt_s5),

       .clk(clk),
       .rst_(rst_),

       .alu_out_s4(alu_out_s4),
       .atomic_s4(atomic_s4),
       .do_mtc0_s4(do_mtc0_s4),
       .cp0_addr_s4(cp0_addr_s4),
       .r2_data_s4(r2_data_s4),
       .d_mem_rdata(d_mem_rdata),

       .link_rw_(link_rw_),

       .sel_mem_s4(sel_mem_s4),
       .rw_s4(rw_s4),

       .waddr_s4(waddr_s4),

       .byte_en_s4(byte_en_s4),
       .halt_s4(halt_s4)
   );


   //---------------------------------------------------------
   // Stage 5: Write Back
   //---------------------------------------------------------

   //---------------------------------------------------------
   // Select data written to the register file
   //---------------------------------------------------------

   assign reg_wdata =
          atomic_s5
          ? {{(BITS-1){1'b0}}, ~link_rw_s5}
          : sel_mem_s5
            ? d_mem_rdata_s5
            : alu_out_s5;


   //---------------------------------------------------------
   // Register file
   //---------------------------------------------------------

   regfile #(
       .WORDS(REG_WORDS),
       .BITS(BITS)
   ) regfile (
       .r1_data(r1_data),
       .r2_data(r2_data),
       .clk(clk),
       .rst_(rst_),

       .rw_(rw_s5),
       .wdata(reg_wdata),
       .waddr(waddr_s5),

       .r1_addr(r1_addr),
       .r2_addr(r2_addr),

       .byte_en(byte_en_s5),

       .jal(jal),
       .pc_addr(pc_addr),

       .do_mfc0(do_mfc0),
       .do_mtc0_s5(do_mtc0_s5),
       .cp0_addr(cp0_addr),
       .cp0_addr_s5(cp0_addr_s5),
       .cp0_wdata(r2_data_s5),

       .exception(exception),


.do_mtc0_s3(do_mtc0_s3),
.cp0_addr_s3(cp0_addr_s3),
.cp0_wdata_s3(r2_data_fwd_s3),

.do_mtc0_s4(do_mtc0_s4),
.cp0_addr_s4(cp0_addr_s4),
.cp0_wdata_s4(r2_data_s4)
   );


   //---------------------------------------------------------
   // Equality comparison for BEQ/BNE
   //---------------------------------------------------------

   equality #(
       .BITS(BITS)
   ) equality (
       .equal(equal),
       .not_equal(not_equal),

       .r1_data(r1_data),
       .r2_data(r2_data),

       // HW08 branch forwarding controls
       .b_r1_fwd_s4(b_r1_fwd_s4),
       .b_r2_fwd_s4(b_r2_fwd_s4),
       .b_r1_fwd_s5(b_r1_fwd_s5),
       .b_r2_fwd_s5(b_r2_fwd_s5),

       // HW08 forwarded values
       .alu_out_s4(alu_out_s4),
       .reg_wdata(reg_wdata)
   );


   //---------------------------------------------------------
   // Halt reaches external CPU output in Stage 5
   //---------------------------------------------------------

   assign halt = halt_s5;


endmodule
