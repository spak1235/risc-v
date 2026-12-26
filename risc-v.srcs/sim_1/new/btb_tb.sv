`timescale 1ns / 1ps

module btb_tb;

    reg clk;
    reg rst;
    reg [31:0] alu_output;
    reg [31:0] prev_pc;
    reg [31:0] pc;
    reg ex_branch;
    reg ex_jump;

    wire [31:0] pc_out;
    wire hit;
    wire is_jump_out;

    integer passed;
    integer failed;

    btb uut(
        .clk(clk),
        .rst(rst),
        .alu_output(alu_output),
        .prev_pc(prev_pc),
        .pc(pc),
        .ex_branch(ex_branch),
        .ex_jump(ex_jump),
        .pc_out(pc_out),
        .hit(hit),
        .is_jump_out(is_jump_out)
    );

    task check_btb;
        input exp_hit;
        input [31:0] exp_pc;
        input exp_is_jump;
        input [511:0] label;
        begin
            #1;
            if ((hit === exp_hit) && (pc_out === exp_pc) && (is_jump_out === exp_is_jump)) begin
                passed = passed + 1;
                $display("PASS: %0s (hit=%b target=%h is_jump=%b)", label, hit, pc_out, is_jump_out);
            end else begin
                failed = failed + 1;
                $display("FAIL: %0s (got hit=%b target=%h is_jump=%b | exp hit=%b target=%h is_jump=%b)",
                         label, hit, pc_out, is_jump_out, exp_hit, exp_pc, exp_is_jump);
            end
        end
    endtask

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    initial begin
        passed = 0;
        failed = 0;

        rst        = 1'b1;
        alu_output = 32'd0;
        prev_pc    = 32'd0;
        pc         = 32'h00000014;
        ex_branch  = 1'b0;
        ex_jump    = 1'b0;

        #20;
        rst = 1'b0;

        // 1. Reset clears valid, target, and is_jump
        check_btb(1'b0, 32'd0, 1'b0, "Reset state empty");

        // 2. Record a conditional branch (ex_jump=0) at 0x14 -> 0x40
        prev_pc    = 32'h00000014;
        alu_output = 32'h00000040;
        ex_branch  = 1'b1;
        ex_jump    = 1'b0;
        @(posedge clk);
        pc = 32'h00000014;
        check_btb(1'b1, 32'h00000040, 1'b0, "Branch entry hit, is_jump=0");

        // 3. Record a jump (ex_jump=1) at 0x18 -> 0x80
        prev_pc    = 32'h00000018;
        alu_output = 32'h00000080;
        ex_branch  = 1'b1;
        ex_jump    = 1'b1;
        @(posedge clk);
        pc = 32'h00000018;
        check_btb(1'b1, 32'h00000080, 1'b1, "Jump entry hit, is_jump=1");

        // 4. Tag mismatch on jump index (0x58 shares pc[5:2] with 0x18)
        pc = 32'h00000058;
        check_btb(1'b0, 32'd0, 1'b0, "Tag mismatch gates is_jump_out");

        // 5. Hold when ex_branch=0 even if ex_jump/target change
        pc         = 32'h00000018;
        prev_pc    = 32'h00000018;
        alu_output = 32'h000000FC;
        ex_branch  = 1'b0;
        ex_jump    = 1'b0;
        @(posedge clk);
        check_btb(1'b1, 32'h00000080, 1'b1, "Hold on ex_branch=0");

        // 6. Overwrite jump entry (0x18) with a branch at same index (0x58) -> is_jump clears
        prev_pc    = 32'h00000058;
        alu_output = 32'h00000090;
        ex_branch  = 1'b1;
        ex_jump    = 1'b0;
        @(posedge clk);
        pc = 32'h00000058;
        check_btb(1'b1, 32'h00000090, 1'b0, "Branch overwrites jump, is_jump=0");

        // 7. Overwrite branch entry (0x14) with a jump at same index -> is_jump sets
        prev_pc    = 32'h00000014;
        alu_output = 32'h000000C0;
        ex_branch  = 1'b1;
        ex_jump    = 1'b1;
        @(posedge clk);
        pc = 32'h00000014;
        check_btb(1'b1, 32'h000000C0, 1'b1, "Jump overwrites branch, is_jump=1");

        // 8. Independent index stays empty
        pc = 32'h00000024;
        check_btb(1'b0, 32'd0, 1'b0, "Independent index empty");

        $display("\n====================================================");
        $display("BTB TEST SUMMARY: PASSED=%0d FAILED=%0d TOTAL=%0d", passed, failed, passed + failed);
        $display("====================================================");

        $finish;
    end

endmodule
