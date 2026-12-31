// =============================================================================
// Step 09 のテストベンチ
//
//   u_test : test.S     RV32I の全命令。テスト番号が 1 から順に全部届くか
//   u_ill  : illegal.S  知らない命令 (0x0000_0000) で illegal = 1 で止まるか
//   u_top  : counter.S  トップ回路。LED が数える、S1 で止まる、S2 で 0 から
//
// プログラムのファイルは build/ にある (シミュレーションは build/ の中で実行される)。
// =============================================================================
`timescale 1ns / 1ps

module tb_rv32i;
    reg clk = 0;
    always #18.5 clk = ~clk;

    integer errors = 0;

    // =========================================================================
    // 1. 全命令テスト
    // =========================================================================
    wire [31:0] t_dbg;
    wire        t_valid, t_halted, t_illegal;
    /* verilator lint_off PINCONNECTEMPTY */
    rv32i_soc #(.PROGRAM("test.hex")) u_test (
        .clk(clk), .rst(1'b0), .btn1(1'b0), .uart_rx(1'b1), .uart_tx(), .led(),
        .dbg_data(t_dbg), .dbg_valid(t_valid), .halted(t_halted), .illegal(t_illegal));
    /* verilator lint_on PINCONNECTEMPTY */

    integer t_next = 1;        // 次に届くはずのテスト番号
    reg     t_done = 0;
    always @(posedge clk) begin
        if (t_valid) begin
            if (t_dbg[31:16] == 16'h900D) begin
                if (t_dbg[15:0] != t_next - 1) begin
                    $display("FAIL: test.S: 完了の印のテスト数 %0d と、届いた数 %0d が違う", t_dbg[15:0], t_next - 1);
                    errors = errors + 1;
                end
                t_done <= 1;
            end else if (t_dbg[31:16] == 16'hBAD0) begin
                $display("FAIL: test.S: テスト %0d が失敗 (build/test.dis で、%0d 番目の CHECK を探す)",
                         t_dbg[15:0], t_dbg[15:0]);
                errors = errors + 1;
                t_done <= 1;
            end else if (t_dbg != t_next) begin
                $display("FAIL: test.S: テスト %0d の次に %0d が届いた (飛ばされた / 2 回通った)", t_next - 1, t_dbg);
                errors = errors + 1;
                t_next = t_dbg + 1;
            end else
                t_next = t_next + 1;
        end
    end

    // 命令の数とクロック数を数える (1 命令あたり何クロックか)
    integer t_cycles = 0, t_instrs = 0;
    always @(posedge clk) if (!t_done) begin
        t_cycles = t_cycles + 1;
        if (u_test.u_core.state == 3'd1) t_instrs = t_instrs + 1;   // DECODE に入った回数
    end

    task test_all;
        integer e0;
        begin
            e0 = errors;
            wait (t_done);
            repeat (5) @(posedge clk);
            if (!t_halted || t_illegal) begin
                $display("FAIL: test.S: 最後に ecall で止まっていない (halted=%b illegal=%b)", t_halted, t_illegal);
                errors = errors + 1;
            end
            if (errors == e0)
                $display("ok   test.S: %0d 個のテストが順番に全部通った (%0d 命令 / %0d クロック = 1 命令 %0.2f クロック)",
                         t_next - 1, t_instrs, t_cycles, 1.0 * t_cycles / t_instrs);
        end
    endtask

    // =========================================================================
    // 2. 知らない命令
    // =========================================================================
    wire [31:0] i_dbg;
    wire        i_valid, i_halted, i_illegal;
    /* verilator lint_off PINCONNECTEMPTY */
    rv32i_soc #(.PROGRAM("illegal.hex")) u_ill (
        .clk(clk), .rst(1'b0), .btn1(1'b0), .uart_rx(1'b1), .uart_tx(), .led(),
        .dbg_data(i_dbg), .dbg_valid(i_valid), .halted(i_halted), .illegal(i_illegal));
    /* verilator lint_on PINCONNECTEMPTY */

    integer i_count = 0;
    always @(posedge clk) if (i_valid) i_count = i_count + 1;

    task test_illegal;
        integer e0;
        begin
            e0 = errors;
            repeat (200) @(posedge clk);
            if (!i_halted || !i_illegal) begin
                $display("FAIL: illegal.S: 止まっていない、または illegal が 0 (halted=%b illegal=%b)", i_halted, i_illegal);
                errors = errors + 1;
            end
            if (i_count != 1 || i_dbg != 1) begin
                $display("FAIL: illegal.S: 出力は 1 が 1 回のはず (回数 %0d、最後の値 %0d)", i_count, i_dbg);
                errors = errors + 1;
            end
            if (u_ill.u_core.pc != 32'h40) begin
                $display("FAIL: illegal.S: 止まった番地は 0x40 のはず (0x%08h)", u_ill.u_core.pc);
                errors = errors + 1;
            end
            if (errors == e0) $display("ok   illegal.S: 知らない命令 (0x40 番地) で illegal = 1 で止まった");
        end
    endtask

    // =========================================================================
    // 3. トップ回路 (counter.S、待ち時間を短くしたもの)
    // =========================================================================
    reg  btn1_n = 1, btn2_n = 1;
    wire [5:0] led_n;
    rv32i_top #(.PROGRAM("counter_sim.hex"), .DEBOUNCE(20)) u_top (
        .clk(clk), .btn1_n(btn1_n), .btn2_n(btn2_n), .led_n(led_n),
        .uart_rx(1'b1), .uart_tx());

    wire [5:0] led = ~led_n;

    // LED に新しい値が書き込まれるのを待つ (同じ値の書き込みも 1 回と数える)
    wire led_write = u_top.u_soc.io_write && (u_top.u_soc.mem_addr[3:2] == 2'd0);
    task expect_led(input integer value, input string what);
        begin
            @(posedge clk); while (!led_write) @(posedge clk);
            @(posedge clk); #1;
            if (led !== value) begin
                $display("FAIL: トップ: %s: LED = %0d (期待値 %0d)", what, led, value);
                errors = errors + 1;
            end
        end
    endtask

    task test_top;
        integer n, e0;
        begin
            e0 = errors;
            for (n = 0; n < 4; n = n + 1) expect_led(n, "数える");
            // 3 を表示した直後に S1 を押す。
            // ボタンが CPU に伝わるまで (同期化 + デバウンス) 約 23 クロックかかるが、プログラムは表示の
            // 4 クロック後に S1 を読む。なので、この回はまだ「離している」と読んで +1 し、4 で止まる。
            // (1 周は約 90 クロックなので、次の回には押したのが伝わっている)
            btn1_n = 0;
            repeat (3) expect_led(4, "S1 を押している間");
            btn1_n = 1;                          // 離すときも同じで、1 回遅れて動き出す
            expect_led(4, "S1 を離した直後");
            expect_led(5, "S1 を離した後");
            expect_led(6, "S1 を離した後");
            // S2 でリセット → 0 から
            btn2_n = 0;
            @(posedge u_top.s2_press);
            expect_led(0, "S2 でリセットした後");
            btn2_n = 1;
            expect_led(1, "リセットの後");
            if (errors == e0) $display("ok   トップ: LED が数える、S1 で止まる、S2 で 0 から");
        end
    endtask

    // =========================================================================
    initial begin
        $dumpfile("tb_rv32i.vcd");
        $dumpvars(0, tb_rv32i);
        fork
            test_all;
            test_illegal;
            test_top;
        join
        if (errors == 0) $display("PASS: RISC-V (RV32I) CPU のテストが通りました");
        else             $display("FAIL: %0d 個のエラー", errors);
        $finish;
    end

    initial begin
        #(37 * 200_000);
        $display("FAIL: タイムアウト");
        $finish;
    end
endmodule
