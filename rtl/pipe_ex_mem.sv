// pipeline register between execute and memory
module pipe_ex_mem
  #(
    parameter BITS=32,
    parameter REG_ADDR_LEFT=4
   )
   (
    output logic [BITS-1:0]           alu_out_s4,
    output logic                      atomic_s4,
    output logic                      do_mtc0_s4,
    output logic [REG_ADDR_LEFT:0]    cp0_addr_s4,
    output logic                      sel_mem_s4,
    output logic                      check_link_s4,
    output logic                      mem_rw_s4,
    output logic                      rw_s4,
    output logic [REG_ADDR_LEFT:0]    waddr_s4,
    output logic                      load_link_s4,
    output logic [BITS-1:0]           r2_data_s4,
    output logic [3:0]                byte_en_s4,
    output logic                      halt_s4,

    input                             clk,
    input                             rst_,
    input  [BITS-1:0]                 alu_out,
    input                             atomic_s3,
    input                             do_mtc0_s3,
    input  [REG_ADDR_LEFT:0]          cp0_addr_s3,
    input                             sel_mem_s3,
    input                             check_link_s3,
    input                             mem_rw_s3,
    input                             rw_s3,
    input  [REG_ADDR_LEFT:0]          waddr_s3,
    input                             load_link_s3,
    input  [BITS-1:0]                 r2_data_s3,
    input  [3:0]                      byte_en_s3,
    input                             halt_s3
   );

   always_ff @(posedge clk or negedge rst_)
   begin
      if (!rst_)
      begin
         alu_out_s4    <= '0;
         atomic_s4     <= 1'b0;
	 do_mtc0_s4    <= 1'b0;
	 cp0_addr_s4     <= '0;
         sel_mem_s4    <= 1'b0;
         check_link_s4 <= 1'b0;

         // active-low controls are inactive on reset
         mem_rw_s4     <= 1'b1;
         rw_s4         <= 1'b1;
         load_link_s4  <= 1'b1;

         waddr_s4      <= '0;
         r2_data_s4    <= '0;
         byte_en_s4    <= '0;
         halt_s4       <= 1'b0;
      end
      else
      begin
         alu_out_s4    <= alu_out;
         atomic_s4     <= atomic_s3;
	 do_mtc0_s4    <= do_mtc0_s3;
	 cp0_addr_s4 <= cp0_addr_s3;
         sel_mem_s4    <= sel_mem_s3;
         check_link_s4 <= check_link_s3;
         mem_rw_s4     <= mem_rw_s3;
         rw_s4         <= rw_s3;
         waddr_s4      <= waddr_s3;
         load_link_s4  <= load_link_s3;
         r2_data_s4    <= r2_data_s3;
         byte_en_s4    <= byte_en_s3;
         halt_s4       <= halt_s3;
      end
   end

endmodule
