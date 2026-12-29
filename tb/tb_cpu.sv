// Testbench: loads a program, runs until HALT, prints registers and data memory.
module tb_cpu;
   logic halt, clk, rst_;
   int   cycles;

   cpu6 cpu (.halt(halt), .clk(clk), .rst_(rst_));

   initial begin
      clk = 1'b0;
      rst_ = 1'b0;
      cycles = 0;
      #1 $readmemh("program.hex", cpu.i_memory.mem);
      #9 rst_ = 1'b1;
      forever #10 clk = ~clk;
   end

   always @(negedge clk)
      if (rst_) begin
         cycles++;
         if (halt || cycles == 20000) begin
            $display("halted %0d cycles %0d", halt, cycles);
            for (int i = 0; i < 32; i++) $display("r %0d %h", i, cpu.regfile.mem[i]);
            for (int i = 0; i < 16; i++) $display("m %0d %h", i, cpu.d_memory.mem[i]);
            $finish;
         end
      end
endmodule
