// =============================================================================
// rv32i_soc: CPU + メモリ + I/O をつないだもの (SoC = System on Chip)
//
// メモリマップ:
//   0x0000_0000 〜 : メモリ 8KB (命令とデータ共通。BSRAM)
//   0x1000_0000    : LED     (書き込むと下位 6 ビットが LED に出る。読むと今の値)
//   0x1000_0004    : ボタン  (読むと bit0 = S1 を押しているか)
//   0x1000_0008    : デバッグ出力 (書き込むと dbg_valid が 1 クロック 1 になる。テスト用)
//   0x1000_000C    : UART データ (書くと送信 FIFO へ。読むと受信 FIFO の先頭を取り出す)
//   0x1000_0010    : UART 状態   (bit0 = 送信 FIFO が満杯、bit1 = 受信した文字がある)
//
// 決まった番地を読み書きすると I/O が動く仕組みを「メモリマップド I/O」と呼ぶ。
// CPU から見ると、メモリも LED も同じ「番地への読み書き」に見える。
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module rv32i_soc #(
    parameter PROGRAM         = "build/program.hex",
    parameter integer MEM_WORDS = 2048,           // 2048 語 × 4 バイト = 8KB
    parameter integer CLKS_PER_BIT = 234,         // UART: 27MHz / 115200bps
    parameter integer UART_FIFO    = 16           // UART の送信・受信 FIFO の深さ
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        btn1,           // S1 (押していると 1)
    input  wire        uart_rx,
    output wire        uart_tx,
    output reg  [5:0]  led = 6'd0,     // 1 で点灯 (正論理)
    output reg  [31:0] dbg_data = 32'd0,
    output reg         dbg_valid = 1'b0,
    output wire        halted,
    output wire        illegal
);
    // ---- CPU ------------------------------------------------------------------
    /* verilator lint_off UNUSEDSIGNAL */   // 番地は、振り分けに上位 4 ビット、メモリに 13〜2 ビットだけ使う
    wire [31:0] mem_addr;
    /* verilator lint_on UNUSEDSIGNAL */
    wire [31:0] mem_wdata;
    wire [3:0]  mem_wstrb;
    wire [31:0] mem_rdata;

    rv32i_core u_core (
        .clk(clk), .rst(rst),
        .mem_addr(mem_addr), .mem_wdata(mem_wdata), .mem_wstrb(mem_wstrb), .mem_rdata(mem_rdata),
        .halted(halted), .illegal(illegal));

    // ---- 番地でメモリと I/O を振り分ける ---------------------------------------------
    wire io_sel = (mem_addr[31:28] == 4'h1);

    // ---- メモリ (BSRAM) -----------------------------------------------------------
    localparam integer AW = $clog2(MEM_WORDS);
    reg [31:0] mem [0:MEM_WORDS-1];
    initial $readmemh(PROGRAM, mem);

    wire [AW-1:0] word_addr = mem_addr[AW+1:2];   // バイト番地 → 語の番地 (下位 2 ビットを捨てる)
    wire [3:0]    mem_we    = io_sel ? 4'b0000 : mem_wstrb;
    reg  [31:0]   ram_rdata = 32'd0;

    always @(posedge clk) begin
        if (mem_we[0]) mem[word_addr][7:0]   <= mem_wdata[7:0];
        if (mem_we[1]) mem[word_addr][15:8]  <= mem_wdata[15:8];
        if (mem_we[2]) mem[word_addr][23:16] <= mem_wdata[23:16];
        if (mem_we[3]) mem[word_addr][31:24] <= mem_wdata[31:24];
        ram_rdata <= mem[word_addr];               // 次のクロックで出てくる
    end

    // ---- I/O ----------------------------------------------------------------------
    // I/O の番地 (下位のビットで選ぶ)
    localparam [2:0] A_LED = 3'd0, A_BUTTON = 3'd1, A_DEBUG = 3'd2, A_UART_DATA = 3'd3, A_UART_STAT = 3'd4;
    wire [2:0] io_reg   = mem_addr[4:2];
    wire       io_write = io_sel && (mem_wstrb != 4'b0000);
    // I/O の番地は、ロード・ストアの MEM の 1 クロックだけ現れる (pc が I/O を指すことはない)。
    // なので、io_sel && 書き込みでない = 「ロードで読まれた」1 クロック
    wire       io_read  = io_sel && (mem_wstrb == 4'b0000);

    // ---- UART (Step 05 / 06 の部品) -------------------------------------------------
    // 送信: CPU → 送信 FIFO → uart_tx
    wire       txf_full, txf_empty, tx_busy;
    wire [7:0] txf_data;
    wire       tx_start = !txf_empty && !tx_busy;
    /* verilator lint_off PINCONNECTEMPTY */
    fifo #(.WIDTH(8), .DEPTH(UART_FIFO)) u_txf (
        .clk(clk),
        .wr_en(io_write && io_reg == A_UART_DATA), .wr_data(mem_wdata[7:0]), .full(txf_full),
        .rd_en(tx_start), .rd_data(txf_data), .empty(txf_empty), .level());
    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
        .clk(clk), .start(tx_start), .data(txf_data), .tx(uart_tx), .busy(tx_busy));

    // 受信: uart_rx → 受信 FIFO → CPU (読むと 1 文字取り出す)
    wire [7:0] rx_data, rxf_data;
    wire       rx_valid, rxf_empty;
    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (
        .clk(clk), .rx(uart_rx), .data(rx_data), .valid(rx_valid));
    fifo #(.WIDTH(8), .DEPTH(UART_FIFO)) u_rxf (
        .clk(clk),
        .wr_en(rx_valid), .wr_data(rx_data), .full(),
        .rd_en(io_read && io_reg == A_UART_DATA), .rd_data(rxf_data), .empty(rxf_empty), .level());
    /* verilator lint_on PINCONNECTEMPTY */

    // ---- 書き込みと読み出し -----------------------------------------------------------
    reg  [31:0] io_rdata = 32'd0;
    reg         io_sel_d = 1'b0;                   // 1 クロック前に I/O を選んでいたか

    always @(posedge clk) begin
        dbg_valid <= 1'b0;
        if (io_write) begin
            case (io_reg)
                A_LED:   led <= mem_wdata[5:0];
                A_DEBUG: begin dbg_data <= mem_wdata; dbg_valid <= 1'b1; end
                default: ;                         // UART_DATA は上の FIFO が受け取る
            endcase
        end
        // 読み出しは、メモリと同じく次のクロックで出す
        case (io_reg)
            A_LED:       io_rdata <= {26'd0, led};
            A_BUTTON:    io_rdata <= {31'd0, btn1};
            A_UART_DATA: io_rdata <= rxf_empty ? 32'd0 : {24'd0, rxf_data};
            A_UART_STAT: io_rdata <= {30'd0, !rxf_empty, txf_full};
            default:     io_rdata <= 32'd0;
        endcase
        io_sel_d <= io_sel;
    end

    assign mem_rdata = io_sel_d ? io_rdata : ram_rdata;
endmodule

`default_nettype wire
