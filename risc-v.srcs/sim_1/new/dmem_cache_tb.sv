`timescale 1ns / 1ps

module dmem_cache_tb;

    reg clk;
    reg rst;

    reg [31:0] addr;
    reg [31:0] dataw;
    reg memrw;

    wire [31:0] datar;
    wire hit;

    dmem_cache dut(
        .clk(clk),
        .rst(rst),
        .addr(addr),
        .dataw(dataw),
        .memread(~memrw),
        .memrw(memrw),
        .load_sel(3'b010),
        .store_sel(2'b10),
        .datar(datar),
        .hit(hit)
    );

    //-----------------------------------
    // Clock
    //-----------------------------------

    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    //-----------------------------------
    // Monitor
    //-----------------------------------

    initial begin

        $display("TIME\tADDR\tHIT\tDATAR");

        forever begin
            @(posedge clk);

            $display("%0t\t%h\t%b\t%h",
                     $time,
                     addr,
                     hit,
                     datar);
        end

    end

    integer passed;
    integer failed;
    integer hits;
    integer misses;
    integer evictions;

    task check_cache;
        input exp_hit;
        input [31:0] exp_data;
        input check_data;
        input [255:0] label;
        begin
            #1;
            if((hit === exp_hit) && (!check_data || (datar === exp_data))) begin
                passed = passed + 1;
                $display("PASS: %0s (hit=%b datar=%h)", label, hit, datar);
            end
            else begin
                failed = failed + 1;
                $display("FAIL: %0s (hit=%b exp_hit=%b datar=%h exp=%h)", label, hit, exp_hit, datar, exp_data);
            end
        end
    endtask

    //-----------------------------------
    // Test
    //-----------------------------------

    initial begin

        passed = 0;
        failed = 0;
        hits = 0;
        misses = 0;
        evictions = 0;

        rst   = 1;
        addr  = 0;
        dataw = 0;
        memrw = 0;

        #20;
        rst = 0;

        //-----------------------------------
        // Read address 0 (cold miss -> fill -> hit)
        //-----------------------------------

        addr = 32'h00000000;
        check_cache(1'b0, 32'h00000000, 1'b0, "Cold miss 0x00");
        misses = misses + 1;

        @(posedge clk);
        check_cache(1'b1, 32'h00000000, 1'b1, "Fill hit 0x00");
        hits = hits + 1;

        //-----------------------------------
        // Store to same address (write hit -> dirty)
        //-----------------------------------

        memrw = 1;
        dataw = 32'hDEADBEEF;
        @(posedge clk);
        #1;
        memrw = 0;
        check_cache(1'b1, 32'hDEADBEEF, 1'b1, "Store hit & readback 0x00");
        hits = hits + 1;

        //-----------------------------------
        // Force conflict miss on 0x40 (dirty eviction)
        //-----------------------------------

        addr = 32'h00000040;
        check_cache(1'b0, 32'h00000010, 1'b0, "Conflict miss 0x40");
        misses = misses + 1;

        @(posedge clk);
        #1;
        if(dut.data_cache.rep_valid === 1'b1 && dut.data_cache.rep_addr === 32'h00000000 && dut.data_cache.rep_data === 32'hDEADBEEF) begin
            passed = passed + 1;
            evictions = evictions + 1;
            $display("PASS: Dirty eviction triggered (addr=%h data=%h)", dut.data_cache.rep_addr, dut.data_cache.rep_data);
        end
        else begin
            failed = failed + 1;
            $display("FAIL: Dirty eviction (rv=%b addr=%h data=%h)", dut.data_cache.rep_valid, dut.data_cache.rep_addr, dut.data_cache.rep_data);
        end
        check_cache(1'b1, 32'h00000010, 1'b1, "Fill hit 0x40");
        hits = hits + 1;

        // Wait one cycle for writeback to commit to data_mem
        @(posedge clk);
        #1;

        //-----------------------------------
        // Return to 0x00 (verifies writeback landed)
        //-----------------------------------

        addr = 32'h00000000;
        check_cache(1'b0, 32'hDEADBEEF, 1'b0, "Re-read miss 0x00");
        misses = misses + 1;

        @(posedge clk);
        check_cache(1'b1, 32'hDEADBEEF, 1'b1, "Writeback verified 0x00");
        hits = hits + 1;

        $display("\n===== INTERNAL STATE =====");

        $display("Valid[0] = %b", dut.data_cache.valid[0]);
        $display("Dirty[0] = %b", dut.data_cache.dirty[0]);
        $display("Tag[0]   = %h", dut.data_cache.cache_tag[0]);
        $display("Cache[0] = %h", dut.data_cache.dmem_cache[0]);
        $display("Rep Addr = %h", dut.data_cache.rep_addr);
        $display("Rep Data = %h", dut.data_cache.rep_data);
        $display("mem_data = %h", dut.mem_data);

        $display("\n====================================================");
        $display("DMEM CACHE TEST SUMMARY: PASSED=%0d FAILED=%0d TOTAL=%0d", passed, failed, passed+failed);
        $display("Hits=%0d Misses=%0d Evictions=%0d", hits, misses, evictions);
        $display("====================================================");

        $finish;

    end

endmodule