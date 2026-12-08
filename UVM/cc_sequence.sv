// Roadmap item 5: constrained-random traffic on a small colliding address set.
//
// Why: fully random 32-bit addresses almost never hit the same line twice, so
// L1/L2 hits, LRU decisions and dirty write-backs are barely exercised.
// Here every address is built from small pools so lines collide on purpose:
//   - idx_pool : only 4 L1 indexes (addr[9:4])         -> constant L1 conflicts
//   - tag      : 0..7 (all below 16 KB, no memory alias) -> 8 tags fight for
//                1 L1 line and the 2 L2 ways of a set
//   - word     : random 0..3 (addr[3:2])                -> every word of a line
// Optional +CC_ALIAS=1 swaps tag 7 for tag 0x10 (aliases tag 0 in main memory).
//
// Plusargs:  +CC_NUM=<n>  requests (default 5000)   +CC_WR_PCT=<0..100> (default 55)
//
// Vivado note: addresses are computed procedurally and passed as a single
// equality constraint (no bit-slice constraints, which crash xsim).
class cc_sequence extends uvm_sequence #(cc_transaction);
  `uvm_object_utils(cc_sequence)

  int unsigned num_trans = 5000;   // normal (non-reset) requests
  int unsigned wr_pct    = 55;     // percent of requests that are writes
  bit          use_alias = 0;      // allow a tag that aliases in main memory

  // L1 indexes (addr[9:4]) the traffic is limited to.
  int unsigned idx_pool[4] = '{3, 10, 17, 40};

  function new(string name="cc_sequence");
    super.new(name);
  endfunction

  virtual task body();
    int unsigned n;
    bit [31:0]   addr;
    bit [31:0]   tag, idx, word;
    bit          wr;

    if ($value$plusargs("CC_NUM=%d", n))    num_trans = n;
    if ($value$plusargs("CC_WR_PCT=%d", n)) wr_pct    = n;
    if ($value$plusargs("CC_ALIAS=%d", n))  use_alias = (n != 0);

    // Apply reset exactly once, at the start.
    req = cc_transaction::type_id::create("cc_reset");
    start_item(req);
    if (!req.randomize() with { reset == 1'b1; })
      `uvm_fatal(get_type_name(), "Randomization of reset item failed")
    finish_item(req);

    repeat (num_trans) begin
      idx  = idx_pool[$urandom_range(0, 3)];
      tag  = $urandom_range(0, 7);
      if (use_alias && tag == 7) tag = 32'h10;     // 0x10 << 10 = 16 KB: aliases tag 0
      word = $urandom_range(0, 3);
      addr = (tag << 10) | (idx << 4) | (word << 2);   // byte offset stays 0
      wr   = ($urandom_range(0, 99) < wr_pct);

      req = cc_transaction::type_id::create("cc_transaction");
      start_item(req);
      if (!req.randomize() with { reset == 1'b0;
                                  cpu_address == local::addr;
                                  cpu_write   == local::wr;
                                  cpu_read    == !local::wr; })
        `uvm_fatal(get_type_name(), "Randomization of request item failed")
      finish_item(req);   // returns only after the driver saw the DUT complete it
    end
    `uvm_info(get_type_name(), $sformatf("done: %0d requests, %0d%% writes, alias=%0b",
                                         num_trans, wr_pct, use_alias), UVM_LOW)
  endtask
endclass