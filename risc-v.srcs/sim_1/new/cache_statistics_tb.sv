`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 06/27/2026 04:59:50 PM
// Design Name: 
// Module Name: cache_statistics_tb
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


`timescale 1ns/1ps

module cache_statistics_tb;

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
integer cycles;
integer retired;
integer ic_stall_cycles;
integer dc_stall_cycles;

// Instruction cache
integer ic_access;
integer ic_hit;
integer ic_miss;

// Data cache
integer dc_access;
integer dc_hit;
integer dc_miss;
integer dc_writebacks;

integer load_count;
integer load_hit;
integer load_miss;
integer store_count;
integer store_hit;
integer store_miss;

real cpi;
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

    cycles = 0;
    retired = 0;
    ic_stall_cycles = 0;
    dc_stall_cycles = 0;

    ic_access = 0;
    ic_hit = 0;
    ic_miss = 0;

    dc_access = 0;
    dc_hit = 0;
    dc_miss = 0;
    dc_writebacks = 0;

    load_count = 0;
    load_hit = 0;
    load_miss = 0;
    store_count = 0;
    store_hit = 0;
    store_miss = 0;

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

    cpi = (retired != 0) ? (1.0*cycles)/retired : 0.0;
    ic_hit_rate = (ic_access != 0) ? (100.0*ic_hit)/ic_access : 0.0;
    dc_hit_rate = (dc_access != 0) ? (100.0*dc_hit)/dc_access : 0.0;
    ld_hit_rate = (load_count != 0) ? (100.0*load_hit)/load_count : 0.0;
    st_hit_rate = (store_count != 0) ? (100.0*store_hit)/store_count : 0.0;

    $display("\n=================================================");
    $display("CACHE STATISTICS");
    $display("=================================================\n");

    $display("Total Cycles              : %0d", cycles);
    $display("Retired Instructions      : %0d", retired);
    $display("CPI                       : %.3f", cpi);

    $display("\nInstruction Cache");
    $display("-----------------------------");
    $display("Accesses                  : %0d", ic_access);
    $display("Hits                      : %0d", ic_hit);
    $display("Misses                    : %0d", ic_miss);
    $display("Miss Stall Cycles         : %0d", ic_stall_cycles);
    $display("Hit Rate                  : %.2f %%", ic_hit_rate);

    $display("\nData Cache");
    $display("-----------------------------");
    $display("Accesses                  : %0d", dc_access);
    $display("Hits                      : %0d", dc_hit);
    $display("Misses                    : %0d", dc_miss);
    $display("Hit Rate                  : %.2f %%", dc_hit_rate);
    $display("Loads                     : %0d (Hits=%0d, Misses=%0d, Rate=%.2f %%)", load_count, load_hit, load_miss, ld_hit_rate);
    $display("Stores                    : %0d (Hits=%0d, Misses=%0d, Rate=%.2f %%)", store_count, store_hit, store_miss, st_hit_rate);
    $display("Dirty Writebacks          : %0d", dc_writebacks);
    $display("Miss Stall Cycles         : %0d", dc_stall_cycles);

    $display("\n=================================================");

    $finish;

end

always @(posedge clk) begin

    if(!rst && !done) begin

        if(dut.ExMa_write && (dut.ExMa_pc_out == 32'h00000090)) begin
            done = 1;
        end
        else begin

        cycles = cycles + 1;

        if(dut.ExMa_write && ((dut.ExMa_regwen && (dut.ExMa_addrd != 5'd0)) || dut.ExMa_memrw || dut.ExMa_branch || dut.ExMa_jump))
            retired = retired + 1;

        if(dut.data_memory.data_cache.rep_valid)
            dc_writebacks = dc_writebacks + 1;

        if(!dut.icache_hit)
            ic_stall_cycles = ic_stall_cycles + 1;

        if((!dut.dcache_hit) && (dut.ExMa_memread || dut.ExMa_memrw))
            dc_stall_cycles = dc_stall_cycles + 1;

        //-----------------------------
        // Instruction Cache
        //-----------------------------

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

        //-----------------------------
        // Data Cache
        //-----------------------------

        if(dut.ExMa_memread || dut.ExMa_memrw) begin
            if(!dut.dcache_hit) begin
                if(!dc_miss_pending) begin
                    dc_access = dc_access + 1;
                    dc_miss = dc_miss + 1;
                    if(dut.ExMa_memread) begin
                        load_count = load_count + 1;
                        load_miss = load_miss + 1;
                    end
                    if(dut.ExMa_memrw) begin
                        store_count = store_count + 1;
                        store_miss = store_miss + 1;
                    end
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
                    if(dut.ExMa_memread) begin
                        load_count = load_count + 1;
                        load_hit = load_hit + 1;
                    end
                    if(dut.ExMa_memrw) begin
                        store_count = store_count + 1;
                        store_hit = store_hit + 1;
                    end
                end
            end
        end

        end

    end

end

endmodule
