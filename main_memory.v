module main_memory #(
    parameter address_width = 32,
    parameter data_width = 128
) (
    input clk,
    input reset,
    input [address_width-1:0] address,
    input [data_width-1:0] write_data,

    input read_enable,
    input write_enable,
    
    output reg [data_width-1:0] read_data,
    output reg ready // indicates that the memory operation is complete since main memory is slow and needs to let L2 know
);

reg [data_width-1:0] memory [0:1023]; // 1024 lines of data_width bits (data_width/8 bytes)
wire [9:0] mem_index;  // 10 bits for 1024 lines, since block size is 16 bytes last 4 bits are byte offset, since 1024 indexes the next 10 bits are index, the rest are tag
assign mem_index = address[13:4];

// Known initial contents (roadmap item 3). Without this every line reads as X
// until it is written, and the UVM scoreboard flags each such read.
// Word w of line i holds 32'hC0DE_0000 | (i << 2) | w, so every word in memory
// is different and a read from the wrong line or word is caught.
// cc_predictor.sv uses the same formula (init_word). Memory keeps its contents
// across reset, like real DRAM; only the caches and LRU are cleared.
integer k;
initial begin
    for (k = 0; k < 1024; k = k + 1)
        memory[k] = {32'hC0DE_0000 | (k << 2) | 3,
                     32'hC0DE_0000 | (k << 2) | 2,
                     32'hC0DE_0000 | (k << 2) | 1,
                     32'hC0DE_0000 | (k << 2) | 0};
end

always @(posedge clk or posedge reset) begin
    if (reset) begin
        ready <= 1'b0;
        read_data <= {data_width{1'b0}};
    end
// never assert read_enable and write_enable at the same time, since that would be a conflict. If both are asserted, the behavior is undefined. 
    else if (read_enable) begin
        read_data <= memory[mem_index]; //since block size is 16 bytes last 4 bits are byte offset, since 1024 indexes the next 10 bits are index, the rest are tag
        ready <= 1'b1; // Indicate that the read operation is complete
    end

    else if (write_enable) begin
        memory[mem_index] <= write_data;
        ready <= 1'b1; // Indicate that the write operation is complete
    end

    else begin
        ready <= 1'b0; // No operation, not ready
    end
end

endmodule

//future work
//Modify main_memory to include a latency counter (e.g., 5 or 10 cycles). 
//Then your WAIT_WRITE_DONE and MEMORY_READ wait states become meaningful and make the controller look more like a real cache controller.