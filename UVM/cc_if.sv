interface cc_if(input logic clk);
  logic reset;
  logic cpu_write;
  logic cpu_read;
  logic [31:0] cpu_address;
  logic [31:0] cpu_write_data;
  logic cpu_ready;
  logic [31:0] cpu_read_data;
endinterface