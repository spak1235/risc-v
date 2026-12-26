`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 05/28/2026 12:10:42 PM
// Design Name: 
// Module Name: btb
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


module btb(
    input clk, rst,
    input [31:0] alu_output,
    input [31:0] prev_pc,
    input [31:0] pc,
    input ex_branch,
    input ex_jump,
    output [31:0] pc_out,
    output hit,
    output is_jump_out
    );

    reg valid [15:0];
    reg is_jump [15:0];
    reg [25:0] tag [15:0];
    reg [31:0] btb_table [15:0];
    wire tag_eq_0, tag_eq_1, tag_eq_2, tag_eq_3, tag_eq_4, tag_eq_5, tag_eq_6, tag_eq_7, tag_eq_8;

    assign tag_eq_0 = (tag[pc[5:2]][2:0] == pc[8:6]);
    assign tag_eq_1 = (tag[pc[5:2]][5:3] == pc[11:9]);
    assign tag_eq_2 = (tag[pc[5:2]][8:6] == pc[14:12]);
    assign tag_eq_3 = (tag[pc[5:2]][11:9] == pc[17:15]);
    assign tag_eq_4 = (tag[pc[5:2]][14:12] == pc[20:18]);
    assign tag_eq_5 = (tag[pc[5:2]][17:15] == pc[23:21]);
    assign tag_eq_6 = (tag[pc[5:2]][20:18] == pc[26:24]);
    assign tag_eq_7 = (tag[pc[5:2]][23:21] == pc[29:27]);
    assign tag_eq_8 = (tag[pc[5:2]][25:24] == pc[31:30]);

    assign hit = valid[pc[5:2]] && (tag_eq_0 && tag_eq_1 && tag_eq_2 && tag_eq_3) && (tag_eq_4 && tag_eq_5 && tag_eq_6 && tag_eq_7 && tag_eq_8);
    assign pc_out = hit ? btb_table[pc[5:2]] : 32'd0;
    assign is_jump_out = hit && is_jump[pc[5:2]];

    integer i;
    always @(posedge clk) begin
        if (rst) begin
            for (i = 0; i < 16; i = i + 1'b1) begin
                btb_table[i] <= 32'd0;
                tag[i] <= 26'd0;
                valid[i] <= 1'b0;
                is_jump[i] <= 1'b0;
            end
        end else begin
            if (ex_branch) begin
                btb_table[prev_pc[5:2]] <= alu_output;
                tag[prev_pc[5:2]] <= prev_pc[31:6];
                valid[prev_pc[5:2]] <= 1'b1;
                is_jump[prev_pc[5:2]] <= ex_jump;
            end
        end
    end
endmodule
