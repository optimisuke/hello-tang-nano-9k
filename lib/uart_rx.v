// =============================================================================
// uart_rx: UART 受信 (8N1)
//
// スタートビットの立ち下がりを見つけたら、各ビットの「真ん中」で値を読む。
// 真ん中で読むと、送信側と受信側のクロックが少しずれていても正しく読める。
//
//  rx     ‾‾‾‾|_______|  D0   |  D1   | ...
//  読む位置       ↑       ↑       ↑
//              (半ビット) (+1ビット)(+1ビット)
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module uart_rx #(
    parameter integer CLKS_PER_BIT = 234
) (
    input  wire       clk,
    input  wire       rx,
    output reg  [7:0] data  = 8'd0,
    output reg        valid = 1'b0    // 1 バイト受け取ったら 1 クロックだけ 1
);
    // 非同期入力なので 2 段 FF で同期化 (Step 03 と同じ)
    reg [1:0] sync = 2'b11;
    always @(posedge clk) sync <= {sync[0], rx};
    wire rx_s = sync[1];

    localparam [1:0] S_IDLE = 2'd0, S_START = 2'd1, S_DATA = 2'd2, S_STOP = 2'd3;
    localparam integer W = $clog2(CLKS_PER_BIT);

    reg [1:0]   state     = S_IDLE;
    reg [W-1:0] clk_count = 0;
    reg [2:0]   bit_index = 0;
    reg [7:0]   shifter   = 0;

    always @(posedge clk) begin
        valid <= 1'b0;
        case (state)
            S_IDLE: begin
                clk_count <= 0;
                if (rx_s == 1'b0) state <= S_START;     // 立ち下がり = スタートの始まり
            end
            S_START: begin                               // 半ビット待ってスタートを確認
                if (clk_count == CLKS_PER_BIT / 2 - 1) begin
                    clk_count <= 0;
                    bit_index <= 0;
                    state     <= (rx_s == 1'b0) ? S_DATA : S_IDLE;  // ノイズなら戻る
                end else
                    clk_count <= clk_count + 1'b1;
            end
            S_DATA: begin                                // 1 ビットごとに真ん中で読む
                if (clk_count == CLKS_PER_BIT - 1) begin
                    clk_count <= 0;
                    shifter   <= {rx_s, shifter[7:1]};   // LSB から届くので右へ詰める
                    bit_index <= bit_index + 1'b1;
                    if (bit_index == 7) state <= S_STOP;
                end else
                    clk_count <= clk_count + 1'b1;
            end
            S_STOP: begin
                if (clk_count == CLKS_PER_BIT - 1) begin
                    clk_count <= 0;
                    state     <= S_IDLE;
                    if (rx_s == 1'b1) begin              // ストップビットが 1 なら成功
                        data  <= shifter;
                        valid <= 1'b1;
                    end
                end else
                    clk_count <= clk_count + 1'b1;
            end
        endcase
    end
endmodule

`default_nettype wire
