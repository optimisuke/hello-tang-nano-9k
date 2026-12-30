// =============================================================================
// led_patterns のテストベンチ
//
// STEP_PERIOD = 2 にして、LED が変わるたびに値を記録し、期待どおりか確かめる。
// =============================================================================
`timescale 1ns / 1ps

module tb_led_patterns;
    reg        clk = 0;
    wire [5:0] led_n;
    wire [5:0] led = ~led_n;   // 見やすいよう正論理に戻す
    always #18.5 clk = ~clk;

    led_patterns #(.STEP_PERIOD(2), .BOUNCES(2)) dut (.clk(clk), .led_n(led_n));

    integer errors = 0;
    integer i;
    reg [5:0] expected;

    // LED が次に変わるまで待って、期待値と比べる
    task expect_next(input [5:0] want);
        begin
            @(led);
            #1;
            if (led !== want) begin
                $display("FAIL t=%0t: led=%b (期待値 %b)", $time, led, want);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("tb_led_patterns.vcd");
        $dumpvars(0, tb_led_patterns);
        #1;   // 時刻 0 の初期化 (x → 000000) が終わるのを待つ

        // モード 0: 1, 2, ..., 63 と数える
        for (i = 1; i < 64; i = i + 1) expect_next(i[5:0]);
        // 63 の次はモード 1 へ。流れる LED が往復 (1 往復目)
        expect_next(6'b000001);
        expect_next(6'b000010);
        expect_next(6'b000100);
        expect_next(6'b001000);
        expect_next(6'b010000);
        expect_next(6'b100000);
        expect_next(6'b010000);
        expect_next(6'b001000);
        expect_next(6'b000100);
        expect_next(6'b000010);
        expect_next(6'b000001);
        // 2 往復目
        expect_next(6'b000010);
        expect_next(6'b000100);
        expect_next(6'b001000);
        expect_next(6'b010000);
        expect_next(6'b100000);
        expect_next(6'b010000);
        expect_next(6'b001000);
        expect_next(6'b000100);
        expect_next(6'b000010);
        expect_next(6'b000001);
        // BOUNCES=2 なのでモード 0 へ戻る (0 → 1 と数え始める)
        expect_next(6'b000000);
        expect_next(6'b000001);

        if (errors == 0) $display("PASS: パターンが期待どおりでした");
        else             $display("FAIL: %0d 個のエラー", errors);
        $finish;
    end

    // 無限ループ防止
    initial begin
        #100_000;
        $display("FAIL: タイムアウト");
        $finish;
    end
endmodule
