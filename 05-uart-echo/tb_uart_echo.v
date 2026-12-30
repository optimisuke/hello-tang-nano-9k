// =============================================================================
// uart_echo のテストベンチ
//
// テストベンチ側で「PC の代わり」に UART でバイトを送り、
// 送り返されたバイトを受け取って同じか確かめる。
// =============================================================================
`timescale 1ns / 1ps

module tb_uart_echo;
    localparam integer CPB = 8;          // シミュレーションでは 1 ビット 8 クロック
    localparam real    T   = 37.0;       // クロック周期 (ns)

    reg  clk = 0;
    always #(T / 2) clk = ~clk;

    reg  pc_tx = 1'b1;                   // PC → FPGA
    wire fpga_tx;                        // FPGA → PC
    wire [5:0] led_n;

    uart_echo #(.CLKS_PER_BIT(CPB)) dut (
        .clk(clk), .uart_rx(pc_tx), .uart_tx(fpga_tx), .led_n(led_n));

    integer errors = 0;

    // PC 側の送信: スタート → 8 ビット (LSB から) → ストップ
    task pc_send(input [7:0] b);
        integer k;
        begin
            pc_tx = 0;                    #(T * CPB);
            for (k = 0; k < 8; k = k + 1) begin
                pc_tx = b[k];             #(T * CPB);
            end
            pc_tx = 1;                    #(T * CPB);
        end
    endtask

    // PC 側の受信: スタートの立ち下がりを待ち、各ビットの真ん中で読む
    task pc_recv(output [7:0] b);
        integer k;
        begin
            @(negedge fpga_tx);
            #(T * CPB * 1.5);
            for (k = 0; k < 8; k = k + 1) begin
                b[k] = fpga_tx;           #(T * CPB);
            end
            if (fpga_tx !== 1'b1) begin
                $display("FAIL: ストップビットが 1 ではありません");
                errors = errors + 1;
            end
        end
    endtask

    reg [7:0] msg [0:4];
    reg [7:0] got;
    integer   n;

    initial begin
        $dumpfile("tb_uart_echo.vcd");
        $dumpvars(0, tb_uart_echo);
        msg[0] = "H"; msg[1] = "e"; msg[2] = "l"; msg[3] = "l"; msg[4] = "o";
        #(T * 20);

        for (n = 0; n < 5; n = n + 1) begin
            fork
                pc_send(msg[n]);
                pc_recv(got);
            join
            if (got !== msg[n]) begin
                $display("FAIL: 送信 '%c' (0x%02h) → 受信 0x%02h", msg[n], msg[n], got);
                errors = errors + 1;
            end else
                $display("ok   '%c' (0x%02h) が返ってきました, LED=%b", got, got, ~led_n);
        end

        if (errors == 0) $display("PASS: エコーバック成功");
        else             $display("FAIL: %0d 個のエラー", errors);
        $finish;
    end

    initial begin #(T * 100_000); $display("FAIL: タイムアウト"); $finish; end
endmodule
