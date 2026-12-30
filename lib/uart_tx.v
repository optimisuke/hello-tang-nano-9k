// =============================================================================
// uart_tx: UART 送信 (8N1 = データ 8 ビット・パリティなし・ストップ 1 ビット)
//
//  アイドル  スタート  D0 D1 D2 D3 D4 D5 D6 D7  ストップ
//  ‾‾‾‾‾‾‾‾‾|_______|XX|XX|XX|XX|XX|XX|XX|XX|‾‾‾‾‾‾‾‾‾
//            ← 1 ビットの長さ = CLKS_PER_BIT クロック →
//  LSB (D0) から先に送る。
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module uart_tx #(
    parameter integer CLKS_PER_BIT = 234    // 27MHz / 115200bps ≒ 234
) (
    input  wire       clk,
    input  wire       start,      // 1 クロック 1 にすると data を送り始める
    input  wire [7:0] data,
    output reg        tx = 1'b1,  // アイドル時は 1
    output wire       busy        // 送信中は 1 (この間 start は無視)
);
    localparam integer W = $clog2(CLKS_PER_BIT);

    reg [W-1:0] clk_count = 0;
    reg [3:0]   bit_index = 0;    // 0: スタート, 1〜8: データ, 9: ストップ
    reg [7:0]   shifter   = 0;
    reg         active    = 1'b0;

    assign busy = active;

    always @(posedge clk) begin
        if (!active) begin
            tx <= 1'b1;
            if (start) begin
                active    <= 1'b1;
                shifter   <= data;
                bit_index <= 0;
                clk_count <= 0;
                tx        <= 1'b0;          // スタートビット
            end
        end else if (clk_count != CLKS_PER_BIT - 1) begin
            clk_count <= clk_count + 1'b1;  // 1 ビット分の時間を待つ
        end else begin
            clk_count <= 0;
            bit_index <= bit_index + 1'b1;
            if (bit_index < 8) begin
                tx      <= shifter[0];       // データ (LSB から)
                shifter <= shifter >> 1;
            end else if (bit_index == 8) begin
                tx <= 1'b1;                  // ストップビット
            end else begin
                active <= 1'b0;              // 送信完了
            end
        end
    end
endmodule

`default_nettype wire
