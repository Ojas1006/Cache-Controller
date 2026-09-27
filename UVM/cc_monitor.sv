class cc_monitor extends uvm_monitor;
  `uvm_component_utils(cc_monitor)

  function new(string name, uvm_component parent);
    super.new(name,parent);
  endfunction

  virtual cc_if vif;
  uvm_analysis_port #(cc_transaction) mon_analysis_port;

  typedef enum { WAIT_ACCEPT, WAIT_COMPLETE } mon_state_e;

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    mon_analysis_port = new("mon_analysis_port",this);
    if(!uvm_config_db #(virtual cc_if)::get(this,"","vif",vif)) begin
      `uvm_error(get_type_name(), "Didn't get handle to virtual interface cc_if")
    end
  endfunction

  virtual task run_phase(uvm_phase phase);
    cc_transaction tr;
    mon_state_e     m_state;
    bit             ready_prev;

    m_state = WAIT_ACCEPT;

    // Prime ready_prev before entering the main loop
    @(posedge vif.clk); #1;
    ready_prev = vif.cpu_ready;

    forever begin
      @(posedge vif.clk); #1;

      // --- Reset: emit a dedicated resync transaction and drop any
      //     in-flight accepted transaction (m_state resets too)
      if (vif.reset) begin
        tr = cc_transaction::type_id::create("tr_rst");
        tr.reset          = 1'b1;
        tr.cpu_read       = 1'b0;
        tr.cpu_write      = 1'b0;
        tr.cpu_address    = '0;
        tr.cpu_write_data = '0;
        tr.cpu_read_data = vif.cpu_read_data;
        mon_analysis_port.write(tr);

        m_state = WAIT_ACCEPT;
        while (vif.reset) begin @(posedge vif.clk); #1; end
        ready_prev = vif.cpu_ready;
        continue;
      end

      case (m_state)

        // ready_prev==1 means cpu_ready was asserted going INTO this edge
        // (i.e. the FSM was in IDLE) -- that's the true accept condition,
        // not whatever cpu_ready reads *after* this edge.
        WAIT_ACCEPT: begin
          if (ready_prev && (vif.cpu_read || vif.cpu_write)) begin
            tr = cc_transaction::type_id::create("tr");
            tr.reset          = 1'b0;
            tr.cpu_read       = vif.cpu_read;
            tr.cpu_write      = vif.cpu_write;
            tr.cpu_address    = vif.cpu_address;
            tr.cpu_write_data = vif.cpu_write_data;
            m_state = WAIT_COMPLETE;
          end
        end

        // ready_prev==0 -> cpu_ready==1 is the low-to-high transition into
        // COMPLETE. Sample cpu_read_data here, once, before we go back to
        // looking for the next accept.
        WAIT_COMPLETE: begin
          if (!ready_prev && vif.cpu_ready) begin
            if (tr.cpu_read) tr.cpu_read_data = vif.cpu_read_data;
            mon_analysis_port.write(tr);
            m_state = WAIT_ACCEPT;
          end
        end

      endcase

      ready_prev = vif.cpu_ready;
    end
  endtask
endclass