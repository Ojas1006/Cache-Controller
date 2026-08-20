class cc_sequencer extends uvm_sequencer #(cc_transaction);
  `uvm_component_utils(cc_sequencer)
  
  function new(string name, uvm_component parent);
    super.new(name,parent);
  endfunction
endclass