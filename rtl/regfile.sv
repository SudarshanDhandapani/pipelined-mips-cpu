// the register file - 2 read, 1 write
module regfile
  #(
   parameter WORDS=32,                  // default number of words
   parameter BITS=32,                   // default number of bits per word
   parameter ADDR_LEFT=$clog2(WORDS)-1, // log base 2 of the number of words
                                        // which is # of bits needed to address
                                        // the memory for read and write
   parameter BYTES=BITS/8               // number of bytes
   )
   (

   output [BITS-1:0] r1_data,          // read value 1
   output [BITS-1:0] r2_data,          // read value 2


   input                clk,           // system clock
   input                rst_,          // system reset
   input                rw_,           // read=1, write=0
   input  [BITS-1:0]    wdata,         // data to write
   input  [ADDR_LEFT:0] waddr,         // write address
   input  [ADDR_LEFT:0] r1_addr,       // read address 1
   input  [ADDR_LEFT:0] r2_addr,       // read address 2
   input  [BYTES-1:0]   byte_en,       // byte enables
   input                jal,           // jump and link
   input  [BITS-1:0]    pc_addr,
   input                do_mfc0,
   input                do_mtc0_s5,
   input  [ADDR_LEFT:0] cp0_addr,
   input  [ADDR_LEFT:0] cp0_addr_s5,
   input  [BITS-1:0]    cp0_wdata,
   input                exception,
   

   input                do_mtc0_s3,
   input  [ADDR_LEFT:0] cp0_addr_s3,
   input  [BITS-1:0]    cp0_wdata_s3,

   input                do_mtc0_s4,
   input  [ADDR_LEFT:0] cp0_addr_s4,
   input  [BITS-1:0]    cp0_wdata_s4

   );

   localparam [ADDR_LEFT:0] ADDR_ZERO =
              {(ADDR_LEFT + 1){1'b0}};

   // Return-address register ($ra = register 31).
   localparam [ADDR_LEFT:0] RA_REG =
              {(ADDR_LEFT + 1){1'b1}};

   // Constant one used for the JAL return address.
   localparam [BITS-1:0] ONE =
              {{(BITS-1){1'b0}}, 1'b1};
      // HW11 CP0 register numbers.
   localparam [ADDR_LEFT:0] CP0_CAUSE = 5'd13;
   localparam [ADDR_LEFT:0] CP0_EPC   = 5'd14;
   localparam [BITS-1:0] RESERVED_INSTR_CAUSE = 32'h0000_0028;

   logic [BITS-1:0] cause;
   logic [BITS-1:0] epc;
   logic [BITS-1:0] cp0_read_data;

   reg [BITS-1:0] mem[0:WORDS-1]; // default creates 32 32-bit words

   // Value after applying the byte enables.
   reg [BITS-1:0] next_value;

   integer i;

      //---------------------------------------------------------
   // HW11 CP0 read path for MFC0
   //
   // Forward an in-flight MTC0 value when MFC0 reads the same
   // CP0 register. Newest pipeline stage has priority:
   // Stage 3 -> Stage 4 -> Stage 5 -> stored CP0 value.
   //---------------------------------------------------------

always @(*)
begin
   cp0_read_data = {BITS{1'b0}};

   if (do_mfc0)
   begin
      if (do_mtc0_s3 && (cp0_addr_s3 == cp0_addr))
         cp0_read_data = cp0_wdata_s3;

      else if (do_mtc0_s4 && (cp0_addr_s4 == cp0_addr))
         cp0_read_data = cp0_wdata_s4;

      else if (do_mtc0_s5 && (cp0_addr_s5 == cp0_addr))
         cp0_read_data = cp0_wdata;

      else
      begin
         case (cp0_addr)
            CP0_CAUSE: cp0_read_data = cause;
            CP0_EPC:   cp0_read_data = epc;
            default:   cp0_read_data = {BITS{1'b0}};
         endcase
      end
   end
end

   // Read port 1. Register 0 is always zero.
   assign r1_data =
       (r1_addr == ADDR_ZERO) ? {BITS{1'b0}} : mem[r1_addr];


   // Read port 2. Register 0 is always zero.
   assign r2_data =
       do_mfc0
       ? cp0_read_data
       : (r2_addr == ADDR_ZERO)
         ? {BITS{1'b0}}
         : mem[r2_addr];


   //---------------------------------------------------------
   // Apply byte enables to the normal register-file write
   //---------------------------------------------------------

   always @(*)
   begin

      case (byte_en)

         4'b0001:
            next_value = {{(BITS-8){1'b0}}, wdata[7:0]};

         4'b0011:
            next_value = {{(BITS-16){1'b0}}, wdata[15:0]};

         4'b1111:
            next_value = wdata;

         default:
            next_value = wdata;

      endcase

   end


   //---------------------------------------------------------
   // Register-file writes
   //---------------------------------------------------------

   always @(posedge clk or negedge rst_)
   begin

      if (rst_ == 1'b0)
      begin

         for (i = 0; i < WORDS; i = i + 1)
            mem[i] <= {BITS{1'b0}};
         
         cause <= {BITS{1'b0}};
         epc   <= {BITS{1'b0}};

      end

      else
      begin
                  

                  //---------------------------------------------------
         // HW11 exception capture
         //---------------------------------------------------

         if (exception)
         begin
            cause <= RESERVED_INSTR_CAUSE;
            epc   <= pc_addr + (-1);
         end

         //---------------------------------------------------
         // HW11 MTC0 writes
         //---------------------------------------------------

         else if (do_mtc0_s5)
         begin
            case (cp0_addr_s5)
               CP0_CAUSE: cause <= cp0_wdata;
               CP0_EPC:   epc   <= cp0_wdata;
               default:
               begin
               end
            endcase
         end
         //---------------------------------------------------
         // Normal register-file write
         //---------------------------------------------------

         if (rw_ == 1'b0)
         begin

            // A JAL occurring now may coincide with the
            // write-back of an older pipelined instruction.
            // Allow that older write unless it is also trying
            // to write $ra.  JAL must own $ra in that case.
            if ((waddr != ADDR_ZERO) &&
                !((jal == 1'b1) && (waddr == RA_REG)))
               mem[waddr] <= next_value;

         end


         //---------------------------------------------------
         // Jump and link
         //
         // Save PC + 1 into register 31 ($ra).
         //---------------------------------------------------

         if (jal == 1'b1)
            mem[RA_REG] <= pc_addr + ONE;

      end

   end

endmodule
