// =============================================================================
// blink のテストベンチ
//
// テストベンチは「実機の代わりにクロックを入れて、出力を観察する」ための
// 合成しない Verilog。ここでは HALF_PERIOD を 5 にして短時間で確認する。
// =============================================================================
`timescale 1ns / 1ps

module tb_blink;
    reg        clk = 0;
    wire [5:0] led_n;

    // 27MHz ≒ 周期 37ns。半周期ごとに反転してクロックを作る
    always #18.5 clk = ~clk;

    blink #(.HALF_PERIOD(5)) dut (.clk(clk), .led_n(led_n));

    integer toggles = 0;
    reg [5:0] prev;

    initial begin
        $dumpfile("tb_blink.vcd");   // 波形ファイル
        $dumpvars(0, tb_blink);

        #1;              // 時刻 0 の初期化が終わるのを待ってから覚える
        prev = led_n;
        repeat (50) begin
            @(posedge clk); #1;
            if (led_n !== prev) begin   // !== は x (不定) も区別して比べる
                toggles = toggles + 1;
                $display("t=%0t ns: led_n = %b", $time, led_n);
                prev = led_n;
            end
        end

        // 50 クロック ÷ 5 クロックごと = 10 回反転するはず
        if (toggles == 10) $display("PASS: %0d 回反転しました", toggles);
        else               $display("FAIL: 反転回数 %0d (期待値 10)", toggles);
        $finish;
    end
endmodule
