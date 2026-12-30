// =============================================================================
// pwm: 8 ビット PWM
//
// 0〜255 で数え続けるカウンタと duty を比べ、カウンタが duty より小さい間だけ 1 を出す。
//   duty =  64 → 25% の時間だけ 1
//   duty = 192 → 75% の時間だけ 1
// 周期は 256 クロック = 27MHz / 256 ≒ 105kHz。速すぎて目には「明るさ」に見える。
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module pwm (
    input  wire       clk,
    input  wire [7:0] duty,     // 0 = 常に 0, 255 = ほぼ常に 1
    output reg        out = 1'b0
);
    reg [7:0] count = 8'd0;
    always @(posedge clk) begin
        count <= count + 1'b1;     // 255 の次は自然に 0 に戻る (オーバーフロー)
        out   <= (count < duty);
    end
endmodule

`default_nettype wire
