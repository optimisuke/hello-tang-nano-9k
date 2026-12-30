// =============================================================================
// Step 05: UART エコーバック
//
// Mac のターミナルから送った文字をそのまま送り返す。
// 受け取った文字コードの下位 6 ビットを LED に表示する。
// 通信設定: 115200bps, 8N1
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module uart_echo #(
    parameter integer CLKS_PER_BIT = 234    // 27MHz / 115200
) (
    input  wire       clk,
    input  wire       uart_rx,
    output wire       uart_tx,
    output wire [5:0] led_n
);
    wire [7:0] rx_data;
    wire       rx_valid;
    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (
        .clk(clk), .rx(uart_rx), .data(rx_data), .valid(rx_valid));

    /* verilator lint_off PINCONNECTEMPTY */
    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
        .clk(clk), .start(rx_valid), .data(rx_data), .tx(uart_tx), .busy());
    /* verilator lint_on PINCONNECTEMPTY */
    // 受信 1 バイトの時間 = 送信 1 バイトの時間なので、送信中に次が届くことはない。
    // 送る前に加工したり、まとめて送ったりするなら FIFO (バッファ) が必要になる。

    reg [5:0] last = 6'd0;
    always @(posedge clk) if (rx_valid) last <= rx_data[5:0];
    assign led_n = ~last;
endmodule

`default_nettype wire
