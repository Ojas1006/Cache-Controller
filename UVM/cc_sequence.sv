class cc_sequence extends uvm_sequence #(cc_transaction);
  `uvm_object_utils(cc_sequence)
  
  function new(string name="cc_sequence");
    super.new(name);
  endfunction
  
  virtual task body();
    repeat(10) begin
      req = cc_transaction::type_id::create("cc_transaction");
      start_item(req);
      assert(req.randomize());
      finish_item(req);
      req.print();
    end
  endtask
endclass
               