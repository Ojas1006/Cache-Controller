class cc_sequence extends uvm_sequence #(cc_transaction);
  `uvm_object_utils(cc_sequence)

  int unsigned num_trans = 10;
  
  function new(string name="cc_sequence");
    super.new(name);
  endfunction
  
  virtual task body();
      req = cc_transaction::type_id::create("cc_transaction");
      start_item(req);
      if(!req.randomize() with {reset == 1'b1;}) begin
        `uvm_fatal(get_type_name(), "Randomisation failed for reset transaction")
      end
      finish_item(req);

      repeat(num_trans) begin
        req = cc_transaction::type_id::create("cc_transaction");
        start_item(req);
        if(!req.randomize() with {reset == 1'b0;}) begin
          `uvm_fatal(get_type_name(), "Randomisation failed for regular transaction")
        end
        finish_item(req);
        req.print();
      end
  endtask
endclass
               