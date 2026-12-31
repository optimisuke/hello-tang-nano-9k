// =============================================================================
// regfile: レジスタファイル (CPU の中の小さな変数の箱)
//
//   読み出し 2 か所 (同時に 2 つの値を読める) + 書き込み 1 か所。
//   ALU の 2 つの入力に同時に値を渡し、結果を 1 つ書き戻す、という CPU の動きに合わせた形。
//
//   読み出し: 番号を変えるとすぐ値が出る (組み合わせ回路)
//   書き込み: クロックの立ち上がりで書き込む
//             → 同じクロックで同じ番号を読んでいると、書き込む前の値が見える
//
//   ZERO_REG = 1 のとき、0 番 (RISC-V の x0) は常に 0。書き込んでも無視される。
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module regfile #(
    parameter integer WIDTH    = 32,   // 1 個のビット数
    parameter integer NREGS    = 32,   // 個数
    parameter integer ZERO_REG = 1     // 1: 0 番は常に 0
) (
    input  wire                     clk,

    input  wire                     we,       // 1 なら書き込む
    input  wire [$clog2(NREGS)-1:0] waddr,
    input  wire [WIDTH-1:0]         wdata,

    input  wire [$clog2(NREGS)-1:0] raddr1,
    output wire [WIDTH-1:0]         rdata1,
    input  wire [$clog2(NREGS)-1:0] raddr2,
    output wire [WIDTH-1:0]         rdata2
);
    reg [WIDTH-1:0] regs [0:NREGS-1];

    // 電源投入時は全部 0 (FPGA のメモリは初期値を持てる)
    integer i;
    initial for (i = 0; i < NREGS; i = i + 1) regs[i] = {WIDTH{1'b0}};

    wire w_ok = we && !(ZERO_REG != 0 && waddr == 0);
    always @(posedge clk) if (w_ok) regs[waddr] <= wdata;

    assign rdata1 = (ZERO_REG != 0 && raddr1 == 0) ? {WIDTH{1'b0}} : regs[raddr1];
    assign rdata2 = (ZERO_REG != 0 && raddr2 == 0) ? {WIDTH{1'b0}} : regs[raddr2];
endmodule

`default_nettype wire
