// =============================================================================
// Step 08: 超ミニ 8 ビット CPU (トップ)
//
//   LED : out 命令で出した値の下位 6 ビット
//   S1  : in 命令で読める (押していると bit0 = 1)
//   S2  : CPU をリセット (プログラムを最初から実行し直す)
//
// 実行するプログラムは make のときに選ぶ: make load PROG=fib
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module mini_cpu_top #(
    parameter PROGRAM          = "build/program.hex",
    parameter integer DEBOUNCE = 270_000
) (
    input  wire       clk,
    input  wire       btn1_n,
    input  wire       btn2_n,
    output wire [5:0] led_n
);
    wire s1_pressed, s2_press;
    /* verilator lint_off PINCONNECTEMPTY */
    debounce #(.STABLE(DEBOUNCE)) u_s1 (.clk(clk), .btn_n(btn1_n), .pressed(s1_pressed), .press());
    debounce #(.STABLE(DEBOUNCE)) u_s2 (.clk(clk), .btn_n(btn2_n), .pressed(), .press(s2_press));
    /* verilator lint_on PINCONNECTEMPTY */

    /* verilator lint_off UNUSEDSIGNAL */   // LED は 6 個なので out_data の上位 2 ビットは使わない。
    wire [7:0] out_data;                    // out_valid と halted も今は使っていない
    wire       out_valid, halted;
    /* verilator lint_on UNUSEDSIGNAL */

    mini_cpu #(.PROGRAM(PROGRAM)) u_cpu (
        .clk(clk), .rst(s2_press),
        .in_data({7'd0, s1_pressed}),
        .out_data(out_data), .out_valid(out_valid), .halted(halted));

    assign led_n = ~out_data[5:0];
endmodule

`default_nettype wire
