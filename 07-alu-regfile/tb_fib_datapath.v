// =============================================================================
// Step 07 のテストベンチ
//
//  1. ALU (8 ビット) : 10 演算 × 256 × 256 = 65 万通りを全部調べる
//  2. ALU (32 ビット): 境界の値の総当たり + 乱数
//  3. レジスタファイル: 読み書き、他の箱に影響しないか、x0 は常に 0 か
//  4. フィボナッチ   : LED に正しい順番で数が出るか
//
// 期待値は ALU とは「別の書き方」で計算する (ref_alu)。
// 同じ書き方で期待値を出すと、同じ間違いをしても気づけないため。
// =============================================================================
`timescale 1ns / 1ps

module tb_fib_datapath;
    reg clk = 0;
    always #18.5 clk = ~clk;

    integer errors = 0;

    // RISC-V の {funct7[5], funct3} に合わせた演算番号 (仕様なので ALU 側と同じ値)
    localparam [3:0] OP_ADD  = 4'b0000, OP_SUB  = 4'b1000,
                     OP_SLL  = 4'b0001, OP_SLT  = 4'b0010,
                     OP_SLTU = 4'b0011, OP_XOR  = 4'b0100,
                     OP_SRL  = 4'b0101, OP_SRA  = 4'b1101,
                     OP_OR   = 4'b0110, OP_AND  = 4'b0111;
    reg [3:0] OPS [0:9];
    initial begin
        OPS[0] = OP_ADD; OPS[1] = OP_SUB; OPS[2] = OP_SLL; OPS[3] = OP_SLT; OPS[4] = OP_SLTU;
        OPS[5] = OP_XOR; OPS[6] = OP_SRL; OPS[7] = OP_SRA; OPS[8] = OP_OR;  OPS[9] = OP_AND;
    end

    // -------------------------------------------------------------------------
    // 期待値 (ALU とは別の書き方で計算する)。32 ビットで計算し、w ビットに切り詰めて使う
    // -------------------------------------------------------------------------
    function [31:0] ref_alu(input [3:0] op, input [31:0] a, input [31:0] b, input integer w);
        reg [31:0] mask, x, msb_a, msb_b;
        integer n, sh;
        begin
            mask  = (w == 32) ? 32'hFFFF_FFFF : ((32'd1 << w) - 1);
            a     = a & mask;
            b     = b & mask;
            sh    = b & (w - 1);                  // シフト量は下位 log2(w) ビット
            msb_a = (a >> (w - 1)) & 1;
            msb_b = (b >> (w - 1)) & 1;
            case (op)
                OP_ADD:  x = a + b;
                OP_SUB:  x = a + (~b & mask) + 1;  // 引き算 = 反転して 1 足す (2 の補数)
                OP_SLL:  begin x = a; for (n = 0; n < sh; n = n + 1) x = (x << 1) & mask; end
                OP_SRL:  begin x = a; for (n = 0; n < sh; n = n + 1) x = x >> 1; end
                OP_SRA:  begin x = a; for (n = 0; n < sh; n = n + 1)            // 1 ビットずつ、
                                   x = (x >> 1) | (msb_a << (w - 1)); end       // 上に符号ビットを入れる
                OP_SLT:  x = (msb_a != msb_b) ? msb_a : (a < b);   // 符号が違えば、負の方が小さい
                OP_SLTU: x = (a < b);
                OP_XOR:  x = (a | b) & ~(a & b);
                OP_OR:   x = ~(~a & ~b);
                OP_AND:  x = ~(~a | ~b);
                default: x = 0;
            endcase
            ref_alu = x & mask;
        end
    endfunction

    // -------------------------------------------------------------------------
    // 1, 2. ALU
    // -------------------------------------------------------------------------
    reg  [3:0]  op8, op32;
    reg  [7:0]  a8, b8;
    reg  [31:0] a32, b32;
    wire [7:0]  y8;
    wire [31:0] y32;
    wire        z8, z32;

    alu #(.WIDTH(8))  u_alu8  (.op(op8),  .a(a8),  .b(b8),  .y(y8),  .zero(z8));
    alu #(.WIDTH(32)) u_alu32 (.op(op32), .a(a32), .b(b32), .y(y32), .zero(z32));

    task test_alu8_exhaustive;
        integer i, x, yv, bad;
        reg [7:0] want;
        begin
            bad = 0;
            for (i = 0; i < 10; i = i + 1)
                for (x = 0; x < 256; x = x + 1)
                    for (yv = 0; yv < 256; yv = yv + 1) begin
                        op8 = OPS[i]; a8 = x; b8 = yv; #1;
                        want = ref_alu(op8, a8, b8, 8);
                        if (y8 !== want || z8 !== (want == 0)) begin
                            if (bad < 5) $display("FAIL: ALU8 op=%b a=%0d b=%0d → %0d (期待値 %0d)", op8, a8, b8, y8, want);
                            bad = bad + 1;
                        end
                    end
            if (bad == 0) $display("ok   ALU 8 ビット: 655,360 通りすべて一致");
            errors = errors + bad;
        end
    endtask

    reg [31:0] CORNER [0:9];
    initial begin
        CORNER[0] = 32'h0000_0000; CORNER[1] = 32'h0000_0001; CORNER[2] = 32'h0000_001F;
        CORNER[3] = 32'h0000_0020; CORNER[4] = 32'h7FFF_FFFF; CORNER[5] = 32'h8000_0000;
        CORNER[6] = 32'h8000_0001; CORNER[7] = 32'hFFFF_FFFF; CORNER[8] = 32'h1234_5678;
        CORNER[9] = 32'hDEAD_BEEF;
    end

    task check32(input [3:0] op, input [31:0] a, input [31:0] b, inout integer bad);
        reg [31:0] want;
        begin
            op32 = op; a32 = a; b32 = b; #1;
            want = ref_alu(op, a, b, 32);
            if (y32 !== want || z32 !== (want == 0)) begin
                if (bad < 5) $display("FAIL: ALU32 op=%b a=%h b=%h → %h (期待値 %h)", op, a, b, y32, want);
                bad = bad + 1;
            end
        end
    endtask

    task test_alu32;
        integer i, j, k, bad, seed;
        begin
            bad = 0; seed = 7;
            for (i = 0; i < 10; i = i + 1)
                for (j = 0; j < 10; j = j + 1)
                    for (k = 0; k < 10; k = k + 1)
                        check32(OPS[i], CORNER[j], CORNER[k], bad);
            for (k = 0; k < 20000; k = k + 1)
                check32(OPS[k % 10], $random(seed), $random(seed), bad);
            if (bad == 0) $display("ok   ALU 32 ビット: 境界の値 1,000 通り + 乱数 20,000 通りすべて一致");
            errors = errors + bad;
        end
    endtask

    // -------------------------------------------------------------------------
    // 3. レジスタファイル (32 ビット × 32 個、x0 は常に 0)
    // -------------------------------------------------------------------------
    reg         rf_we = 0;
    reg  [4:0]  rf_waddr = 0, rf_ra1 = 0, rf_ra2 = 0;
    reg  [31:0] rf_wdata = 0;
    wire [31:0] rf_rd1, rf_rd2;

    regfile #(.WIDTH(32), .NREGS(32), .ZERO_REG(1)) u_rf (
        .clk(clk), .we(rf_we), .waddr(rf_waddr), .wdata(rf_wdata),
        .raddr1(rf_ra1), .rdata1(rf_rd1), .raddr2(rf_ra2), .rdata2(rf_rd2));

    function [31:0] pattern(input integer r);
        pattern = 32'hA5A5_0000 + r * 32'h0101;
    endfunction

    task rf_write(input [4:0] r, input [31:0] d);
        begin
            @(negedge clk); rf_we = 1; rf_waddr = r; rf_wdata = d;
            @(negedge clk); rf_we = 0;
        end
    endtask

    task test_regfile;
        integer r, bad;
        reg [31:0] want;
        begin
            bad = 0;
            for (r = 0; r < 32; r = r + 1) rf_write(r, pattern(r));   // x0 にも書いてみる
            // 全部読み出す (ポート 1 は順番に、ポート 2 は逆順に)
            for (r = 0; r < 32; r = r + 1) begin
                rf_ra1 = r; rf_ra2 = 31 - r; #1;
                want = (r == 0) ? 0 : pattern(r);
                if (rf_rd1 !== want) begin bad = bad + 1; $display("FAIL: x%0d (ポート 1) = %h (期待値 %h)", r, rf_rd1, want); end
                want = (r == 31) ? 0 : pattern(31 - r);
                if (rf_rd2 !== want) begin bad = bad + 1; $display("FAIL: x%0d (ポート 2) = %h (期待値 %h)", 31 - r, rf_rd2, want); end
            end
            // 書き込み中に同じ番号を読むと、クロックの立ち上がりまでは古い値が見える
            @(negedge clk); rf_we = 1; rf_waddr = 5; rf_wdata = 32'hCAFE_F00D; rf_ra1 = 5; #1;
            if (rf_rd1 !== pattern(5)) begin bad = bad + 1; $display("FAIL: 書き込み前なのに新しい値が見えた"); end
            @(negedge clk); rf_we = 0; #1;
            if (rf_rd1 !== 32'hCAFE_F00D) begin bad = bad + 1; $display("FAIL: 書き込み後に新しい値が見えない"); end
            rf_ra1 = 6; #1;
            if (rf_rd1 !== pattern(6)) begin bad = bad + 1; $display("FAIL: 隣の x6 が変わってしまった"); end
            if (bad == 0) $display("ok   レジスタファイル: 32 個の読み書き、x0 は常に 0、書き込みのタイミング");
            errors = errors + bad;
        end
    endtask

    // -------------------------------------------------------------------------
    // 4. フィボナッチ
    // -------------------------------------------------------------------------
    reg  btn2_n = 1;
    wire [5:0] led_n;
    fib_datapath #(.STEP_PERIOD(20), .DEBOUNCE(4)) dut (.clk(clk), .btn2_n(btn2_n), .led_n(led_n));

    task press_s2;
        begin
            btn2_n = 0; repeat (20) @(posedge clk); btn2_n = 1;
            wait (dut.state == 3'd2);             // 初期化が終わって WAIT 状態になるまで待つ
            #1;
        end
    endtask

    task test_fib;
        integer n, bad;
        reg [7:0] f1, f2, f3;
        begin
            // フィボナッチの回路は時刻 0 から動き続けているので、まず S2 で最初からやり直させる
            // (ALU のテストをしている間に、もう何百回も計算が進んでいる)
            press_s2;
            if (dut.shown !== 8'd1) begin
                errors = errors + 1;
                $display("FAIL: S2 の後の表示 = %0d (期待値 1)", dut.shown);
            end else
                $display("ok   S2 で最初 (1) に戻った");

            // 表示は 1 から始まる。次も 1 (0+1) で値が変わらないので、最初に変わるのは 2。
            // そこから 2, 3, 5, 8, ... と変わっていくはず。
            bad = 0; f1 = 1; f2 = 1;
            for (n = 0; n < 20; n = n + 1) begin
                @(dut.shown); #1;                 // 表示が変わるのを待つ
                f3 = f1 + f2; f1 = f2; f2 = f3;   // 8 ビットなので 255 を超えると桁あふれする
                if (dut.shown !== f2) begin
                    bad = bad + 1;
                    $display("FAIL: %0d 番目の表示 = %0d (期待値 %0d)", n, dut.shown, f2);
                end
            end
            if (bad == 0) $display("ok   フィボナッチ: 2, 3, 5, 8, 13, ... と 20 回正しく表示 (最後は %0d、8 ビットで桁あふれ込み)", dut.shown);
            errors = errors + bad;
        end
    endtask

    // -------------------------------------------------------------------------
    initial begin
        $dumpfile("tb_fib_datapath.vcd");
        $dumpvars(1, tb_fib_datapath);
        $dumpvars(0, dut);

        test_alu8_exhaustive;
        test_alu32;
        test_regfile;
        test_fib;

        if (errors == 0) $display("PASS: ALU・レジスタファイル・フィボナッチのテストが通りました");
        else             $display("FAIL: %0d 個のエラー", errors);
        $finish;
    end
endmodule
