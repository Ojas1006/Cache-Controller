class cc_monitor extends uvm_monitor;
  `uvm_component_utils(cc_monitor);
  
  function new(string name, uvm_component parent);
    super.new(name,parent);
  endfunction
  
  virtual cc_if vif;
  uvm_analysis_port #(cc_transaction) mon_analysis_port;
  
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    mon_analysis_port = new("mon_analysis_port",this);
    if(!uvm_config_db #(virtual cc_if)::get(this,"","vif",vif)) begin
      `uvm_error(get_type_name(), "Didn't get handle to virtual interface cc_if")
    end
  endfunction
  
  virtual task run_phase(uvm_phase phase);
    cc_transaction tr;
    forever begin
      @(posedge vif.clk);
      #1;
      tr = cc_transaction::type_id::create("tr");
      tr.reset = vif.reset;
      tr.cpu_read = vif.cpu_read;
      tr.cpu_write = vif.cpu_write;
      tr.cpu_address = vif.cpu_address;
      tr.cpu_write_data = vif.cpu_write_data;
      tr.cpu_ready = vif.cpu_ready;
      mon_analysis_port.write(tr);
    end
  endtask
endclass
      
      