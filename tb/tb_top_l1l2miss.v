module tb_top;
reg clk;
reg reset;
reg cpu_read;
reg cpu_write;
reg [31:0] cpu_address;
reg [31:0] cpu_write_data;

wire cpu_ready;

cache_controller_top dut(
    .clk(clk),
    .reset(reset),
    .cpu_read(cpu_read),
    .cpu_write(cpu_write),
    .cpu_address(cpu_address),
    .cpu_write_data(cpu_write_data),
    .cpu_ready(cpu_ready)
);

initial begin
    clk = 0;
    forever #5 clk = ~clk; // 100MHz clock
end

reg [31:0] TEST_ADDRESS;
wire [5:0] index;
wire [21:0] tag;

assign index = TEST_ADDRESS[9:4]; // Extract index bits from the test address
assign tag = TEST_ADDRESS[31:10]; // Extract tag bits from the test address

wire [6:0] l2_index;
wire [20:0] l2_tag;

assign l2_index = TEST_ADDRESS[10:4];
assign l2_tag   = TEST_ADDRESS[31:11];

wire [9:0] mem_index;
assign mem_index = TEST_ADDRESS[13:4]; // Extract index bits for main memory from the test address

wire [31:0] victim_mem_addr;
assign victim_mem_addr = {l2_tag + 1, l2_index, 4'b0000};

wire [9:0] victim_mem_index;
assign victim_mem_index = victim_mem_addr[13:4];

reg [127:0] victim_data_before;

initial begin
    TEST_ADDRESS = 32'h0000_1000;
end

initial begin
    reset = 1;
    cpu_read = 0;
    cpu_write = 0;
    cpu_address = 32'b0;
    cpu_write_data = 32'b0;

    #20;
    reset = 0;

    dut.l1_cache_inst.cache_valid[index] = 1'b0; // Set the valid bit for the cache line at the specified index
    dut.l1_cache_inst.cache_tag[index] = tag; // Set the tag for the cache line at the specified index
    dut.l1_cache_inst.cache_data[index] = 128'h11112222_33334444_55556666_77778888;
    dut.l1_cache_inst.cache_dirty[index] = 1'b0; // Set the dirty bit for the cache line at the specified index

    dut.l2_cache_inst.cache_valid[0][l2_index] = 1'b1;
    dut.l2_cache_inst.cache_tag[0][l2_index]   = l2_tag + 1;
    dut.l2_cache_inst.cache_data[0][l2_index]  = 128'h11112222_33334444_55556666_77778888;
    dut.l2_cache_inst.cache_dirty[0][l2_index] = 1'b1;

    dut.l2_cache_inst.cache_valid[1][l2_index] = 1'b1;
    dut.l2_cache_inst.cache_tag[1][l2_index]   = l2_tag + 2;
    dut.l2_cache_inst.cache_data[1][l2_index]  = 128'hAAAA_BBBB_CCCC_DDDD_EEEE_FFFF_0000_1111;
    dut.l2_cache_inst.cache_dirty[1][l2_index] = 1'b0;

    victim_data_before = dut.l2_cache_inst.cache_data[0][l2_index];
    dut.lru_inst.lru_bit[l2_index] = 1'b0;

    dut.main_memory_inst.memory[mem_index] = 128'h11112222_33334444_55556666_77778888;
    dut.main_memory_inst.memory[victim_mem_index] = 128'hDEAD_BEEF_CAFE_BABE_1234_5678_9ABC_DEF0;
    @(posedge clk);

    cpu_address = TEST_ADDRESS;
    cpu_read = 1'b1;
    
    #15;
    cpu_read = 1'b0;

    wait(cpu_ready);

    if (dut.l1_cache_inst.cache_valid[index] && dut.l1_cache_inst.cache_tag[index] == tag && dut.l1_cache_inst.cache_data[index] == dut.l2_cache_inst.cache_data[0][l2_index]) begin
    $display("PASS: L1 successfully refilled from L2");
    end
    else begin
    $display("FAIL: L1 refill incorrect");
    end

    if(dut.l2_cache_inst.cache_valid[0][l2_index] && dut.l2_cache_inst.cache_tag[0][l2_index] == l2_tag && dut.l2_cache_inst.cache_data[0][l2_index] == dut.main_memory_inst.memory[mem_index]) begin
        $display("PASS, L2 REFILL");
    end
    else begin
        $display("FAIL, L2 REFILL");
    end

    if(dut.main_memory_inst.memory[victim_mem_index] == victim_data_before) begin
        $display("WRITE TO MEM SUCCESSFULL");
    end
    else begin
        $display("WRITE TO MEM UNSUCCESSFUL");
    end


    #20;
    $finish;
end

endmodule