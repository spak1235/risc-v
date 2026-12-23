# RV32I 5-Stage Pipelined RISC-V Processor

A fully synthesizable 32-bit RV32I RISC-V processor implemented in SystemVerilog/Verilog HDL featuring a 5-stage pipeline, dynamic branch prediction, direct-mapped instruction and write-back data caches, ID-stage registered forwarding, synchronous hazard recovery, and timing closure at **160 MHz** on a Xilinx Artix-7 (`xc7a200tfbg676-2`) FPGA.

![architecture](./Images/architecture_v2.svg)

---

## Highlights

- **160.0 MHz** timing closure (`6.250 ns`, **WNS `+0.003 ns`**, **WHS `+0.026 ns`**, `0` failing endpoints, est. **~160.1 MHz**) on Artix-7 XC7A200T-2 — up **+20.0%** from the initial `133.3 MHz` baseline
- **`0` `LUTAR-1` warnings** (all pipeline flush/stall clears converted to synchronous resets)
- **97 / 97** self-checking unit tests passing across 8 module testbenches
- **3 / 3** golden architectural self-checks passing on a **3,367-instruction**, two-phase RV32I benchmark (`CPI = 1.350`, `IPC = 0.740`, **98.98%** I-cache hit rate, **88.30%** D-cache hit rate with **72** dirty writebacks)
- **2,303 LUTs** (`1.72%`), **2,211 FFs** (`0.83%`), **0.140 W** total on-chip power

---

## Architecture Overview

- **5-Stage Pipeline:** `IF` → `ID` → `EX` → `MEM` → `WB`
- **ID-Stage Registered Forwarding & `mux4` Operand Select:**
  - `forwardA` / `forwardB` hazard comparisons are pre-computed in **ID** and registered in `IdEx` (`IdEx_forwardA/B`).
  - `asel` / `bsel` are folded with forwarding selects into `IdEx_alu_asel/bsel`, driving a single `mux4` per ALU input (`IdEx_data`, `ExMa_alu_output`, `wb`, `PC`/`Imm`) while parallel `mux3` instances feed `branch_comparator` and store data (`ExMa_datab`).
- **Register File:** `posedge clk` writes with same-cycle combinational **WB→ID bypass** and hardwired `x0 = 0`.
- **Hazard & Flush Control:**
  - Load-use and `JALR`-load hazards freeze `PC`/`IF/ID` and insert a synchronous bubble into `ID/EX`.
  - Branch/jump misprediction resolution in **EX/MEM** (`flush_exma`) overrides load-use stalls on `pc_write` and synchronously flushes all 3 in-flight stages (`IF/ID`, `ID/EX`, `EX/MEM`).
  - `JALR` target LSB masked to `0` (`jump_target = ExMa_jump ? {ExMa_alu_output[31:1], 1'b0} : ExMa_alu_output`) per the RV32I spec
- **Dynamic Branch Prediction (1-Level Bimodal + BTB):**
  - 16-entry **BPB** (2-bit saturating counters: `00` SNT ↔ `01` WNT ↔ `10` WT ↔ `11` ST)
  - 16-entry **BTB** (valid bit, 26-bit tag with 3-bit-grouped LUT6 compare, predicted target)
  - Trained from `EX/MEM` gated by `ExMa_write` (prevents multi-updates during cache stalls)
- **Caches:**
  - **I-Cache:** 16-entry direct-mapped, 1-word lines, 3-bit-grouped LUT6 tag compare
  - **D-Cache:** 16-entry direct-mapped **write-back**, `mem_req`-gated (`memread || memrw`), parallel **compare-then-mux** tag lookup (`line_hit[15:0]` → 16:1 1-bit mux), dirty eviction writebacks (`rep_valid`, `rep_addr`, `rep_data`)

---

## RV32I ISA Support

| Category | Instructions |
| :--- | :--- |
| Arithmetic | `add`, `sub`, `addi` |
| Logical | `and`, `or`, `xor`, `andi`, `ori`, `xori` |
| Shift | `sll`, `srl`, `sra`, `slli`, `srli`, `srai` |
| Comparison | `slt`, `sltu`, `slti`, `sltiu` |
| Loads | `lb`, `lh`, `lw`, `lbu`, `lhu` |
| Stores | `sb`, `sh`, `sw` |
| Branches | `beq`, `bne`, `blt`, `bge`, `bltu`, `bgeu` |
| Jumps | `jal`, `jalr` |
| Upper Immediate | `lui`, `auipc` |

---

## Timing Optimization Summary (133.3 MHz → 160.0 MHz)

