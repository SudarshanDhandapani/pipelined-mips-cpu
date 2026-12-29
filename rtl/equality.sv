// module to check for branch equality
module equality
  #(
   parameter BITS = 32
   )
   (
   output logic equal,                  // branch operands are equal
   output logic not_equal,              // branch operands are not equal

   input [BITS-1:0] r1_data,            // register-file value for RS
   input [BITS-1:0] r2_data,            // register-file value for RT

   // HW08: branch-forwarding controls.
   // These signals select newer values from Stage 4 or Stage 5
   // when a BEQ/BNE operand has not yet reached the register file.
   input            b_r1_fwd_s4,        // forward Stage-4 result to RS
   input            b_r2_fwd_s4,        // forward Stage-4 result to RT
   input            b_r1_fwd_s5,        // forward Stage-5 result to RS
   input            b_r2_fwd_s5,        // forward Stage-5 result to RT

   // HW08: data values available for branch forwarding.
   input [BITS-1:0] alu_out_s4,          // result produced in Stage 4
   input [BITS-1:0] reg_wdata            // value being written back in Stage 5
   );


   //---------------------------------------------------------
   // Values actually used by the branch comparator
   //
   // These operands may come directly from the register file
   // or from a newer value forwarded from Stage 4 or Stage 5.
   //---------------------------------------------------------

   logic [BITS-1:0] r1_compare;          // final RS comparison value
   logic [BITS-1:0] r2_compare;          // final RT comparison value


   //---------------------------------------------------------
   // HW08 branch forwarding
   //
   // Stage 4 has priority over Stage 5 because Stage 4 contains
   // the newer result if both stages target the same register.
   //---------------------------------------------------------

   always_comb
   begin

      //------------------------------------------------------
      // RS forwarding
      //
      // Use the newest available value for the first branch
      // operand; otherwise use the register-file value.
      //------------------------------------------------------

      if (b_r1_fwd_s4)
         r1_compare = alu_out_s4;
      else if (b_r1_fwd_s5)
         r1_compare = reg_wdata;
      else
         r1_compare = r1_data;


      //------------------------------------------------------
      // RT forwarding
      //
      // Use the newest available value for the second branch
      // operand; otherwise use the register-file value.
      //------------------------------------------------------

      if (b_r2_fwd_s4)
         r2_compare = alu_out_s4;
      else if (b_r2_fwd_s5)
         r2_compare = reg_wdata;
      else
         r2_compare = r2_data;


      //------------------------------------------------------
      // Equality comparison
      //
      // Compare the final operands after any required
      // forwarding has been applied.
      //------------------------------------------------------

      if (r1_compare == r2_compare)
      begin
         equal     = 1'b1;
         not_equal = 1'b0;
      end
      else
      begin
         equal     = 1'b0;
         not_equal = 1'b1;
      end

   end


endmodule
