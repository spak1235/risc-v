`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/19/2026 11:03:04 AM
// Design Name: 
// Module Name: branch_comparator_tb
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

module branch_comparator_tb;

    reg [31:0] data1;
    reg [31:0] data2;
    reg [2:0] funct3;

    wire taken_branch;

    integer passed;
    integer failed;

    // DUT
    branch_comparator uut (
        .data1(data1),
        .data2(data2),
        .funct3(funct3),
        .taken_branch(taken_branch)
    );

    task check_br;
        input [31:0] a;
        input [31:0] b;
        input [2:0] f3;
        input exp;
        input [255:0] label;
        begin
            data1 = a;
            data2 = b;
            funct3 = f3;
            #10;
            if(taken_branch === exp) begin
                passed = passed + 1;
                $display("PASS: %0s (taken=%b)", label, taken_branch);
            end
            else begin
                failed = failed + 1;
                $display("FAIL: %0s (got=%b exp=%b)", label, taken_branch, exp);
            end
        end
    endtask

    initial begin
        passed = 0;
        failed = 0;

        check_br(32'd10,  32'd10, 3'b000, 1'b1, "BEQ TRUE");
        check_br(32'd10,  32'd5,  3'b000, 1'b0, "BEQ FALSE");
        check_br(32'd20,  32'd15, 3'b001, 1'b1, "BNE TRUE");
        check_br(32'd20,  32'd20, 3'b001, 1'b0, "BNE FALSE");
        check_br(-32'd5,  32'd3,  3'b100, 1'b1, "BLT TRUE (signed)");
        check_br(32'd3,   -32'd5, 3'b100, 1'b0, "BLT FALSE (signed)");
        check_br(32'd7,   -32'd2, 3'b101, 1'b1, "BGE TRUE (signed)");
        check_br(-32'd5,  32'd3,  3'b101, 1'b0, "BGE FALSE (signed)");
        check_br(32'd5,   32'd10, 3'b110, 1'b1, "BLTU TRUE (unsigned)");
        check_br(-32'd5,  32'd3,  3'b110, 1'b0, "BLTU FALSE (-5 as unsigned > 3)");
        check_br(32'd15,  32'd10, 3'b111, 1'b1, "BGEU TRUE (unsigned)");
        check_br(32'd5,   32'd10, 3'b111, 1'b0, "BGEU FALSE (unsigned)");

        $display("\n====================================================");
        $display("BRANCH COMP TEST SUMMARY: PASSED=%0d FAILED=%0d TOTAL=%0d", passed, failed, passed+failed);
        $display("====================================================");

        $finish;

    end

endmodule
