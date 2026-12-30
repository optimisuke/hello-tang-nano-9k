// =============================================================================
// Step 04: PWM とステートマシン
//
// S1 を押すたびに状態が変わる:
//   OFF (消灯) → ON (点灯) → BREATHE (6 個そろってふわっと) → WAVE (波のように) → OFF ...
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module breathe_fsm #(
    parameter integer DEBOUNCE    = 270_000,   // 10ms
    parameter integer PHASE_STEP  = 105_000    // 明るさを 1 段階変える間隔 (512 段階で約 2 秒)
) (
    input  wire       clk,
    input  wire       btn1_n,
    output wire [5:0] led_n
);
    // ---- ボタン --------------------------------------------------------------
    wire s1_press;
    /* verilator lint_off PINCONNECTEMPTY */
    debounce #(.STABLE(DEBOUNCE)) u_s1 (.clk(clk), .btn_n(btn1_n), .pressed(), .press(s1_press));
    /* verilator lint_on PINCONNECTEMPTY */

    // ---- ステートマシン (FSM) ------------------------------------------------
    // 状態に名前をつける。数字を直接書くより読みやすく、間違いにくい。
    localparam [1:0] S_OFF     = 2'd0,
                     S_ON      = 2'd1,
                     S_BREATHE = 2'd2,
                     S_WAVE    = 2'd3;

    reg [1:0] state = S_OFF;

    // 状態遷移: 「今の状態」と「入力」から「次の状態」を決める
    always @(posedge clk) begin
        if (s1_press) begin
            case (state)
                S_OFF:     state <= S_ON;
                S_ON:      state <= S_BREATHE;
                S_BREATHE: state <= S_WAVE;
                S_WAVE:    state <= S_OFF;
                default:   state <= S_OFF;
            endcase
        end
    end

    // ---- 明るさの元になる位相 (0〜511 をぐるぐる回る) -------------------------
    wire step;
    tick #(.PERIOD(PHASE_STEP)) u_tick (.clk(clk), .tick(step));

    reg [8:0] phase = 9'd0;
    always @(posedge clk) if (step) phase <= phase + 1'b1;

    // 三角波: 位相 0〜255 で明るくなり、256〜511 で暗くなる
    function [7:0] triangle(input [8:0] p);
        triangle = p[8] ? ~p[7:0] : p[7:0];
    endfunction

    // 人の目は暗いところの変化に敏感なので、2 乗して「見た目の明るさ」を自然にする
    // (ガンマ補正の簡易版)。8bit × 8bit = 16bit の上位 8bit を使う。
    function [7:0] gamma(input [7:0] x);
        /* verilator lint_off UNUSEDSIGNAL */  // 下位 8bit は意図的に捨てている
        reg [15:0] sq;
        /* verilator lint_on UNUSEDSIGNAL */
        begin
            sq    = x * x;
            gamma = sq[15:8];
        end
    endfunction

    // ---- LED ごとの明るさを決めて PWM に渡す ---------------------------------
    genvar i;
    generate
        for (i = 0; i < 6; i = i + 1) begin : g_led
            // WAVE のときは LED ごとに位相を 1/6 ずつずらす (512 / 6 ≒ 85)
            wire [8:0] my_phase = (state == S_WAVE) ? phase + i * 9'd85 : phase;

            // 組み合わせ回路で状態ごとの出力を決める
            reg [7:0] duty;
            always @(*) begin
                case (state)
                    S_OFF:   duty = 8'd0;
                    S_ON:    duty = 8'd255;
                    default: duty = gamma(triangle(my_phase));
                endcase
            end

            wire on;
            pwm u_pwm (.clk(clk), .duty(duty), .out(on));
            assign led_n[i] = ~on;
        end
    endgenerate
endmodule

`default_nettype wire
