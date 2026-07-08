module lru (
    input clk,
    input reset,
    input update_lru, //signal to update the LRU bit for a specific set
    input [6:0] index,
    input accessed_way, //0 for way0, 1 for way1
    output lru_way
);

reg lru_bit [0:127]; //1 bit for each set, 0 for way0 is LRU, 1 for way1 is LRU

integer i;
always @(posedge clk or posedge reset) begin
    if(reset) begin
        for(i = 0; i < 128; i = i + 1) begin
            lru_bit[i] <= 1'b0; //default to way0 being LRU
        end
    end else begin
        if(update_lru) begin  //never assert update_lru when the cache is being reset, as it will cause an out-of-bounds access to the lru_bit array
            if(accessed_way == 1'b0) begin
                lru_bit[index] <= 1'b1; //way0 was accessed, so way1 is now LRU
            end else begin
                lru_bit[index] <= 1'b0; //way1 was accessed, so way0 is now LRU
            end
        end
    end
end

assign lru_way = lru_bit[index];

endmodule

//fill the invalid way first and ignore LRU