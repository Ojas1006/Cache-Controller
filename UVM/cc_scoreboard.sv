`uvm_analysis_imp_decl(_expected)
`uvm_analysis_imp_decl(_actual)

class cc_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(cc_scoreboard)

  function new(string name, uvm_component parent);
    super.new(name,parent);
  endfunction

  uvm_analysis_imp_actual #(cc_transaction, cc_scoreboard) ap_imp;
  uvm_analysis_imp_expected #(cc_transaction, cc_scoreboard) exp_imp;

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    ap_imp  = new("ap_imp", this);
    exp_imp = new("exp_imp", this);
  endfunction

  cc_transaction actual_queue[$];
  cc_transaction expected_queue[$];

  int unsigned num_checked     = 0;   // all compared pairs, including resets
  int unsigned num_ops_checked = 0;   // compared pairs that were reads/writes (non-reset)
  int unsigned num_passed      = 0;
  int unsigned num_failed      = 0;

  function void write_actual(cc_transaction tr);
    actual_queue.push_back(tr);
    try_compare();
  endfunction

  function void write_expected(cc_transaction tr);
    expected_queue.push_back(tr);
    try_compare();
  endfunction

  function void try_compare();
    while (actual_queue.size() > 0 && expected_queue.size() > 0) begin
      cc_transaction act = actual_queue.pop_front();
      cc_transaction exp = expected_queue.pop_front();
      compare_pair(act, exp);
    end
  endfunction

  function void compare_pair(cc_transaction act, cc_transaction exp);
    bit    match = 1'b1;
    string msg;

    num_checked++;

    // Reset transactions: only the reset flag itself is meaningful.
    if (act.reset || exp.reset) begin
      if (act.reset !== exp.reset) begin
        match = 1'b0;
        msg = $sformatf("RESET mismatch: actual=%0b expected=%0b", act.reset, exp.reset);
      end
    end
    else begin
      num_ops_checked++;
      if (act.cpu_read !== exp.cpu_read) begin
        match = 1'b0;
        msg = $sformatf("cpu_read mismatch: actual=%0b expected=%0b", act.cpu_read, exp.cpu_read);
      end
      else if (act.cpu_write !== exp.cpu_write) begin
        match = 1'b0;
        msg = $sformatf("cpu_write mismatch: actual=%0b expected=%0b", act.cpu_write, exp.cpu_write);
      end
      else if (act.cpu_address !== exp.cpu_address) begin
        match = 1'b0;
        msg = $sformatf("cpu_address mismatch: actual=0x%08h expected=0x%08h", act.cpu_address, exp.cpu_address);
      end
      else if (exp.cpu_write && (act.cpu_write_data !== exp.cpu_write_data)) begin
        match = 1'b0;
        msg = $sformatf("cpu_write_data mismatch @0x%08h: actual=0x%08h expected=0x%08h",
                         act.cpu_address, act.cpu_write_data, exp.cpu_write_data);
      end
      else if (exp.cpu_read && (act.cpu_read_data !== exp.cpu_read_data)) begin
        match = 1'b0;
        msg = $sformatf("cpu_read_data mismatch @0x%08h: actual=0x%08h expected=0x%08h",
                         act.cpu_address, act.cpu_read_data, exp.cpu_read_data);
      end
    end

    if (match) begin
      num_passed++;
      `uvm_info(get_type_name(), $sformatf("MATCH #%0d addr=0x%08h", num_checked, act.cpu_address), UVM_HIGH)
    end else begin
      num_failed++;
      `uvm_error(get_type_name(), $sformatf("MISMATCH #%0d: %s", num_checked, msg))
    end
  endfunction

  virtual function void report_phase(uvm_phase phase);
    super.report_phase(phase);
    `uvm_info(get_type_name(),
      $sformatf("Scoreboard summary: checked=%0d (reads/writes=%0d, driven=%0d) passed=%0d failed=%0d (unmatched left: actual=%0d expected=%0d)",
                num_checked, num_ops_checked, cc_transaction::num_driven, num_passed, num_failed,
                actual_queue.size(), expected_queue.size()),
      UVM_LOW)

    if (actual_queue.size() != 0 || expected_queue.size() != 0)
      `uvm_error(get_type_name(), "Queues did not drain evenly — indicates a dropped or duplicated transaction somewhere upstream")

    // Catches a vacuous pass: every request the driver sent must have been checked.
    if (num_ops_checked != cc_transaction::num_driven)
      `uvm_error(get_type_name(),
        $sformatf("Coverage gap: driver sent %0d non-reset requests but the scoreboard checked %0d",
                  cc_transaction::num_driven, num_ops_checked))

    if (num_failed > 0)
      `uvm_error(get_type_name(), $sformatf("TEST FAILED: %0d mismatches", num_failed))
    else if (num_checked == 0)
      `uvm_warning(get_type_name(), "No transactions were ever checked — scoreboard never received anything")
  endfunction
endclass