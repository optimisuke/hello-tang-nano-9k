// =============================================================================
// Step 07: ALU とレジスタファイルで、フィボナッチ数列を計算する
//
// 0.5 秒ごとに次のフィボナッチ数を計算して、下位 6 ビットを LED に出す。
//   1, 1, 2, 3, 5, 8, 13, 21, 34, 55, ... (8 ビットなので 255 を超えると桁あふれする)
// S2 を押すと最初からやり直す。
//
// データパス (計算する部分):
//
//          raddr1 ─▶┌──────────┐─ rdata1 ─────────────▶┌─────┐
//          raddr2 ─▶│ regfile  │─ rdata2 ─▶┐           │ ALU │── y ─┐
//          waddr  ─▶│ 8bit × 4 │           ├─(MUX)─ b ▶└─────┘      │
//          we     ─▶│          │   imm  ──▶┘  use_imm               │
//                   └──────────┘◀─ wdata ─────────────────────────────┘
//
// 制御 (FSM) が、状態ごとに「どの番号を読んで、何の演算をして、どこに書くか」を決める。
// 状態の並びが、そのまま「プログラム」になっている:
//
//   INIT0 : r1 ← x0 + 0      (r1 = 0)
//   INIT1 : r2 ← x0 + 1      (r2 = 1)
//   WAIT  : 0.5 秒待つ
//   ADD   : r3 ← r1 + r2
//   MOV1  : r1 ← r2 + 0
//   MOV2  : r2 ← r3 + 0      → LED に表示して WAIT へ
//
// Step 08 では、この状態の並びをメモリから読み出す「命令」に置き換える。それが CPU。
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module fib_datapath #(
    parameter integer STEP_PERIOD = 13_500_000,   // 0.5 秒
    parameter integer DEBOUNCE    = 270_000       // 10ms
) (
    input  wire       clk,
    input  wire       btn2_n,     // S2: 最初からやり直す
    output wire [5:0] led_n
);
    // ---- ボタンとタイマー ------------------------------------------------------
    wire restart;
    /* verilator lint_off PINCONNECTEMPTY */
    debounce #(.STABLE(DEBOUNCE)) u_s2 (.clk(clk), .btn_n(btn2_n), .pressed(), .press(restart));
    /* verilator lint_on PINCONNECTEMPTY */

    wire step;
    tick #(.PERIOD(STEP_PERIOD)) u_tick (.clk(clk), .tick(step));

    // ---- データパス ------------------------------------------------------------
    reg  [1:0] raddr1, raddr2, waddr;
    reg        we;
    reg  [3:0] alu_op;
    reg        use_imm;
    reg  [7:0] imm;

    wire [7:0] rdata1, rdata2, alu_y;

    regfile #(.WIDTH(8), .NREGS(4), .ZERO_REG(1)) u_regs (
        .clk(clk),
        .we(we), .waddr(waddr), .wdata(alu_y),
        .raddr1(raddr1), .rdata1(rdata1),
        .raddr2(raddr2), .rdata2(rdata2));

    /* verilator lint_off PINCONNECTEMPTY */
    alu #(.WIDTH(8)) u_alu (
        .op(alu_op), .a(rdata1), .b(use_imm ? imm : rdata2), .y(alu_y), .zero());
    /* verilator lint_on PINCONNECTEMPTY */

    // ---- 制御 (FSM) -------------------------------------------------------------
    localparam [2:0] S_INIT0 = 3'd0, S_INIT1 = 3'd1, S_WAIT = 3'd2,
                     S_ADD   = 3'd3, S_MOV1  = 3'd4, S_MOV2 = 3'd5;
    localparam [3:0] OP_ADD  = 4'b0000;
    localparam [1:0] X0 = 2'd0, R1 = 2'd1, R2 = 2'd2, R3 = 2'd3;

    reg [2:0] state = S_INIT0;

    // 次の状態
    always @(posedge clk) begin
        if (restart) state <= S_INIT0;
        else case (state)
            S_INIT0: state <= S_INIT1;
            S_INIT1: state <= S_WAIT;
            S_WAIT:  if (step) state <= S_ADD;
            S_ADD:   state <= S_MOV1;
            S_MOV1:  state <= S_MOV2;
            S_MOV2:  state <= S_WAIT;
            default: state <= S_INIT0;
        endcase
    end

    // 状態ごとに、データパスへの指示を決める (組み合わせ回路)
    always @(*) begin
        // 何もしないときの値
        we = 1'b0; waddr = X0; raddr1 = X0; raddr2 = X0;
        alu_op = OP_ADD; use_imm = 1'b1; imm = 8'd0;
        case (state)
            S_INIT0: begin we = 1'b1; waddr = R1; raddr1 = X0; imm = 8'd0; end   // r1 ← x0 + 0
            S_INIT1: begin we = 1'b1; waddr = R2; raddr1 = X0; imm = 8'd1; end   // r2 ← x0 + 1
            S_ADD:   begin we = 1'b1; waddr = R3; raddr1 = R1; raddr2 = R2;
                           use_imm = 1'b0; end                                  // r3 ← r1 + r2
            S_MOV1:  begin we = 1'b1; waddr = R1; raddr1 = R2; end               // r1 ← r2 + 0
            S_MOV2:  begin we = 1'b1; waddr = R2; raddr1 = R3; end               // r2 ← r3 + 0
            default: ;
        endcase
    end

    // ---- 表示 -------------------------------------------------------------------
    // r2 に書き込むときの値 (= 最新のフィボナッチ数) を覚えておいて LED に出す
    /* verilator lint_off UNUSEDSIGNAL */   // LED は 6 個なので上位 2 ビットは表示しない (テストベンチでは見る)
    reg [7:0] shown = 8'd1;
    /* verilator lint_on UNUSEDSIGNAL */
    always @(posedge clk) if (we && waddr == R2) shown <= alu_y;
    assign led_n = ~shown[5:0];
endmodule

`default_nettype wire
