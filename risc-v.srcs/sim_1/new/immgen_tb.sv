`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/18/2026 08:04:16 PM
// Design Name: 
// Module Name: immgen_tb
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

module immgen_tb;

    reg [31:0] instr;
    reg [2:0] immsel;

    wire [31:0] imm;

    integer passed;
    integer failed;

    // DUT
    immgen uut (
        .instr(instr),
        .immsel(immsel),
        .imm(imm)
    );

    task check_imm;
        input [31:0] ins;
        input [2:0] sel;
        input [31:0] exp;
        input [255:0] label;
        begin
            instr = ins;
            immsel = sel;
            #10;
            if(imm === exp) begin
                passed = passed + 1;
                $display("PASS: %0s (imm=%h)", label, imm);
            end
            else begin
                failed = failed + 1;
                $display("FAIL: %0s (got=%h exp=%h)", label, imm, exp);
            end
        end
    endtask

    initial begin
        passed = 0;
        failed = 0;

        check_imm(32'b000000000101_00010_000_00001_0010011, 3'b000, 32'd5,        "I-TYPE POSITIVE");
        check_imm(32'b111111111111_00010_000_00001_0010011, 3'b000, 32'hFFFFFFFF, "I-TYPE NEGATIVE");
        check_imm(32'b0000000_00101_00001_010_01000_0100011, 3'b001, 32'd8,       "S-TYPE POSITIVE");
        check_imm(32'b1111111_00101_00001_010_11100_0100011, 3'b001, 32'hFFFFFFFC,"S-TYPE NEGATIVE");
        check_imm(32'b0000000_00010_00001_000_1000_0_1100011, 3'b010, 32'd16,     "B-TYPE POSITIVE");
        check_imm(32'b1111111_00010_00001_000_1100_1_1100011, 3'b010, 32'hFFFFFFF8,"B-TYPE NEGATIVE");
        check_imm(32'h123450B7, 3'b011, 32'h12345000,                             "U-TYPE");
        check_imm(32'b00000010000000000000_00001_1101111, 3'b100, 32'd32,         "J-TYPE POSITIVE");
        check_imm(32'b1_1111111110_1_11111111_00001_1101111, 3'b100, 32'hFFFFFFFC,"J-TYPE NEGATIVE");

        $display("\n====================================================");
        $display("IMMGEN TEST SUMMARY: PASSED=%0d FAILED=%0d TOTAL=%0d", passed, failed, passed+failed);
        $display("====================================================");

        $finish;

    end

endmodule