// =============================================================================
// uart_fifo_echo のテストベンチ
//
//  1. FIFO 単体: 順番どおりに出てくるか、満杯・空っぽの扱いは正しいか
//  2. 連続送信: 間を空けずに文字を送っても、全部順番どおりに返ってくるか
//     (Step 05 のテストベンチはここを試していなかったので、バグを見逃した)
// =============================================================================
`timescale 1ns / 1ps

module tb_uart_fifo_echo;
    localparam real T = 37.0;     // クロック周期 (ns)
    reg clk = 0;
    always #(T / 2) clk = ~clk;

    integer errors = 0;
    integer i;

    // =========================================================================
    // 1. FIFO 単体テスト (DEPTH = 4 で小さく試す)
    // =========================================================================
    reg        f_wr = 0, f_rd = 0;
    reg  [7:0] f_wdata = 0;
    wire [7:0] f_rdata;
    wire       f_full, f_empty;
    wire [2:0] f_level;

    fifo #(.WIDTH(8), .DEPTH(4)) u_fifo (
        .clk(clk), .wr_en(f_wr), .wr_data(f_wdata), .full(f_full),
        .rd_en(f_rd), .rd_data(f_rdata), .empty(f_empty), .level(f_level));

    task f_write(input [7:0] d);
        begin
            f_wdata = d; f_wr = 1;
            @(posedge clk); #1;
            f_wr = 0;
        end
    endtask

    task f_read_expect(input [7:0] want);
        begin
            if (f_rdata !== want) begin
                $display("FAIL: FIFO の先頭が %0d (期待値 %0d)", f_rdata, want);
                errors = errors + 1;
            end
            f_rd = 1;
            @(posedge clk); #1;
            f_rd = 0;
        end
    endtask

    // 日本語の文字列はビット列 (reg [N:0]) で渡すと文字化けするので、SystemVerilog の string 型で渡す
    task f_check(input exp_empty, input exp_full, input [2:0] exp_level, input string what);
        begin
            if (f_empty !== exp_empty || f_full !== exp_full || f_level !== exp_level) begin
                $display("FAIL: %0s: empty=%b full=%b level=%0d (期待値 %b %b %0d)",
                         what, f_empty, f_full, f_level, exp_empty, exp_full, exp_level);
                errors = errors + 1;
            end else
                $display("ok   FIFO %0s", what);
        end
    endtask

    task fifo_unit_test;
        begin
            #1;
            f_check(1, 0, 0, "最初は空っぽ");

            f_write(10); f_write(20); f_write(30); f_write(40);
            f_check(0, 1, 4, "4 個入れたら満杯");

            f_write(99);                              // 満杯なので無視されるはず
            f_check(0, 1, 4, "満杯のとき書き込み無視");

            f_read_expect(10); f_read_expect(20);
            f_check(0, 0, 2, "2 個読んだら残り 2 個");

            f_write(50); f_write(60);                 // 輪を 1 周して箱 0, 1 に入る
            f_check(0, 1, 4, "1 周して再び満杯");

            f_read_expect(30); f_read_expect(40); f_read_expect(50); f_read_expect(60);
            f_check(1, 0, 0, "全部読んだら空っぽ");

            f_rd = 1; @(posedge clk); #1; f_rd = 0;   // 空っぽなので無視されるはず
            f_check(1, 0, 0, "空っぽのとき読み出し無視");

            // 同時に読み書き: 個数は変わらず、順番も保たれる
            f_write(70);
            f_wdata = 80; f_wr = 1; f_rd = 1;
            @(posedge clk); #1;
            f_wr = 0; f_rd = 0;
            f_check(0, 0, 1, "同時に読み書き");
            f_read_expect(80);
            f_check(1, 0, 0, "最後まで順番どおり");
        end
    endtask

    // =========================================================================
    // 2. 連続送信テスト
    // =========================================================================
    localparam integer CPB = 16;             // FPGA 側の 1 ビット = 16 クロック
    localparam integer N   = 20;             // 送る文字数

    reg  pc_tx = 1'b1;                       // PC → FPGA
    wire fpga_tx;                            // FPGA → PC
    wire [5:0] led_n;

    uart_fifo_echo #(.CLKS_PER_BIT(CPB), .FIFO_DEPTH(16)) dut (
        .clk(clk), .uart_rx(pc_tx), .uart_tx(fpga_tx), .led_n(led_n));

    // PC 側の送信。host_bit = PC 側の 1 ビットの長さ (クロック数)
    task pc_send(input [7:0] b, input real host_bit);
        integer k;
        begin
            pc_tx = 0;                       #(T * host_bit);
            for (k = 0; k < 8; k = k + 1) begin
                pc_tx = b[k];                #(T * host_bit);
            end
            pc_tx = 1;                       #(T * host_bit);   // ストップビットの直後に次を送る
        end
    endtask

    // PC 側の受信。送信とは別に、ずっと動き続けて返ってきた文字を記録する
    reg [7:0] rx_buf [0:63];
    integer   rx_count = 0;
    reg [7:0] b;
    integer   k;
    initial begin
        forever begin
            @(negedge fpga_tx);              // スタートビット
            #(T * CPB * 1.5);                // D0 の真ん中へ
            for (k = 0; k < 8; k = k + 1) begin
                b[k] = fpga_tx;              #(T * CPB);
            end
            if (fpga_tx !== 1'b1) begin
                $display("FAIL: ストップビットが 1 ではありません");
                errors = errors + 1;
            end
            rx_buf[rx_count] = b;
            rx_count = rx_count + 1;
        end
    end

    // N 文字を間を空けずに送り、全部順番どおりに返ってくるか確かめる
    task burst_test(input real host_bit, input string what);
        integer start, n, bad;
        begin
            start = rx_count;
            for (n = 0; n < N; n = n + 1) pc_send("A" + n, host_bit);
            #(T * CPB * 10 * 20);            // 送り返し終わるまで待つ
            bad = 0;
            if (rx_count - start != N) bad = 1;
            for (n = 0; n < N; n = n + 1)
                if (rx_buf[start + n] !== "A" + n) bad = 1;
            if (bad) begin
                $display("FAIL: %0s: %0d 文字送って %0d 文字返ってきた", what, N, rx_count - start);
                errors = errors + 1;
            end else
                $display("ok   %0s: %0d 文字すべて順番どおり返ってきた", what, N);
        end
    endtask

    // =========================================================================
    initial begin
        $dumpfile("tb_uart_fifo_echo.vcd");
        $dumpvars(0, tb_uart_fifo_echo);

        fifo_unit_test;

        #(T * 100);
        burst_test(16.0, "PC と FPGA が同じ速さ");
        burst_test(16.1,  "PC の方が少し遅い (FPGA は 234 クロック、115200bps は 234.375 クロック)");
        burst_test(15.95, "PC の方が少し速い (FIFO にたまっていく)");

        if (errors == 0) $display("PASS: FIFO と連続送信のテストが通りました");
        else             $display("FAIL: %0d 個のエラー", errors);
        $finish;
    end

    initial begin #(T * 2_000_000); $display("FAIL: タイムアウト"); $finish; end
endmodule
