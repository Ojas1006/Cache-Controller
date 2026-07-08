module tb_l1;

reg clk;
reg reset;
reg [5:0] lookup_index;
reg [21:0] lookup_tag;
reg line_write_enable;
reg [5:0] write_index;
reg [21:0] line_tag_in;
reg [127:0] line_data_in;
reg cpu_write_enable;
reg [31:0] cpu_write_data;
reg [1:0] cpu_word_offset;
wire hit;
wire [127:0] read_line;
wire valid;
wire dirty;

l1_cache dut (
    .clk(clk),
    .reset(reset),
    .lookup_index(lookup_index),
    .lookup_tag(lookup_tag),
    .line_write_enable(line_write_enable),
    .write_index(write_index),
    .line_tag_in(line_tag_in),
    .line_data_in(line_data_in),
    .cpu_write_enable(cpu_write_enable),
    .cpu_write_data(cpu_write_data),
    .cpu_word_offset(cpu_word_offset),
    .hit(hit),
    .read_line(read_line),
    .valid(valid),
    .dirty(dirty)
);

initial begin
    clk = 0;
    forever #5 clk = ~clk; // 10 time units clock period
end

initial begin
    reset = 1;
    lookup_index = 6'd0;
    lookup_tag = 22'd0;
    line_write_enable = 0;
    cpu_write_enable = 0;
    
    #10;

    reset = 0;

    lookup_index = 6'd10;
    lookup_tag = 22'h12345;

    #10;

    $display("hit: %b, valid: %b, dirty: %b, read_line: %h", hit, valid, dirty, read_line);

    //refill
    line_write_enable = 1;
    write_index = 6'd10;
    line_tag_in = 22'h12345;
    line_data_in = {
        32'hAAAAAAAA,
        32'hBBBBBBBB,
        32'hCCCCCCCC,
        32'hDDDDDDDD
    };

    $display("Refilling cache line at index %d with tag %h and data %h", write_index, line_tag_in, line_data_in);

    #10;
    line_write_enable = 0;

    //lookup
    lookup_index = 6'd10;
    lookup_tag = 22'h12345;

    #10;
    $display("After refill - hit: %b, valid: %b, dirty: %b, read_line: %h", hit, valid, dirty, read_line);

    //cpu write hit
    cpu_write_enable = 1;
    cpu_write_data = 32'hEEEEEEEE;
    cpu_word_offset = 2'b01; // Write to the second word (bits 32-63)

    #10;
    cpu_write_enable = 0;

    //read after CPU write
    #10;
    $display("After CPU write - hit: %b, valid: %b, dirty: %b, read_line: %h", hit, valid, dirty, read_line);

    //wrong tag lookup
    lookup_index = 6'd10;
    lookup_tag = 22'h54321; // Different tag
    #10;
    $display("After wrong tag lookup - hit: %b, valid: %b, dirty: %b, read_line: %h", hit, valid, dirty, read_line);

    //conflict miss
    lookup_index = 6'd10;
    lookup_tag = 22'h99999; // Different tag
    $display("After conflict miss lookup - hit: %b, valid: %b, dirty: %b, read_line: %h", hit, valid, dirty, read_line);

    // Refill with new tag
    line_write_enable = 1;
    write_index = 6'd10;
    line_tag_in = 22'h99999;
    line_data_in = {
        32'h11111111,
        32'h22222222,
        32'h33333333,
        32'h44444444
    };

    #10;
    line_write_enable = 0;

    $display("After refill with new tag - hit: %b, valid: %b, dirty: %b, read_line: %h", hit, valid, dirty, read_line);

    #20;
    $finish;

end

endmodule