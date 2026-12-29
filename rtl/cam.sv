// Cache using CAM
module cam
  #(
   parameter WORDS=8,                   // default number of words
   parameter BITS=8,                    // default number of bits per word
   parameter ADDR_LEFT=$clog2(WORDS)-1, // log base 2 of the number of words
                                        // which is # of bits needed to address
                                        // the memory for read and write
   parameter TAG_SZ=8                   // size of the tag
   )
   (

   output logic [BITS-1:0]    cache_data,  // the data
   output logic               cache_hit,   // was in the CAM
   output logic               cache_full,  // CAM is full!

   input  [TAG_SZ-1:0]        check_tag,   // the tag to match
   input                      read,        // read signal

   input                      write_,      // write_ signal (active low)
   input  [ADDR_LEFT:0]       w_addr,      // address to clear
   input  [BITS-1:0]          wdata,       // data to write
   input  [TAG_SZ-1:0]        new_tag,     // the new tag
   input                      new_valid,   // new valid bit

   input                      clk,         // system clock
   input                      rst_         // system reset
   );

   `include "cam_params.vh"

   // ---------------------------------------------------------
   // Cache storage
   // ---------------------------------------------------------

   logic [BITS-1:0]   data_mem[0:WORDS-1]; // data memory
   logic [TAG_SZ-1:0] tag_mem[0:WORDS-1];  // tag memory
   logic [WORDS-1:0]  val_mem;             // valid memory

   // Variables used for CAM lookup
   integer index;
   logic [ADDR_LEFT:0] match_index;
   logic found;

   // Variables used for finding a free location
   integer windex;
   logic [ADDR_LEFT:0] write_index;
   logic write_found;

   // Separate loop variable for reset
   integer rindex;


   // =========================================================
   // BLOCK 1:
   // Find the first available location in the cache
   // =========================================================

   always_comb
     begin
        write_index = {(ADDR_LEFT+1){1'b0}};
        write_found = 1'b0;

        for (windex = 0; windex < WORDS; windex = windex + 1)
          begin
             if ((!val_mem[windex]) && (!write_found))
               begin
                  write_index = windex[ADDR_LEFT:0];
                  write_found = 1'b1;
               end
          end
     end

   // If no free entry was found, the cache is full
   assign cache_full = ~write_found;


   // =========================================================
   // BLOCK 2:
   // Write new entries or clear existing entries
   //
   // write_ is ACTIVE LOW:
   //
   // write_ = 0, new_valid = 1 -> add new entry
   // write_ = 0, new_valid = 0 -> clear w_addr
   // =========================================================

   always_ff @(posedge clk or negedge rst_)
     begin

        // Active-low reset
        if (!rst_)
          begin
             val_mem <= {WORDS{1'b0}};

             for (rindex = 0;
                  rindex < WORDS;
                  rindex = rindex + 1)
               begin
                  data_mem[rindex] <= {BITS{1'b0}};
                  tag_mem[rindex]  <= {TAG_SZ{1'b0}};
               end
          end

        // write_ is asserted when LOW
        else if (!write_)
          begin

             // Add a new cache entry
             if (new_valid)
               begin

                  // Do not write if the cache is full
                  if (write_found)
                    begin
                       data_mem[write_index] <= wdata;
                       tag_mem[write_index]  <= new_tag;
                       val_mem[write_index]  <= 1'b1;
                    end
               end

             // Clear the entry selected by w_addr
             else
               begin
                  val_mem[w_addr] <= 1'b0;
               end
          end
     end


   // =========================================================
   // BLOCK 3:
   // CAM lookup
   //
   // Only search when read is asserted.
   // Output is combinational, so a cache hit has no
   // additional clock-cycle delay.
   // =========================================================

   always_comb
     begin

        // Default outputs
        cache_data  = {BITS{1'b0}};
        cache_hit   = 1'b0;

        match_index = {(ADDR_LEFT+1){1'b0}};
        found       = 1'b0;

        if (read)
          begin

             for (index = 0;
                  index < WORDS;
                  index = index + 1)
               begin

                  // Match only valid entries
                  if (val_mem[index] &&
                      (tag_mem[index] == check_tag) &&
                      (!found))
                    begin

                       match_index = index[ADDR_LEFT:0];
                       cache_data  = data_mem[index];
                       cache_hit   = 1'b1;
                       found       = 1'b1;

                    end
               end
          end
     end

endmodule
