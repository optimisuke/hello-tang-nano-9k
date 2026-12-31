// =============================================================================
// Step 08 のテストベンチ
//
// CPU を 4 個並べて、それぞれに別のプログラムを入れて動かす。
//   u_test : test.s     全部の命令を試す。out で出た値の並びを期待値と比べる
//   u_fib  : fib.s      フィボナッチ (待ち時間を短くしたもの)
//   u_cnt  : counter.s  カウンタ。in (S1) で止まるか、リセットで最初に戻るか
//   u_top  : トップ回路  LED とボタン (S2 でリセット) のつながり
//
// プログラムのファイルは build/ にある (シミュレーションは build/ の中で実行される)。
// =============================================================================
`timescale 1ns / 1ps

module tb_mini_cpu;
    reg clk = 0;
    always #18.5 clk = ~clk;

    integer errors = 0;

    // =========================================================================
    // 1. 全命令テスト
    // =========================================================================
    wire [7:0] t_out;
    wire       t_valid, t_halted;
    mini_cpu #(.PROGRAM("test.hex")) u_test (
        .clk(clk), .rst(1'b0), .in_data(8'd2),
        .out_data(t_out), .out_valid(t_valid), .halted(t_halted));

    // test.s の「->」の値と同じ並び
    localparam integer N_TEST = 18;
    reg [7:0] t_expect [0:N_TEST-1];
    initial begin
        t_expect[0]  = 107; t_expect[1]  = 93;  t_expect[2]  = 163; t_expect[3]  = 4;
        t_expect[4]  = 103; t_expect[5]  = 99;  t_expect[6]  = 56;  t_expect[7]  = 30;
        t_expect[8]  = 254; t_expect[9]  = 1;   t_expect[10] = 0;   t_expect[11] = 99;
        t_expect[12] = 131; t_expect[13] = 0;   t_expect[14] = 100; t_expect[15] = 5;
        t_expect[16] = 2;   t_expect[17] = 170;
    end

    integer t_count = 0;
    always @(posedge clk) if (t_valid) begin
        if (t_count >= N_TEST)
            begin errors = errors + 1; $display("FAIL: test.s: 余分な out (%0d)", t_out); end
        else if (t_out !== t_expect[t_count])
            begin errors = errors + 1; $display("FAIL: test.s: %0d 個目の out = %0d (期待値 %0d)", t_count, t_out, t_expect[t_count]); end
        t_count = t_count + 1;
    end

    task test_all_instructions;
        begin
            wait (t_halted);
            repeat (10) @(posedge clk);       // halt の後に何も出ないことも確かめる
            if (t_count != N_TEST) begin
                errors = errors + 1;
                $display("FAIL: test.s: out が %0d 個 (期待値 %0d)", t_count, N_TEST);
            end else
                $display("ok   test.s: 全命令の結果 %0d 個が期待どおり、halt で停止", N_TEST);
        end
    endtask

    // =========================================================================
    // 2. フィボナッチ
    // =========================================================================
    wire [7:0] f_out;
    wire       f_valid;
    /* verilator lint_off PINCONNECTEMPTY */
    mini_cpu #(.PROGRAM("fib_sim.hex")) u_fib (
        .clk(clk), .rst(1'b0), .in_data(8'd0),
        .out_data(f_out), .out_valid(f_valid), .halted());
    /* verilator lint_on PINCONNECTEMPTY */

    integer f_count = 0, f_bad = 0;
    reg [7:0] fa = 0, fb = 1, fc;           // 期待値: 1, 1, 2, 3, 5, ...
    always @(posedge clk) if (f_valid && f_count < 20) begin
        if (f_out !== fb) begin
            f_bad = f_bad + 1;
            $display("FAIL: fib.s: %0d 個目 = %0d (期待値 %0d)", f_count, f_out, fb);
        end
        fc = fa + fb; fa = fb; fb = fc;
        f_count = f_count + 1;
    end

    task test_fib;
        begin
            wait (f_count == 20);
            if (f_bad == 0) $display("ok   fib.s: 1, 1, 2, 3, 5, 8, ... を 20 個正しく計算");
            errors = errors + f_bad;
        end
    endtask

    // =========================================================================
    // 3. カウンタ (in 命令とリセット)
    // =========================================================================
    reg        c_rst = 0;
    reg  [7:0] c_in = 0;
    wire [7:0] c_out;
    wire       c_valid;
    /* verilator lint_off PINCONNECTEMPTY */
    mini_cpu #(.PROGRAM("counter_sim.hex")) u_cnt (
        .clk(clk), .rst(c_rst), .in_data(c_in),
        .out_data(c_out), .out_valid(c_valid), .halted());
    /* verilator lint_on PINCONNECTEMPTY */

    // 次の out を待って、値を返す
    task c_next(output [7:0] v);
        begin
            @(posedge clk);
            while (!c_valid) @(posedge clk);
            v = c_out;
        end
    endtask

    task c_expect(input [7:0] want, input string what);
        reg [7:0] v;
        begin
            c_next(v);
            if (v !== want) begin
                errors = errors + 1;
                $display("FAIL: counter.s: %0s: out = %0d (期待値 %0d)", what, v, want);
            end
        end
    endtask

    task test_counter;
        integer n, e0;
        begin
            e0 = errors;
            for (n = 0; n < 5; n = n + 1) c_expect(n, "数える");
            // 4 を表示した直後に S1 を押す。プログラムは「表示 → ボタンを読む → 押されていなければ +1」
            // の順なので、次にボタンを読んだときに押されていると判断して、4 のまま止まる
            c_in = 8'd1;
            c_expect(4, "S1 を押している間");
            c_expect(4, "S1 を押している間");
            c_expect(4, "S1 を押している間");
            c_in = 8'd0;                              // 離す → また数える
            c_expect(5, "S1 を離した後");
            c_expect(6, "S1 を離した後");
            @(posedge clk); c_rst = 1; @(posedge clk); c_rst = 0;   // リセット
            c_expect(0, "リセット後");
            c_expect(1, "リセット後");
            if (errors == e0) $display("ok   counter.s: 数える、S1 (in) で止まる、リセットで 0 から");
        end
    endtask

    // =========================================================================
    // 4. トップ回路 (LED とボタン)
    // =========================================================================
    reg  btn1_n = 1, btn2_n = 1;
    wire [5:0] led_n;
    mini_cpu_top #(.PROGRAM("counter_sim.hex"), .DEBOUNCE(4)) u_top (
        .clk(clk), .btn1_n(btn1_n), .btn2_n(btn2_n), .led_n(led_n));

    task test_top;
        begin
            wait (~led_n == 6'd3);                    // LED に 3 まで出るのを待つ
            // S2 でリセット。リセット後の最初の out は数クロックで出てしまう (ボタンを離す前に出る)
            // ので、ボタンを押すのと並行して、リセットがかかった瞬間から見張る
            fork
                begin btn2_n = 0; repeat (20) @(posedge clk); btn2_n = 1; end
                begin
                    @(posedge u_top.s2_press);
                    @(posedge clk);
                    while (!u_top.u_cpu.out_valid) @(posedge clk);
                    #1;
                end
            join_any
            if (~led_n !== 6'd0) begin
                errors = errors + 1;
                $display("FAIL: トップ: S2 の後の LED = %0d (期待値 0)", ~led_n);
            end else
                $display("ok   トップ: LED に out の値が出る、S2 で最初から");
        end
    endtask

    // =========================================================================
    initial begin
        $dumpfile("tb_mini_cpu.vcd");
        $dumpvars(1, tb_mini_cpu);
        $dumpvars(1, u_test);
        $dumpvars(1, u_fib);

        fork
            test_all_instructions;
            test_fib;
            test_counter;
            test_top;
        join

        if (errors == 0) $display("PASS: ミニ CPU のテストが通りました");
        else             $display("FAIL: %0d 個のエラー", errors);
        $finish;
    end

    initial begin #(37 * 3_000_000); $display("FAIL: タイムアウト"); $finish; end
endmodule
