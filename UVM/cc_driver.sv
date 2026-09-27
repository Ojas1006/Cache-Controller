class cc_driver extends uvm_driver #(cc_transaction);
  `uvm_component_utils(cc_driver)

  int unsigned timeout_cycles = 1000;
  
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
      if(req.reset) drive_reset();
      else drive_request(req);
      seq_item_port.item_done();
    end
  endtask

  task drive_reset();
    @(negedge vif.clk);
      vif.reset <= 1'b1;
      vif.cpu_read <= 1'b0;
      vif.cpu_write <= 1'b0;
      vif.cpu_address <= '0;
      vif.cpu_write_data <= '0;
      repeat (2) @(negedge vif.clk);
      vif.reset <= 1'b0;
  endtask

  task drive_request(cc_transaction req);
    @(negedge vif.clk);
      wait_ready();
      vif.reset <= 1'b0;
      vif.cpu_address <= req.cpu_address;
      vif.cpu_write_data <= req.cpu_write_data;
      vif.cpu_write <= req.cpu_write;
      vif.cpu_read <= req.cpu_read;

      @(negedge vif.clk);
      if(vif.cpu_ready)
        `uvm_fatal("DRV", $sformatf("Request to 0x%08h was not accepted (cpu_ready still high)", req.cpu_address))
      wait_ready();

      @(posedge vif.clk);
      vif.cpu_write <= 1'b0;
      vif.cpu_read <= 1'b0;
      cc_transaction::num_driven++;
  endtask

  task wait_ready();
    int unsigned cycles = 0;
    while(!vif.cpu_ready) begin
      @(negedge vif.clk);
      cycles++;
      if(cycles > timeout_cycles)
        `uvm_fatal("DRV", $sformatf("Timeout waiting for cpu_ready to go high (after %0d cycles)", cycles));
    end
  endtask
endclass