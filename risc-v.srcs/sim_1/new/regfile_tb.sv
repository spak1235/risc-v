`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/18/2026 07:27:08 PM
// Design Name: 
// Module Name: regfile_tb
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

module regfile_tb;

    reg clk;
    reg regwen;

    reg [4:0] addrA;
    reg [4:0] addrB;
    reg [4:0] addrD;

    reg [31:0] wb;

    wire [31:0] dataA;
    wire [31:0] dataB;

    integer passed;
    integer failed;

    // DUT
    regfile uut (
        .clk(clk),
        .addrA(addrA),
        .addrB(addrB),
        .addrD(addrD),
        .wb(wb),
        .regwen(regwen),
        .dataA(dataA),
        .dataB(dataB)
    );

    task check_rf;
        input [31:0] expA;
        input [31:0] expB;
        input [255:0] label;
        begin
            #1;
            if((dataA === expA) && (dataB === expB)) begin
                passed = passed + 1;
                $display("PASS: %0s (dataA=%0d dataB=%0d)", label, dataA, dataB);
            end
            else begin
                failed = failed + 1;
                $display("FAIL: %0s (got=%0d,%0d exp=%0d,%0d)", label, dataA, dataB, expA, expB);
            end
        end
    endtask

    // Clock generation
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    initial begin

        passed = 0;
        failed = 0;

        // Initial values
        regwen = 0;
        addrA = 0;
        addrB = 0;
        addrD = 0;
        wb = 0;

        #10;

        // ---------------------------------
        // Write 5 into x1 + verify same-cycle WB->ID bypass
        // ---------------------------------
        regwen = 1;
        addrD = 5'd1;
        wb = 32'd5;
        addrA = 5'd1;
        addrB = 5'd0;
        check_rf(32'd5, 32'd0, "Same-cycle bypass x1");

        @(posedge clk);
        #1;

        // ---------------------------------
        // Write 10 into x2
        // ---------------------------------
        addrD = 5'd2;
        wb = 32'd10;
        addrB = 5'd2;
        check_rf(32'd5, 32'd10, "Same-cycle bypass x2");

        @(posedge clk);
        #1;

        // Stop writing & read committed x1 and x2
        regwen = 0;
        addrA = 5'd1;
        addrB = 5'd2;
        check_rf(32'd5, 32'd10, "Committed read x1,x2");

        // ---------------------------------
        // Attempt write to x0 (bypass and commit must stay 0)
        // ---------------------------------
        regwen = 1;
        addrD = 5'd0;
        wb = 32'd999;
        addrA = 5'd0;
        check_rf(32'd0, 32'd10, "x0 bypass blocked");

        @(posedge clk);
        #1;
        regwen = 0;
        check_rf(32'd0, 32'd10, "x0 hardwired zero");

        // ---------------------------------
        // Read same register on both ports
        // ---------------------------------
        addrA = 5'd2;
        addrB = 5'd2;
        check_rf(32'd10, 32'd10, "Dual-port read x2");

        $display("\n====================================================");
        $display("REGFILE TEST SUMMARY: PASSED=%0d FAILED=%0d TOTAL=%0d", passed, failed, passed+failed);
        $display("====================================================");

        $finish;

    end

endmodule