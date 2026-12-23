`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/18/2026 10:57:01 PM
// Design Name: 
// Module Name: dmem_tb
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

module dmem_tb;

    reg clk;
    reg memrw;

    reg [31:0] addr;
    reg [31:0] dataw;

    wire [31:0] datar;

    integer passed;
    integer failed;

    // DUT
    dmem uut (
        .clk(clk),
        .addr(addr),
        .dataw(dataw),
        .memrw(memrw),
        .datar(datar)
    );

    task check_mem;
        input [31:0] exp;
        input [255:0] label;
        begin
            #1;
            if(datar === exp) begin
                passed = passed + 1;
                $display("PASS: %0s (ADDR=%0d DATA=%0d)", label, addr, datar);
            end
            else begin
                failed = failed + 1;
                $display("FAIL: %0s (ADDR=%0d got=%0d exp=%0d)", label, addr, datar, exp);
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
        memrw = 0;
        addr = 0;
        dataw = 0;

        #10;

        addr = 32'd0;
        check_mem(32'd0, "Init read addr 0");

        addr = 32'd4;
        check_mem(32'd1, "Init read addr 4");

        addr = 32'd8;
        check_mem(32'd2, "Init read addr 8");

        // Write 100 to address 8
        memrw = 1;
        addr = 32'd8;
        dataw = 32'd100;
        @(posedge clk);
        #1;
        memrw = 0;
        check_mem(32'd100, "Write/read addr 8");

        // Write 55 to address 0
        memrw = 1;
        addr = 32'd0;
        dataw = 32'd55;
        @(posedge clk);
        #1;
        memrw = 0;
        check_mem(32'd55, "Write/read addr 0");

        $display("\n====================================================");
        $display("DMEM TEST SUMMARY: PASSED=%0d FAILED=%0d TOTAL=%0d", passed, failed, passed+failed);
        $display("====================================================");

        $finish;

    end

endmodule
