# RV32I 5-Stage Pipelined RISC-V Processor

A synthesizable 32-bit **RV32I** RISC-V processor in SystemVerilog/Verilog HDL featuring a 5-stage pipeline, **ID-stage registered forwarding**, a **16-entry bimodal branch predictor + BTB**, **direct-mapped I-cache and write-back D-cache**, synchronous hazard recovery, and timing closure at **160.0 MHz** on a Xilinx Artix-7 (`xc7a200tfbg676-2`) FPGA.

![architecture](./Images/architecture_v2.svg)

---

## Key Results

| Metric | Value |
| :--- | :--- |
| **Target Frequency / Period** | **160.0 MHz** / `6.250 ns` (`+20.0%` vs `133.3 MHz` baseline) |
| **Timing Slack (Slow Corner)** | **WNS `+0.125 ns`**, **WHS `+0.048 ns`**, **WPWS `+1.995 ns`**, `0 / 6,915` failing |
| **Area (Artix-7 XC7A200T-2)** | **2,398 LUTs** (`1.79%`: 2,098 logic + 300 LUTRAM), **2,308 FFs** (`0.86%`), **0 BRAM**, **0 DSP** |
| **On-Chip Power** *(prior 160 MHz baseline)* | **0.140 W** total (`0.010 W` dynamic, `0.131 W` static, `25.3 °C` Tj) |
| **DRC / Methodology** *(prior 160 MHz baseline)* | **`0` `LUTAR-1`**, **`0` latches**, `33` `TIMING-18`, plus expected `NSTD-1`/`UCIO-1`/`CFGBVS-1` (no board pin/IOSTANDARD XDC) |
| **Verification** | **105 / 105** unit checks (9 testbenches) + **32 / 32** full-core checks (`topmodule_tb`, `jal_fwd_tb`, `lw_jalr_tb`) |
| **Benchmark CPI / IPC** | **`1.350`** / **`0.740`** (`4,547` cycles, `397` load-use stalls, `132` cache stalls, `223` flushes) |
| **Cache Performance** | **98.98%** I-cache hit rate, **88.30%** D-cache hit rate (**72** dirty writebacks) |

---

## Table of Contents

