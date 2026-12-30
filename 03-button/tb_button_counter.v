// =============================================================================
// button_counter のテストベンチ
//
// 「ガチャガチャ揺れながら押される」ボタンを再現して、
// 1 回押したら 1 だけ増えることを確かめる。
// =============================================================================
`timescale 1ns / 1ps

module tb_button_counter;
    reg  clk = 0;
    reg  btn1_n = 1, btn2_n = 1;   // 離している = 1
    wire [5:0] led_n;
    wire [5:0] count = ~led_n;
    always #18.5 clk = ~clk;

    // DEBOUNCE = 20 クロックにして短く
    button_counter #(.DEBOUNCE(20)) dut (
        .clk(clk), .btn1_n(btn1_n), .btn2_n(btn2_n), .led_n(led_n));

    integer errors = 0;

    // ボタン番号 (1 or 2) の入力を変える
    task set_btn(input integer which, input reg value);
        begin
            if (which == 1) btn1_n = value;
            else            btn2_n = value;
        end
    endtask

    // チャタリング付きで押して離す
    // 注意: task の inout 引数は task 終了時にまとめて書き戻されるので、
    //       途中の変化を外に見せたいときは使えない。番号で指定している。
    task bouncy_press(input integer which);
        integer k;
        begin
            for (k = 0; k < 5; k = k + 1) begin   // 押し始めに 5 回揺れる
                set_btn(which, 0); #(37 * 3);
                set_btn(which, 1); #(37 * 2);
            end
            set_btn(which, 0); #(37 * 100);        // しっかり押している
            for (k = 0; k < 5; k = k + 1) begin   // 離すときも揺れる
                set_btn(which, 1); #(37 * 3);
                set_btn(which, 0); #(37 * 2);
            end
            set_btn(which, 1); #(37 * 100);        // 離した
        end
    endtask

    task check(input [5:0] want);
        begin
            if (count !== want) begin
                $display("FAIL t=%0t: count=%0d (期待値 %0d)", $time, count, want);
                errors = errors + 1;
            end else begin
                $display("ok   t=%0t: count=%0d", $time, count);
            end
        end
    endtask

    initial begin
        $dumpfile("tb_button_counter.vcd");
        $dumpvars(0, tb_button_counter);
        #(37 * 10);
        check(0);
        bouncy_press(1); check(1);
        bouncy_press(1); check(2);
        bouncy_press(1); check(3);
        bouncy_press(2); check(0);   // リセット
        bouncy_press(1); check(1);

        // 短いノイズ (DEBOUNCE より短い) は無視されるはず
        btn1_n = 0; #(37 * 10); btn1_n = 1; #(37 * 100);
        check(1);

        if (errors == 0) $display("PASS: チャタリングがあっても 1 回ずつ数えられました");
        else             $display("FAIL: %0d 個のエラー", errors);
        $finish;
    end
endmodule