| Optimization | Effect |
| :--- | :--- |
| Moved forwarding comparisons from **EX → ID** (`IdEx_forwardA/B`) | Eliminated the original #1 critical path (`forwarding → ALU`) |
| Folded serial `mux3 → mux2` ALU inputs into a single **`mux4`** | Removed a mux level ahead of the ALU |
| Split `IfId_en` (`!cache_stall`) from `IfId_write` (`!stall`) | Cut `dcache_hit → IfId/CE` from **10 → 7 logic levels** |
| 3-bit-grouped LUT6 tag compares (`data_cache`, `btb`, `instr_cache`) | Replaced `CARRY4×3` chains (~1.0 ns logic saved on D-cache) |
| Parallel **compare-then-mux** D-cache lookup (`line_hit[15:0]`) | Reduced F7/F8 muxes (`211 → 159`) and shortened tag-to-hit routing |
| Removed CE gating on `rep_addr` / `rep_data` (`rep_valid` gates writes) | Removed `dcache_hit → rep_data/CE` critical path |
| Converted `flush`/`stall` to synchronous clears | Eliminated both `LUTAR-1` async-reset LUT warnings (`2 → 0`) |
| Switched `regfile` writes to `posedge clk` with WB→ID bypass | Eliminated half-cycle timing paths |
| Added `max_fanout` on key registers (`pc`, `MaWb_wbsel`, `ExMa_alu_output`, `IdEx_*`) | Reduced routing congestion on high-fanout nets |
| Enabled `Performance_ExplorePostRoutePhysOpt` strategy | Tightened placement, routing, and post-route optimization |

---

## Verification & Benchmarking

### Unit Testbenches (**97 / 97 PASS, 0 FAIL**)

| Testbench | Checks | What It Verifies |
| :--- | :---: | :--- |
| `branch_comparator_tb.v` | **12 / 12 PASS** | All 6 branch ops (true/false + signed/unsigned edge case) |
| `immgen_tb.sv` | **9 / 9 PASS** | I/S/B/U/J positive and negative sign extension |
| `control_unit_tb.sv` | **40 / 40 PASS** | 26 RV32I instructions + `immsel`, `load_sel`, `store_sel` |
| `regfile_tb.sv` | **6 / 6 PASS** | `posedge` writes, WB→ID bypass, `x0 = 0`, dual-port read |
| `bpb_tb.sv` | **11 / 11 PASS** | Full 2-bit saturating FSM, hold on `ex_branch = 0`, index isolation |
| `imem_tb.sv` | **6 / 6 PASS** | Instruction memory initialization & word fetch |
| `dmem_tb.sv` | **5 / 5 PASS** | Data memory init reads & synchronous writes |
| `dmem_cache_tb.sv` | **8 / 8 PASS** | Cold miss, fill hit, dirty store hit, conflict eviction & writeback (`Hits=4, Misses=3, Evictions=1`) |

### Full-Core Two-Phase RV32I Benchmark (`topmodule_tb.sv` & `cache_statistics_tb.sv`)

A self-checking, pure RV32I benchmark (37 instructions, stops cleanly at `DONE`, no halt-loop spin inflation):
- **Phase 1 (High Locality):** 16 passes over 16 words (`0x00..0x3C`, fits in 16-entry D-cache) with sum accumulation (`x7`), an alternating even/odd `bne` (`x10`), increment, and store.
- **Phase 2 (Conflict & Write-Back Stress):** 5 passes over 24 words (`0x00..0x5C`, exceeds 16-entry D-cache) forcing conflict misses and dirty writebacks while computing checksum (`x11`).

| Metric | Value |
| :--- | ---: |
| Golden Self-Check (`x7`, `x10`, `x11`) | **3 / 3 PASS** (`3840`, `128`, `3140`) |
| Total Cycles | `4,547` |
| Retired Instructions | `3,367` |
| **CPI / IPC** | **`1.350` / `0.740`** |
| Load-Use Stall Cycles | `397` |
| Cache Stall Cycles | `132` (`44` I$, `88` D$) |
| Pipeline Flushes | `223` |
| Branches Executed | `653` |
| Branch Prediction Accuracy | **`65.85%`** *(adversarial alternating even/odd branch + nested loops; `223` mispredictions)* |
| **I-Cache Hit Rate** | **`98.98%`** (`3,977 / 4,018`, `41` misses) |
| **D-Cache Hit Rate** | **`88.30%`** (`664 / 752`, `88` misses) |
| D-Cache Load Hit Rate | `76.60%` (`288 / 376`, `88` misses) |
| D-Cache Store Hit Rate | **`100.00%`** (`376 / 376`, `0` misses) |
| **Dirty Writebacks** | **`72`** |

> **Note:** Previous `133 MHz` loop-dominated compliance run achieved **98.36%** branch prediction accuracy (`1,404` branches, `23` mispredictions). The new two-phase benchmark intentionally includes an alternating even/odd branch that a 1-level bimodal predictor cannot correlate, motivating a future gshare / global-history predictor.