1. [Pipeline & ID-Stage Registered Forwarding](#pipeline--id-stage-registered-forwarding)
2. [Hazard, Stall & Flush Control](#hazard-stall--flush-control)
3. [Dynamic Branch Prediction (BPB + BTB)](#dynamic-branch-prediction-bpb--btb)
4. [Cache Subsystem (I-Cache & Write-Back D-Cache)](#cache-subsystem-i-cache--write-back-d-cache)
5. [RV32I ISA Scope](#rv32i-isa-scope)
6. [Verification & Performance Evaluation](#verification--performance-evaluation)
7. [FPGA Implementation & Timing Closure](#fpga-implementation--timing-closure)
8. [Known Limitations](#known-limitations)
9. [Repository Structure & Quick Start](#repository-structure--quick-start)

---

## Pipeline & ID-Stage Registered Forwarding

The core implements a classic 5-stage pipeline (`IF` → `ID` → `EX` → `MEM` → `WB`) separated by `IfId`, `IdEx`, `ExMa`, and `MaWb` registers. To keep forwarding comparisons off the **EX** critical path, hazard detection runs one stage earlier in **ID** and latches the resulting 2-bit mux selects into `IdEx`.

### Why Computing Forwarding in ID Works

When consumer instruction **`I`** is in **ID**, the producers ahead of it advance by one stage on the same clock edge that latches `I` into `ID/EX`:

| Producer Stage When `I` Is in ID | Producer Stage When `I` Is in EX | Handling Path | Select Code |
| :--- | :--- | :--- | :---: |
| `ID/EX` (non-load, `rd != 0`) | `EX/MEM` | Forward `ExMa_alu_output` in EX | `2'b01` |
| `EX/MEM` (`rd != 0`) | `MEM/WB` | Forward `wb` in EX | `2'b10` |
| `MEM/WB` (`rd != 0`) | Committed to `regfile` | Combinational **WB→ID bypass** in `regfile.sv` | `2'b00` |
| `ID/EX` (load, `memread == 1`) | Stalled in `EX/MEM` | Load-use stall inserts bubble into `ID/EX` | — |

In addition, `asel` (`PC` vs `rs1`) and `bsel` (`Imm` vs `rs2`) are folded into `IdEx_alu_asel` / `IdEx_alu_bsel` (`2'b11` overrides forwarding), turning a serial `mux3 → mux2` ALU input chain into a single **`mux4`**. Parallel `mux3` instances still supply un-overridden forwarded operands to `branch_comparator` and store data (`ExMa_datab`).

```mermaid
flowchart LR
    subgraph ID["ID Stage (pre-compute selects)"]
        IFID["IfId_instr rs1/rs2"]
        RF["regfile (posedge + WB->ID bypass)"]
        FWD["Forwarding Logic (forwardA/B)"]
        FOLD["Fold asel/bsel -> alu_asel/bsel"]
        IFID --> RF
        IFID --> FWD
        FWD --> FOLD
    end

    subgraph IDEX["ID/EX Reg"]
        R1["IdEx_dataA / IdEx_dataB"]
        R2["IdEx_forwardA / IdEx_forwardB"]
        R3["IdEx_alu_asel / IdEx_alu_bsel"]
    end

    subgraph EX["EX Stage (single mux level)"]
        M3A["mux3 a_forward"]
        M3B["mux3 b_forward"]
        M4A["mux4 a_select (+ PC)"]
        M4B["mux4 b_select (+ Imm)"]
        BC["branch_comparator"]
        ALU["ALU"]
        EXMA_O["ExMa_alu_output"]
        WB_O["wb (MEM/WB)"]
    end

    RF --> R1
    FWD --> R2
    FOLD --> R3
    R1 --> M3A
    R1 --> M3B
    R1 --> M4A
    R1 --> M4B
    R2 --> M3A
    R2 --> M3B
    R3 --> M4A
    R3 --> M4B
    EXMA_O --> M3A
    EXMA_O --> M3B
    EXMA_O --> M4A
    EXMA_O --> M4B
    WB_O --> M3A
    WB_O --> M3B
    WB_O --> M4A
    WB_O --> M4B
    M3A --> BC
    M3B --> BC
    M3B -->|"store data"| EXMA_D["ExMa_datab"]
    M4A --> ALU
    M4B --> ALU
```

- **Register File (`regfile.sv`):** `posedge clk` synchronous writes with hardwired `x0 = 0` and same-cycle combinational **WB→ID bypass** (`(regwen && addrD == addrA) ? wb : regs[addrA]`). Switching from `negedge` to `posedge` eliminated half-cycle timing paths (`3.125 ns` budget at `160 MHz`).
- **Branch/Jump Resolution Stage:** `branch_comparator` executes in **EX**, and `taken_branch` is registered into `ExMa`. Final misprediction detection (`flush_exma`) and PC redirection happen in **EX/MEM** (**3-cycle misprediction penalty**), trading +1 cycle per misprediction to break the `forwarding → branch_comp → flush → pc_write → PC` combinational path.
- **`JALR` Target Masking & Link Forwarding (`topmodule.sv`):** Per the RV32I spec, bit 0 of the computed `JALR` target is cleared: `jump_target = ExMa_jump ? {ExMa_alu_output[31:1], 1'b0} : ExMa_alu_output`. For `EX/MEM → EX` forwarding, `exma_fwd_data = ExMa_jump ? ExMa_pc_add : ExMa_alu_output` ensures an immediate consumer at a predicted-taken jump target receives `PC + 4` instead of the jump target across all four EX forwarding muxes.

---

## Hazard, Stall & Flush Control

Three hazard sources govern pipeline advancement, with strict priority **`cache_stall` > `flush_exma` > `stall`**:

- **`cache_stall`:** `!icache_hit || (!dcache_hit && (ExMa_memread || ExMa_memrw))` — freezes every pipeline register and PC.
- **`flush_exma`:** Fires when a jump was not predicted taken or its masked `jump_target` mismatches `ExMa_pred_target`, or when a conditional branch's direction or taken target mismatches the prediction.
- **`stall`:** Standard load-use hazard (`IdEx_memread` matching `IfId` `rs1`/`rs2`, `rd != 0`). The earlier conservative `jalr_load_hazard` second stall cycle was removed because `JALR` resolves in **EX** and `forwardA_ma` already forwards `wb` (`MaWb_datar`) after the single standard load-use bubble.

```mermaid
flowchart TD
    CS{"cache_stall?"}
    FL{"flush_exma?"}
    ST{"stall (load-use)?"}

    CS -->|Yes| A1["FREEZE ALL: pc_write=0, IfId_en=0, IdEx_write=0, ExMa_write=0, MaWb_write=0"]
    CS -->|No| FL

    FL -->|Yes| A2["FLUSH 3 STAGES: pc_write=1 (pf_pc), IfId sync flush, IdEx sync clear, ExMa sync clear"]
    FL -->|No| ST

    ST -->|Yes| A3["INSERT BUBBLE: pc_write=0, IfId_write=0 (hold), IdEx sync clear, ExMa/MaWb advance"]
    ST -->|No| A4["NORMAL: pc_write=1 (next_pc), all stages advance"]
```

### Split `IfId` Enable (`IfId_en` vs. `IfId_write`)

In `IfId.sv`, the outer enable is `IfId_en = IdEx_write = !cache_stall` (which gates `flush`), while `IfId_write = !stall` only freezes new instruction capture on load-use hazards. This ensures:
1. A branch flush in `EX/MEM` **overrides** a load-use stall in `ID` (`pc_write = (!stall || flush) && !cache_stall`).
2. `dcache_hit` no longer passes through `stall` logic to reach `IfId/CE`, cutting that path from **10 → 7 logic levels**.

All flush/clear actions are **synchronous** inside `always @(posedge clk or posedge rst)`, keeping async `rst` strictly dedicated to top-level reset (`0` `LUTAR-1` warnings).

---

## Dynamic Branch Prediction (BPB + BTB)

Branch prediction combines two 16-entry direct-mapped tables indexed by `pc[5:2]`:

- **Branch Prediction Buffer (`bpb.sv`):** 16 × 2-bit saturating counters predicting taken when MSB (`bpb_table[pc[5:2]][1]`) is `1`. Reset to `2'b00` (`LOW_0`, strongly not taken). Trained only when `ExMa_branch && icache_hit` (strictly conditional branches — no jump pollution).
- **Branch Target Buffer (`btb.sv`):** 16 entries storing `{valid, is_jump, tag[25:0], target[31:0]}` with 3-bit-grouped LUT6 tag matching against `pc[31:6]`. Trained with `jump_target` and `ExMa_jump` when `(ExMa_branch || ExMa_jump) && icache_hit`.

Because branch and jump opcodes are mutually exclusive with load/store opcodes (`ExMa_memread == 0 && ExMa_memrw == 0` whenever `ExMa_branch || ExMa_jump`), gating both tables on **`icache_hit`** instead of `ExMa_write` is functionally identical while severing the redundant `dcache_hit → IdEx_write → btb/CE` timing path. Fetch predicts taken on `pred_taken = btb_hit && (btb_is_jump || branch_pred)`, so unconditional `JAL`/`JALR` jumps are predicted taken immediately on their next execution without touching the untagged `bpb`.

```mermaid
flowchart LR
    PC["pc_out"]
    BPB["BPB (16 x 2-bit)"]
    BTB["BTB (16 x valid, is_jump, 26b tag, 32b target)"]
    AND["pred_taken = btb_hit && (is_jump || branch_pred)"]
    PC4["pc_out + 4"]
    M_PRED["mux2 pred_pc"]
    M_CORR["mux2 correct_pc (ExMa)"]
    M_FIN["mux2 final_pc (flush)"]
    NPC["f_pc -> PC Reg"]

    PC -->|"pc[5:2]"| BPB
    PC -->|"pc[31:6] tag, pc[5:2] idx"| BTB
    PC --> PC4
    BPB -->|"branch_pred (MSB)"| AND
    BTB -->|"btb_hit, btb_is_jump"| AND
    BTB -->|"btb_out"| M_PRED
    PC4 --> M_PRED
    AND --> M_PRED

    M_PRED --> M_FIN
    M_CORR -->|"pf_pc"| M_FIN
    M_FIN --> NPC

    EXMA["EX/MEM (ExMa_pc_out, jump_target, taken)"] -->|"ExMa_branch && icache_hit"| BPB
    EXMA -->|"(ExMa_branch || ExMa_jump) && icache_hit"| BTB
```

### BPB 2-Bit Saturating Counter FSM

```mermaid
stateDiagram-v2
    [*] --> LOW_0: rst
    state "LOW_0 (00) - Predict Not Taken" as LOW_0
    state "LOW_1 (01) - Predict Not Taken" as LOW_1
    state "HIGH_0 (10) - Predict Taken" as HIGH_0
    state "HIGH_1 (11) - Predict Taken" as HIGH_1

    LOW_0 --> LOW_0: Not Taken
    LOW_0 --> LOW_1: Taken
    LOW_1 --> LOW_0: Not Taken
    LOW_1 --> HIGH_0: Taken
    HIGH_0 --> LOW_1: Not Taken
    HIGH_0 --> HIGH_1: Taken
    HIGH_1 --> HIGH_0: Not Taken
    HIGH_1 --> HIGH_1: Taken
```

- **Unconditional jump prediction:** Uses the tagged BTB's 1-bit `is_jump` flag (`pred_taken = btb_hit && (btb_is_jump || branch_pred)`), keeping `bpb` strictly for conditional branches. *(Indirect `JALR` targets still use the last recorded BTB target until a Return Address Stack is added.)*

---

## Cache Subsystem (I-Cache & Write-Back D-Cache)

Both caches sit in front of **1 KB backing memories** (`instr_mem.sv` and `data_mem.sv`, each `256 × 32-bit` distributed LUTRAM initialized via `$readmemh` with combinational reads).

| Parameter | Instruction Cache (`instr_cache.sv`) | Data Cache (`data_cache.sv`) |
| :--- | :--- | :--- |
| **Capacity / Geometry** | **64 B** — 16 entries × 1 word (4 B), direct-mapped | **64 B** — 16 entries × 1 word (4 B), direct-mapped |
| **Address Split** | Tag `[31:6]` (26 b) \| Index `[5:2]` (4 b) \| Offset `[1:0]` (2 b) | Tag `[31:6]` (26 b) \| Index `[5:2]` (4 b) \| Offset `[1:0]` (2 b) |
| **Tag Comparison** | Mux tag first, then 3-bit-grouped LUT6 compare | **Parallel compare-then-mux** (`line_hit[15:0]` → 16:1 1-bit mux) |
| **Write Policy** | Read-only | **Write-back, write-allocate** (1-bit `dirty` per line) |
| **Miss Penalty** | **1 cycle** (`cache_stall = 1`, fills from `instr_mem`) | **1 cycle** load fill; **2 cycles** for cold store miss (fill then hit+write) |
| **Access Widths** | 32-bit instruction word (`NOP` `32'h00000013` on miss) | `lb`/`lh`/`lw`/`lbu`/`lhu` & `sb`/`sh`/`sw` via `load_sel`/`store_sel` |

### D-Cache Compare-Then-Mux Lookup

Replacing `mux 26-bit tags → compare` with **16 parallel 3-bit-grouped LUT6 comparators** (each checking 3 tag bits + 3 address bits inside one `LUT6`, eliminating `CARRY4×3` chains) followed by a single 16:1 1-bit mux reduced `F7/F8` muxes from **`211 → 159`** and saved ~1.0 ns of logic delay.

```mermaid
flowchart LR
    ADDR["32-bit addr from ExMa_alu_output"]
    TAG["Tag: addr[31:6] (26b)"]
    IDX["Index: addr[5:2] (4b)"]
    OFF["Offset: addr[1:0] (2b)"]

    subgraph CMP["Parallel Tag Compare (g = 0..15)"]
        L0["line_hit[0] = valid[0] && 9x LUT6 eq"]
        LD["..."]
        L15["line_hit[15] = valid[15] && 9x LUT6 eq"]
    end

    MUX1["16:1 1-bit Mux"]
    HIT["hit"]
    DM["dmem_cache[addr[5:2]]"]
    EXT["load_sel sign/zero align (lb/lh/lw/lbu/lhu)"]
    DATAR["dataR -> MaWb"]

    ADDR --> TAG
    ADDR --> IDX
    ADDR --> OFF
    TAG --> L0
    TAG --> LD
    TAG --> L15
    L0 --> MUX1
    LD --> MUX1
    L15 --> MUX1
    IDX --> MUX1
    MUX1 --> HIT
    IDX --> DM
    OFF --> EXT
    DM --> EXT
    HIT --> EXT
    EXT --> DATAR
```

### D-Cache Miss & Dirty Eviction Flow

`rep_addr` and `rep_data` latch the currently indexed line unconditionally on every clock edge (keeping `dcache_hit` off their `CE` pins), while registered `rep_valid` gates the actual write into `data_mem.sv`.

```mermaid
flowchart TD
    REQ{"mem_req = ExMa_memread || ExMa_memrw"}
    CHK{"hit?"}
    WR{"memrw (store)?"}
    DIRTY{"valid[idx] && dirty[idx]?"}

    REQ -->|No| IDLE["No cache stall; rep_valid <= 0"]
    REQ -->|Yes| CHK

    CHK -->|Yes| WR
    WR -->|No| RD["Load hit: align via load_sel -> dataR"]
    WR -->|Yes| ST["Store hit: update byte/half/word via store_sel; dirty[idx] <= 1"]

    CHK -->|No| MISS["cache_stall = 1 (freeze pipeline 1 cycle)"]
    MISS --> FILL["Fill dmem_cache[idx] <= data_mem; valid <= 1; tag <= addr[31:6]; dirty <= 0"]
    FILL --> DIRTY
    DIRTY -->|Yes| WB["Assert rep_valid <= 1 (data_mem commits on edge ending T+1)"]
    DIRTY -->|No| CLEAN["No writeback needed; rep_valid <= 0"]
    WB --> NEXT["Next cycle: hit=1, pipeline resumes"]
    CLEAN --> NEXT
```

### I-Cache Lookup & Fill (`instr_cache.sv`)

```mermaid
flowchart LR
    PC["pc_out"]
    IM["instr_mem (256 x 32b LUTRAM)"]
    IC["instr_cache (16 x 32b + tag + valid)"]
    TC["9x 3-bit LUT6 tag compare"]
    OUT["hit ? line : NOP (32'h00000013)"]

    PC -->|"pc[5:2] idx"| IC
    PC -->|"pc[31:6] tag"| TC
    PC --> IM
    IC -->|"tag, valid"| TC
    TC -->|"icache_hit"| OUT
    IC -->|"imem_cache[idx]"| OUT
    IM -->|"on miss: fill at posedge clk"| IC
```

---

## RV32I ISA Scope

Supports **37 of 40** RV32I base integer instructions (**all user-level compute, memory, and control-flow ops**). System/ordering instructions (`FENCE`, `ECALL`, `EBREAK`) are not implemented.

| Category | Count | Instructions |
| :--- | :---: | :--- |
| Arithmetic | 3 | `add`, `sub`, `addi` |
| Logical | 6 | `and`, `or`, `xor`, `andi`, `ori`, `xori` |
| Shift | 6 | `sll`, `srl`, `sra`, `slli`, `srli`, `srai` |
| Comparison | 4 | `slt`, `sltu`, `slti`, `sltiu` |
| Loads | 5 | `lb`, `lh`, `lw`, `lbu`, `lhu` |
| Stores | 3 | `sb`, `sh`, `sw` |
| Branches | 6 | `beq`, `bne`, `blt`, `bge`, `bltu`, `bgeu` |
| Jumps | 2 | `jal`, `jalr` *(LSB masked to `0`)* |
| Upper Immediate | 2 | `lui`, `auipc` |
| **Omitted** | 3 | `fence`, `ecall`, `ebreak` |

---

## Verification & Performance Evaluation

### Unit Testbenches (**105 / 105 PASS, 0 FAIL**)

| Testbench | Checks | Coverage |
| :--- | :---: | :--- |
| `branch_comparator_tb.v` | **12 / 12** | All 6 branch ops (taken/not-taken + signed vs. unsigned edge cases) |
| `immgen_tb.sv` | **9 / 9** | I/S/B/U/J positive and negative sign extension |
| `control_unit_tb.sv` | **40 / 40** | 26 RV32I instructions + `immsel`, `load_sel`, `store_sel` |
| `regfile_tb.sv` | **6 / 6** | `posedge` writes, WB→ID bypass, `x0 = 0`, dual-port read |
| `bpb_tb.sv` | **11 / 11** | Full 2-bit saturating FSM transitions, hold on `ex_branch = 0`, index isolation |
| `btb_tb.sv` | **8 / 8** | Reset empty, branch/jump `is_jump` bit, tag-mismatch gating, hold, branch↔jump overwrite |
| `imem_tb.sv` | **6 / 6** | Instruction memory initialization & word fetch |
| `dmem_tb.sv` | **5 / 5** | Data memory init reads & synchronous writes |
| `dmem_cache_tb.sv` | **8 / 8** | Cold miss, fill hit, dirty store hit, conflict eviction & writeback (`Hits=4, Misses=3, Evictions=1`) |

### Directed Full-Core Jump & Hazard Testbenches (**29 / 29 PASS, 0 FAIL**)

| Testbench | Checks | Coverage |
| :--- | :---: | :--- |
| `jal_fwd_tb.sv` | **14 / 14** | 3-iteration loop covering `JAL → rs1`/`rs2`/`beq`/`sw` and `JALR` (LSB=1 masked) immediate `rd` forwarding, BTB `is_jump` repeat prediction (`20` hits, `0` mispreds), and `BPB[5..9]` untouched (`2'b00`) |
| `lw_jalr_tb.sv` | **15 / 15** | Cold-miss + dirty-eviction `lw → jalr` (`1` stall), reload `lw → jalr` (`1` stall), `lw → nop → jalr` (`0` stalls), and `lw → addi x5 → jalr` (`forwardA_ex` beats `forwardA_ma`, `0` stalls) |

### Full-Core Two-Phase RV32I Benchmark (`topmodule_tb.sv` & `cache_statistics_tb.sv`)

A self-checking, 37-instruction pure RV32I program in `instruction_mem.mem` that terminates cleanly when `ExMa_pc_out == 32'h00000090` (no halt-loop spin inflating hit rates):

- **Phase 1 (High Locality):** 16 passes over 16 words (`0x00..0x3C`, fits inside the 64 B D-cache) accumulating sum (`x7`), an alternating even/odd `bne` counter (`x10`), increment, and store.
- **Phase 2 (Conflict & Write-Back Stress):** 5 passes over 24 words (`0x00..0x5C`, exceeds the 16-entry D-cache) forcing conflict misses and dirty evictions while computing checksum (`x11`).

| Metric | Value | Notes |
| :--- | ---: | :--- |
| Golden Check: `x7` (`sum`) | **`3840`** (`0x00000F00`) | PASS |
| Golden Check: `x10` (`even_cnt`) | **`128`** (`0x00000080`) | PASS |
| Golden Check: `x11` (`checksum`) | **`3140`** (`0x00000C44`) | PASS |
| Total Cycles / Retired Instructions | `4,547` / `3,367` | Ends at `PC = 0x90` |
| **CPI / IPC** | **`1.350` / `0.740`** | `397` load-use stalls, `132` cache stalls, `223` flushes |
| Cache Stall Breakdown | `44` I$ / `88` D$ | `132` total cycles (`3` I$ stall cycles overlapped with load-use stalls) |
| Branch Prediction Accuracy | **`65.85%`** | `653` branches, `223` mispredictions *(adversarial alternating `bne`)* |
| **I-Cache Hit Rate** | **`98.98%`** | `3,977` hits / `41` misses (`4,018` accesses) |
| **D-Cache Hit Rate** | **`88.30%`** | `664` hits / `88` misses (`752` accesses) |
| D-Cache Load / Store Hit Rate | `76.60%` / **`100.00%`** | `288/376` loads; `376/376` stores hit because each loop loads before storing |
| **Dirty Writebacks** | **`72`** | Triggered by Phase 2 conflict evictions |

> **Prior Compliance Baseline (`133 MHz`):** An earlier loop-dominated compliance run achieved **98.36%** branch prediction accuracy (`1,404` branches, `23` mispredictions) prior to adding the intentional alternating even/odd branch in the two-phase benchmark.

---

## FPGA Implementation & Timing Closure

Implemented in **Vivado 2025.2** targeting **Xilinx Artix-7 `xc7a200tfbg676-2`** with `clock_constraint.xdc` (`create_clock -period 6.250 [get_ports clk]`) and strategy **`Performance_ExplorePostRoutePhysOpt`**.

### Frequency Progression & Timing Closure

Milestones in `Images/`: **`100 MHz`** → **`125 MHz`** → **`133.3 MHz`** (post-compliance baseline) → **`160.0 MHz`** (current `main`).

| Metric | Value |
| :--- | ---: |
| Target Frequency / Clock Period | **160.0 MHz** / `6.250 ns` |
| Worst Negative Slack (WNS) | **`+0.125 ns`** (`0 / 6,915` failing) |
| Worst Hold Slack (WHS) | **`+0.048 ns`** (`0 / 6,915` failing) |
| Worst Pulse Width Slack (WPWS) | **`+1.995 ns`** (`0 / 2,653` failing) |
| Estimated Max Frequency | **~163.3 MHz** *(attempt at `6.000 ns` / `166.7 MHz` hit routing congestion: `-0.418 ns` WNS, `661` failing)* |

### Post-Route Critical Path Breakdown (`6.250 ns` / `160.0 MHz` Run)

| Rank | Slack | Source → Destination | Logic Levels | Data Delay | Logic / Route Split |
| :---: | :---: | :--- | :---: | :---: | :--- |
| **#1** | `+0.125 ns` | `ExMa_reg/ExMa_alu_output_reg[12]/C` → `data_cache/dmem_cache_reg_0_15_0_0/SP/I` | `7` (`LUT4, 3×LUT6, 2×MUXF7, MUXF8`) | `5.742 ns` | **`1.522 ns` (26.5%)** / **`4.220 ns` (73.5%)** |
| **#2** | `+0.155 ns` | `MaWb_reg/MaWb_wbsel_reg[0]/C` → `ExMa_reg/ExMa_alu_output_reg[25]/D` | `7` (`LUT3, LUT5, 5×LUT6`) | `6.009 ns` | **`1.168 ns` (19.4%)** / **`4.841 ns` (80.6%)** |
| **#3** | `+0.161 ns` | `ExMa_reg/ExMa_alu_output_reg[12]/C` → `ExMa_reg/ExMa_alu_output_reg[9]_rep__1/CE` | `7` (`2×LUT4, 3×LUT6, MUXF7, MUXF8`) | `5.788 ns` | **`1.400 ns` (24.2%)** / **`4.388 ns` (75.8%)** |

All three top paths sit within `36 ps` of each other and routing accounts for **73.5%–80.6%** of delay; moving past `165–170 MHz` on Artix-7 `-2` requires splitting **`MEM`** into two stages (tag/lookup vs. data/align) rather than further single-cycle LUT trimming.

### Key Optimizations Applied (`133.3 MHz → 160.0 MHz`)

| Optimization | Concrete Change & Effect |
| :--- | :--- |
| Forwarding moved **EX → ID** | Registered `IdEx_forwardA/B`, removing forwarding hazard comparators ahead of the ALU |
| Serial `mux3 → mux2` folded to **`mux4`** | Combined `asel`/`bsel` with forwarding into `IdEx_alu_asel/bsel`, saving 1 mux stage |
| Split `IfId_en` vs. `IfId_write` | Cut `dcache_hit → IfId/CE` from **`10 → 7` logic levels** |
| 3-bit-grouped LUT6 tag compares | Replaced 26-bit `CARRY4×3` equality chains across `data_cache`, `btb`, and `instr_cache` |
| Parallel compare-then-mux D-cache | `line_hit[15:0]` → 16:1 1-bit mux cut `F7/F8` muxes **`211 → 159`** |
| Unconditional `rep_addr` / `rep_data` latch | Removed `dcache_hit` from eviction registers' `CE` pin (`rep_valid` gates writes) |
| Gate `bpb`/`btb` on `icache_hit` | Severed redundant `dcache_hit → IdEx_write → btb/CE` path (`386 → 21` failing endpoints) |
| `max_fanout = 16` on `ExMa_alu_output` | Halved `addr` fanout into the 16 parallel tag comparators; closed `160 MHz` at **`+0.125 ns`** (`0` failing, no `post_route_phys_opt` needed) |
| Synchronous flush/stall clears | Eliminated **`LUTAR-1` warnings (`2 → 0`)** |
| `posedge` regfile + WB→ID bypass | Eliminated half-cycle `negedge` timing paths |
| `Performance_ExplorePostRoutePhysOpt` | Implementation strategy targeting `6.250 ns` (`160.0 MHz`) |

### Resource Utilization (`160.0 MHz` Run) & Power *(Prior Baseline)*

| Resource | Used | Available | Util% | Power Component *(prior 160 MHz baseline)* | Power (W) |
| :--- | ---: | ---: | ---: | :--- | ---: |
| Slice LUTs | `2,398` | `133,800` | `1.79%` | Clocks | `0.008` |
| — LUT as Logic | `2,098` | `133,800` | `1.57%` | Slice Logic + Signals + I/O | `0.002` |
| — LUT as Distributed RAM | `300` | `46,200` | `0.65%` | **Total Dynamic** | **`0.010`** |
| Slice Registers (FFs) | `2,308` | `267,600` | `0.86%` | **Device Static** | **`0.131`** |
| BRAM / DSP | `0` / `0` | `365` / `740` | `0.00%` | **Total On-Chip** | **`0.140`** |

### Milestone Screenshots (Prior Runs)

- `133.3 MHz` post-compliance baseline: [design.png](./Images/133MHz_impl_post_compliance/design.png) · [timing.png](./Images/133MHz_impl_post_compliance/timing.png) · [power.png](./Images/133MHz_impl_post_compliance/power.png)
- Earlier milestones: [100MHz_impl/](./Images/100MHz_impl/) · [125MHz_impl/](./Images/125MHz_impl/)

---

## Known Limitations

- **Registered writeback latency (module-level interface note):** `rep_valid`, `rep_addr`, and `rep_data` are registered on the miss cycle (`T`), so `data_mem` commits the eviction on the clock edge ending `T+1`. Inside this pipeline this is **safe** because `cache_stall` holds the missing instruction in `EX/MEM` during `T+1`, so a following instruction cannot miss on the evicted address until `T+2` (after `dmem` is updated). If `dmem_cache` were reused in a 0-cycle-refill or un-stalled interface, a 1-entry writeback bypass (`(rep_valid && rep_addr == addr) ? rep_data : dmem[addr>>2]`) would be needed.
- **`IfId` flush value:** Flushes `IfId_instr` to `32'd0` rather than `NOP` (`32'h00000013`), causing `immsel = 3'bXXX` during flushed cycles (architecturally harmless since write/branch/mem controls are `0` and `rd = 0`, though `NOP` is cleaner for X-propagation).
- **Testbench jump-counter detail:** `topmodule_tb.sv` compares `dut.ExMa_alu_output` rather than `dut.jump_target` (unmasked bit 0) when counting `jump_mispred`; unaffected by the two-phase benchmark (`Jumps = 0`).
- **Unconstrained I/O & routing ceiling:** `160.0 MHz` closes cleanly (`+0.125 ns` WNS, `0` failing), while `6.000 ns` (`166.7 MHz`) hits a routing cliff (`-0.418 ns`, `661` failing). `clock_constraint.xdc` omits `set_input_delay`/`set_output_delay`, pin/IOSTANDARD constraints, and a 2-FF reset synchronizer (`33` `TIMING-18` warnings on `rst`/`rout[31:0]`, plus expected `NSTD-1`/`UCIO-1`/`CFGBVS-1` notices in the prior baseline).
- **Small combinational backing memory:** `imem` and `dmem` are `1 KB` distributed LUTRAM (`$readmemh` init) rather than synchronous-read BRAMs.
- **Screenshots:** Visual screenshots in `Images/` reflect the `133.3 MHz` baseline; `160.0 MHz` metrics are taken directly from Vivado post-route timing and utilization reports.

---

## Repository Structure & Quick Start

```text
risc-v/
├── risc-v.srcs/
│   ├── sources_1/new/
│   │   ├── topmodule.sv             # 5-stage core top-level, hazard/forwarding, flush
│   │   ├── IfId.sv / IdEx.sv / ExMa.sv / MaWb.sv
│   │   ├── regfile.sv               # posedge writes + WB->ID bypass + x0=0
│   │   ├── control_unit.sv / alu_decoder.sv / alu.sv / immgen.sv / branch_comparator.sv
│   │   ├── bpb.sv / btb.sv          # 16-entry bimodal BPB + 16-entry BTB
│   │   ├── data_cache.sv / data_mem.sv / dmem_cache.sv
│   │   ├── instr_cache.sv / instr_mem.sv / imem_cache.sv
│   │   ├── mux2.sv / mux3.sv / mux4.sv / adder.sv / pc.sv
│   │   ├── instruction_mem.mem      # Two-phase RV32I benchmark (37 instructions)
│   │   └── data_mem.mem             # Initial data memory contents
│   ├── sim_1/new/                   # 9 unit testbenches + topmodule_tb, cache_statistics_tb, jal_fwd_tb, lw_jalr_tb
│   └── constrs_1/new/
│       └── clock_constraint.xdc     # 6.250 ns (160.0 MHz) clock constraint
├── Images/                          # architecture_v2.svg + 100/125/133 MHz screenshots
├── Resources/RISCV_CARD.pdf         # RV32I reference card
├── risc-v.xpr                       # Vivado 2025.2 project
└── README.md
```

### Quick Start (Vivado 2025.2)

1. Open `risc-v.xpr` in **Vivado 2025.2** (`xc7a200tfbg676-2`).
2. **Simulate:** Set `topmodule_tb`, `cache_statistics_tb`, `jal_fwd_tb`, `lw_jalr_tb`, `btb_tb`, or any unit `*_tb` as simulation top and run Behavioral Simulation.
3. **Synthesize & Implement:** Run Synthesis and Implementation (`Performance_ExplorePostRoutePhysOpt`) against `clock_constraint.xdc` (`6.250 ns` / `160.0 MHz`).

### Planned Next Steps

- `gshare` / global-history branch predictor + Return Address Stack (for indirect `JALR` returns)
- 1-entry writeback bypass buffer in `data_mem` & flush `IfId_instr` to `32'h00000013`
- 6-stage pipeline (split `MEM` into tag/lookup vs. data/align) targeting `200+ MHz`
- Synchronous-read BRAMs, RV32M (DSP48), CSRs/traps, and board-level UART + I/O constraints

---

**Repository:** <https://github.com/spak1235/risc-v>
