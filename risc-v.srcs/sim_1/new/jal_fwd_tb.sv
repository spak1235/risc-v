`timescale 1ns / 1ps

module jal_fwd_tb;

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
    reg [15:0] seen_jump;
    integer passed;
    integer failed;
    integer i;
    integer cycles;
    integer total_jumps;
    integer repeat_jump_pred_hits;
    integer repeat_jump_mispreds;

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
        clk                   = 1'b0;
        rst                   = 1'b1;
        done                  = 1'b0;
        seen_jump             = 16'd0;
        passed                = 0;
        failed                = 0;
        cycles                = 0;
        total_jumps           = 0;
        repeat_jump_pred_hits = 0;
        repeat_jump_mispreds  = 0;

        // Wait for instr_mem's initial $readmemh, then load self-contained JAL/JALR test
        #5;
        for (i = 0; i < 256; i = i + 1)
            dut.instruction_memory.instruction_mem.imem[i] = 32'h00000013; // NOP

        // Init
        dut.instruction_memory.instruction_mem.imem[ 0] = 32'h00300113; // 0x00          addi x2, x0, 3
        dut.instruction_memory.instruction_mem.imem[ 1] = 32'h02000713; // 0x04          addi x14, x0, 0x20
        dut.instruction_memory.instruction_mem.imem[ 2] = 32'h0F900593; // 0x08          addi x11, x0, 0xF9 (0xF8 | 1)
        dut.instruction_memory.instruction_mem.imem[ 3] = 32'h00000293; // 0x0C          addi x5, x0, 0
        dut.instruction_memory.instruction_mem.imem[ 4] = 32'h00000793; // 0x10          addi x15, x0, 0

        // Loop (3 iterations; every control instruction has a unique BTB pc[5:2] index)
        dut.instruction_memory.instruction_mem.imem[ 5] = 32'h068000EF; // 0x14 [BTB  5] jal  x1, 0x7C
        dut.instruction_memory.instruction_mem.imem[ 6] = 32'h0A8000EF; // 0x18 [BTB  6] jal  x1, 0xC0
        dut.instruction_memory.instruction_mem.imem[ 7] = 32'h0AC000EF; // 0x1C [BTB  7] jal  x1, 0xC8
        dut.instruction_memory.instruction_mem.imem[ 8] = 32'h094000EF; // 0x20 [BTB  8] jal  x1, 0xB4
        dut.instruction_memory.instruction_mem.imem[ 9] = 32'h00058567; // 0x24 [BTB  9] jalr x10, 0(x11)
        dut.instruction_memory.instruction_mem.imem[10] = 32'h00178793; // 0x28          addi x15, x15, 1
        dut.instruction_memory.instruction_mem.imem[11] = 32'hFFF10113; // 0x2C          addi x2, x2, -1
        dut.instruction_memory.instruction_mem.imem[12] = 32'hFE0112E3; // 0x30 [BTB 12] bne  x2, x0, 0x14
        dut.instruction_memory.instruction_mem.imem[13] = 32'h00002303; // 0x34          lw   x6, 0(x0)
        dut.instruction_memory.instruction_mem.imem[14] = 32'h00000013; // 0x38          nop
        dut.instruction_memory.instruction_mem.imem[15] = 32'h00000013; // 0x3C          nop (DONE marker)
        dut.instruction_memory.instruction_mem.imem[16] = 32'h0000006F; // 0x40          jal  x0, 0x40 (park)

        // Handler 1: JAL -> immediate rs1 read (a_select)
        dut.instruction_memory.instruction_mem.imem[31] = 32'h00008193; // 0x7C          addi x3, x1, 0
        dut.instruction_memory.instruction_mem.imem[32] = 32'h00008067; // 0x80 [BTB  0] jalr x0, 0(x1)

        // Handler 4: JAL -> immediate sw data read (b_forwad)
        dut.instruction_memory.instruction_mem.imem[45] = 32'h00102023; // 0xB4          sw   x1, 0(x0)
        dut.instruction_memory.instruction_mem.imem[46] = 32'h00008067; // 0xB8 [BTB 14] jalr x0, 0(x1)

        // Handler 2: JAL -> immediate rs2 read (b_select)
        dut.instruction_memory.instruction_mem.imem[48] = 32'h00100233; // 0xC0          add  x4, x0, x1
        dut.instruction_memory.instruction_mem.imem[49] = 32'h00008067; // 0xC4 [BTB  1] jalr x0, 0(x1)

        // Handler 3: JAL -> immediate beq compare (a_forwad)
        dut.instruction_memory.instruction_mem.imem[50] = 32'h00E08463; // 0xC8 [BTB  2] beq  x1, x14, 0xD0
        dut.instruction_memory.instruction_mem.imem[51] = 32'h00008067; // 0xCC [BTB  3] jalr x0, 0(x1) (fail)
        dut.instruction_memory.instruction_mem.imem[52] = 32'h00128293; // 0xD0          addi x5, x5, 1
        dut.instruction_memory.instruction_mem.imem[58] = 32'h00008067; // 0xE8 [BTB 10] jalr x0, 0(x1) (pass)

        // Handler 5: JALR (LSB=1 masked to 0xF8) -> immediate rs1 read (a_select)
        dut.instruction_memory.instruction_mem.imem[62] = 32'h00050613; // 0xF8          addi x12, x10, 0
        dut.instruction_memory.instruction_mem.imem[63] = 32'h00050067; // 0xFC [BTB 15] jalr x0, 0(x10)

        #15;
        rst = 1'b0;

        fork
            begin
                wait (done);
            end
            begin
                #20000;
                $display("WARNING: JAL/JALR forwarding test timed out!");
            end
        join_any
        disable fork;

        // Wait one cycle for final writes to settle in regfile
        @(posedge clk);
        #1;

        check_eq({31'd0, done},                32'd1,        "Reached DONE marker (PC=0x3C)");
        check_eq(dut.registers.regs[15],       32'd3,        "Loop iterations completed (x15)");
        check_eq(dut.registers.regs[3],        32'h00000018, "JAL->rs1 fwd via a_select (x3)");
        check_eq(dut.registers.regs[4],        32'h0000001C, "JAL->rs2 fwd via b_select (x4)");
        check_eq(dut.registers.regs[5],        32'd3,        "JAL->beq fwd via a_forwad (x5)");
        check_eq(dut.registers.regs[6],        32'h00000024, "JAL->sw  fwd via b_forwad (x6)");
        check_eq(dut.registers.regs[12],       32'h00000028, "JALR(LSB mask)->rs1 fwd (x12)");

        // All 10 jumps (5 calls + 5 returns) repeat twice after warmup -> 20 predicted-taken hits
        check_eq(repeat_jump_pred_hits,        32'd20,       "Repeat jumps predicted taken (BTB is_jump)");
        check_eq(repeat_jump_mispreds,         32'd0,        "Repeat jumps caused 0 mispredictions");

        // BPB must remain untouched (2'b00) at every loop jump index (5..9)
        check_eq({30'd0, dut.branch_predictor.bpb_table[5]}, 32'd0, "BPB[5] untouched by JAL");
        check_eq({30'd0, dut.branch_predictor.bpb_table[6]}, 32'd0, "BPB[6] untouched by JAL");
        check_eq({30'd0, dut.branch_predictor.bpb_table[7]}, 32'd0, "BPB[7] untouched by JAL");
        check_eq({30'd0, dut.branch_predictor.bpb_table[8]}, 32'd0, "BPB[8] untouched by JAL");
        check_eq({30'd0, dut.branch_predictor.bpb_table[9]}, 32'd0, "BPB[9] untouched by JALR");

        $display("\nCycles=%0d TotalJumps=%0d RepeatHits=%0d RepeatMispreds=%0d",
                 cycles, total_jumps, repeat_jump_pred_hits, repeat_jump_mispreds);
        $display("====================================================");
        $display("JAL/JALR FWD+BTB SUMMARY: PASSED=%0d FAILED=%0d TOTAL=%0d",
                 passed, failed, passed + failed);
        $display("====================================================");

        $finish;
    end

    always @(posedge clk) begin
        if (!rst && !done) begin
            cycles = cycles + 1;

            if (dut.ExMa_write) begin
                if (dut.ExMa_pc_out == 32'h0000003C) begin
                    done = 1'b1;
                end else if (dut.ExMa_jump) begin
                    total_jumps = total_jumps + 1;
                    if (!seen_jump[dut.ExMa_pc_out[5:2]]) begin
                        seen_jump[dut.ExMa_pc_out[5:2]] = 1'b1;
                    end else begin
                        if (dut.ExMa_pred_taken && !dut.flush) begin
                            repeat_jump_pred_hits = repeat_jump_pred_hits + 1;
                        end else begin
                            repeat_jump_mispreds = repeat_jump_mispreds + 1;
                            $display("[%0t] FAIL repeat jump PC=%h pred_taken=%b pred_target=%h jump_target=%h flush=%b",
                                     $time, dut.ExMa_pc_out, dut.ExMa_pred_taken,
                                     dut.ExMa_pred_target, dut.jump_target, dut.flush);
                        end
                    end
                end
            end
        end
    end

endmodule
