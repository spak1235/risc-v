`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/25/2026 07:47:35 PM
// Design Name: 
// Module Name: bpb_tb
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


module bpb_tb;

    reg clk;
    reg rst;
    reg branch_taken;
    reg [31:0] prev_pc;
    reg ex_branch;
    reg [31:0] pc_out;

    wire branch_pred;

    integer passed;
    integer failed;

    // -------------------------------------------------
    // DUT
    // -------------------------------------------------

    bpb uut(
        .clk(clk),
        .rst(rst),
        .branch_taken(branch_taken),
        .prev_pc(prev_pc),
        .ex_branch(ex_branch),
        .pc_out(pc_out),
        .branch_pred(branch_pred)
    );

    task check_pred;
        input expected;
        input [255:0] label;
        begin
            #1;
            if(branch_pred === expected) begin
                passed = passed + 1;
                $display("PASS: %0s (pred=%b)", label, branch_pred);
            end
            else begin
                failed = failed + 1;
                $display("FAIL: %0s (got=%b exp=%b)", label, branch_pred, expected);
            end
        end
    endtask

    // -------------------------------------------------
    // CLOCK
    // -------------------------------------------------

    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    // -------------------------------------------------
    // TEST
    // -------------------------------------------------

    initial begin
        passed = 0;
        failed = 0;

        rst = 1'b1;
        branch_taken = 1'b0;
        prev_pc = 32'd0;
        ex_branch = 1'b0;
        pc_out = 32'h00000020;

        #20;
        rst = 1'b0;

        // 00 -> initial prediction NOT TAKEN
        check_pred(1'b0, "Reset state 00");

        // 00 + taken -> 01 (still NOT TAKEN)
        prev_pc = 32'h00000020;
        ex_branch = 1'b1;
        branch_taken = 1'b1;
        @(posedge clk);
        check_pred(1'b0, "00->01 taken");

        // 01 + taken -> 10 (now TAKEN)
        @(posedge clk);
        check_pred(1'b1, "01->10 taken");

        // 10 + taken -> 11 (strongly TAKEN)
        @(posedge clk);
        check_pred(1'b1, "10->11 taken");

        // 11 + taken -> 11 (saturate high)
        @(posedge clk);
        check_pred(1'b1, "11->11 saturate");

        // ex_branch=0 should hold state even if branch_taken=0
        ex_branch = 1'b0;
        branch_taken = 1'b0;
        @(posedge clk);
        check_pred(1'b1, "Hold on ex_branch=0");

        // 11 + not taken -> 10 (hysteresis keeps TAKEN)
        ex_branch = 1'b1;
        branch_taken = 1'b0;
        @(posedge clk);
        check_pred(1'b1, "11->10 not taken");

        // 10 + not taken -> 01 (now NOT TAKEN)
        @(posedge clk);
        check_pred(1'b0, "10->01 not taken");

        // 01 + not taken -> 00 (strongly NOT TAKEN)
        @(posedge clk);
        check_pred(1'b0, "01->00 not taken");

        // 00 + not taken -> 00 (saturate low)
        @(posedge clk);
        check_pred(1'b0, "00->00 saturate");

        // Separate PC index should stay 00
        pc_out = 32'h00000024;
        check_pred(1'b0, "Independent index 00");

        $display("\n====================================================");
        $display("BPB TEST SUMMARY: PASSED=%0d FAILED=%0d TOTAL=%0d", passed, failed, passed+failed);
        $display("====================================================");

        $finish;
    end

endmodule
