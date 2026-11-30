module l2_cache(
    input clk,
    input reset,

    // Lookup interface
    input [6:0] lookup_index,
    input [20:0] lookup_tag,

    //refill interface
    input line_write_enable,
    input [6:0] write_index,
    input write_way,   //in the set which way to write the line, 0 for way0, 1 for way1
    input [20:0] line_tag_in,
    input [127:0] line_data_in,

    //updating a line
    input line_update_enable,
    input [6:0] update_index,
    input update_way, //similar to way, 0 for way0, 1 for way1
    input [127:0] update_data,

    input [20:0] update_tag, //tag of the line to be updated
    input [127:0] update_line_data, //data of the line to be updated
    input update_dirty, //dirty bit of the line to be updated
    input update_valid, //valid bit of the line to be updated

    //L1 write-back: lookup and victim selection in the set of the evicted L1 line
    input [6:0] wb_index,
    input [20:0] wb_tag,
    input wb_lru_way,   //LRU way of set wb_index
    output wb_way,      //way the L1 line must be written to
    output wb_evict,    //1 if a different dirty line in wb_way must go to memory first
    output [20:0] wb_victim_tag,
    output [127:0] wb_victim_data,

    output hit,
    output hit_way,
    output victim_valid,
    output victim_dirty,
    output [20:0] victim_tag,
    output [127:0] victim_data,  //for overwriting the victim line in the next level of memory
    output [127:0] read_line
);

reg [127:0] cache_data [0:1][0:127];
reg [20:0]  cache_tag  [0:1][0:127];

reg cache_valid [0:1][0:127];
reg cache_dirty [0:1][0:127];

wire hit_way0, hit_way1;

//hit logic
assign hit_way0 = (cache_valid[0][lookup_index] && (cache_tag[0][lookup_index] == lookup_tag));
assign hit_way1 = (cache_valid[1][lookup_index] && (cache_tag[1][lookup_index] == lookup_tag));
assign hit = hit_way0 || hit_way1;
assign hit_way = hit_way1;  //identifying which way was accessed (to update the LRU bit for that set)

//read logic
assign read_line = hit_way0 ? cache_data[0][lookup_index] : (hit_way1 ? cache_data[1][lookup_index] : 128'd0);

//L1 write-back logic
wire wb_hit_way0, wb_hit_way1, wb_hit;
assign wb_hit_way0 = (cache_valid[0][wb_index] && (cache_tag[0][wb_index] == wb_tag));
assign wb_hit_way1 = (cache_valid[1][wb_index] && (cache_tag[1][wb_index] == wb_tag));
assign wb_hit = wb_hit_way0 || wb_hit_way1;

//matching way first, then an invalid way, then the LRU way
assign wb_way = wb_hit                   ? wb_hit_way1 :
                !cache_valid[0][wb_index] ? 1'b0 :
                !cache_valid[1][wb_index] ? 1'b1 :
                wb_lru_way;

//on a match the line is updated in place, so nothing is evicted
assign wb_evict = !wb_hit && cache_valid[wb_way][wb_index] && cache_dirty[wb_way][wb_index];
assign wb_victim_tag = cache_tag[wb_way][wb_index];
assign wb_victim_data = cache_data[wb_way][wb_index];

integer i, j;
always @(posedge clk or posedge reset) begin
    if(reset) begin
        for(i = 0; i < 2; i = i + 1) begin
            for(j = 0; j < 128; j = j + 1) begin
                cache_data[i][j] <= 128'd0;
                cache_tag[i][j] <= 21'd0;
                cache_valid[i][j] <= 1'b0;
                cache_dirty[i][j] <= 1'b0;
            end
        end
    end

//never assert line_write_enable and line_update_enable at the same time, since that would be a conflict. If both are asserted, the behavior is undefined.
    else if(line_write_enable) begin
        cache_data[write_way][write_index] <= line_data_in;
        cache_tag[write_way][write_index] <= line_tag_in;
        cache_valid[write_way][write_index] <= 1'b1;
        cache_dirty[write_way][write_index] <= 1'b0; // Fresh line is clean
    end

    else if(line_update_enable) begin
        cache_data[update_way][update_index]  <= update_data;
        cache_tag [update_way][update_index]  <= update_tag;
        cache_valid[update_way][update_index] <= update_valid;
        cache_dirty[update_way][update_index] <= update_dirty;
    end

end

assign victim_valid = write_way ? cache_valid[1][write_index] : cache_valid[0][write_index];
assign victim_dirty = write_way ? cache_dirty[1][write_index] : cache_dirty[0][write_index];
assign victim_tag = write_way ? cache_tag[1][write_index] : cache_tag[0][write_index];
assign victim_data = write_way ? cache_data[1][write_index] : cache_data[0][write_index];

endmodule