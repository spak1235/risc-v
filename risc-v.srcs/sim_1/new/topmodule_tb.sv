`timescale 1ns/1ps

module topmodule_tb;

reg clk;
reg rst;

wire [31:0] rout;

topmodule dut(
    .clk(clk),
    .rst(rst),
    .rout(rout)
);

always #5 clk = ~clk;

reg done;
reg ic_miss_pending;
reg dc_miss_pending;
integer passed;
integer failed;
integer cycles;
integer retired;
integer stall_cycles;
integer icache_miss_cycles;
integer dcache_miss_cycles;
integer cache_stall_cycles;
integer flushes;
integer branches;
integer jumps;
integer branch_dir_mispred;
integer branch_tgt_mispred;
integer branch_mispred;
integer jump_mispred;
integer ic_access;
integer ic_hit;
integer ic_miss;
integer dc_access;
integer dc_hit;
integer dc_miss;
integer load_hit;
integer load_miss;
integer store_hit;
integer store_miss;
integer dc_writebacks;

real cpi;
real ipc;
real br_dir_acc;
real br_acc;
real ctrl_acc;
real ic_hit_rate;
real dc_hit_rate;
real ld_hit_rate;
real st_hit_rate;

initial begin

    clk = 0;
    rst = 1;
    done = 0;
    ic_miss_pending = 0;
    dc_miss_pending = 0;
    passed = 0;
    failed = 0;

    cycles = 0;
    retired = 0;
    stall_cycles = 0;
    icache_miss_cycles = 0;
    dcache_miss_cycles = 0;
    cache_stall_cycles = 0;
    flushes = 0;
    branches = 0;
    jumps = 0;
    branch_dir_mispred = 0;
    branch_tgt_mispred = 0;
    branch_mispred = 0;
    jump_mispred = 0;
    ic_access = 0;
    ic_hit = 0;
    ic_miss = 0;
    dc_access = 0;
    dc_hit = 0;
    dc_miss = 0;
    load_hit = 0;
    load_miss = 0;
    store_hit = 0;
    store_miss = 0;
    dc_writebacks = 0;

    #20;
    rst = 0;

    // run until benchmark reaches DONE (PC=0x90) or timeout
    fork
        begin
            wait(done);
        end
        begin
            #150000;
            $display("WARNING: Benchmark timed out!");
        end
    join_any
    disable fork;

    if(dut.registers.regs[7] === 32'h00000F00) passed = passed + 1; else failed = failed + 1;
    if(dut.registers.regs[10] === 32'h00000080) passed = passed + 1; else failed = failed + 1;
    if(dut.registers.regs[11] === 32'h00000C44) passed = passed + 1; else failed = failed + 1;

    cpi = (retired != 0) ? (1.0 * cycles) / retired : 0.0;
    ipc = (cycles != 0) ? (1.0 * retired) / cycles : 0.0;
    br_dir_acc = (branches != 0) ? (100.0 * (branches - branch_dir_mispred)) / branches : 0.0;
    br_acc = (branches != 0) ? (100.0 * (branches - branch_mispred)) / branches : 0.0;
    ctrl_acc = ((branches + jumps) != 0) ? (100.0 * (branches + jumps - branch_mispred - jump_mispred)) / (branches + jumps) : 0.0;
    ic_hit_rate = (ic_access != 0) ? (100.0 * ic_hit) / ic_access : 0.0;
    dc_hit_rate = (dc_access != 0) ? (100.0 * dc_hit) / dc_access : 0.0;
    ld_hit_rate = ((load_hit + load_miss) != 0) ? (100.0 * load_hit) / (load_hit + load_miss) : 0.0;
    st_hit_rate = ((store_hit + store_miss) != 0) ? (100.0 * store_hit) / (store_hit + store_miss) : 0.0;

    $display("\n====================================================");
    $display("REGISTER DUMP");
    $display("====================================================");

    for(integer i=0;i<32;i=i+1)
        $display("x%0d = %h", i, dut.registers.regs[i]);

    $display("\n====================================================");
    $display("PIPELINE STATS");
    $display("====================================================");

    $display("Cycles                = %0d", cycles);
    $display("Retired Instructions  = %0d", retired);
    $display("CPI                   = %.3f", cpi);
    $display("IPC                   = %.3f", ipc);
    $display("Load-Use Stall Cycles = %0d", stall_cycles);
    $display("I-Cache Stall Cycles  = %0d", icache_miss_cycles);
    $display("D-Cache Stall Cycles  = %0d", dcache_miss_cycles);
    $display("Total Cache Stalls    = %0d", cache_stall_cycles);
    $display("Flushes               = %0d", flushes);

    $display("\n====================================================");
    $display("BRANCH & JUMP PREDICTION STATS");
    $display("====================================================");

    $display("Branches              = %0d", branches);
    $display("Branch Dir Mispreds   = %0d", branch_dir_mispred);
    $display("Branch Tgt Mispreds   = %0d", branch_tgt_mispred);
    $display("Branch Total Mispreds = %0d", branch_mispred);
    $display("Branch Dir Accuracy   = %.2f%%", br_dir_acc);
    $display("Branch Total Accuracy = %.2f%%", br_acc);
    $display("Jumps                 = %0d", jumps);
    $display("Jump Mispreds         = %0d", jump_mispred);
    $display("Combined Ctrl Acc     = %.2f%%", ctrl_acc);

    $display("\n====================================================");
    $display("CACHE STATS");
    $display("====================================================");

    $display("I-Cache Accesses      = %0d (Hits=%0d, Misses=%0d, Hit Rate=%.2f%%)", ic_access, ic_hit, ic_miss, ic_hit_rate);
    $display("D-Cache Accesses      = %0d (Hits=%0d, Misses=%0d, Hit Rate=%.2f%%)", dc_access, dc_hit, dc_miss, dc_hit_rate);
    $display("D-Cache Loads         = %0d (Hits=%0d, Misses=%0d, Hit Rate=%.2f%%)", load_hit + load_miss, load_hit, load_miss, ld_hit_rate);
    $display("D-Cache Stores        = %0d (Hits=%0d, Misses=%0d, Hit Rate=%.2f%%)", store_hit + store_miss, store_hit, store_miss, st_hit_rate);
    $display("D-Cache Writebacks    = %0d", dc_writebacks);

    $display("\n====================================================");
    $display("BPB CONTENTS");
    $display("====================================================");

    for(integer i=0;i<16;i=i+1)
        $display(
            "BPB[%0d] = %b",
            i,
            dut.branch_predictor.bpb_table[i]
        );

    $display("\n====================================================");
    $display("CACHE CONTENTS");
    $display("====================================================");

    for(integer i=0;i<8;i=i+1)
        $display(
        "LINE=%0d VALID=%b DIRTY=%b TAG=%h DATA=%h",
        i,
        dut.data_memory.data_cache.valid[i],
        dut.data_memory.data_cache.dirty[i],
        dut.data_memory.data_cache.cache_tag[i],
        dut.data_memory.data_cache.dmem_cache[i]
        );

    $display("\n====================================================");
    $display("BENCHMARK SELF-CHECK");
    $display("====================================================");
    $display("x7  (sum)       = %0d (exp 3840)", dut.registers.regs[7]);
    $display("x10 (even_cnt)  = %0d (exp 128)",  dut.registers.regs[10]);
    $display("x11 (checksum)  = %0d (exp 3140)", dut.registers.regs[11]);
    $display("RESULT: PASSED=%0d FAILED=%0d TOTAL=%0d", passed, failed, passed+failed);

    $display("\n====================================================");
    $display("END OF TEST");
    $display("====================================================");

    $finish;
end

always @(posedge clk) begin

    if(!rst && !done) begin

        if(dut.ExMa_write && (dut.ExMa_pc_out == 32'h00000090)) begin
            done = 1;
        end
        else begin

        cycles = cycles + 1;

        if(dut.data_memory.data_cache.rep_valid)
            dc_writebacks = dc_writebacks + 1;

        if(dut.cache_stall) begin
            cache_stall_cycles = cache_stall_cycles + 1;
            if(!dut.icache_hit)
                icache_miss_cycles = icache_miss_cycles + 1;
            if((!dut.dcache_hit) && (dut.ExMa_memread || dut.ExMa_memrw))
                dcache_miss_cycles = dcache_miss_cycles + 1;
        end
        else if(dut.stall) begin
            stall_cycles = stall_cycles + 1;
        end

        if(!(dut.stall || ((!dut.dcache_hit) && (dut.ExMa_memread || dut.ExMa_memrw)))) begin
            if(!dut.icache_hit) begin
                if(!ic_miss_pending) begin
                    ic_access = ic_access + 1;
                    ic_miss = ic_miss + 1;
                    ic_miss_pending = 1;
                end
            end
            else if(ic_miss_pending) begin
                ic_miss_pending = 0;
            end
            else begin
                ic_access = ic_access + 1;
                ic_hit = ic_hit + 1;
            end
        end

        if(dut.ExMa_memread || dut.ExMa_memrw) begin
            if(!dut.dcache_hit) begin
                if(!dc_miss_pending) begin
                    dc_access = dc_access + 1;
                    dc_miss = dc_miss + 1;
                    if(dut.ExMa_memread)
                        load_miss = load_miss + 1;
                    if(dut.ExMa_memrw)
                        store_miss = store_miss + 1;
                    dc_miss_pending = 1;
                end
            end
            else if(dut.ExMa_write) begin
                if(dc_miss_pending) begin
                    dc_miss_pending = 0;
                end
                else begin
                    dc_access = dc_access + 1;
                    dc_hit = dc_hit + 1;
                    if(dut.ExMa_memread)
                        load_hit = load_hit + 1;
                    if(dut.ExMa_memrw)
                        store_hit = store_hit + 1;
                end
            end
        end

        if(dut.ExMa_write) begin
            if((dut.ExMa_regwen && (dut.ExMa_addrd != 5'd0)) || dut.ExMa_memrw || dut.ExMa_branch || dut.ExMa_jump)
                retired = retired + 1;

            if(dut.flush)
                flushes = flushes + 1;

            if(dut.ExMa_branch) begin
                branches = branches + 1;

                if(dut.ExMa_pred_taken != dut.ExMa_taken_branch) begin
                    branch_dir_mispred = branch_dir_mispred + 1;
                    branch_mispred = branch_mispred + 1;
                end
                else if(dut.ExMa_taken_branch && (dut.ExMa_pred_target != dut.ExMa_alu_output)) begin
                    branch_tgt_mispred = branch_tgt_mispred + 1;
                    branch_mispred = branch_mispred + 1;
                end
            end

            if(dut.ExMa_jump) begin
                jumps = jumps + 1;

                if(!dut.ExMa_pred_taken || (dut.ExMa_alu_output != dut.ExMa_pred_target))
                    jump_mispred = jump_mispred + 1;
            end

            // Print only mispredictions to keep log readable
            if(dut.flush) begin

                $display(
                "[%0t] MISPRED PC=%h branch=%b jump=%b taken=%b pred=%b",
                $time,
                dut.ExMa_pc_out,
                dut.ExMa_branch,
                dut.ExMa_jump,
                dut.ExMa_taken_branch,
                dut.ExMa_pred_taken
                );

            end
        end
        end
    end
end

endmodule