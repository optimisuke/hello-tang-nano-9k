// =============================================================================
// Step 01: Lチカ
//
// 27MHz のクロックを数えて、0.5 秒ごとに LED の点灯/消灯を切り替える。
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none   // 宣言していない信号名をエラーにする (タイプミス対策)

module blink #(
    // 何クロックごとに LED を反転するか。27MHz なので 13,500,000 で 0.5 秒。
    // parameter にしておくと、シミュレーションでは小さい値に差し替えられる。
    parameter integer HALF_PERIOD = 13_500_000
) (
    input  wire       clk,     // 27MHz
    output wire [5:0] led_n    // 0 で点灯 (負論理)
);
    // カウンタに必要なビット数を自動で計算 ($clog2 = log2 の切り上げ)
    localparam integer W = $clog2(HALF_PERIOD);

    reg [W-1:0] counter = 0;   // FPGA は電源投入時の初期値を指定できる
    reg         led     = 1'b0;

    // クロックの立ち上がりごとに 1 回実行される = 「レジスタ (FF)」になる
    always @(posedge clk) begin
        if (counter == HALF_PERIOD - 1) begin
            counter <= 0;
            led     <= ~led;   // 反転
        end else begin
            counter <= counter + 1'b1;
        end
    end

    // 負論理なので反転して出す。6 個全部同じ動きにする。
    assign led_n = {6{~led}};
endmodule

`default_nettype wire
