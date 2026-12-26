`timescale 1ns / 1ps

module lw_jalr_tb;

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
    integer passed;
    integer failed;
    integer i;
    integer stalls_1C;
    integer stalls_38;
    integer stalls_4C;
    integer stalls_5C;

    task check_eq;
        input [31:0] got;
        input [31:0] exp;
        input [511:0] label;
        begin
            if (got === exp) begin
                passed = passed + 1;
                $display("PASS: %0s (got=%h)", label, got);
            end else begin
                failed = failed + 1;
                $display("FAIL: %0s (got=%h exp=%h)", label, got, exp);
            end
        end
    endtask

    initial begin
        clk       = 1'b0;
        rst       = 1'b1;
        done      = 1'b0;
        passed    = 0;
        failed    = 0;
        stalls_1C = 0;
        stalls_38 = 0;
        stalls_4C = 0;
        stalls_5C = 0;

        #5;
        for (i = 0; i < 256; i = i + 1)
            dut.instruction_memory.instruction_mem.imem[i] = 32'h00000013;

        // Preload cold uncached data memory word at 0x44 -> jump target 0x30
        dut.data_memory.data_mem.dmem[32'h44 >> 2] = 32'h00000030;

        // Setup
        dut.instruction_memory.instruction_mem.imem[ 0] = 32'h04000093; // 0x00 addi x1, x0, 0x40
        dut.instruction_memory.instruction_mem.imem[ 1] = 32'h00102223; // 0x04 sw   x1, 4(x0)
        dut.instruction_memory.instruction_mem.imem[ 2] = 32'h05000093; // 0x08 addi x1, x0, 0x50
        dut.instruction_memory.instruction_mem.imem[ 3] = 32'h00102423; // 0x0C sw   x1, 8(x0)
        dut.instruction_memory.instruction_mem.imem[ 4] = 32'h06000093; // 0x10 addi x1, x0, 0x60
        dut.instruction_memory.instruction_mem.imem[ 5] = 32'h00102623; // 0x14 sw   x1, 12(x0)

        // Case 1: cold miss + dirty eviction lw -> jalr (back-to-back)
        dut.instruction_memory.instruction_mem.imem[ 6] = 32'h04402283; // 0x18 lw   x5, 0x44(x0)
        dut.instruction_memory.instruction_mem.imem[ 7] = 32'h00028567; // 0x1C jalr x10, 0(x5)
        dut.instruction_memory.instruction_mem.imem[ 8] = 32'h06300A13; // 0x20 addi x20, x0, 99 (skipped)

        // Case 2: back-to-back lw -> jalr (reloads evicted 0x04)
        dut.instruction_memory.instruction_mem.imem[12] = 32'h00100A93; // 0x30 addi x21, x0, 1
        dut.instruction_memory.instruction_mem.imem[13] = 32'h00402283; // 0x34 lw   x5, 4(x0)
        dut.instruction_memory.instruction_mem.imem[14] = 32'h000285E7; // 0x38 jalr x11, 0(x5)

        // Case 3: lw -> nop -> jalr (0 stalls expected)
        dut.instruction_memory.instruction_mem.imem[16] = 32'h00200B13; // 0x40 addi x22, x0, 2
        dut.instruction_memory.instruction_mem.imem[17] = 32'h00802283; // 0x44 lw   x5, 8(x0)
        dut.instruction_memory.instruction_mem.imem[18] = 32'h00000013; // 0x48 nop
        dut.instruction_memory.instruction_mem.imem[19] = 32'h00028667; // 0x4C jalr x12, 0(x5)

        // Case 4: lw -> addi x5 -> jalr (forwardA_ex beats forwardA_ma)
        dut.instruction_memory.instruction_mem.imem[20] = 32'h00300B93; // 0x50 addi x23, x0, 3
        dut.instruction_memory.instruction_mem.imem[21] = 32'h00C02283; // 0x54 lw   x5, 12(x0)
        dut.instruction_memory.instruction_mem.imem[22] = 32'h07000293; // 0x58 addi x5, x0, 0x70
        dut.instruction_memory.instruction_mem.imem[23] = 32'h000286E7; // 0x5C jalr x13, 0(x5)
        dut.instruction_memory.instruction_mem.imem[24] = 32'h05800C13; // 0x60 addi x24, x0, 88 (fail)

        dut.instruction_memory.instruction_mem.imem[28] = 32'h00400C93; // 0x70 addi x25, x0, 4
        dut.instruction_memory.instruction_mem.imem[29] = 32'h00000013; // 0x74 nop
        dut.instruction_memory.instruction_mem.imem[30] = 32'h00000013; // 0x78 nop (DONE)
        dut.instruction_memory.instruction_mem.imem[31] = 32'h0000006F; // 0x7C jal  x0, 0x7C

        #15;
        rst = 1'b0;

        fork
            begin wait (done); end
            begin #5000; $display("WARNING: lw_jalr_tb timed out!"); end
        join_any
        disable fork;

        @(posedge clk);
        #1;

        check_eq({31'd0, done},          32'd1,        "Reached DONE (PC=0x78)");
        check_eq(dut.registers.regs[21], 32'd1,        "Case 1 miss lw->jalr landed at 0x30 (x21)");
        check_eq(dut.registers.regs[10], 32'h00000020, "Case 1 link addr (x10)");
        check_eq(dut.registers.regs[22], 32'd2,        "Case 2 lw->jalr landed at 0x40 (x22)");
        check_eq(dut.registers.regs[11], 32'h0000003C, "Case 2 link addr (x11)");
        check_eq(dut.registers.regs[23], 32'd3,        "Case 3 lw->nop->jalr landed at 0x50 (x23)");
        check_eq(dut.registers.regs[12], 32'h00000050, "Case 3 link addr (x12)");
        check_eq(dut.registers.regs[25], 32'd4,        "Case 4 lw->addi->jalr took 0x70 (x25)");
        check_eq(dut.registers.regs[13], 32'h00000060, "Case 4 link addr (x13)");

        check_eq(stalls_1C, 32'd1, "Case 1 lw->jalr load-use stalls == 1 (not 2)");
        check_eq(stalls_38, 32'd1, "Case 2 lw->jalr load-use stalls == 1 (not 2)");
        check_eq(stalls_4C, 32'd0, "Case 3 lw->nop->jalr load-use stalls == 0 (not 1)");
        check_eq(stalls_5C, 32'd0, "Case 4 lw->addi->jalr load-use stalls == 0");

        if (dut.registers.regs[20] !== 32'd99) begin
            passed = passed + 1;
            $display("PASS: Case 1 skipped fallthrough (x20=%h)", dut.registers.regs[20]);
        end else begin
            failed = failed + 1;
            $display("FAIL: Case 1 executed fallthrough (x20=99)");
        end

        if (dut.registers.regs[24] !== 32'd88) begin
            passed = passed + 1;
            $display("PASS: Case 4 did not jump to stale lw target 0x60 (x24=%h)", dut.registers.regs[24]);
        end else begin
            failed = failed + 1;
            $display("FAIL: Case 4 jumped to stale lw target 0x60 (x24=88)");
        end

        $display("====================================================");
        $display("LW->JALR TEST SUMMARY: PASSED=%0d FAILED=%0d TOTAL=%0d",
                 passed, failed, passed + failed);
        $display("====================================================");
        $finish;
    end

    always @(posedge clk) begin
        if (!rst && !done) begin
            if (dut.ExMa_write && (dut.ExMa_pc_out == 32'h00000078))
                done = 1'b1;

            if (!dut.cache_stall && dut.stall) begin
                if (dut.IfId_pc_out == 32'h0000001C) stalls_1C = stalls_1C + 1;
                if (dut.IfId_pc_out == 32'h00000038) stalls_38 = stalls_38 + 1;
                if (dut.IfId_pc_out == 32'h0000004C) stalls_4C = stalls_4C + 1;
                if (dut.IfId_pc_out == 32'h0000005C) stalls_5C = stalls_5C + 1;
            end
        end
    end

endmodule
