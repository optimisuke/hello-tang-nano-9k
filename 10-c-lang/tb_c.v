// =============================================================================
// Step 10 のテストベンチ
//
//   u_test : test.c  C 言語のいろいろな機能。テスト番号が 1 から順に全部届くか
//   u_top  : main.c  トップ回路。流れる LED、S1 で速くなる、S2 で最初から
//
// プログラムのファイルは build/ にある (シミュレーションは build/ の中で実行される)。
// =============================================================================
`timescale 1ns / 1ps

module tb_c;
    reg clk = 0;
    always #18.5 clk = ~clk;

    integer errors = 0;

    // =========================================================================
    // 1. C 言語のテスト
    // =========================================================================
    wire [31:0] t_dbg;
    wire        t_valid, t_halted, t_illegal;
    /* verilator lint_off PINCONNECTEMPTY */
    rv32i_soc #(.PROGRAM("test.hex")) u_test (
        .clk(clk), .rst(1'b0), .btn1(1'b0), .uart_rx(1'b1), .uart_tx(), .led(),
        .dbg_data(t_dbg), .dbg_valid(t_valid), .halted(t_halted), .illegal(t_illegal));
    /* verilator lint_on PINCONNECTEMPTY */

    localparam integer N_TEST = 23;    // test.c の check() の数
    integer t_next = 1;
    reg     t_done = 0;
    always @(posedge clk) begin
        if (t_valid) begin
            if (t_dbg[31:16] == 16'h900D) begin
                if (t_dbg[15:0] != N_TEST || t_next - 1 != N_TEST) begin
                    $display("FAIL: test.c: テストの数が違う (完了の印 %0d、届いた数 %0d、期待 %0d)",
                             t_dbg[15:0], t_next - 1, N_TEST);
                    errors = errors + 1;
                end
                t_done <= 1;
            end else if (t_dbg[31:16] == 16'hBAD0) begin
                $display("FAIL: test.c: テスト %0d が失敗 (test.c の %0d 番目の check)", t_dbg[15:0], t_dbg[15:0]);
                errors = errors + 1;
                t_done <= 1;
            end else if (t_dbg != t_next) begin
                $display("FAIL: test.c: テスト %0d の次に %0d が届いた", t_next - 1, t_dbg);
                errors = errors + 1;
                t_next = t_dbg + 1;
            end else
                t_next = t_next + 1;
        end
    end

    integer t_cycles = 0;
    always @(posedge clk) if (!t_done) t_cycles = t_cycles + 1;

    task test_c;
        integer e0;
        begin
            e0 = errors;
            wait (t_done);
            // 完了の印を書いた後、main は退避したレジスタをスタックから戻して ret し、
            // crt_main が ecall を実行する。それまで少しかかるので、最大 2000 クロック待つ
            begin : wait_halt
                integer n;
                for (n = 0; n < 2000 && !t_halted; n = n + 1) @(posedge clk);
            end
            if (!t_halted || t_illegal) begin
                $display("FAIL: test.c: main から戻った後、ecall で止まっていない (halted=%b illegal=%b)",
                         t_halted, t_illegal);
                errors = errors + 1;
            end
            if (errors == e0)
                $display("ok   test.c: %0d 個のテストが全部通り、main から戻って止まった (%0d クロック)",
                         N_TEST, t_cycles);
        end
    endtask

    // =========================================================================
    // 2. トップ回路 (main.c、待ち時間を短くしたもの)
    // =========================================================================
    reg  btn1_n = 1, btn2_n = 1;
    wire [5:0] led_n;
    rv32i_top #(.PROGRAM("main_sim.hex"), .DEBOUNCE(4)) u_top (
        .clk(clk), .btn1_n(btn1_n), .btn2_n(btn2_n), .led_n(led_n),
        .uart_rx(1'b1), .uart_tx());
    wire [5:0] led = ~led_n;

    // LED への書き込みを待ち、書き込みの間隔 (クロック数) を測る
    wire    led_write = u_top.u_soc.io_write && (u_top.u_soc.mem_addr[3:2] == 2'd0);
    integer last_write = 0, interval = 0, now = 0;
    always @(posedge clk) now = now + 1;

    task expect_led(input integer value, input string what);
        begin
            @(posedge clk); while (!led_write) @(posedge clk);
            interval = now - last_write; last_write = now;
            @(posedge clk); #1;
            if (led !== value) begin
                $display("FAIL: トップ: %s: LED = %b (期待値 %b)", what, led, value[5:0]);
                errors = errors + 1;
            end
        end
    endtask

    task test_top;
        integer i, e0, slow, fast;
        begin
            e0 = errors;
            // 往復: 1, 2, 4, 8, 16, 32, 16, 8, 4, 2, 1, 2
            for (i = 0; i < 6; i = i + 1) expect_led(1 << i, "左へ流れる");
            for (i = 4; i >= 0; i = i - 1) expect_led(1 << i, "右へ戻る");
            slow = interval;
            expect_led(2, "端で折り返す");
            // S1 を押すと速くなる (1 コマ分は押す前の速さが残る)
            btn1_n = 0;
            expect_led(4, "S1 を押している");
            expect_led(8, "S1 を押している");
            expect_led(16, "S1 を押している");
            fast = interval;
            btn1_n = 1;
            if (!(fast < slow)) begin
                $display("FAIL: トップ: S1 で速くなっていない (1 コマ %0d → %0d クロック)", slow, fast);
                errors = errors + 1;
            end
            // S2 でリセット → また 1 から
            btn2_n = 0;
            @(posedge u_top.s2_press);
            expect_led(1, "S2 でリセットした後");
            btn2_n = 1;
            expect_led(2, "リセットの後");
            if (errors == e0)
                $display("ok   トップ: LED が往復する、S1 で速くなる (1 コマ %0d → %0d クロック)、S2 で最初から",
                         slow, fast);
        end
    endtask

    // =========================================================================
    initial begin
        $dumpfile("tb_c.vcd");
        $dumpvars(0, tb_c);
        fork
            test_c;
            test_top;
        join
        if (errors == 0) $display("PASS: C 言語のプログラムが自作の RISC-V CPU で動きました");
        else             $display("FAIL: %0d 個のエラー", errors);
        $finish;
    end

    initial begin
        #(37 * 2_000_000);
        $display("FAIL: タイムアウト");
        $finish;
    end
endmodule
