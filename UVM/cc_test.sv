class cc_test extends uvm_test;
  `uvm_component_utils(cc_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  cc_env m_env;

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    m_env = cc_env::type_id::create("m_env", this);
  endfunction

  virtual task run_phase(uvm_phase phase);
    cc_sequence seq;

    phase.raise_objection(this);

    seq = cc_sequence::type_id::create("seq");
    seq.start(m_env.m_agent.m_sequencer);

    phase.drop_objection(this);
  endtask

endclass