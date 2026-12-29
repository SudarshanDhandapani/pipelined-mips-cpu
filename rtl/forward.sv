// forwarding and hazard detection logic
module forward
  #(
    parameter REG_ADDR_LEFT=4
   )
   (
    //---------------------------------------------------------
    // Stage 3 source register addresses
    //
    // These addresses identify the source registers currently
    // used by the instruction in the execute stage. They are
    // compared against destination registers in later stages
    // to determine whether operand forwarding is required.
    //---------------------------------------------------------

    input  [REG_ADDR_LEFT:0] r1_addr_s3,  // Stage-3 source register 1
    input  [REG_ADDR_LEFT:0] r2_addr_s3,  // Stage-3 source register 2


    //---------------------------------------------------------
    // Stage 4 destination information
    //
    // rw_s4 is active low. When it is 0, the Stage-4
    // instruction writes its result to waddr_s4.
    //---------------------------------------------------------

    input                      rw_s4,      // Stage-4 register write control
    input  [REG_ADDR_LEFT:0]  waddr_s4,   // Stage-4 destination register


    //---------------------------------------------------------
    // Stage 5 destination information
    //
    // Used to detect dependencies on a value currently in the
    // write-back stage.
    //---------------------------------------------------------

    input                      rw_s5,      // Stage-5 register write control
    input  [REG_ADDR_LEFT:0]  waddr_s5,   // Stage-5 destination register


    //---------------------------------------------------------
    // Load-use hazard information
    //
    // sel_mem_s3 indicates that the Stage-3 instruction obtains
    // its result from memory. Such a value is not yet available
    // for immediate forwarding to a dependent Stage-2 instruction.
    //---------------------------------------------------------

    input                      sel_mem_s3, // Stage-3 result comes from memory
    input  [REG_ADDR_LEFT:0]  waddr_s3,   // Stage-3 destination register


    //---------------------------------------------------------
    // Stage 2 information
    //
    // These source addresses and control signals are used to
    // detect load-use, JR, and branch dependencies while the
    // instruction is still in the decode stage.
    //---------------------------------------------------------

    input  [REG_ADDR_LEFT:0]  r1_addr,    // Stage-2 source register 1
    input  [REG_ADDR_LEFT:0]  r2_addr,    // Stage-2 source register 2
    input                      jreg,       // Stage-2 instruction is JR
    input                      rw_s3,      // Stage-3 register write control
    input                      sel_mem_s4, // Stage-4 result comes from memory
    input                      breq,       // Stage-2 instruction is BEQ
    input                      brne,       // Stage-2 instruction is BNE


    //---------------------------------------------------------
    // Stage 4 -> Stage 3 forwarding controls
    //
    // Asserted when the Stage-3 instruction needs a value being
    // produced by the instruction currently in Stage 4.
    //---------------------------------------------------------

    output logic               r1_fwd_s4, // forward Stage-4 result to source 1
    output logic               r2_fwd_s4, // forward Stage-4 result to source 2


    //---------------------------------------------------------
    // Stage 5 -> Stage 3 forwarding controls
    //
    // Asserted when the Stage-3 instruction needs a value being
    // written back by the instruction currently in Stage 5.
    //---------------------------------------------------------

    output logic               r1_fwd_s5, // forward Stage-5 result to source 1
    output logic               r2_fwd_s5, // forward Stage-5 result to source 2


    //---------------------------------------------------------
    // Pipeline stall control
    //
    // Freezes fetch/decode and causes a bubble to be inserted
    // when a dependency cannot yet be resolved by forwarding.
    //---------------------------------------------------------

    output logic               stall_pipe,


    //---------------------------------------------------------
    // JR forwarding controls
    //
    // These signals select a pending Stage-4 or Stage-5 result
    // as the register value used to calculate the JR target.
    //---------------------------------------------------------

    output logic               j_fwd_s4,  // JR target forwarded from Stage 4
    output logic               j_fwd_s5,  // JR target forwarded from Stage 5


    //---------------------------------------------------------
    // Branch forwarding controls
    //
    // These signals forward pending results to the two operands
    // used by the BEQ/BNE equality comparison.
    //---------------------------------------------------------

    output logic               b_r1_fwd_s4, // branch operand 1 from Stage 4
    output logic               b_r2_fwd_s4, // branch operand 2 from Stage 4
    output logic               b_r1_fwd_s5, // branch operand 1 from Stage 5
    output logic               b_r2_fwd_s5, // branch operand 2 from Stage 5


    //---------------------------------------------------------
    // Stage 5 -> pipe_id_ex forwarding
    //
    // Forward Stage-5 write-back data to Stage-2 source values
    // before those values are captured by pipe_id_ex.
    //---------------------------------------------------------

    output logic               r1_fwd_s6, // forward to Stage-2 source 1
    output logic               r2_fwd_s6  // forward to Stage-2 source 2
   );


   //---------------------------------------------------------
   // Register zero
   //
   // Register $0 is never treated as a forwarding dependency
   // because writes to the zero register have no effect.
   //---------------------------------------------------------

   localparam [REG_ADDR_LEFT:0] ZERO_REG = '0;


   always_comb
   begin

      //------------------------------------------------------
      // Default values
      //
      // No forwarding or pipeline stall is requested unless
      // one of the dependency conditions below is detected.
      //------------------------------------------------------

      r1_fwd_s4   = 1'b0;
      r2_fwd_s4   = 1'b0;

      r1_fwd_s5   = 1'b0;
      r2_fwd_s5   = 1'b0;

      r1_fwd_s6   = 1'b0;
      r2_fwd_s6   = 1'b0;

      j_fwd_s4    = 1'b0;
      j_fwd_s5    = 1'b0;

      b_r1_fwd_s4 = 1'b0;
      b_r2_fwd_s4 = 1'b0;
      b_r1_fwd_s5 = 1'b0;
      b_r2_fwd_s5 = 1'b0;

      stall_pipe  = 1'b0;


      //------------------------------------------------------
      // One-stage data hazards: Stage 4 -> Stage 3
      //
      // rw is active low, therefore rw_s4 == 0 means that
      // the Stage-4 instruction writes a register.
      //
      // If its destination matches either Stage-3 source,
      // forward the Stage-4 result directly to that operand.
      //------------------------------------------------------

      if ((!rw_s4) &&
          (waddr_s4 != ZERO_REG) &&
          (waddr_s4 == r1_addr_s3))
         r1_fwd_s4 = 1'b1;

      if ((!rw_s4) &&
          (waddr_s4 != ZERO_REG) &&
          (waddr_s4 == r2_addr_s3))
         r2_fwd_s4 = 1'b1;


      //------------------------------------------------------
      // Two-stage data hazards: Stage 5 -> Stage 3
      //
      // A value in the write-back stage can also be forwarded
      // directly to either Stage-3 operand.
      //
      // Stage 4 has priority over Stage 5 because it contains
      // the newer value when both stages target the same source.
      //------------------------------------------------------

      if ((!rw_s5) &&
          (waddr_s5 != ZERO_REG) &&
          (waddr_s5 == r1_addr_s3) &&
          !r1_fwd_s4)
         r1_fwd_s5 = 1'b1;

      if ((!rw_s5) &&
          (waddr_s5 != ZERO_REG) &&
          (waddr_s5 == r2_addr_s3) &&
          !r2_fwd_s4)
         r2_fwd_s5 = 1'b1;


      //------------------------------------------------------
      // Stage-5 forwarding into pipe_id_ex
      //
      // A Stage-2 instruction can read an old register-file
      // value during the same cycle that Stage 5 writes the new
      // value. Forward the Stage-5 write-back value before the
      // operands are captured by the Stage-2/3 pipeline register.
      //------------------------------------------------------

      if ((!rw_s5) &&
          (waddr_s5 != ZERO_REG) &&
          (waddr_s5 == r1_addr))
         r1_fwd_s6 = 1'b1;

      if ((!rw_s5) &&
          (waddr_s5 != ZERO_REG) &&
          (waddr_s5 == r2_addr))
         r2_fwd_s6 = 1'b1;


      //------------------------------------------------------
      // Load-use data hazard
      //
      // Stage 3 is reading memory and Stage 2 needs the
      // destination. The loaded value is not available yet,
      // so forwarding alone cannot resolve the dependency.
      //------------------------------------------------------

      if (sel_mem_s3 &&
          (!rw_s3) &&
          (waddr_s3 != ZERO_REG) &&
          ((waddr_s3 == r1_addr) ||
           (waddr_s3 == r2_addr)))
         stall_pipe = 1'b1;


      //------------------------------------------------------
      // JR forwarding
      //
      // JR requires its register value while it is still in
      // Stage 2. Forward a newer value from Stage 4 or Stage 5
      // when one of those instructions produces the JR source.
      //------------------------------------------------------

      // Stage 4 has priority over Stage 5.
      if (jreg &&
          (!rw_s4) &&
          (waddr_s4 != ZERO_REG) &&
          (waddr_s4 == r1_addr))
         j_fwd_s4 = 1'b1;

      else if (jreg &&
               (!rw_s5) &&
               (waddr_s5 != ZERO_REG) &&
               (waddr_s5 == r1_addr))
         j_fwd_s5 = 1'b1;


      //------------------------------------------------------
      // JR stall
      //
      // A value currently in Stage 3 has not yet been
      // computed, so JR must wait instead of using the stale
      // value from the register file.
      //------------------------------------------------------

      if (jreg &&
          (!rw_s3) &&
          (waddr_s3 != ZERO_REG) &&
          (waddr_s3 == r1_addr))
         stall_pipe = 1'b1;

      // A load in Stage 4 has not yet produced its value, so a
      // dependent JR must remain stalled until the data exists.
      if (jreg &&
          sel_mem_s4 &&
          (!rw_s4) &&
          (waddr_s4 != ZERO_REG) &&
          (waddr_s4 == r1_addr))
         stall_pipe = 1'b1;


      //------------------------------------------------------
      // Branch forwarding
      //
      // BEQ/BNE perform their comparison while the instruction
      // is in Stage 2. Forward newer Stage-4/Stage-5 values to
      // either branch comparison operand when possible.
      //------------------------------------------------------

      if (breq || brne)
      begin

         if ((!rw_s4) &&
             (waddr_s4 != ZERO_REG) &&
             (waddr_s4 == r1_addr))
            b_r1_fwd_s4 = 1'b1;

         if ((!rw_s4) &&
             (waddr_s4 != ZERO_REG) &&
             (waddr_s4 == r2_addr))
            b_r2_fwd_s4 = 1'b1;

         // Stage 4 has priority over Stage 5 for operand 1.
         if ((!rw_s5) &&
             (waddr_s5 != ZERO_REG) &&
             (waddr_s5 == r1_addr) &&
             !b_r1_fwd_s4)
            b_r1_fwd_s5 = 1'b1;

         // Stage 4 has priority over Stage 5 for operand 2.
         if ((!rw_s5) &&
             (waddr_s5 != ZERO_REG) &&
             (waddr_s5 == r2_addr) &&
             !b_r2_fwd_s4)
            b_r2_fwd_s5 = 1'b1;


         //---------------------------------------------------
         // Branch stalls
         //
         // A result still being generated in Stage 3 cannot
         // yet be forwarded to the Stage-2 branch comparator.
         //---------------------------------------------------

         if ((!rw_s3) &&
             (waddr_s3 != ZERO_REG) &&
             ((waddr_s3 == r1_addr) ||
              (waddr_s3 == r2_addr)))
            stall_pipe = 1'b1;

         // A Stage-4 load also cannot provide its memory value
         // to the branch comparator yet, so the branch waits.
         if (sel_mem_s4 &&
             (!rw_s4) &&
             (waddr_s4 != ZERO_REG) &&
             ((waddr_s4 == r1_addr) ||
              (waddr_s4 == r2_addr)))
            stall_pipe = 1'b1;

      end

   end

endmodule
