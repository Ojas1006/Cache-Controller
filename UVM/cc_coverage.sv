// Functional coverage for cache_controller_top, attached via `bind` so the
// DUT itself is never modified.
//
// Coverage goal: classify every completed CPU transaction into exactly one
// of the three access paths, then cross that with op type and with which
// victim (L1 or L2) was dirty on the way there.
//
//   L1_HIT               - resolved in L1, never touched L2 or memory
//   L1_MISS_L2_HIT        - L1 missed, L2 answered
//   L1_MISS_L2_MISS_MEM   - both missed, main memory was read
//
// IMPORTANT TIMING NOTE:
// hit_l1 / hit_l2 are combinational off lookup_index/lookup_tag, and once a
// refill happens cache_valid flips - so reading these signals "live" at
// COMPLETE would see the *post-refill* state and misclassify a miss as a
// hit. Instead we latch each signal at the exact FSM state where the FSM
// itself branches on it (CHECK_L1, CHECK_L2, CHECK_DIRTY_L1,
// CHECK_DIRTY_L2), and only derive/sample the access path once, at COMPLETE,
// from those latched values.
//
// FIX (2026-09-27): `state` used to be threaded in through the bind's port
// connection list as `.state(cache_fsm_inst.state)`. On this xsim build
// that connection silently failed to resolve to the real signal - the
// simulation log showed a "sampled" print on EVERY clock edge for an
// entire transaction (12 prints for a 12-cycle transaction) with path
// always coming out as ACC_L1_MISS_L2_MISS_MEM, which only happens if
// `state` is stuck at a constant equal to COMPLETE the whole time and
// never actually reads CHECK_L1/CHECK_L2. Every other port in the bind
// (hit_l1, hit_l2, request, ...) is a plain signal declared directly in
// cache_controller_top's own scope and connected fine; `state` was the
// only one reaching one level deeper into the cache_fsm_inst sub-instance,
// which is what singled it out.
//
// The fix is to stop passing it as a port value at all. `bind` places
// cc_cov_inst as a sibling of cache_fsm_inst inside cache_controller_top's
// scope, so this module can read cache_fsm_inst.state directly via an
// ordinary hierarchical reference in its own body - the standard pattern
// for bind-based whitebox coverage, and the one actually exercised by
// most simulators (including this one) rather than the less common
// "hierarchical name as a port-connection actual" form.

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
      $display("[COV-DBG] state -> %0d at time %0t", state, $time);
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
        $display("[COV] sampled at %0t, path=%0d", $time, cap_path);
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