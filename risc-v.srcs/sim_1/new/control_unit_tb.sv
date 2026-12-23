`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/18/2026 07:37:35 PM
// Design Name: 
// Module Name: control_unit_tb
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


`timescale 1ns / 1ps

module control_unit_tb;

    reg [31:0] instr;

    wire [2:0] immsel;
    wire regwen;
    wire bsel;
    wire asel;
    wire [3:0] alusel;
    wire memrw;
    wire [1:0] wbsel;
    wire memread;
    wire [2:0] load_sel;
    wire [1:0] store_sel;

    integer passed;
    integer failed;

    // DUT
    control_unit uut (
        .instr(instr),
        .immsel(immsel),
        .regwen(regwen),
        .bsel(bsel),
        .asel(asel),
        .alusel(alusel),
        .memrw(memrw),
        .wbsel(wbsel),
        .memread(memread),
        .load_sel(load_sel),
        .store_sel(store_sel)
    );

    task check_ctrl;
        input exp_regwen;
        input exp_asel;
        input exp_bsel;
        input [3:0] exp_alusel;
        input exp_memrw;
        input [1:0] exp_wbsel;
        input exp_memread;
        input [255:0] label;
        begin
            #10;
            if((regwen===exp_regwen) && (asel===exp_asel) && (bsel===exp_bsel) &&
               (alusel===exp_alusel) && (memrw===exp_memrw) && (wbsel===exp_wbsel) &&
               (memread===exp_memread)) begin
                passed = passed + 1;
                $display("PASS: %0s", label);
            end
            else begin
                failed = failed + 1;
                $display("FAIL: %0s (reg=%b a=%b b=%b alu=%h mrw=%b wb=%b mrd=%b)", label, regwen, asel, bsel, alusel, memrw, wbsel, memread);
            end
        end
    endtask

    initial begin
        passed = 0;
        failed = 0;

        // R-type
        instr = 32'b0000000_00010_00001_000_00011_0110011; // ADD
        check_ctrl(1'b1, 1'b0, 1'b0, 4'h0, 1'b0, 2'b00, 1'b0, "ADD");

        instr = 32'b0100000_00010_00001_000_00011_0110011; // SUB
        check_ctrl(1'b1, 1'b0, 1'b0, 4'h1, 1'b0, 2'b00, 1'b0, "SUB");

        instr = 32'b0000000_00010_00001_001_00011_0110011; // SLL
        check_ctrl(1'b1, 1'b0, 1'b0, 4'h5, 1'b0, 2'b00, 1'b0, "SLL");

        instr = 32'b0000000_00010_00001_010_00011_0110011; // SLT
        check_ctrl(1'b1, 1'b0, 1'b0, 4'h8, 1'b0, 2'b00, 1'b0, "SLT");

        instr = 32'b0000000_00010_00001_011_00011_0110011; // SLTU
        check_ctrl(1'b1, 1'b0, 1'b0, 4'h9, 1'b0, 2'b00, 1'b0, "SLTU");

        instr = 32'b0000000_00010_00001_100_00011_0110011; // XOR
        check_ctrl(1'b1, 1'b0, 1'b0, 4'h2, 1'b0, 2'b00, 1'b0, "XOR");

        instr = 32'b0000000_00010_00001_101_00011_0110011; // SRL
        check_ctrl(1'b1, 1'b0, 1'b0, 4'h6, 1'b0, 2'b00, 1'b0, "SRL");

        instr = 32'b0100000_00010_00001_101_00011_0110011; // SRA
        check_ctrl(1'b1, 1'b0, 1'b0, 4'h7, 1'b0, 2'b00, 1'b0, "SRA");

        instr = 32'b0000000_00010_00001_110_00011_0110011; // OR
        check_ctrl(1'b1, 1'b0, 1'b0, 4'h3, 1'b0, 2'b00, 1'b0, "OR");

        instr = 32'b0000000_00010_00001_111_00011_0110011; // AND
        check_ctrl(1'b1, 1'b0, 1'b0, 4'h4, 1'b0, 2'b00, 1'b0, "AND");

        // I-type
        instr = 32'b000000000101_00001_000_00010_0010011; // ADDI
        check_ctrl(1'b1, 1'b0, 1'b1, 4'h0, 1'b0, 2'b00, 1'b0, "ADDI");
        if(immsel === 3'b000) passed = passed + 1; else failed = failed + 1;

        instr = 32'b0000000_00010_00001_001_00010_0010011; // SLLI
        check_ctrl(1'b1, 1'b0, 1'b1, 4'h5, 1'b0, 2'b00, 1'b0, "SLLI");

        instr = 32'b0100000_00010_00001_101_00010_0010011; // SRAI
        check_ctrl(1'b1, 1'b0, 1'b1, 4'h7, 1'b0, 2'b00, 1'b0, "SRAI");

        // Loads
        instr = 32'b000000000100_00001_000_00010_0000011; // LB
        check_ctrl(1'b1, 1'b0, 1'b1, 4'h0, 1'b0, 2'b01, 1'b1, "LB");
        if(load_sel === 3'b000) passed = passed + 1; else failed = failed + 1;

        instr = 32'b000000000100_00001_001_00010_0000011; // LH
        check_ctrl(1'b1, 1'b0, 1'b1, 4'h0, 1'b0, 2'b01, 1'b1, "LH");
        if(load_sel === 3'b001) passed = passed + 1; else failed = failed + 1;

        instr = 32'b000000000100_00001_010_00010_0000011; // LW
        check_ctrl(1'b1, 1'b0, 1'b1, 4'h0, 1'b0, 2'b01, 1'b1, "LW");
        if(load_sel === 3'b010) passed = passed + 1; else failed = failed + 1;

        instr = 32'b000000000100_00001_100_00010_0000011; // LBU
        check_ctrl(1'b1, 1'b0, 1'b1, 4'h0, 1'b0, 2'b01, 1'b1, "LBU");
        if(load_sel === 3'b100) passed = passed + 1; else failed = failed + 1;

        instr = 32'b000000000100_00001_101_00010_0000011; // LHU
        check_ctrl(1'b1, 1'b0, 1'b1, 4'h0, 1'b0, 2'b01, 1'b1, "LHU");
        if(load_sel === 3'b101) passed = passed + 1; else failed = failed + 1;

        // Stores
        instr = 32'b0000000_00010_00001_000_00100_0100011; // SB
        check_ctrl(1'b0, 1'b0, 1'b1, 4'h0, 1'b1, 2'b00, 1'b0, "SB");
        if(store_sel === 2'b00) passed = passed + 1; else failed = failed + 1;

        instr = 32'b0000000_00010_00001_001_00100_0100011; // SH
        check_ctrl(1'b0, 1'b0, 1'b1, 4'h0, 1'b1, 2'b00, 1'b0, "SH");
        if(store_sel === 2'b01) passed = passed + 1; else failed = failed + 1;

        instr = 32'b0000000_00010_00001_010_00100_0100011; // SW
        check_ctrl(1'b0, 1'b0, 1'b1, 4'h0, 1'b1, 2'b00, 1'b0, "SW");
        if(store_sel === 2'b10) passed = passed + 1; else failed = failed + 1;

        // Branch, Jumps, Upper Imm
        instr = 32'b0000000_00010_00001_000_00100_1100011; // BEQ
        check_ctrl(1'b0, 1'b1, 1'b1, 4'h0, 1'b0, 2'b00, 1'b0, "BEQ");
        if(immsel === 3'b010) passed = passed + 1; else failed = failed + 1;

        instr = 32'h0000006F; // JAL
        check_ctrl(1'b1, 1'b1, 1'b1, 4'h0, 1'b0, 2'b10, 1'b0, "JAL");
        if(immsel === 3'b100) passed = passed + 1; else failed = failed + 1;

        instr = 32'h00000067; // JALR
        check_ctrl(1'b1, 1'b0, 1'b1, 4'h0, 1'b0, 2'b10, 1'b0, "JALR");
        if(immsel === 3'b000) passed = passed + 1; else failed = failed + 1;

        instr = 32'h00000037; // LUI
        check_ctrl(1'b1, 1'b0, 1'b1, 4'hA, 1'b0, 2'b00, 1'b0, "LUI");
        if(immsel === 3'b011) passed = passed + 1; else failed = failed + 1;

        instr = 32'h00000017; // AUIPC
        check_ctrl(1'b1, 1'b1, 1'b1, 4'h0, 1'b0, 2'b00, 1'b0, "AUIPC");
        if(immsel === 3'b011) passed = passed + 1; else failed = failed + 1;

        $display("\n====================================================");
        $display("CONTROL UNIT TEST SUMMARY: PASSED=%0d FAILED=%0d TOTAL=%0d", passed, failed, passed+failed);
        $display("====================================================");

        $finish;

    end

endmodule
