// =============================================================================
// alu: 算術論理演算装置 (Arithmetic Logic Unit)
//
// CPU の「計算する部分」。組み合わせ回路なので、a, b, op が変わるとすぐ y が変わる。
//
// 演算の番号 op は、RISC-V の命令の {funct7[5], funct3} に合わせてある。
// Step 09 で RISC-V の命令を解読したとき、その欄をそのまま op に渡せる。
//
//   op     演算  意味
//   0000   ADD   a + b
//   1000   SUB   a - b
//   0001   SLL   a << b          (左シフト。空いたところは 0)
//   0010   SLT   a < b ? 1 : 0   (符号付きで比べる)
//   0011   SLTU  a < b ? 1 : 0   (符号なしで比べる)
//   0100   XOR   a ^ b
//   0101   SRL   a >> b          (右シフト。空いたところは 0)
//   1101   SRA   a >>> b         (右シフト。空いたところは符号ビット)
//   0110   OR    a | b
//   0111   AND   a & b
//   シフト量は b の下位 log2(WIDTH) ビットだけを使う (32 ビットなら 0〜31)
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module alu #(
    parameter integer WIDTH = 32
) (
    input  wire [3:0]       op,
    input  wire [WIDTH-1:0] a,
    input  wire [WIDTH-1:0] b,
    output reg  [WIDTH-1:0] y,
    output wire             zero      // y == 0 なら 1 (条件分岐に使う)
);
    localparam [3:0] OP_ADD  = 4'b0000, OP_SUB  = 4'b1000,
                     OP_SLL  = 4'b0001, OP_SLT  = 4'b0010,
                     OP_SLTU = 4'b0011, OP_XOR  = 4'b0100,
                     OP_SRL  = 4'b0101, OP_SRA  = 4'b1101,
                     OP_OR   = 4'b0110, OP_AND  = 4'b0111;

    localparam integer SW = $clog2(WIDTH);   // シフト量のビット数
    wire [SW-1:0] shamt = b[SW-1:0];

    always @(*) begin
        case (op)
            OP_ADD:  y = a + b;
            OP_SUB:  y = a - b;
            OP_SLL:  y = a << shamt;
            OP_SLT:  y = {{(WIDTH-1){1'b0}}, $signed(a) < $signed(b)};
            OP_SLTU: y = {{(WIDTH-1){1'b0}}, a < b};
            OP_XOR:  y = a ^ b;
            OP_SRL:  y = a >> shamt;
            OP_SRA:  y = $signed(a) >>> shamt;   // >>> は符号付きの値に使うと算術シフトになる
            OP_OR:   y = a | b;
            OP_AND:  y = a & b;
            default: y = {WIDTH{1'b0}};
        endcase
    end

    assign zero = (y == {WIDTH{1'b0}});
endmodule

`default_nettype wire
