// =============================================================================
// tick: 一定間隔で 1 クロックだけ 1 になるパルスを出す
//
//   clk  _|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_
//   tick ___________|‾‾‾|____________  ← PERIOD クロックに 1 回
//
// 「遅いクロックを作る」のではなく「速いクロックのまま、たまに有効になる
// 信号を作る」のが FPGA 設計の定石 (クロックイネーブル)。
// クロックを何種類も作ると、タイミング解析が難しくなるため。
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module tick #(
    parameter integer PERIOD = 27_000_000   // 何クロックに 1 回パルスを出すか
) (
    input  wire clk,
    output reg  tick = 1'b0
);
    localparam integer W = (PERIOD > 1) ? $clog2(PERIOD) : 1;
    reg [W-1:0] count = 0;

    always @(posedge clk) begin
        if (count == PERIOD - 1) begin
            count <= 0;
            tick  <= 1'b1;
        end else begin
            count <= count + 1'b1;
            tick  <= 1'b0;
        end
    end
endmodule

`default_nettype wire
