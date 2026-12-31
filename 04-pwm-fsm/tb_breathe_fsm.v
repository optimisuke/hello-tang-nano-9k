// =============================================================================
// breathe_fsm のテストベンチ
//
//  1. PWM 単体: duty に応じて 256 クロック中の 1 の数が正しいか
//  2. FSM: ボタンを押すたびに OFF → ON → BREATHE → WAVE → OFF と進むか
//  3. 明るさ: BREATHE では 6 個そろい、WAVE では位相がずれているか
//     (ここは波形を眺める用に、明るさの 1 周期分ずつ長めに動かす)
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
    // PHASE_STEP = 256: PWM 1 周期 (256 クロック) ごとに明るさが 1 段階変わる。
    // 明るさの 1 周期 = 512 段階 × 256 クロック ≒ 4.8ms (実機は約 2 秒)
    localparam integer PHASE_STEP = 256;
    localparam integer CYCLE = 512 * PHASE_STEP;
    breathe_fsm #(.DEBOUNCE(4), .PHASE_STEP(PHASE_STEP)) dut (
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

    // 6 個の LED の duty がそろっているか (want_differ=0) / ずれているか (=1) を
    // 明るさ 1 周期の中で何回か調べる
    task check_duties(input want_differ);
        integer k, differ;
        begin
            differ = 0;
            for (k = 0; k < 8; k = k + 1) begin
                repeat (CYCLE / 8) @(posedge clk);
                if (dut.g_led[0].duty !== dut.g_led[1].duty ||
                    dut.g_led[0].duty !== dut.g_led[3].duty ||
                    dut.g_led[0].duty !== dut.g_led[5].duty) differ = differ + 1;
            end
            // 注意: $display で "? :" を使って長さの違う文字列を選ぶと、
            //       短い方に合わせて切られて文字化けする。if で分けて書く。
            if (want_differ && differ != 8) begin
                $display("FAIL: WAVE なのに duty がそろっている (8 回中 %0d 回だけずれていた)", differ);
                errors = errors + 1;
            end else if (!want_differ && differ != 0) begin
                $display("FAIL: BREATHE なのに duty がずれている (8 回中 %0d 回)", differ);
                errors = errors + 1;
            end else if (want_differ)
                $display("ok   6 個の duty がずれている (波)");
            else
                $display("ok   6 個の duty がそろっている (呼吸)");
        end
    endtask

    initial begin
        $dumpfile("tb_breathe_fsm.vcd");
        // 全部記録すると PWM のカウンタが毎クロック変わって 60MB 超になるので、
        // 見たい信号の階層だけを記録する (数字 1 = その階層の信号だけ、下の階層は含めない)
        $dumpvars(1, tb_breathe_fsm);        // テストベンチ直下
        $dumpvars(1, dut);                   // FSM (state, phase など)
        // generate の階層 (g_led[i]) は丸ごと指定すると iverilog が落ちるので、信号を個別に指定する
        $dumpvars(0, dut.g_led[0].duty, dut.g_led[1].duty, dut.g_led[2].duty,
                     dut.g_led[3].duty, dut.g_led[4].duty, dut.g_led[5].duty);   // LED ごとの明るさ
        $dumpvars(0, dut.g_led[0].on, dut.g_led[1].on, dut.g_led[2].on,
                     dut.g_led[3].on, dut.g_led[4].on, dut.g_led[5].on);         // LED ごとの PWM 出力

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

        // ---------------- 3. 明るさの確認 (波形を見る用) ----------------
        press; press; check_state(2, "BREATHE");
        check_duties(0);
        repeat (CYCLE) @(posedge clk);
        press; check_state(3, "WAVE");
        check_duties(1);
        repeat (CYCLE) @(posedge clk);

        if (errors == 0) $display("PASS: PWM と FSM が期待どおりでした");
        else             $display("FAIL: %0d 個のエラー", errors);
        $finish;
    end
endmodule