---

## FPGA Implementation (Vivado 2025.2)

- **Target Device:** Xilinx Artix-7 `xc7a200tfbg676-2` (Speed Grade `-2`)
- **Strategy:** `Performance_ExplorePostRoutePhysOpt`

### Timing Summary

| Metric | Value |
| :--- | ---: |
| Target Frequency | **160.0 MHz** |
| Clock Period | `6.250 ns` |
| Worst Setup Slack (WNS) | **`+0.003 ns`** |
| Total Negative Slack (TNS) | `0.000 ns` (`0 / 6,721` failing) |
| Worst Hold Slack (WHS) | **`+0.026 ns`** |
| Total Hold Slack (THS) | `0.000 ns` (`0 / 6,721` failing) |
| Worst Pulse Width Slack (WPWS) | `+1.995 ns` |
| Estimated Max Frequency | **~160.1 MHz** |
| Timing Closure | **PASS** |

### Resource Utilization

| Resource | Used | Available | Util% |
| :--- | ---: | ---: | ---: |
| Slice LUTs | `2,303` | `133,800` | `1.72%` |
| — LUT as Logic | `2,003` | `133,800` | `1.50%` |
| — LUT as Memory (Distributed RAM) | `300` | `46,200` | `0.65%` |
| Slice Registers (FFs) | `2,211` | `267,600` | `0.83%` |
| F7 Muxes | `121` | `66,900` | `0.18%` |
| F8 Muxes | `38` | `33,450` | `0.11%` |
| Occupied Slices | `751` | `33,450` | `2.25%` |
| Block RAM | `0` | `365` | `0.00%` |
| DSPs | `0` | `740` | `0.00%` |

### Power Consumption

| Metric | Value |
| :--- | ---: |
| Total On-Chip Power | **`0.140 W`** |
| Dynamic Power | `0.010 W` |
| Device Static Power | `0.131 W` |
| Junction Temperature | `25.3 °C` |

### DRC & Methodology Notes

- **`LUTAR-1`:** **`0`** (fixed from `2` by moving pipeline flushes/stalls to synchronous clears).
- **`TIMING-18`:** `33` expected warnings on unpinned top-level testbench ports (`rst`, `rout[31:0]`); pin constraints, a reset synchronizer, and output registering/MMIO are left for board-level integration.

---

## Baseline FPGA Screenshots (Previous 133 MHz Run)

*Screenshots below are from the earlier `133 MHz` post-compliance baseline prior to the `160 MHz` timing optimization pass:*

- Utilization: [design.png](./Images/133MHz_impl_post_compliance/design.png)
- Timing: [timing.png](./Images/133MHz_impl_post_compliance/timing.png)
- Power: [power.png](./Images/133MHz_impl_post_compliance/power.png)

---

## Repository Structure

```text
risc-v/
├── risc-v.srcs/
│   ├── sources_1/new/              # Synthesizable RV32I RTL modules & .mem images
│   │   ├── topmodule.sv            # 5-stage pipelined processor top-level
│   │   ├── data_cache.sv           # Direct-mapped write-back D-cache (compare-then-mux)
│   │   ├── instr_cache.sv          # Direct-mapped I-cache (LUT6-grouped tag compare)
│   │   ├── btb.sv / bpb.sv         # 16-entry BTB + 2-bit bimodal branch predictor
│   │   ├── instruction_mem.mem     # Two-phase RV32I benchmark (37 instructions)
│   │   └── data_mem.mem            # Initial data memory contents
│   ├── sim_1/new/                  # 10 self-checking unit & system testbenches
│   └── constrs_1/new/
│       └── clock_constraint.xdc    # Timing constraint (6.250 ns / 160.0 MHz)
├── Images/
│   ├── architecture_v2.svg         # Final 160 MHz architecture diagram
│   ├── architechture.png           # Original baseline diagram
│   ├── 100MHz_impl/                # Early 100 MHz milestone screenshots
│   ├── 125MHz_impl/                # 125 MHz milestone screenshots
│   └── 133MHz_impl_post_compliance/# 133 MHz post-compliance screenshots
├── Resources/
│   └── RISCV_CARD.pdf              # RV32I instruction reference card
├── risc-v.xpr                      # Vivado 2025.2 project file
├── .gitignore
└── README.md
```

### Quick Start (Vivado 2025.2)

1. Open `risc-v.xpr` in Vivado 2025.2 (`xc7a200tfbg676-2`).
2. **Simulate:** Set any testbench (`topmodule_tb`, `cache_statistics_tb`, or a unit `*_tb`) as the simulation top and run Behavioral Simulation.
3. **Synthesize & Implement:** Run Synthesis and Implementation (`Performance_ExplorePostRoutePhysOpt` strategy) against `clock_constraint.xdc` (`6.250 ns` / `160.0 MHz`).

