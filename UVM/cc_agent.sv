class cc_agent extends uvm_agent;
  `uvm_component_utils(cc_agent)
  
  function new(string name,uvm_component parent);
    super.new(name,parent);
  endfunction
  
  cc_sequencer m_sequencer;
  cc_driver m_driver;
  cc_monitor m_monitor;
  
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    
    if(get_is_active()) begin
      m_sequencer = cc_sequencer::type_id::create("m_sequencer",this);
      m_driver = cc_driver::type_id::create("m_driver",this);
    end
    m_monitor = cc_monitor::type_id::create("m_monitor",this);
  endfunction
  
  virtual function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    
    if(get_is_active()) begin
      m_driver.seq_item_port.connect(m_sequencer.seq_item_export);
    end
  endfunction
endclass
    