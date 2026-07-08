module l1_cache (
    input clk,
    input reset,
    // Lookup
    input  [5:0]  lookup_index,
    input  [21:0] lookup_tag,
    // Refill (write an entire cache line)
    input line_write_enable,
    input [5:0] write_index,
    input  [21:0] line_tag_in,
    input  [127:0] line_data_in,
    // CPU write hit (modify one word)
    input cpu_write_enable,
    input  [31:0] cpu_write_data,
    input  [1:0]  cpu_word_offset,
    // Outputs
    output hit,
    output [127:0] read_line,
    output [127:0] victim_data,
    output [21:0]  victim_tag,
    output victim_valid,
    output victim_dirty,
    output [5:0] victim_index
);

reg [127:0] cache_data [0:63]; // 64 lines of 128 bits (16 bytes)
reg [21:0] cache_tag [0:63];  // 64 tags of 22 bits
reg cache_valid [0:63];  // 64 valid bits
reg cache_dirty [0:63];  // 64 dirty bits

//read logic
assign read_line = cache_data[lookup_index];

//hit logic
assign hit = (cache_valid[lookup_index] && (cache_tag[lookup_index] == lookup_tag));

integer i;
always @(posedge clk or posedge reset) begin
    if (reset) begin
        for (i = 0; i < 64; i = i + 1) begin
            cache_data[i]  <= 128'd0;
            cache_tag[i]   <= 22'd0;
            cache_valid[i] <= 1'b0;
            cache_dirty[i] <= 1'b0;
        end
    end

    else if (line_write_enable) begin
        cache_data[write_index]  <= line_data_in;
        cache_tag[write_index]   <= line_tag_in;
        cache_valid[write_index] <= 1'b1;
        cache_dirty[write_index] <= 1'b0;   // Fresh line is clean
    end

    // CPU write hit
    else if (cpu_write_enable && hit) begin
        case (cpu_word_offset)
            2'b00: cache_data[lookup_index][31:0]    <= cpu_write_data;
            2'b01: cache_data[lookup_index][63:32]   <= cpu_write_data;
            2'b10: cache_data[lookup_index][95:64]   <= cpu_write_data;
            2'b11: cache_data[lookup_index][127:96]  <= cpu_write_data;
            default: ; // Do nothing
        endcase

        cache_dirty[lookup_index] <= 1'b1; //since data is modified , line is dirty
    end
end

assign victim_data  = cache_data[lookup_index];
assign victim_tag   = cache_tag[lookup_index];
assign victim_valid = cache_valid[lookup_index];
assign victim_dirty = cache_dirty[lookup_index];
assign victim_index = write_index;

endmodule 