// block size of 16 bytes and address width of 32 bits
module address_decoder #(
    parameter addr_width = 32,
    parameter l1_offset = 4,   // l1 of 1kb and direct mapped
    parameter l1_index = 6,
    parameter l2_offset = 4,  //l2 of 4 kb and 2 way set associative
    parameter l2_index = 7
)(
    input [addr_width-1:0] addr,

    output [addr_width - l1_offset - l1_index - 1:0] l1_tag_out,
    output [l1_index-1:0] l1_index_out,
    output [l1_offset-1:0] l1_offset_out,

    output [addr_width - l2_offset - l2_index - 1:0] l2_tag_out,
    output [l2_index-1:0] l2_index_out,
    output [l2_offset-1:0] l2_offset_out
);

assign l1_offset_out = addr[l1_offset-1:0];
assign l1_index_out = addr[l1_offset + l1_index - 1:l1_offset];
assign l1_tag_out = addr[addr_width - 1:l1_offset + l1_index];

assign l2_offset_out = addr[l2_offset-1:0];
assign l2_index_out = addr[l2_offset + l2_index - 1:l2_offset];
assign l2_tag_out = addr[addr_width - 1:l2_offset + l2_index];

endmodule