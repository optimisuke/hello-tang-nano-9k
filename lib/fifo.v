// =============================================================================
// fifo: 同期 FIFO (先入れ先出しのバッファ)
//
// DEPTH 個のデータをためておける。入れた順番に出てくる。
// 書き込みと読み出しは同じクロックで動く (同期 FIFO)。
//
// 仕組み: リングバッファ
//   DEPTH 個の箱を輪のように使い、書き込み位置 wr_ptr と読み出し位置 rd_ptr で管理する。
//
//   箱   [0][1][2][3] ... [DEPTH-1]
//            ↑        ↑
//          rd_ptr   wr_ptr     書いたら wr_ptr、読んだら rd_ptr を 1 進める。最後の次は 0 に戻る
//
//   ポインタは箱の番号より 1 ビット多く持つ (DEPTH=16 なら 4 ビットではなく 5 ビット)。
//   一番上のビットは「何周目か」を表す。
//     空っぽ: 位置も周回も同じ      (読む方が書く方に追いついた)
//     満杯  : 位置は同じで周回が違う (書く方が 1 周して読む方に追いついた)
//
// 読み出し: rd_data には常に「次に出てくるデータ」が見えている (First-Word Fall-Through)。
//           値を使い終わったら rd_en を 1 クロック 1 にすると、次のデータに進む。
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module fifo #(
    parameter integer WIDTH = 8,    // 1 個のデータのビット数
    parameter integer DEPTH = 16    // ためられる個数 (2 のべき乗にする)
) (
    input  wire             clk,

    input  wire             wr_en,     // 1 なら wr_data を入れる (満杯なら無視)
    input  wire [WIDTH-1:0] wr_data,
    output wire             full,

    input  wire             rd_en,     // 1 なら先頭を捨てて次に進む (空っぽなら無視)
    output wire [WIDTH-1:0] rd_data,   // 先頭のデータ
    output wire             empty,

    output wire [$clog2(DEPTH):0] level   // 今たまっている個数 (0〜DEPTH)
);
    localparam integer AW = $clog2(DEPTH);   // 箱の番号のビット数

    reg [WIDTH-1:0] mem [0:DEPTH-1];
    reg [AW:0]      wr_ptr = 0;              // 1 ビット多い (一番上は周回)
    reg [AW:0]      rd_ptr = 0;

    assign empty   = (wr_ptr == rd_ptr);
    assign full    = (wr_ptr[AW] != rd_ptr[AW]) && (wr_ptr[AW-1:0] == rd_ptr[AW-1:0]);
    assign level   = wr_ptr - rd_ptr;
    assign rd_data = mem[rd_ptr[AW-1:0]];

    always @(posedge clk) begin
        if (wr_en && !full) begin
            mem[wr_ptr[AW-1:0]] <= wr_data;
            wr_ptr <= wr_ptr + 1'b1;
        end
        if (rd_en && !empty) begin
            rd_ptr <= rd_ptr + 1'b1;
        end
    end
endmodule

`default_nettype wire
