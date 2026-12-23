`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 06/01/2026 07:37:01 PM
// Design Name: 
// Module Name: instr_cache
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


module instr_cache(
    input clk,
    input rst,
    input [31:0] addr,
    input [31:0] instr_mem,
    
    output [31:0] instr,
    output hit
    );

    reg [31:0] imem_cache [15:0];
    reg [25:0] cache_tag [15:0];
    reg [0:0] valid [15:0];
    wire tag_eq_0, tag_eq_1, tag_eq_2, tag_eq_3, tag_eq_4, tag_eq_5, tag_eq_6, tag_eq_7, tag_eq_8;

    assign tag_eq_0 = (cache_tag[addr[5:2]][2:0] == addr[8:6]);
    assign tag_eq_1 = (cache_tag[addr[5:2]][5:3] == addr[11:9]);
    assign tag_eq_2 = (cache_tag[addr[5:2]][8:6] == addr[14:12]);
    assign tag_eq_3 = (cache_tag[addr[5:2]][11:9] == addr[17:15]);
    assign tag_eq_4 = (cache_tag[addr[5:2]][14:12] == addr[20:18]);
    assign tag_eq_5 = (cache_tag[addr[5:2]][17:15] == addr[23:21]);
    assign tag_eq_6 = (cache_tag[addr[5:2]][20:18] == addr[26:24]);
    assign tag_eq_7 = (cache_tag[addr[5:2]][23:21] == addr[29:27]);
    assign tag_eq_8 = (cache_tag[addr[5:2]][25:24] == addr[31:30]);

    assign hit = valid[addr[5:2]] && (tag_eq_0 && tag_eq_1 && tag_eq_2 && tag_eq_3) && (tag_eq_4 && tag_eq_5 && tag_eq_6 && tag_eq_7 && tag_eq_8);

    assign instr = (hit) ? imem_cache[addr[5:2]] : 32'h00000013;

    integer i;

    always@(posedge clk) begin
        if(rst) begin
            for(i=0; i<16; i=i+1) begin
                valid[i] <= 1'b0;
            end
        end
        else begin
            if(!hit) begin
                imem_cache[addr[5:2]] <= instr_mem;
                valid[addr[5:2]] <= 1'b1;
                cache_tag[addr[5:2]] <= addr>>6; 
            end
        end
    end
endmodule
