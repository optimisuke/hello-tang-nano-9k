// =============================================================================
// breathe_fsm のテストベンチ
//
//  1. PWM 単体: duty に応じて 256 クロック中の 1 の数が正しいか
//  2. FSM: ボタンを押すたびに OFF → ON → BREATHE → WAVE → OFF と進むか
// =============================================================================
`timescale 1ns / 1ps

module tb_breathe_fsm;
    reg  clk = 0;
    always #18.5 clk = ~clk;

    integer errors = 0;

    // ---------------- 1. PWM 単体テスト ----------------
    reg  [7:0] duty = 0;
    wire       pwm_out;
    pwm u_pwm (.clk(clk), .duty(duty), .out(pwm_out));

    task check_duty(input [7:0] d);
        integer k, highs;
        begin
            duty = d;
            repeat (300) @(posedge clk);   // 前の duty の影響が抜けるまで待つ
            highs = 0;
            for (k = 0; k < 256; k = k + 1) begin
                @(posedge clk); #1;
                if (pwm_out) highs = highs + 1;
            end
            if (highs !== d) begin
                $display("FAIL: duty=%0d なのに 1 が %0d 回", d, highs);
                errors = errors + 1;
            end else
                $display("ok   PWM duty=%3d → 256 クロック中 %3d 回 1", d, highs);
        end
    endtask

    // ---------------- 2. FSM テスト ----------------
    reg  btn1_n = 1;
    wire [5:0] led_n;
    breathe_fsm #(.DEBOUNCE(4), .PHASE_STEP(2)) dut (
        .clk(clk), .btn1_n(btn1_n), .led_n(led_n));

    task press;
        begin
            btn1_n = 0; repeat (20) @(posedge clk);
            btn1_n = 1; repeat (20) @(posedge clk);
        end
    endtask

    task check_state(input [1:0] want, input [8*8-1:0] name);
        begin
            if (dut.state !== want) begin   // 階層参照: テストベンチから内部信号を覗ける
                $display("FAIL: state=%0d (期待値 %0s)", dut.state, name);
                errors = errors + 1;
            end else
                $display("ok   FSM state = %0s", name);
        end
    endtask

    initial begin
        $dumpfile("tb_breathe_fsm.vcd");
        $dumpvars(0, tb_breathe_fsm);

        check_duty(0);
        check_duty(1);
        check_duty(64);
        check_duty(128);
        check_duty(255);

        check_state(0, "OFF");
        repeat (600) @(posedge clk);
        if (led_n !== 6'b111111) begin $display("FAIL: OFF なのに点灯"); errors = errors + 1; end

        press; check_state(1, "ON");
        press; check_state(2, "BREATHE");
        press; check_state(3, "WAVE");
        press; check_state(0, "OFF");

        if (errors == 0) $display("PASS: PWM と FSM が期待どおりでした");
        else             $display("FAIL: %0d 個のエラー", errors);
        $finish;
    end
endmodule
