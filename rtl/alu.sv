// the alu module 
module alu
  #(
   parameter NUM_BITS=32, // default data width
   parameter OP_BITS=4,   // bits needed to define operations
   parameter SHIFT_BITS=5 // bits needed to define shift amount
   )

   (
   output [NUM_BITS-1:0] alu_out,     // alu result

   input  [NUM_BITS-1:0]   data1,     // two data inputs
   input  [NUM_BITS-1:0]   data2,
   input  [OP_BITS-1:0]    alu_op,    // operation to perform
   input  [SHIFT_BITS-1:0] shamt      // shift amount needed for shifting
   );

   `include "common.vh" // holds the common constant values

   logic [NUM_BITS-1:0] alu_tmp;

   logic pp;  // these indicate the sign of the two arguments, both positive 
   logic np;  // data1 is negative and data2 is positive
   logic nn;  // these indicate the sign of the two arguments, both negative 
   
   logic comp_lt;   // data1 is less than data2
   logic lt_neg;    // data1 is less than data2 when both are negative
   logic lt_pos;    // data1 is less than data2 when both are positive
   logic signed_lt;   // signed less-than result
   integer i;
   
assign pp = (~data1[31]) & (~data2[31]);
assign np = ( data1[31]) & (~data2[31]);
assign nn = ( data1[31]) & ( data2[31]);

assign comp_lt = (data1 < data2);

assign lt_pos = pp & comp_lt;

assign lt_neg = nn & comp_lt;

assign signed_lt = np | lt_pos | lt_neg;

always @(*)
begin
    case (alu_op)
            
        ALU_PASS1:
            alu_tmp = data1;

        // Add the two operands.
        ALU_ADD:
            alu_tmp = data1 + data2;

        // Bitwise AND.
        ALU_AND:
            alu_tmp = data1 & data2;

        // Bitwise OR.
        ALU_OR:
            alu_tmp = data1 | data2;

        // Bitwise NOR.
        ALU_NOR:
            alu_tmp = ~(data1 | data2);

        
        ALU_PASS2:
            alu_tmp = data2;
                // Shift left logical.
        ALU_SLL:
            alu_tmp = data2 << shamt;

        // Shift right logical.
        ALU_SRL:
            alu_tmp = data2 >> shamt;
                
        ALU_LTU:
            alu_tmp = {{(NUM_BITS-1){1'b0}}, comp_lt};
        ALU_LTS:
	       alu_tmp = {{(NUM_BITS-1){1'b0}}, signed_lt};
        
        ALU_SUB:
		alu_tmp = data1 + ((~data2) + 1);

        ALU_SRA:
        begin
        alu_tmp = data2 >> shamt;
        if (data2[31])
        begin
           for (i = NUM_BITS-1; i >= NUM_BITS-shamt; i = i - 1)
             begin
               alu_tmp[i] = 1'b1;
        end
    end
 end

        // HW11: Bit reverse
        ALU_BREV:
        begin
           alu_tmp = {NUM_BITS{1'b0}};
           for (i = 0; i < NUM_BITS; i = i + 1)
              alu_tmp[i] = data2[NUM_BITS-1-i];
        end

        // HW11: Bitwise XOR
        ALU_XOR:
        begin
           alu_tmp = data1 ^ data2;
        end

        // HW11: Rotate right
        ALU_ROTR:
        begin
           alu_tmp = {data2, data2} >> shamt;
        end

        // HW11: Byte swap
        ALU_BSWP:
        begin
           alu_tmp = {data2[7:0],
                      data2[15:8],
                      data2[23:16],
                      data2[31:24]};
        end
       default:
         alu_tmp = {NUM_BITS{1'b0}};
endcase
end
   // Drive the module output.
assign alu_out = alu_tmp;

endmodule
