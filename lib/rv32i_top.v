// =============================================================================
// rv32i_top: RISC-V (RV32I) CPU のトップ (Step 09 / 10 で使う)
//
//   LED : 0x1000_0000 に書き込んだ値
//   S1  : 0x1000_0004 で読める
//   S2  : CPU をリセット
//
// 実行するプログラムは make のときに選ぶ: make load PROG=counter
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module rv32i_top #(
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

    wire [5:0] led;
    /* verilator lint_off UNUSEDSIGNAL */   // デバッグ出力と停止の印は、実機では使わない
    wire [31:0] dbg_data;
    wire        dbg_valid, halted, illegal;
    /* verilator lint_on UNUSEDSIGNAL */

    rv32i_soc #(.PROGRAM(PROGRAM)) u_soc (
        .clk(clk), .rst(s2_press), .btn1(s1_pressed), .led(led),
        .dbg_data(dbg_data), .dbg_valid(dbg_valid), .halted(halted), .illegal(illegal));

    assign led_n = ~led;
endmodule

`default_nettype wire
