# Multi-Level Cache Controller (Verilog)

## Overview

This project implements a **two-level cache hierarchy** in Verilog, designed to demonstrate how modern processors reduce memory access latency using multiple cache levels. The controller supports cache lookup, replacement, write-back, and refill operations through a finite state machine (FSM).

The project is intended as a learning-oriented RTL implementation while following hardware design practices such as modularity, parameterization, and synthesizable Verilog.

---

# Cache Hierarchy

## L1 Cache

| Parameter | Value |
|-----------|-------|
| Organization | Direct Mapped |
| Size | 1 KB |
| Number of Lines | 64 |
| Block Size | 16 Bytes (128 bits) |
| Words per Block | 4 (32-bit words) |
| Write Policy | Write Back |
| Allocation Policy | Write Allocate |

### Address Breakdown

| Tag | Index | Block Offset | Byte Offset |
|-----|-------|--------------|-------------|
|22 bits|6 bits|2 bits|2 bits|

---

## L2 Cache

| Parameter | Value |
|-----------|-------|
| Organization | 2-Way Set Associative |
| Size | 4 KB |
| Number of Sets | 128 |
| Ways | 2 |
| Block Size | 16 Bytes (128 bits) |
| Replacement Policy | LRU |
| Write Policy | Write Back |
| Allocation Policy | Write Allocate |

### Address Breakdown

| Tag | Index | Block Offset | Byte Offset |
|-----|-------|--------------|-------------|
|21 bits|7 bits|2 bits|2 bits|

---

## Main Memory

| Parameter | Value |
|-----------|-------|
| Memory Width | 128 bits |
| Number of Blocks | 1024 |
| Block Size | 16 Bytes |

---

# Finite State Machine (FSM)

The cache controller is driven by a finite state machine that coordinates communication between the CPU, L1 cache, L2 cache, and main memory.

## FSM States

| State | Purpose |
|--------|---------|
| **IDLE** | Waits for a CPU read/write request. |
| **CHECK_L1** | Performs L1 cache lookup. If hit, request completes immediately. |
| **CHECK_DIRTY_L1** | On an L1 miss, checks whether the victim line is dirty before replacement. |
| **WRITE_L1_TO_L2** | Writes the dirty L1 victim into L2. |
| **CHECK_L2** | Searches the requested block in L2 cache. |
| **CHECK_DIRTY_L2** | If L2 replacement is required, checks whether the victim line is dirty. |
| **WRITE_L2_TO_MEM** | Writes dirty L2 victim back to main memory. |
| **MEMORY_READ** | Reads the requested cache block from main memory. |
| **REFILL_L2** | Installs the fetched block into L2 and updates LRU information. |
| **REFILL_L1** | Copies the required block from L2 into L1. |
| **COMPLETE** | Returns data to the CPU and asserts completion. |

---

# Control Signals

The FSM generates several control signals to coordinate data movement throughout the cache hierarchy.

| Signal | Description |
|---------|-------------|
| `cpu_ready` | Indicates completion of the CPU request. |
| `l1_lookup` | Initiates an L1 cache lookup. |
| `l2_lookup` | Initiates an L2 cache lookup. |
| `l1_write_enable` | Writes a cache line into L1 during refill or CPU write. |
| `l2_write_enable` | Writes a cache line into L2 during refill or victim write-back. |
| `mem_read_enable` | Initiates a block read from main memory. |
| `mem_write_enable` | Initiates a block write to main memory. |
| `lru_update_enable` | Updates the LRU bit after an L2 access or refill. |

---

# Cache Operation Flow

## Read Hit

```
CPU
  │
  ▼
L1 Lookup
  │
  ├── Hit ──► Return Data
  │
  ▼
L2 Lookup
  │
  ├── Hit ──► Refill L1 ──► Return Data
  │
  ▼
Main Memory
  │
  ▼
Refill L2
  │
  ▼
Refill L1
  │
  ▼
Return Data
```

---

## Write Miss

```
CPU Write
     │
     ▼
L1 Miss
     │
     ▼
Write Back Dirty Line (if required)
     │
     ▼
L2 Lookup
     │
     ▼
Main Memory (if L2 miss)
     │
     ▼
Refill L2
     │
     ▼
Refill L1
     │
     ▼
Update Word
```

---

# Project Features

- Parameterized cache architecture
- Two-level cache hierarchy
- Direct-mapped L1 cache
- 2-way set associative L2 cache
- LRU replacement policy
- Write-back policy
- Write-allocate policy
- Dirty bit handling
- Valid bit handling
- Modular RTL implementation
- Fully synthesizable Verilog

---

# Future Work

The current implementation focuses on the functional behavior of a multi-level cache controller. Several enhancements can be added to more closely resemble modern processor cache subsystems.

- Add configurable main memory latency to model realistic DRAM access times.
- Implement pipelined request handling for higher throughput.
- Implement configurable replacement policies (Pseudo-LRU, Random, FIFO).
- Add cache performance counters (hit rate, miss rate, write-back count, average memory access time).
- Make cache size, associativity, and block size fully parameterizable.
- Integrate the controller with a RISC-V processor.

---

# Directory Structure

```
.
├── rtl/
│   ├── cache_controller_fsm.v
│   ├── l1_cache.v
│   ├── l2_cache.v
│   ├── main_memory.v
│   ├── lru.v
│   ├── address_decoder.v
│   └── cache_controller_top.v
│
├── tb/
│   └── tb_top.v
│
├── docs/
│   └── state_diagram.png
│
└── README.md
```

---

# Author

**Ojas**  
Electronics and Communication Engineering  
National Institute of Technology Karnataka (NITK)

---
