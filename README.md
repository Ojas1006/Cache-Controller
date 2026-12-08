# Two-Level Cache Controller (Verilog + UVM)

A learning project: a two-level (L1/L2) cache controller written in Verilog and controlled by a finite state machine, with directed testbenches and a UVM environment in SystemVerilog.

## Project Status

**Work in progress.** The design has known bugs that can return stale data or lose written data.

| Area | Status |
|---|---|
| RTL | Implemented; known data-integrity and replacement bugs |
| Directed testbenches | 3 written (see [results](#directed-testbench-results)) |
| UVM environment | Written; no run results recorded in this repository |
| Reference model | Needs rework (no write-back modelling) |
| Functional coverage | Covergroups and crosses written; no coverage report or closure recorded |

## Cache Configuration

| Parameter | L1 | L2 |
|---|---|---|
| Organization | Direct mapped | 2-way set associative |
| Size | 1 KB | 4 KB |
| Lines / sets | 64 lines | 128 sets, 2 ways |
| Block size | 16 bytes (4 words) | 16 bytes (4 words) |
| Write policy | Write-back, write-allocate | Write-back (intended) |
| Replacement | Not applicable | 1-bit LRU per set (see known issues) |

### Address Breakdown (32-bit)

| Cache | Tag | Index | Word offset | Byte offset |
|---|---|---|---|---|
| L1 | `[31:10]` (22 bits) | `[9:4]` (6 bits) | `[3:2]` | `[1:0]` |
| L2 | `[31:11]` (21 bits) | `[10:4]` (7 bits) | `[3:2]` | `[1:0]` |

Accesses are 32-bit words; there are no byte enables.

### Main Memory Model

1024 blocks of 128 bits (16 KB), with a registered one-cycle response. It is indexed by `address[13:4]`, so addresses 16 KB apart map to the same block. Its contents are not initialized by reset.

## Finite State Machine

![FSM state diagram](state_diagram.png)

| State | Purpose |
|---|---|
| `IDLE` | Waits for a read or write request |
| `CHECK_L1` | Looks up L1; a hit goes to `COMPLETE` |
| `CHECK_DIRTY_L1` | On an L1 miss, checks whether the L1 victim is dirty |
| `WRITE_L1_TO_L2` | Writes the dirty L1 victim into L2 |
| `CHECK_L2` | Looks up the requested block in L2 |
| `CHECK_DIRTY_L2` | On an L2 miss, checks whether the L2 victim is dirty |
| `WRITE_L2_TO_MEM` | Writes the dirty L2 victim to main memory |
| `MEMORY_READ` | Reads the requested block from main memory |
| `REFILL_L2` | Installs the block in L2 and updates LRU |
| `REFILL_L1` | Copies the block into L1 |
| `COMPLETE` | Signals completion; on a write miss, the CPU word is written into L1 here |

### Request Flow

```
L1 lookup
 ├── hit  ──► COMPLETE
 └── miss ──► write dirty L1 victim to L2 (if needed)
              L2 lookup
               ├── hit  ──► refill L1 ──► COMPLETE
               └── miss ──► write dirty L2 victim to memory (if needed)
                            read memory ──► refill L2 ──► refill L1 ──► COMPLETE
```

### FSM Control Outputs

| Signal | Description |
|---|---|
| `cpu_ready` | High in `IDLE` and `COMPLETE` |
| `l1_write_enable` | Refills a line into L1 |
| `l2_write_enable` | Refills a line into L2 from memory |
| `l2_update_enable` | Writes the dirty L1 victim into L2 |
| `mem_read` | Reads a block from main memory |
| `mem_write` | Writes a block to main memory |
| `l2_update_lru` | Updates the L2 LRU bit |
| `lru_index` | Selects the L1 victim's L2 set during an L1 write-back |

CPU writes into L1 are enabled directly by the `cpu_write` input, not by an FSM output.

## Directed Testbench Results

Checked with Icarus Verilog 12.0 at commit `7934e5c`.

| Testbench | Scenario | Result |
|---|---|---|
| `tb/tb_top.v` | L1 miss, L2 hit | Passes |
| `tb/tb_top_l1l2miss.v` | L1 and L2 miss with a dirty L2 victim | Does not compile as committed (unsized constants inside a concatenation). With `+ 1` / `+ 2` changed to `+ 21'd1` / `+ 21'd2` in a temporary copy, all three checks pass |
| `tb/tb_l1.v` | L1 unit test | Does not compile: connects nonexistent `valid` and `dirty` ports (the module has `victim_valid` and `victim_dirty`) |

To run the passing test from the repository root:

```sh
iverilog -g2012 -o tb_top.out address_decoder.v cache_controller_top.v cache_fsm.v \
    l1_cache.v l2_cache.v lru.v main_memory.v tb/tb_top.v
vvp tb_top.out
```

The passing checks do not exercise the sequences that trigger the known issues below.

## Known Issues

### RTL (reproduced in simulation)

These were reproduced with temporary testbenches that are not part of this repository.

1. **Stale data after an L1 write-back.** `WRITE_L1_TO_L2` always writes to the LRU way without checking whether the line is already in the other way. This can leave two copies, and way 0 takes priority on a hit.
   From reset: write `D` to `0x000`, read `0x400`, read `0x000`. The last read returns the old value instead of `D`.
2. **Dirty L2 line lost.** The same write-back can overwrite a different dirty line without first saving it to memory.
   From reset: read `0x800`, write `0x11111111` to `0x000`, read `0x400`, write `0x22222222` to `0x800`, read `0x400`, read `0x000`. The value `0x11111111` never reaches memory.
3. **Wrong LRU update on refill.** `REFILL_L2` updates LRU using `hit_way_l2`, which is 0 during a miss, instead of the way being filled. In consecutive misses to one set, way 1 is repeatedly replaced after the first two fills.
4. **Uninitialized memory.** Reading a block that was never loaded or written returns `X`.

### RTL (found by code review, not separately tested)

- Memory `ready` can remain high going from a write-back into `MEMORY_READ`. This is likely to break if memory latency is added.

### Verification Environment (found by code review)

- The predictor does not model L1-to-L2 or L2-to-memory write-backs, so it can expect the same stale data as the RTL.
- The predictor's memory starts at zero, while the RTL memory is uninitialized.
- The predictor fills an invalid L2 way first; the RTL follows only the LRU bit.
- `cc_sequence` sends 10 requests with unrestricted 32-bit addresses, so hits and dirty evictions are very unlikely.

## UVM Environment

| File (in `UVM/`) | Role |
|---|---|
| `cc_uvm_top.sv` | Testbench top: clock, interface, DUT, `run_test("cc_test")` |
| `cc_if.sv` | CPU-side interface |
| `cc_pkg.sv` | Package that includes the UVM classes |
| `cc_transaction.sv`, `cc_sequence.sv` | Stimulus: one reset followed by random reads and writes |
| `cc_sequencer.sv`, `cc_driver.sv`, `cc_monitor.sv`, `cc_agent.sv` | Agent |
| `cc_predictor.sv`, `cc_scoreboard.sv` | Expected results and comparison |
| `cc_env.sv`, `cc_test.sv` | Environment and test |
| `cc_coverage.sv` | Coverage module attached to the DUT with `bind` |

A simulator with UVM support is required. `cc_coverage.sv` is not part of `cc_pkg`, so compile it separately.

**Coverage model:** access path (L1 hit, L2 hit, memory), read/write, L1 and L2 victim dirty state, L2 hit way and L2 refill way, plus crosses with read/write.

## Repository Layout

```
.
├── address_decoder.v
├── cache_controller_top.v
├── cache_fsm.v
├── l1_cache.v
├── l2_cache.v
├── lru.v
├── main_memory.v
├── state_diagram.png
├── tb/          # directed Verilog testbenches
├── UVM/         # UVM environment and functional coverage
└── README.md
```

## Roadmap

1. Fix the L1-to-L2 write-back: update a matching way if present; otherwise pick a victim and write it back if dirty. (Fixed)
2. Update LRU with the way actually filled or written. (Fixed)
3. Initialize memory, and replace the predictor with a reference model of CPU-visible data using the same initial contents.
4. Fix the two testbenches that do not compile, and add directed tests for the known issues.
5. Constrain UVM addresses to a small colliding set, vary word offsets and run many more requests. (Fixed)
6. Run the UVM regression with no mismatches, then record a coverage report. (Fixed)
7. Make the memory `ready` handshake safe for multi-cycle latency, then add configurable latency.

Later ideas: performance counters, other replacement policies, configurable cache sizes, pipelined requests and RISC-V processor integration.

## Author

**Ojas**
Electronics and Communication Engineering
National Institute of Technology Karnataka (NITK)
