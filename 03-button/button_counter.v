// =============================================================================
// Step 03: ボタンでカウント
//
//   S1 を押す → LED の 2 進数が +1
//   S2 を押す → 0 に戻す
//
// チャタリング除去がないと、1 回押しただけで何回もカウントされてしまう。
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module button_counter #(
    parameter integer DEBOUNCE = 270_000   // 10ms
) (
    input  wire       clk,
    input  wire       btn1_n,   // S1
    input  wire       btn2_n,   // S2
    output wire [5:0] led_n
);
    wire s1_press, s2_press;
    /* verilator lint_off PINCONNECTEMPTY */
    debounce #(.STABLE(DEBOUNCE)) u_s1 (.clk(clk), .btn_n(btn1_n), .pressed(), .press(s1_press));
    debounce #(.STABLE(DEBOUNCE)) u_s2 (.clk(clk), .btn_n(btn2_n), .pressed(), .press(s2_press));
    /* verilator lint_on PINCONNECTEMPTY */

    reg [5:0] count = 6'd0;
    always @(posedge clk) begin
        if (s2_press)      count <= 6'd0;
        else if (s1_press) count <= count + 1'b1;
    end

    assign led_n = ~count;
endmodule

`default_nettype wire
