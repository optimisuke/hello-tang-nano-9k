// =============================================================================
// Step 11 のテストベンチ
//
//   u_soc : test.c   printf の書式、長い行 (送信 FIFO より長い)、1 行入力 (Backspace、入りきらない入力)
//   u_top : hello.c  トップ回路。UART のピンから最初のあいさつが出るか、S2 でまた最初から出るか
//
// CPU が UART のピンから送ってきた文字は、テストベンチの uart_rx で受け取って、
// 期待する文字列と 1 バイトずつ比べる。キーボードの代わりに、テストベンチが UART のピンへ文字を送る。
// シミュレーションを速くするため、UART は 1 ビット 8 クロックにしている (実機は 234)。
// =============================================================================
`timescale 1ns / 1ps

module tb_uart_printf;
    reg clk = 0;
    always #18.5 clk = ~clk;

    localparam integer BIT = 8;        // UART の 1 ビットのクロック数
    string  CRLF = "\015\n";      // localparam string は iverilog で長さがずれるので、普通の変数にする
    // エラーの数は、テストごとに数える (2 つのテストを同時に動かすので、1 つの変数だと
    // 片方の失敗で、もう片方の ok が出なくなる)
    integer err_c = 0, err_top = 0;

    // =========================================================================
    // 1. test.c
    // =========================================================================
    reg  host_tx = 1'b1;               // テストベンチ → CPU
    wire cpu_tx;                       // CPU → テストベンチ
    wire halted, illegal;
    /* verilator lint_off PINCONNECTEMPTY */
    rv32i_soc #(.PROGRAM("test.hex"), .CLKS_PER_BIT(BIT)) u_soc (
        .clk(clk), .rst(1'b0), .btn1(1'b0), .uart_rx(host_tx), .uart_tx(cpu_tx), .led(),
        .dbg_data(), .dbg_valid(), .halted(halted), .illegal(illegal));
    /* verilator lint_on PINCONNECTEMPTY */

    // CPU が送ってきた文字を受け取ってためる
    wire [7:0] rx_data;
    wire       rx_valid;
    uart_rx #(.CLKS_PER_BIT(BIT)) u_host_rx (.clk(clk), .rx(cpu_tx), .data(rx_data), .valid(rx_valid));
    reg [7:0] got [0:4095];
    integer   n_got = 0;
    always @(posedge clk) if (rx_valid) begin got[n_got] = rx_data; n_got = n_got + 1; end

    // テストベンチから CPU へ 1 バイト送る (8N1)
    task send_byte(input [7:0] b);
        integer i;
        begin
            host_tx = 0; repeat (BIT) @(posedge clk);                       // スタートビット
            for (i = 0; i < 8; i = i + 1) begin host_tx = b[i]; repeat (BIT) @(posedge clk); end
            host_tx = 1; repeat (BIT) @(posedge clk);                       // ストップビット
        end
    endtask
    task send_str(input string s);
        integer i;
        for (i = 0; i < s.len(); i = i + 1) send_byte(s[i]);
    endtask

    // 期待する出力。入力を送る前に、ここまで出ているはずの位置まで待つ
    string expect_all = "";
    task wait_output(input string part);
        begin
            expect_all = {expect_all, part};
            while (n_got < expect_all.len()) @(posedge clk);
        end
    endtask

    task test_c;
        integer i, first_bad;
        begin
            wait_output({"A:-123|456|4000000000|beef|BEEF|Z|abc|%", CRLF,
                         "B:[   42][42   ][-0042][00001234][  a][b  ]", CRLF,
                         "C:0 2147483647 -2147483648", CRLF,
                         "D:0x00001234 日本語", CRLF,
                         "E:0123456789abcdefghijklmnopqrstuvwxyz0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ", CRLF});
            send_str("hello\015");
            wait_output({"hello", CRLF, "F:[hello](5)", CRLF});
            send_str("abX\177c\015");                                      // \177 = Backspace (0x7F)
            wait_output({"abX\010 \010c", CRLF, "G:[abc](3)", CRLF});        // \010 = \b
            send_str("0123456789ABCDEFGHIJ\015");                           // 一気に 21 バイト
            wait_output({"0123456789ABCDE", CRLF, "H:[0123456789ABCDE](15)", CRLF, "END", CRLF});

            // 1 バイトずつ比べる
            first_bad = -1;
            for (i = 0; i < expect_all.len(); i = i + 1)
                if (first_bad < 0 && got[i] !== expect_all[i]) first_bad = i;
            if (first_bad >= 0) begin
                $display("FAIL: test.c: %0d バイト目が違う: 0x%02h (期待値 0x%02h)",
                         first_bad, got[first_bad], expect_all[first_bad]);
                $write("      受け取った: \"");
                for (i = (first_bad > 20 ? first_bad - 20 : 0); i < first_bad + 10 && i < n_got; i = i + 1)
                    $write("%s", (got[i] == 8'h0D || got[i] == 8'h0A) ? " " : got[i]);
                $display("\"");
                err_c = err_c + 1;
            end
            repeat (2000) @(posedge clk);
            if (n_got != expect_all.len()) begin
                $display("FAIL: test.c: 受け取ったのは %0d バイト (期待 %0d バイト)", n_got, expect_all.len());
                err_c = err_c + 1;
            end
            if (!halted || illegal) begin
                $display("FAIL: test.c: main から戻って止まっていない (halted=%b illegal=%b)", halted, illegal);
                err_c = err_c + 1;
            end
            if (err_c == 0)
                $display("ok   test.c: printf の書式、長い行、1 行入力 (Backspace、入りきらない入力) が %0d バイト全部一致",
                         n_got);
        end
    endtask

    // =========================================================================
    // 2. トップ回路 (hello.c)
    // =========================================================================
    reg  btn1_n = 1, btn2_n = 1;
    wire top_tx;
    /* verilator lint_off PINCONNECTEMPTY */
    rv32i_top #(.PROGRAM("hello.hex"), .DEBOUNCE(4), .CLKS_PER_BIT(BIT)) u_top (
        .clk(clk), .btn1_n(btn1_n), .btn2_n(btn2_n), .led_n(),
        .uart_rx(1'b1), .uart_tx(top_tx));
    /* verilator lint_on PINCONNECTEMPTY */

    wire [7:0] trx_data;
    wire       trx_valid;
    uart_rx #(.CLKS_PER_BIT(BIT)) u_top_rx (.clk(clk), .rx(top_tx), .data(trx_data), .valid(trx_valid));
    reg [7:0] tgot [0:4095];
    integer   n_tgot = 0;
    always @(posedge clk) if (trx_valid) begin tgot[n_tgot] = trx_data; n_tgot = n_tgot + 1; end

    // from 番目から、あいさつの始まりが出ているか
    string BANNER = "\015\n==========";
    task check_banner(input integer from, input string what);
        integer i;
        begin
            while (n_tgot < from + BANNER.len()) @(posedge clk);
            for (i = 0; i < BANNER.len(); i = i + 1)
                if (tgot[from + i] !== BANNER[i]) begin
                    $display("FAIL: トップ: %s: %0d バイト目が 0x%02h (期待値 0x%02h)", what, i, tgot[from + i], BANNER[i]);
                    err_top = err_top + 1;
                    i = BANNER.len();
                end
        end
    endtask

    task test_top;
        integer n_before;
        begin
            check_banner(0, "最初のあいさつ");
            // 全部表示し終わって、入力待ち (「1> 」) になるまで待つ
            while (!(n_tgot >= 3 && tgot[n_tgot-3] == "1" && tgot[n_tgot-2] == ">" && tgot[n_tgot-1] == " "))
                @(posedge clk);
            n_before = n_tgot;
            btn2_n = 0; repeat (20) @(posedge clk); btn2_n = 1;      // S2 でリセット
            check_banner(n_before, "S2 の後のあいさつ");
            if (err_top == 0)
                $display("ok   トップ: UART のピンからあいさつ (入力待ちまで %0d バイト) が出て、S2 でまた最初から出る", n_before);
        end
    endtask

    // =========================================================================
    initial begin
        $dumpfile("tb_uart_printf.vcd");
        $dumpvars(1, tb_uart_printf);
        $dumpvars(1, tb_uart_printf.u_soc);
        $dumpvars(1, tb_uart_printf.u_soc.u_core);
        fork
            test_c;
            test_top;
        join
        if (err_c + err_top == 0) $display("PASS: UART で printf と 1 行入力ができました");
        else                      $display("FAIL: %0d 個のエラー", err_c + err_top);
        $finish;
    end

    initial begin
        #(37 * 3_000_000);
        $display("FAIL: タイムアウト (test.c は %0d バイト、トップは %0d バイト受け取った)", n_got, n_tgot);
        $finish;
    end
endmodule
