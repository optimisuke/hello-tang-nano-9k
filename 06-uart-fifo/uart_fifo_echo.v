// =============================================================================
// Step 06: FIFO 付き UART エコーバック
//
// Step 05 と同じく、受け取った文字をそのまま送り返す。
// 間に FIFO を入れたので、文字が途切れずに続けて届いても取りこぼさない。
//
//   uart_rx ──(rx_valid)──▶ FIFO ──(空いていれば取り出す)──▶ uart_tx
//
// LED: 受け取った文字コードの下位 6 ビット (Step 05 と同じ)
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module uart_fifo_echo #(
    parameter integer CLKS_PER_BIT = 234,   // 27MHz / 115200
    parameter integer FIFO_DEPTH   = 16
) (
    input  wire       clk,
    input  wire       uart_rx,
    output wire       uart_tx,
    output wire [5:0] led_n
);
    // ---- 受信 ----------------------------------------------------------------
    wire [7:0] rx_data;
    wire       rx_valid;
    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (
        .clk(clk), .rx(uart_rx), .data(rx_data), .valid(rx_valid));

    // ---- FIFO: 受け取った文字をためておく ------------------------------------
    wire [7:0] fifo_data;
    wire       fifo_empty;
    wire       tx_busy;
    wire       tx_start = !fifo_empty && !tx_busy;   // 文字があって、送信器が空いていれば送る

    /* verilator lint_off PINCONNECTEMPTY */
    fifo #(.WIDTH(8), .DEPTH(FIFO_DEPTH)) u_fifo (
        .clk(clk),
        .wr_en(rx_valid), .wr_data(rx_data), .full(),
        .rd_en(tx_start), .rd_data(fifo_data), .empty(fifo_empty),
        .level());
    /* verilator lint_on PINCONNECTEMPTY */

    // ---- 送信 ----------------------------------------------------------------
    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
        .clk(clk), .start(tx_start), .data(fifo_data), .tx(uart_tx), .busy(tx_busy));

    // ---- LED ------------------------------------------------------------------
    reg [5:0] last = 6'd0;
    always @(posedge clk) if (rx_valid) last <= rx_data[5:0];
    assign led_n = ~last;
endmodule

`default_nettype wire
