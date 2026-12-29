module ca_ctrl
  #(
   parameter CACHE_ENTRIES = 8,
   parameter CACHE_ADDR_LEFT=$clog2(CACHE_ENTRIES)-1
   )
   (
   output logic cache_read,
   output logic cache_write_,
   output logic [CACHE_ADDR_LEFT:0] cache_w_addr,
   output logic new_valid,
   output logic cache_stall,

   input cache_hit,
   input cache_full,
   input branch_or_jump,
   input clk,
   input rst_
   );

   localparam STATE_BITS = 2;
   localparam [STATE_BITS-1:0] IDLE  = 2'h0;
   localparam [STATE_BITS-1:0] LOAD  = 2'h1;
   localparam [STATE_BITS-1:0] CLEAR = 2'h2;

   logic [STATE_BITS-1:0] state;
   logic [STATE_BITS-1:0] next_state;

   // Simple replacement counter, as specified in the lecture.
   logic [CACHE_ADDR_LEFT:0] clear_index;


   //---------------------------------------------------------
   // State register / replacement counter
   //---------------------------------------------------------
   always_ff @(posedge clk or negedge rst_)
     begin
        if (!rst_)
          begin
             state       <= IDLE;
             clear_index <= {(CACHE_ADDR_LEFT+1){1'b0}};
          end
        else
          begin
             state <= next_state;

             // Advance replacement location whenever an entry
             // is actually cleared.
             if (state == CLEAR)
               begin
                  if (clear_index == CACHE_ENTRIES-1)
                    clear_index <= {(CACHE_ADDR_LEFT+1){1'b0}};
                  else
                    clear_index <= clear_index + 1'b1;
               end
          end
     end


   //---------------------------------------------------------
   // Next-state logic
   //---------------------------------------------------------
   always_comb
     begin
        next_state = state;

        case (state)

          IDLE:
            begin
               // A taken branch/jump changes the fetch address,
               // so do not treat the old-path lookup as a miss.
               if (branch_or_jump)
                 next_state = IDLE;

               else if (!cache_hit)
                 begin
                    if (cache_full)
                      next_state = CLEAR;
                    else
                      next_state = LOAD;
                 end
            end

          CLEAR:
            begin
               next_state = LOAD;
            end

          LOAD:
            begin
               next_state = IDLE;
            end

          default:
            begin
               next_state = IDLE;
            end

        endcase
     end


   //---------------------------------------------------------
   // Output logic
   //---------------------------------------------------------
   always_comb
     begin
        // Defaults: cache lookup enabled, no write.
        cache_read   = 1'b1;
        cache_write_ = 1'b1;
        cache_w_addr = clear_index;
        new_valid    = 1'b0;
        cache_stall  = 1'b0;

        case (state)

          IDLE:
            begin
               cache_read = 1'b1;

               // The lecture specifies that a cache miss stalls
               // fetch unless control flow is changing.
               if ((!cache_hit) && (!branch_or_jump))
                 cache_stall = 1'b1;
            end

          CLEAR:
            begin
               cache_read   = 1'b0;
               cache_write_ = 1'b0;
               cache_w_addr = clear_index;
               new_valid    = 1'b0;
               cache_stall  = 1'b1;
            end

          LOAD:
            begin
               cache_read   = 1'b0;
               cache_write_ = 1'b0;
               new_valid    = 1'b1;
               cache_stall  = 1'b1;
            end

          default:
            begin
               cache_read   = 1'b0;
               cache_write_ = 1'b1;
               new_valid    = 1'b0;
               cache_stall  = 1'b1;
            end

        endcase
     end

endmodule
