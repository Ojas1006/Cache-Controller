class cc_driver extends uvm_driver #(cc_transaction);
  `uvm_component_utils(cc_driver)
  
  function new(string name, uvm_component parent);
    super.new(name,parent);
  endfunction
  
  virtual cc_if vif;
  
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if(!uvm_config_db #(virtual cc_if)::get(this,"","vif",vif))
      `uvm_fatal("DRV", "No virtual interface")
  endfunction
      
  virtual task run_phase(uvm_phase phase);
    forever begin
      seq_item_port.get_next_item(req);
      @(negedge vif.clk);
      vif.reset <= req.reset;
      vif.cpu_read <= req.cpu_read;
      vif.cpu_write <= req.cpu_write;
      vif.cpu_address <= req.cpu_address;
      vif.cpu_write_data <= req.cpu_write_data;
      seq_item_port.item_done();
    end
  endtask
endclass