module cache_controller_top(
    input clk,
    input reset,

    input cpu_read,
    input cpu_write,

    input [31:0] cpu_address,
    input [31:0] cpu_write_data,

    output cpu_ready,
    output [31:0] cpu_read_data
);



// for address decoder
wire [3:0] l1_offset;
wire [5:0] l1_index;
wire [21:0] l1_tag;
wire [3:0] l2_offset;
wire [6:0] l2_index;
wire [20:0] l2_tag;

//address decoder for victim line in l1 to get the corresponding index and tag in l2
wire [3:0] victim_offset_l2;
wire [20:0] l1victim_tag_l2;  //tag of the victim line in l1 to be used for updating l2
wire [6:0] l1_l2_update_index;  //index of the victim line in l1 to be used for updating l2

//l1 cache signals
wire hit_l1;
wire [127:0] read_line_l1;
wire [127:0] victim_data_l1;
wire [21:0] victim_tag_l1;
wire victim_valid_l1;
wire victim_dirty_l1;
wire [127:0] line_data_in;  //data to write to l1 on refill
wire [31:0] victim_index_l1;  //index of the victim line in l1

assign victim_index_l1 = {victim_tag_l1, l1_index , 4'b0000}; //reconstruct the address of the victim line in l1 to be used for updating l2
//l2 cache signals
wire hit_l2;
wire hit_way_l2;
wire [127:0] read_line_l2;
wire [127:0] victim_data_l2;
wire [20:0] victim_tag_l2;
wire victim_valid_l2;
wire victim_dirty_l2;
wire victim_way_l2;
wire [127:0] l2_line_data_in;  //data to write to l2 on refill
wire l2_line_update_enable;
wire [6:0] l2_update_index;
wire l2_update_way;
wire [127:0] l2_update_data;
wire [20:0] l2_update_tag;
wire l2_update_valid;
wire l2_update_dirty;
wire wb_evict_l2;
wire [20:0] wb_victim_tag_l2;
wire [127:0] wb_victim_data_l2;
wire wb_mem_write;  //memory write is for the line displaced by an L1 write-back

//main memory signals
wire [127:0] read_data_from_mem;
wire mem_ready;
wire [31:0] address_to_mem;
wire [127:0] write_data_to_mem;

//lru signals
wire l2_update_lru;
wire l2_lru_way;
wire [6:0] selected_lru_index;  //to choose either l2_index or l1_l2_update_index when l1 evicts block to l2

//cache controller signals
wire request;
assign request = cpu_read | cpu_write;
wire l1_line_write_enable;
wire l2_line_write_enable;
wire mem_read_enable;
wire mem_write_enable;
wire lru_index;  //to choose either l2_index or l1_l2_update_index when l1 evicts block to l2

address_decoder # (
    .addr_width(32),
    .l1_offset(4),
    .l1_index(6),   // l1 of 1kb and direct mapped
    .l2_offset(4),  // l2 of 4 kb and 2 way set associative
    .l2_index(7)
) address_decoder_inst(
    .addr(cpu_address),
    .l1_tag_out(l1_tag),
    .l1_index_out(l1_index),
    .l1_offset_out(l1_offset),
    .l2_tag_out(l2_tag),
    .l2_index_out(l2_index),
    .l2_offset_out(l2_offset)
);

address_decoder # (
    .addr_width(32),
    .l1_offset(4),
    .l1_index(6),   // l1 of 1kb and direct mapped
    .l2_offset(4),  // l2 of 4 kb and 2 way set associative
    .l2_index(7)
) victim_address_decoder_inst(
    .addr(victim_index_l1),
    .l1_tag_out(),
    .l1_index_out(),
    .l1_offset_out(),
    .l2_tag_out(l1victim_tag_l2),
    .l2_index_out(l1_l2_update_index),
    .l2_offset_out(victim_offset_l2)
);

l1_cache l1_cache_inst (
    .clk(clk),
    .reset(reset),
    .lookup_index(l1_index),
    .lookup_tag(l1_tag),
    .line_write_enable(l1_line_write_enable),  //from cache controller
    .line_data_in(line_data_in),    //from l2 on miss
    .line_tag_in(l1_tag),
    .write_index(l1_index),
    .cpu_write_enable(cpu_write),
    .cpu_write_data(cpu_write_data),
    .cpu_word_offset(l1_offset[3:2]),  //l1_offset[3:2] to select the word in the line, [1:0] is byte inside word
    .hit(hit_l1),
    .read_line(read_line_l1),
    .victim_data(victim_data_l1),
    .victim_tag(victim_tag_l1),
    .victim_valid(victim_valid_l1),
    .victim_dirty(victim_dirty_l1)
);

