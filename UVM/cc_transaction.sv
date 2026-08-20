class cc_transaction extends uvm_sequence_item;
  rand bit reset;
  rand bit cpu_write;
  rand bit cpu_read;
  rand bit [31:0] cpu_address;
  rand bit [31:0] cpu_write_data;
  bit cpu_ready;
  
  constraint wr_or_rd{
    cpu_write != cpu_read;
  }
  
  constraint write_data_valid {
    if (!cpu_write)
        cpu_write_data == 32'b0;
  }	
  
  `uvm_object_utils_begin(cc_transaction)
  `uvm_field_int(reset,  UVM_ALL_ON)
  `uvm_field_int(cpu_write,  UVM_ALL_ON)
  `uvm_field_int(cpu_read,   UVM_ALL_ON)
  `uvm_field_int(cpu_address,  UVM_ALL_ON)
  `uvm_field_int(cpu_write_data,  UVM_ALL_ON)
  `uvm_object_utils_end
  
  function new(string name = "cc_transaction");
    super.new(name);
  endfunction
  
endclass