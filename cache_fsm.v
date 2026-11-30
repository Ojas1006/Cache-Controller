module cache_fsm(
    input clk,
    input reset,
    input request,
    input hit_l1,
    input dirty_l1,
    input hit_l2,
    input dirty_l2,
    input wb_evict,  //L1 write-back would overwrite a different dirty line in L2
    input mem_ready,

    output reg cpu_ready,
    output reg l1_write_enable,
    output reg l2_write_enable,
    output reg l2_update_enable,
    output reg mem_read,
    output reg mem_write,
    output reg l2_update_lru,
    output reg lru_index,  //to choose either l2_index or l1_l2_update_index when l1 evicts block to l2
    output reg wb_mem_write  //memory write of the L2 line displaced by an L1 write-back
);

localparam [3:0] IDLE = 4'd0;
localparam [3:0] CHECK_L1 = 4'd1;
localparam [3:0] CHECK_DIRTY_L1 = 4'd2;
localparam [3:0] REFILL_L1 = 4'd3;
localparam [3:0] CHECK_L2 = 4'd4;
localparam [3:0] CHECK_DIRTY_L2 = 4'd5;
localparam [3:0] REFILL_L2 = 4'd6;
localparam [3:0] MEMORY_READ = 4'd7;
localparam [3:0] WRITE_L1_TO_L2 = 4'd8;
localparam [3:0] WRITE_L2_TO_MEM = 4'd9;
localparam [3:0] COMPLETE = 4'd10;
localparam [3:0] WRITE_WB_VICTIM_TO_MEM = 4'd11;


reg [3:0] state, next_state;

always @(*) begin
    next_state = state; // Default to current state

    case(state)
        IDLE: begin
            if(request) 
                next_state = CHECK_L1;
            else
                next_state = IDLE;
        
        end

        CHECK_L1: begin
            if(hit_l1) begin
                next_state = COMPLETE;
            end else begin
                next_state = CHECK_DIRTY_L1; //stay in this state until the line is refilled
            end
        end

        CHECK_DIRTY_L1: begin  
            if(dirty_l1 && wb_evict) begin
                next_state = WRITE_WB_VICTIM_TO_MEM; //save the dirty L2 line before overwriting it
            end else if(dirty_l1) begin
                next_state = WRITE_L1_TO_L2;
            end else begin
                next_state = CHECK_L2;
            end
        end

        REFILL_L1: begin   //assert read from L2 signal
            next_state = COMPLETE;
        end

        CHECK_L2: begin
            if(hit_l2) begin
                next_state = REFILL_L1;
            end else begin
                next_state = CHECK_DIRTY_L2; //stay in this state until the line is refilled
            end
        end

        CHECK_DIRTY_L2: begin  
            if(dirty_l2) begin
                next_state = WRITE_L2_TO_MEM;
            end else begin
                next_state = MEMORY_READ;
            end
        end

        REFILL_L2: begin   //assert read from main memory signal
            next_state = REFILL_L1; //after refilling L2, we need to refill L1;
        end

        WRITE_L1_TO_L2: begin
            next_state = CHECK_L2; //after writing to L2, we need to check if the line is in L2;
        end

        WRITE_WB_VICTIM_TO_MEM: begin
            if (mem_ready) begin
                next_state = WRITE_L1_TO_L2;
            end else begin
                next_state = WRITE_WB_VICTIM_TO_MEM; //stay in this state until main memory is ready
            end
        end

        WRITE_L2_TO_MEM: begin
            if (mem_ready) begin
                next_state = MEMORY_READ; //after writing to main memory, we need to read from main memory;
            end else begin
                next_state = WRITE_L2_TO_MEM; //stay in this state until main memory is ready
            end
        end

        MEMORY_READ: begin
            if(mem_ready) begin
                next_state = REFILL_L2; //after accessing main memory, we need to refill L2;
            end else begin
                next_state = MEMORY_READ; //stay in this state until main memory is ready
            end
        end

        COMPLETE: begin
            next_state = IDLE;
        end

        default: begin
            next_state = IDLE;
        end
    endcase
end

always @(posedge clk or posedge reset) begin
    if (reset) begin
        state <= IDLE;
    end else begin
        state <= next_state;
    end
end


always @(*) begin

    cpu_ready = 1'b0;
    l1_write_enable = 1'b0;
    l2_write_enable = 1'b0;
    l2_update_enable = 1'b0;
    mem_read = 1'b0;
    mem_write = 1'b0;
    l2_update_lru = 1'b0;
    lru_index = 1'b0; // to choose either l2_index or l1_l2_update_index when l1 evicts block to l2
    wb_mem_write = 1'b0;
    case(state)
        IDLE: begin
            cpu_ready = 1'b1; // Indicate that the CPU can issue a new request
        end

        CHECK_L1: begin
            
        end

        CHECK_DIRTY_L1: begin
            lru_index = 1'b1; // wb_evict must see the LRU way of the L1 victim's set
        end

        WRITE_WB_VICTIM_TO_MEM: begin
            mem_write = 1'b1;
            wb_mem_write = 1'b1;
            lru_index = 1'b1; // keep the same way selected
        end

        REFILL_L1: begin
            l1_write_enable = 1'b1; // Assert write to L1 signal
        end

        CHECK_L2: begin
            if (hit_l2) begin
                l2_update_lru = 1'b1; // Update LRU on L2 hit
            end
        end

        CHECK_DIRTY_L2: begin
        end

        WRITE_L1_TO_L2: begin
            l2_update_enable = 1'b1; // Assert write to L2 signal
            l2_update_lru = 1'b1; // Update LRU with the way written by the L1 write-back
            lru_index = 1'b1; // Use l1_l2_update_index for L2 update
        end

        WRITE_L2_TO_MEM: begin
            mem_write = 1'b1; // Assert write to main memory signal
        end

        REFILL_L2: begin
            l2_write_enable = 1'b1; // Assert write to L2 signal
            l2_update_lru = 1'b1; // Update LRU on L2 refill
        end

        MEMORY_READ: begin
            mem_read = 1'b1; // Assert read from main memory signal
        end

        COMPLETE: begin
            cpu_ready = 1'b1; // Indicate that the CPU can issue a new request
        end
    endcase
end
 
endmodule