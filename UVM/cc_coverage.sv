module cc_functional_coverage (
    input clk,
    input reset,

    input        request,
    input        cpu_write,      // 1 = write, 0 = read (valid while request is accepted)

    input        hit_l1,
    input        hit_l2,
    input        hit_way_l2,     // which L2 way answered, on an L2 hit
    input        victim_dirty_l1,
    input        victim_dirty_l2,
    input        l2_lru_way      // which L2 way gets the new line on a fill
);

  // Direct hierarchical reference into the sibling FSM instance - see the
  // FIX note above for why this replaces a bind port connection.
  wire [3:0] state = cache_fsm_inst.state;

  // Mirrors cache_fsm's own state encoding - keep in sync with cache_fsm.v.
  localparam [3:0] IDLE            = 4'd0;
  localparam [3:0] CHECK_L1        = 4'd1;
  localparam [3:0] CHECK_DIRTY_L1  = 4'd2;
  localparam [3:0] REFILL_L1       = 4'd3;
  localparam [3:0] CHECK_L2        = 4'd4;
  localparam [3:0] CHECK_DIRTY_L2  = 4'd5;
  localparam [3:0] REFILL_L2       = 4'd6;
  localparam [3:0] MEMORY_READ     = 4'd7;
  localparam [3:0] WRITE_L1_TO_L2  = 4'd8;
  localparam [3:0] WRITE_L2_TO_MEM = 4'd9;
  localparam [3:0] COMPLETE        = 4'd10;
  localparam [3:0] WRITE_WB_VICTIM_TO_MEM = 4'd11;   // added by Fix 1

  // Debug prints are off by default (a 5000-request run printed ~100k lines).
  // Turn them on with +COV_DEBUG.
  bit cov_debug;
  initial cov_debug = $test$plusargs("COV_DEBUG");

  // ---- Per-transaction latches --------------------------------------
  logic cap_op;          // 0 = read, 1 = write
  logic cap_hit_l1;
  logic cap_hit_l2;
  logic cap_way_l2_hit;
  logic cap_dirty_l1;
  logic cap_dirty_l2;
  logic cap_refill_way;

  typedef enum logic [1:0] {
    ACC_L1_HIT,
    ACC_L1_MISS_L2_HIT,
    ACC_L1_MISS_L2_MISS_MEM
  } access_path_e;

  access_path_e cap_path;

  // Debug trace: print only when state actually changes, so a healthy run
  // shows the FSM walking through IDLE -> CHECK_L1 -> ... -> COMPLETE
  // instead of one value repeated every cycle. This is the fastest way to
  // confirm the hierarchical reference is really tracking the DUT now.
  reg [3:0] state_dbg_prev;
  always @(posedge clk or posedge reset) begin
    if (reset) begin
      state_dbg_prev <= IDLE;
    end else if (state !== state_dbg_prev) begin
      if (cov_debug) $display("[COV-DBG] state -> %0d at time %0t", state, $time);
      state_dbg_prev <= state;
    end
  end

  always_ff @(posedge clk or posedge reset) begin
    if (reset) begin
      cap_op         <= 1'b0;
      cap_hit_l1     <= 1'b0;
      cap_hit_l2     <= 1'b0;
      cap_way_l2_hit <= 1'b0;
      cap_dirty_l1   <= 1'b0;
      cap_dirty_l2   <= 1'b0;
      cap_refill_way <= 1'b0;
    end else begin
      // Op is stable for the whole transaction - latch once, on accept.
      if (state == IDLE && request)
        cap_op <= cpu_write;

      // Latch each signal exactly where the FSM branches on it.
      if (state == CHECK_L1)
        cap_hit_l1 <= hit_l1;

      if (state == CHECK_DIRTY_L1)
        cap_dirty_l1 <= victim_dirty_l1;

      if (state == CHECK_L2) begin
        cap_hit_l2     <= hit_l2;
        cap_way_l2_hit <= hit_way_l2;
      end

      if (state == CHECK_DIRTY_L2)
        cap_dirty_l2 <= victim_dirty_l2;

      if (state == REFILL_L2)
        cap_refill_way <= l2_lru_way;

      // Sample the covergroup once the FSM has fully resolved this
      if (state == COMPLETE) begin
        cc_access_cg_inst.sample();
        if (cov_debug) $display("[COV] sampled at %0t, path=%0d", $time, cap_path);
      end
    end
  end

  always_comb begin
    if (cap_hit_l1)
      cap_path = ACC_L1_HIT;
    else if (cap_hit_l2)
      cap_path = ACC_L1_MISS_L2_HIT;
    else
      cap_path = ACC_L1_MISS_L2_MISS_MEM;
  end

  covergroup cc_access_cg;
    option.per_instance = 1;

    cp_path: coverpoint cap_path {
      bins l1_hit         = {ACC_L1_HIT};
      bins l1_miss_l2_hit = {ACC_L1_MISS_L2_HIT};
      bins miss_to_mem    = {ACC_L1_MISS_L2_MISS_MEM};
    }

    cp_op: coverpoint cap_op {
      bins rd = {1'b0};
      bins wr = {1'b1};
    }

    // Only meaningful once we know L1 actually missed.
    cp_l1_victim: coverpoint cap_dirty_l1 iff (cap_path != ACC_L1_HIT) {
      bins clean_or_invalid = {1'b0};
      bins dirty            = {1'b1};
    }

    // Only meaningful once we know L2 actually missed too.
    cp_l2_victim: coverpoint cap_dirty_l2 iff (cap_path == ACC_L1_MISS_L2_MISS_MEM) {
      bins clean_or_invalid = {1'b0};
      bins dirty            = {1'b1};
    }

    cp_l2_hit_way: coverpoint cap_way_l2_hit iff (cap_path == ACC_L1_MISS_L2_HIT) {
      bins way0 = {1'b0};
      bins way1 = {1'b1};
    }

    cp_l2_refill_way: coverpoint cap_refill_way iff (cap_path == ACC_L1_MISS_L2_MISS_MEM) {
      bins way0 = {1'b0};
      bins way1 = {1'b1};
    }

    // The crosses are where this actually earns its keep
    x_path_op:        cross cp_path, cp_op;
    x_l1miss_dirty:   cross cp_op, cp_l1_victim;
    x_l2miss_dirty:   cross cp_op, cp_l2_victim;
    x_l2_hit_way:     cross cp_op, cp_l2_hit_way;
    x_l2_refill_way:  cross cp_op, cp_l2_refill_way;
  endgroup

  cc_access_cg cc_access_cg_inst = new();

  // ---- FSM state and transition coverage -----------------------------
  // Sampled on every clock out of reset, so every state the FSM visits and
  // every arc it takes is recorded.
  covergroup cc_fsm_cg @(posedge clk iff !reset);
    option.per_instance = 1;

    cp_state: coverpoint state {
      bins idle            = {IDLE};
      bins check_l1        = {CHECK_L1};
      bins check_dirty_l1  = {CHECK_DIRTY_L1};
      bins refill_l1       = {REFILL_L1};
      bins check_l2        = {CHECK_L2};
      bins check_dirty_l2  = {CHECK_DIRTY_L2};
      bins refill_l2       = {REFILL_L2};
      bins memory_read     = {MEMORY_READ};
      bins write_l1_to_l2  = {WRITE_L1_TO_L2};
      bins write_l2_to_mem = {WRITE_L2_TO_MEM};
      bins complete        = {COMPLETE};
      // Unreachable with the current design: every L1 line is also in L2,
      // so an L1 write-back always finds its own line in L2 (see fix log,
      // Fix 1, "the new state is not reached normally"). Kept out of the
      // score; a hit here would show up in the report as an ignored bin.
      ignore_bins wb_victim_to_mem = {WRITE_WB_VICTIM_TO_MEM};
    }

    cp_arc: coverpoint state {
      bins l1_hit_done      = (CHECK_L1 => COMPLETE);
      bins l1_miss          = (CHECK_L1 => CHECK_DIRTY_L1);
      bins l1_victim_clean  = (CHECK_DIRTY_L1 => CHECK_L2);
      bins l1_victim_dirty  = (CHECK_DIRTY_L1 => WRITE_L1_TO_L2);
      bins wb_then_l2       = (WRITE_L1_TO_L2 => CHECK_L2);
      bins l2_hit           = (CHECK_L2 => REFILL_L1);
      bins l2_miss          = (CHECK_L2 => CHECK_DIRTY_L2);
      bins l2_victim_clean  = (CHECK_DIRTY_L2 => MEMORY_READ);
      bins l2_victim_dirty  = (CHECK_DIRTY_L2 => WRITE_L2_TO_MEM);
      bins mem_write_done   = (WRITE_L2_TO_MEM => MEMORY_READ);
      bins mem_read_done    = (MEMORY_READ => REFILL_L2);
      bins l2_then_l1       = (REFILL_L2 => REFILL_L1);
      bins refill_done      = (REFILL_L1 => COMPLETE);
      ignore_bins wb_victim = (CHECK_DIRTY_L1 => WRITE_WB_VICTIM_TO_MEM);
    }
  endgroup

  cc_fsm_cg cc_fsm_cg_inst = new();

endmodule


// Attaches the coverage module to the DUT with zero changes to the DUT
bind cache_controller_top cc_functional_coverage cc_cov_inst (
    .clk             (clk),
    .reset           (reset),
    .request         (request),
    .cpu_write       (cpu_write),
    .hit_l1          (hit_l1),
    .hit_l2          (hit_l2),
    .hit_way_l2      (hit_way_l2),
    .victim_dirty_l1 (victim_dirty_l1),
    .victim_dirty_l2 (victim_dirty_l2),
    .l2_lru_way      (l2_lru_way)
);