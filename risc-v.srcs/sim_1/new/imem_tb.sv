`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/18/2026 10:37:46 PM
// Design Name: 
// Module Name: imem_tb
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

module imem_tb;

    reg [31:0] pc;

    wire [31:0] instr;

    integer passed;
    integer failed;

    // DUT
    imem uut (
        .pc(pc),
        .instr(instr)
    );

    task check_fetch;
        input [31:0] addr;
        input [31:0] exp;
        input [255:0] label;
        begin
            pc = addr;
            #10;
            if(instr === exp) begin
                passed = passed + 1;
                $display("PASS: %0s (PC=%0d INSTR=%h)", label, pc, instr);
            end
            else begin
                failed = failed + 1;
                $display("FAIL: %0s (PC=%0d got=%h exp=%h)", label, pc, instr, exp);
            end
        end
    endtask

    initial begin
        passed = 0;
        failed = 0;

        check_fetch(32'd0,  32'h00000093, "Fetch word 0");
        check_fetch(32'd4,  32'h00000393, "Fetch word 1");
        check_fetch(32'd8,  32'h00000513, "Fetch word 2");
        check_fetch(32'd12, 32'h00000593, "Fetch word 3");
        check_fetch(32'd16, 32'h01000693, "Fetch word 4");
        check_fetch(32'd32, 32'h00000193, "Fetch word 8");

        $display("\n====================================================");
        $display("IMEM TEST SUMMARY: PASSED=%0d FAILED=%0d TOTAL=%0d", passed, failed, passed+failed);
        $display("====================================================");

        $finish;

    end

endmodule