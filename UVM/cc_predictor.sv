// Reference model for cache_controller_top (roadmap item 3).
//
// For every request the monitor sees, this class replays what the RTL does,
// in the same order as cache_fsm.v, and sends the expected result to the
// scoreboard. It keeps its own copy of L1, L2, the L2 LRU bits and main memory.
//
//   L1 hit                -> read/write the word in L1 (write marks L1 dirty)
//   L1 miss               -> 1. if the L1 victim is dirty, write it back to L2
//                               (WRITE_WB_VICTIM_TO_MEM / WRITE_L1_TO_L2)
//                            2. L2 hit: update LRU, copy the line into L1
//                               L2 miss: if the LRU way is dirty, write it to
//                               memory (WRITE_L2_TO_MEM), read memory, fill
//                               the LRU way (REFILL_L2), then fill L1
//                            3. a write then updates the word in L1 (dirty)
//
// Memory starts with the same pattern as main_memory.v (init_word) and is not
// cleared by reset. Reset clears only the caches and LRU, as in the RTL.
class cc_predictor extends uvm_component;
  `uvm_component_utils(cc_predictor)

  function new(string name, uvm_component parent);
    super.new(name,parent);
  endfunction

  uvm_analysis_imp #(cc_transaction, cc_predictor) analysis_imp; //input from monitor
  uvm_analysis_port #(cc_transaction) expected_port;             //output to scoreboard

  //L1 cache: 64 lines, direct mapped
  bit [127:0] l1_data  [0:63];
  bit [21:0]  l1_tag   [0:63];
  bit         l1_valid [0:63];
  bit         l1_dirty [0:63];

  //L2 cache: 128 sets x 2 ways
  bit [127:0] l2_data  [0:1][0:127];
  bit [20:0]  l2_tag   [0:1][0:127];
  bit         l2_valid [0:1][0:127];
  bit         l2_dirty [0:1][0:127];
  bit         l2_lru   [0:127];      // way that is least recently used

  //main memory: 1024 lines, indexed by address[13:4]
  bit [127:0] memory [0:1023];

  // Counters reported at the end, so a run shows which paths were exercised
  int unsigned n_l1_wb, n_l2_wb_evict, n_l2_to_mem;

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    analysis_imp  = new("analysis_imp",this);
    expected_port = new("expected_port",this);
    init_memory();
    reset_caches();
  endfunction

  // Same formula as the initial block in main_memory.v
  function automatic bit [31:0] init_word(int line, int word);
    return 32'hC0DE_0000 | (line << 2) | word;
  endfunction

  function void init_memory();
    for (int i = 0; i < 1024; i++)
      for (int w = 0; w < 4; w++)
        memory[i][w*32 +: 32] = init_word(i, w);
  endfunction

  function void reset_caches();
    for (int i = 0; i < 64; i++) begin
      l1_data[i] = '0; l1_tag[i] = '0; l1_valid[i] = 0; l1_dirty[i] = 0;
    end
    for (int w = 0; w < 2; w++)
      for (int s = 0; s < 128; s++) begin
        l2_data[w][s] = '0; l2_tag[w][s] = '0; l2_valid[w][s] = 0; l2_dirty[w][s] = 0;
      end
    for (int s = 0; s < 128; s++) l2_lru[s] = 0;   // RTL resets every set to "way 0 is LRU"
  endfunction

  virtual function void write(cc_transaction tr);
    cc_transaction expected_tr;
    expected_tr = cc_transaction::type_id::create("expected_tr");

    if (tr.reset) begin
      reset_caches();                 // memory keeps its contents
      expected_tr.reset = 1'b1;
      expected_port.write(expected_tr);
      return;
    end

    expected_tr.cpu_read       = tr.cpu_read;
    expected_tr.cpu_write      = tr.cpu_write;
    expected_tr.cpu_address    = tr.cpu_address;
    expected_tr.cpu_write_data = tr.cpu_write_data;
    expected_tr.cpu_ready      = 1'b1;
    expected_tr.cpu_read_data  = access(tr.cpu_address, tr.cpu_write, tr.cpu_write_data);
    expected_port.write(expected_tr);
  endfunction

  // One CPU request, following cache_fsm.v. Returns the word at the address
  // after the access (the read data for a read).
  function automatic bit [31:0] access(bit [31:0] address, bit is_write, bit [31:0] wdata);
    bit [5:0]  l1_index = address[9:4];
    bit [21:0] l1_t     = address[31:10];
    bit [1:0]  word     = address[3:2];
    bit [6:0]  set      = address[10:4];
    bit [20:0] l2_t     = address[31:11];
    int        way;
    bit        v;
    bit [127:0] line;

    if (!(l1_valid[l1_index] && l1_tag[l1_index] == l1_t)) begin
      // ---- L1 miss ----
      // CHECK_DIRTY_L1: save the dirty L1 line before it is replaced
      if (l1_valid[l1_index] && l1_dirty[l1_index])
        l1_writeback(l1_index);

      // CHECK_L2
      way = find_l2(set, l2_t);
      if (way != -1) begin
        update_lru(set, way);
        line = l2_data[way][set];
      end else begin
        // CHECK_DIRTY_L2: the RTL refills the LRU way (write_way = lru_way)
        v = l2_lru[set];
        if (l2_valid[v][set] && l2_dirty[v][set]) begin       // WRITE_L2_TO_MEM
          memory[{l2_tag[v][set][2:0], set}] = l2_data[v][set];
          n_l2_to_mem++;
        end
        line = memory[address[13:4]];                         // MEMORY_READ
        l2_data[v][set]  = line;                              // REFILL_L2
        l2_tag[v][set]   = l2_t;
        l2_valid[v][set] = 1;
        l2_dirty[v][set] = 0;
        update_lru(set, v);
      end

      // REFILL_L1: fresh line is clean
      l1_data[l1_index]  = line;
      l1_tag[l1_index]   = l1_t;
      l1_valid[l1_index] = 1;
      l1_dirty[l1_index] = 0;
    end

    // L1 hit (or the line just filled): a write updates one word and marks it dirty
    if (is_write) begin
      l1_data[l1_index][word*32 +: 32] = wdata;
      l1_dirty[l1_index] = 1;
    end
    return l1_data[l1_index][word*32 +: 32];
  endfunction

  // L1-to-L2 write-back of the line in L1 slot idx (Fix 1 in the fix log):
  // matching way first, then an empty way, then the LRU way. If the LRU way
  // holds a different dirty line, it goes to memory first.
  function automatic void l1_writeback(bit [5:0] idx);
    bit [31:0] vaddr = {l1_tag[idx], idx, 4'b0000};
    bit [6:0]  set   = vaddr[10:4];
    bit [20:0] t     = vaddr[31:11];
    bit        hit0  = l2_valid[0][set] && l2_tag[0][set] == t;
    bit        hit1  = l2_valid[1][set] && l2_tag[1][set] == t;
    bit        w;

    if (hit0 || hit1)          w = hit1;       // RTL: wb_way = wb_hit_way1
    else if (!l2_valid[0][set]) w = 0;
    else if (!l2_valid[1][set]) w = 1;
    else begin
      w = l2_lru[set];
      if (l2_dirty[w][set]) begin              // WRITE_WB_VICTIM_TO_MEM
        memory[{l2_tag[w][set][2:0], set}] = l2_data[w][set];
        n_l2_wb_evict++;
      end
    end

    l2_data[w][set]  = l1_data[idx];           // WRITE_L1_TO_L2
    l2_tag[w][set]   = t;
    l2_valid[w][set] = 1;
    l2_dirty[w][set] = 1;
    update_lru(set, w);                        // Fix 2, write-back part
    l1_dirty[idx]    = 0;
    n_l1_wb++;
  endfunction

  function automatic int find_l2(bit [6:0] set, bit [20:0] t);
    if (l2_valid[0][set] && l2_tag[0][set] == t) return 0;
    if (l2_valid[1][set] && l2_tag[1][set] == t) return 1;
    return -1;
  endfunction

  // The way just used becomes most recently used; the other way becomes LRU.
  function automatic void update_lru(bit [6:0] set, int accessed_way);
    l2_lru[set] = (accessed_way == 0);
  endfunction

  virtual function void report_phase(uvm_phase phase);
    super.report_phase(phase);
    `uvm_info(get_type_name(),
      $sformatf("Model events: L1->L2 write-backs=%0d, L2 dirty evictions to memory=%0d, write-back victims to memory=%0d",
                n_l1_wb, n_l2_to_mem, n_l2_wb_evict), UVM_LOW)
  endfunction
endclass