// =============================================================================
// debounce: ボタン入力をきれいにする
//
//  1. 同期化     : 非同期の入力を 2 段の FF に通してメタステーブルを防ぐ
//  2. チャタリング除去 : 同じ値が STABLE クロック続いたら初めて受け付ける
//  3. エッジ検出 : 押された瞬間だけ 1 クロック 1 になる press を出す
//
//  btn_n (生)   ‾‾‾‾|_|‾|_|‾|________________|‾|_|‾‾‾‾‾‾   ← ガチャガチャ揺れる
//  pressed      _____________|‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾|______
//  press        _____________|‾|__________________________  ← 1 回だけ
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module debounce #(
    parameter integer STABLE = 270_000   // 10ms (27MHz)
) (
    input  wire clk,
    input  wire btn_n,          // 押すと 0 (負論理)
    output reg  pressed = 1'b0, // 押されている間 1 (正論理に直す)
    output wire press           // 押された瞬間だけ 1 クロック 1
);
    // --- 1. 同期化 (2 段 FF シンクロナイザ) --------------------------------
    // 初期値 1 = 離している状態
    reg [1:0] sync = 2'b11;
    always @(posedge clk) sync <= {sync[0], btn_n};
    wire btn = ~sync[1];        // 正論理: 1 = 押されている

    // --- 2. チャタリング除去 -----------------------------------------------
    localparam integer W = $clog2(STABLE + 1);
    reg [W-1:0] count = 0;

    always @(posedge clk) begin
        if (btn == pressed) begin
            count <= 0;                    // 変化なし → カウンタを戻す
        end else if (count == STABLE - 1) begin
            pressed <= btn;                // 十分長く続いた → 受け付ける
            count   <= 0;
        end else begin
            count <= count + 1'b1;         // 違う値が続いている間数える
        end
    end

    // --- 3. エッジ検出 -----------------------------------------------------
    reg pressed_d = 1'b0;                  // 1 クロック前の pressed
    always @(posedge clk) pressed_d <= pressed;
    assign press = pressed & ~pressed_d;   // 0 → 1 に変わった瞬間
endmodule

`default_nettype wire