---

## Future Improvements

- Global history (`gshare`) / tournament branch predictor (to handle alternating/correlated branches)
- Return Address Stack (RAS) for `jal` / `jalr`
- Move branch/jump resolution from `EX/MEM` to `EX` (cuts misprediction penalty from 3 cycles → 2)
- Split `MEM` into 2 stages (6-stage pipeline) for 200+ MHz closure with full 32-bit tags
- Multi-word cache lines / 2-way set associativity
- Convert `imem` / `dmem` to synchronous-read BRAM for larger memory capacity
- RV32M multiply/divide extension (using available DSP slices)
- CSRs, exception & interrupt handling
- Memory-mapped UART peripheral & board-level pin/I/O constraints

---

## Optimization Techniques

A quick reference of the RTL and FPGA implementation techniques used to close timing at **160.0 MHz** — plus additional techniques for pushing past **200+ MHz**:

### Applied in This Design (`133.3 MHz → 160.0 MHz`)

- **Stage-Shifting Control Logic:** Moved forwarding hazard comparisons (`rs1/rs2` vs `rd`) from `EX` back into `ID` and latched the 2-bit select signals in `ID/EX`, removing comparator delay from the ALU critical path.
- **Mux Folding:** Merged serial `mux3 (forward) → mux2 (PC/Imm)` ALU operand selectors into a single 4:1 mux (`mux4`) controlled by pre-computed `IdEx_alu_asel/bsel`, saving a full LUT stage ahead of the ALU.
- **Parallelizing Clock-Enable (CE) Cones:** Split `IfId_en` (`!cache_stall`) from `IfId_write` (`!stall`) instead of combining them behind a single `keep` net, cutting the `dcache_hit → IfId/CE` path from **10 → 7 logic levels**.
- **LUT6-Grouped Equality Compares:** Replaced wide 26-bit `==` checks (which infer `CARRY4×3` chains) with 3-bit-grouped equality wires that pack cleanly into shallow `LUT6` trees.
- **Compare-Then-Mux Tag Lookup:** Rewrote the direct-mapped D-cache tag check to compare all 16 lines in parallel (`line_hit[15:0]` with `valid` folded in) followed by a single 16:1 1-bit mux, rather than muxing 26-bit tags first and comparing afterward.
- **Removing Unnecessary CE Gating:** Let `rep_addr` / `rep_data` latch unconditionally on every cycle while `rep_valid` gates actual memory writes, taking `dcache_hit` off the eviction registers' CE pin.
- **Synchronous Resets for Control Clears:** Separated async top-level `rst` from synchronous pipeline `flush`/`clear` signals, removing both `LUTAR-1` combinational-reset warnings.
- **Register-Only Fanout Directives:** Applied `(* max_fanout = ... *)` on **registers** (`pc`, `IdEx_*`, `ExMa_alu_output`, `MaWb_wbsel`) while avoiding `keep` / `max_fanout` on combinational nets so Vivado stays free to fold LUTs.
- **Single-Edge Register File:** Switched `regfile` writes from `negedge clk` to `posedge clk` with a combinational WB→ID bypass, eliminating half-cycle paths.
- **Implementation Strategy:** Closed final timing using Vivado's `Performance_ExplorePostRoutePhysOpt` strategy to tighten placement, routing, and post-route physical optimization.

### Additional Techniques for Higher Frequency (200+ MHz)

- **Deepen the Critical Stage (Pipelining):** Split `MEM` into two stages (tag/lookup vs data/align) so the D-cache hit signal no longer drives global stall/CE nets in the same cycle as the tag comparison.
- **Synchronous-Read BRAM Inference:** Replace combinational `assign` reads in `instr_mem` / `data_mem` with registered reads so Vivado maps arrays into dedicated Block RAMs instead of distributed LUT RAM.
- **Pipeline / Register High-Fanout Control:** Replicate stall/enable registers across pipeline slices (`max_fanout` or `phys_opt_design -force_replication_on_nets` during placement) to cut route skew on 500+ load CE nets.
- **Floorplanning (`pblock`s) & Clock Regions:** Constrain tightly coupled stages (e.g., `dmem_cache` and `ExMa`) into the same clock region to reduce BUFG skew and long-distance routing delay.
- **Registered I/O & Reset Synchronizers:** Add flip-flop stages on external outputs, a 2-FF reset synchronizer, and proper `set_input_delay`/`set_output_delay` constraints when targeting physical board pins.
- **Retiming & Logic Restructuring:** Enable `-retiming` in synthesis and balance adders/comparators (e.g., dedicated DSP48 blocks for RV32M multiply/MAC) to equalize stage delays.

---

**Repository:** <https://github.com/spak1235/risc-v>
