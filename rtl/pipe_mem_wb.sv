// pipeline register between memory and write back
module pipe_mem_wb
  #(
    parameter BITS=32,
    parameter REG_ADDR_LEFT=4
   )
   (
    output logic [BITS-1:0]           alu_out_s5,
    output logic                      atomic_s5,
    output logic                      do_mtc0_s5,
    output logic [REG_ADDR_LEFT:0]    cp0_addr_s5,
    output logic [BITS-1:0]           r2_data_s5,
    output logic [BITS-1:0]           d_mem_rdata_s5,
    output logic                      link_rw_s5,
    output logic                      sel_mem_s5,
    output logic                      rw_s5,
    output logic [REG_ADDR_LEFT:0]    waddr_s5,
    output logic [3:0]                byte_en_s5,
    output logic                      halt_s5,

    input                             clk,
    input                             rst_,
    input  [BITS-1:0]                 alu_out_s4,
    input                             atomic_s4,
    input                             do_mtc0_s4,
    input  [REG_ADDR_LEFT:0]          cp0_addr_s4,
    input  [BITS-1:0]                 r2_data_s4,
    input  [BITS-1:0]                 d_mem_rdata,
    input                             link_rw_,
    input                             sel_mem_s4,
    input                             rw_s4,
    input  [REG_ADDR_LEFT:0]          waddr_s4,
    input  [3:0]                      byte_en_s4,
    input                             halt_s4
   );

   always_ff @(posedge clk or negedge rst_)
   begin
      if (!rst_)
      begin
         alu_out_s5     <= '0;
         atomic_s5      <= 1'b0;
	 do_mtc0_s5     <= 1'b0;
	 cp0_addr_s5 <= '0;
	 r2_data_s5     <= '0;
         d_mem_rdata_s5 <= '0;
         link_rw_s5     <= 1'b1;
         sel_mem_s5     <= 1'b0;

         // active-low register-file write is inactive on reset
         rw_s5          <= 1'b1;

         waddr_s5       <= '0;
         byte_en_s5     <= '0;
         halt_s5        <= 1'b0;
      end
      else
      begin
         alu_out_s5     <= alu_out_s4;
         atomic_s5      <= atomic_s4;
	 do_mtc0_s5     <= do_mtc0_s4;
	 cp0_addr_s5 <= cp0_addr_s4;
	 r2_data_s5     <= r2_data_s4;
         d_mem_rdata_s5 <= d_mem_rdata;
         link_rw_s5     <= link_rw_;
         sel_mem_s5     <= sel_mem_s4;
         rw_s5          <= rw_s4;
         waddr_s5       <= waddr_s4;
         byte_en_s5     <= byte_en_s4;
         halt_s5        <= halt_s4;
      end
   end

endmodule