l2_cache l2_cache_inst (
    .clk(clk),
    .reset(reset),
    .lookup_index(l2_index),
    .lookup_tag(l2_tag),
    .line_write_enable(l2_line_write_enable),  //from cache controller
    .write_index(l2_index),
    .write_way(l2_lru_way),   //from cache controller
    .line_tag_in(l2_tag),
    .line_data_in(l2_line_data_in),    //from memory on miss
    .line_update_enable(l2_line_update_enable),  //from cache controller
    .update_index(l2_update_index),  //from cache controller
    .update_way(l2_update_way),  //from cache controller
    .update_data(l2_update_data),  //from cache controller
    .update_tag(l2_update_tag),  //from cache controller
    .update_valid(l2_update_valid),  //from cache controller
    .update_dirty(l2_update_dirty),  //from cache controller
    .wb_index(l1_l2_update_index),
    .wb_tag(l1victim_tag_l2),
    .wb_lru_way(l2_lru_way),
    .wb_way(l2_update_way),
    .wb_evict(wb_evict_l2),
    .wb_victim_tag(wb_victim_tag_l2),
    .wb_victim_data(wb_victim_data_l2),
    .hit(hit_l2),
    .hit_way(hit_way_l2),
    .victim_valid(victim_valid_l2),
    .victim_dirty(victim_dirty_l2),
    .victim_tag(victim_tag_l2),
    .victim_data(victim_data_l2),
    .read_line(read_line_l2)
);

main_memory #(
    .address_width(32),
    .data_width(128)
) main_memory_inst(
    .clk(clk),
    .reset(reset),
    .address(address_to_mem), //from cache controller
    .write_data(write_data_to_mem), //from cache controller
    .read_enable(mem_read_enable), //from cache controller
    .write_enable(mem_write_enable), //from cache controller
    .read_data(read_data_from_mem), 
    .ready(mem_ready) 
);

lru lru_inst(
    .clk(clk),
    .reset(reset),
    .update_lru(l2_update_lru),  //from cache controller
    .index(selected_lru_index),  //from address decoder
    .accessed_way(l2_line_write_enable  ? l2_lru_way    :   //refill: way being filled
                  l2_line_update_enable ? l2_update_way :   //L1 write-back: way being written
                  hit_way_l2),                              //otherwise: hit way
    .lru_way(l2_lru_way)  
);

cache_fsm cache_fsm_inst(
    .clk(clk),
    .reset(reset),
    .request(request),
    .hit_l1(hit_l1),
    .dirty_l1(victim_dirty_l1),
    .hit_l2(hit_l2),
    .dirty_l2(victim_dirty_l2),
    .wb_evict(wb_evict_l2),
    .mem_ready(mem_ready),
    .cpu_ready(cpu_ready),
    .l1_write_enable(l1_line_write_enable),
    .l2_write_enable(l2_line_write_enable),
    .mem_read(mem_read_enable),
    .mem_write(mem_write_enable),
    .l2_update_lru(l2_update_lru),
    .l2_update_enable(l2_line_update_enable),
    .lru_index(lru_index),  //to choose either l2_index or l1_l2_update_index when l1 evicts block to l2
    .wb_mem_write(wb_mem_write)
);

assign line_data_in = hit_l2 ? read_line_l2 : read_data_from_mem;  //data to write to l1 on refill
assign l2_line_data_in = read_data_from_mem;  //data to write to l2 on refill
assign write_data_to_mem = wb_mem_write ? wb_victim_data_l2 : victim_data_l2;  //data to write to memory on l2 eviction

assign l2_update_index = l1_l2_update_index;
assign l2_update_data  = victim_data_l1;
assign l2_update_tag = l1victim_tag_l2;
assign l2_update_valid = victim_valid_l1;
assign l2_update_dirty = 1'b1;
assign selected_lru_index = lru_index ? l1_l2_update_index : l2_index;  //to choose either l2_index or l1_l2_update_index when l1 evicts block to l2

//address to memory on write is the address of the evicted l2 line, on read is the cpu address
assign address_to_mem = wb_mem_write     ? {wb_victim_tag_l2, l1_l2_update_index, 4'b0000} :
                        mem_write_enable ? {victim_tag_l2, l2_index, 4'b0000} :
                        cpu_address;

assign cpu_read_data = (l1_offset[3:2] == 2'b00) ? read_line_l1[31:0]: 
                       (l1_offset[3:2] == 2'b01) ? read_line_l1[63:32]: 
                       (l1_offset[3:2] == 2'b10) ? read_line_l1[95:64]: 
                       read_line_l1[127:96];
endmodule