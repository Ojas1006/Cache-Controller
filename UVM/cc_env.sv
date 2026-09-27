class cc_env extends uvm_env;
  `uvm_component_utils(cc_env)
  
  function new(string name, uvm_component parent);
    super.new(name,parent);
  endfunction
  
  cc_agent m_agent;
  cc_predictor m_predictor;
  cc_scoreboard m_scoreboard;
  
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    
    m_agent = cc_agent::type_id::create("m_agent",this);
    m_predictor = cc_predictor::type_id::create("m_predictor",this);
    m_scoreboard = cc_scoreboard::type_id::create("m_scoreboard",this);
  endfunction
  
  virtual function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    
    m_agent.m_monitor.mon_analysis_port.connect(m_scoreboard.ap_imp);
    m_agent.m_monitor.mon_analysis_port.connect(m_predictor.analysis_imp);
    m_predictor.expected_port.connect(m_scoreboard.exp_imp);
    
  endfunction
  
endclass