// pipeline register between instruction decode and execute
module pipe_id_ex
  #(
    parameter BITS=32,
    parameter REG_ADDR_LEFT=4,
    parameter SHIFT_BITS=5,
    parameter OP_BITS=4
   )
   (                                          
    output logic                    atomic_s3,
    output logic                    do_mtc0_s3,
    output logic [REG_ADDR_LEFT:0]  cp0_addr_s3,
    output logic                    sel_mem_s3,
    output logic                    check_link_s3,
    output logic                    mem_rw_s3,
    output logic                    rw_s3,
    output logic [REG_ADDR_LEFT:0]  waddr_s3,

    // HW08: source register addresses are carried into Stage 3
    // so the forwarding unit can detect RAW dependencies.
    output logic [REG_ADDR_LEFT:0]  r1_addr_s3, // Stage-3 source register 1
    output logic [REG_ADDR_LEFT:0]  r2_addr_s3, // Stage-3 source register 2

    output logic                    load_link_s3,
    output logic [BITS-1:0]         r2_data_s3,
    output logic [BITS-1:0]         r1_data_s3,
    output logic                    alu_imm_s3,
    output logic [BITS-1:0]         sign_ext_imm_s3,
    output logic [SHIFT_BITS-1:0]   shamt_s3,
    output logic [OP_BITS-1:0]      alu_op_s3,
    output logic [3:0]              byte_en_s3,
    output logic                    halt_s3,

    input                           clk,
    input                           rst_,

    // HW08: asserted when an unresolved dependency requires the
    // fetch/decode stages to stall and this register to insert a bubble.
    input                           stall_pipe,

    input                           atomic,
    input                           do_mtc0,
    input  [REG_ADDR_LEFT:0]        cp0_addr,
    input                           sel_mem,
    input                           check_link,
    input                           mem_rw_,
    input                           rw_,
    input  [REG_ADDR_LEFT:0]        waddr,

    // HW08: Stage-2 source addresses captured for later
    // dependency detection and forwarding in Stage 3.
    input  [REG_ADDR_LEFT:0]        r1_addr, // Stage-2 source register 1
    input  [REG_ADDR_LEFT:0]        r2_addr, // Stage-2 source register 2

    input                           load_link_,
    input  [BITS-1:0]               r2_data,
    input  [BITS-1:0]               r1_data,
    input                           alu_imm,
    input  [BITS-1:0]               sign_ext_imm,
    input  [SHIFT_BITS-1:0]         shamt,
    input  [OP_BITS-1:0]            alu_op,
    input  [3:0]                    byte_en,
    input                           halt_s2
   );


   //---------------------------------------------------------
   // Stage 2 -> Stage 3 pipeline register
   //---------------------------------------------------------

   always_ff @(posedge clk or negedge rst_)
   begin

      //------------------------------------------------------
      // Reset
      //
      // Clear the Stage-3 pipeline state and disable all
      // controls that could modify architectural state.
      //------------------------------------------------------

      if (!rst_)
      begin
         atomic_s3       <= 1'b0;
	 do_mtc0_s3      <= 1'b0;
	 cp0_addr_s3       <= '0;
         sel_mem_s3      <= 1'b0;
         check_link_s3   <= 1'b0;

         // Active-low controls are inactive on reset.
         mem_rw_s3       <= 1'b1;
         rw_s3           <= 1'b1;
         load_link_s3    <= 1'b1;

         waddr_s3        <= '0;

         // No source-register dependency exists after reset.
         r1_addr_s3      <= '0;
         r2_addr_s3      <= '0;

         r2_data_s3      <= '0;
         r1_data_s3      <= '0;

         alu_imm_s3      <= 1'b0;
         sign_ext_imm_s3 <= '0;
         shamt_s3        <= '0;
         alu_op_s3       <= '0;
         byte_en_s3      <= '0;
         halt_s3         <= 1'b0;
      end


      //------------------------------------------------------
      // HW08 pipeline stall
      //
      // The PC and instruction register are held while this
      // pipeline register inserts a bubble into Stage 3.
      // This allows the older instruction to continue through
      // the pipeline until the required value becomes available.
      //------------------------------------------------------

      else if (stall_pipe)
      begin

         //---------------------------------------------------
         // Kill all controls that could cause side effects.
         //
         // The inserted bubble must not write a register,
         // access memory, or modify the LL/SC link state.
         //---------------------------------------------------

         atomic_s3       <= 1'b0;
	 do_mtc0_s3      <= 1'b0;
	 cp0_addr_s3       <= '0;
         sel_mem_s3      <= 1'b0;
         check_link_s3   <= 1'b0;

         // These controls are active low, so 1 disables them.
         mem_rw_s3       <= 1'b1;
         rw_s3           <= 1'b1;
         load_link_s3    <= 1'b1;

         //---------------------------------------------------
         // Clear remaining pipeline values for a clean bubble.
         //---------------------------------------------------

         waddr_s3        <= '0;

         // Clear source addresses so the bubble cannot create
         // false forwarding dependencies in the next cycle.
         r1_addr_s3      <= '0;
         r2_addr_s3      <= '0;

         r2_data_s3      <= '0;
         r1_data_s3      <= '0;

         alu_imm_s3      <= 1'b0;
         sign_ext_imm_s3 <= '0;
         shamt_s3        <= '0;
         alu_op_s3       <= '0;
         byte_en_s3      <= '0;
         halt_s3         <= 1'b0;
      end


      //------------------------------------------------------
      // Normal pipeline operation
      //
      // Capture the decoded Stage-2 controls, operands, and
      // register addresses for execution in Stage 3.
      //------------------------------------------------------

      else
      begin
         atomic_s3       <= atomic;
	 do_mtc0_s3      <= do_mtc0;
	 cp0_addr_s3    <= cp0_addr;
         sel_mem_s3      <= sel_mem;
         check_link_s3   <= check_link;

         mem_rw_s3       <= mem_rw_;
         rw_s3           <= rw_;

         waddr_s3        <= waddr;

         // Preserve both source addresses so the forwarding
         // unit can compare them against later destinations.
         r1_addr_s3      <= r1_addr;
         r2_addr_s3      <= r2_addr;

         load_link_s3    <= load_link_;

         r2_data_s3      <= r2_data;
         r1_data_s3      <= r1_data;

         alu_imm_s3      <= alu_imm;
         sign_ext_imm_s3 <= sign_ext_imm;
         shamt_s3        <= shamt;
         alu_op_s3       <= alu_op;
         byte_en_s3      <= byte_en;
         halt_s3         <= halt_s2;
      end

   end


endmodule
