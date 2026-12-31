// =============================================================================
// mini_cpu: 超ミニ 8 ビット CPU (命令セットは自作)
//
//   データ 8 ビット / レジスタ 8 個 (r0 は常に 0) / 命令 16 ビット × 256 語
//   1 命令を 2 クロックで実行する (FETCH → EXECUTE)
//
//           ┌───────────── 制御 (FSM: FETCH → EXECUTE → FETCH ...) ─────────────┐
//           └──────┬──────────────────┬──────────────────┬───────────────────────┘
//                  ▼                  ▼                  ▼
//  ┌────┐ 番地 ┌────────┐ ir  ┌──────────┐      ┌─────┐
//  │ PC │────▶│ 命令    │───▶│ 解読      │─────▶│     │
//  └────┘     │ メモリ  │    │ (decode)  │      │     │
//    ▲        └────────┘    └──────────┘      │     │
//    │                 ┌──────────┐ rs1_val   │ ALU │── alu_y ──┐
//    │                 │ レジスタ   │──────────▶│     │           │
//    │                 │ ファイル   │ rs2_val/imm│     │           │
//    │                 │ r0〜r7    │──────────▶└─────┘           │
//    │                 └──────────┘◀── 書き戻し (alu_y か in_data) ┘
//    └──── next_pc (pc + 1、またはジャンプ先)
//
// 命令の形は asm.py の説明を参照。
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module mini_cpu #(
    parameter PROGRAM = "build/program.hex"   // 命令メモリの初期値 (アセンブラが作る)
) (
    input  wire       clk,
    input  wire       rst,          // 1 クロック 1 にすると、PC を 0 に戻して最初から実行する
    input  wire [7:0] in_data,      // in 命令で読む値
    output reg  [7:0] out_data = 8'd0,   // out 命令で書いた値
    output reg        out_valid = 1'b0,  // out 命令を実行したクロックだけ 1
    output wire       halted        // halt 命令で止まっていれば 1
);
    // ---- 命令の種類 (命令の上位 4 ビット) -------------------------------------
    localparam [3:0] OP_ALU0 = 4'h0, OP_ALU1 = 4'h1, OP_ADDI = 4'h2, OP_LDI  = 4'h3,
                     OP_JMP  = 4'h4, OP_BEQZ = 4'h5, OP_BNEZ = 4'h6, OP_OUT  = 4'h7,
                     OP_IN   = 4'h8, OP_HALT = 4'hF;

    // ---- 制御の状態 -----------------------------------------------------------
    localparam [1:0] S_FETCH = 2'd0, S_EXECUTE = 2'd1, S_HALT = 2'd2;
    reg [1:0] state = S_FETCH;

    // ---- PC と命令メモリ -------------------------------------------------------
    reg [7:0]  pc = 8'd0;
    reg [15:0] rom [0:255];
    initial $readmemh(PROGRAM, rom);

    reg [15:0] ir = 16'h0000;        // 命令レジスタ: 今実行している命令

    // ---- 解読 (decode): 命令のビットを切り分ける (配線だけ) -----------------------
    wire [3:0] op     = ir[15:12];
    wire [2:0] rd     = ir[11:9];
    wire [2:0] rs1    = ir[8:6];
    wire [2:0] rs2    = ir[5:3];
    wire [2:0] funct3 = ir[2:0];
    wire [7:0] imm6   = {{2{ir[5]}}, ir[5:0]};   // 符号拡張: 6 ビットの符号付きを 8 ビットに
    wire [7:0] imm8   = ir[7:0];
    wire [7:0] target = ir[7:0];

    wire is_alu    = (op == OP_ALU0) || (op == OP_ALU1);
    wire uses_r_hi = (op == OP_BEQZ) || (op == OP_BNEZ) || (op == OP_OUT);  // レジスタ番号が [11:9]

    // ---- レジスタファイル (Step 07 の部品) ---------------------------------------
    wire [7:0] rs1_val, rs2_val, wb_data;
    wire [2:0] raddr1 = uses_r_hi       ? rd     :   // 分岐と out は [11:9] のレジスタを読む
                        (op == OP_LDI)  ? 3'd0   :   // ldi は r0 (= 0) + imm8 として計算する
                                          rs1;
    wire       we     = (state == S_EXECUTE) &&
                        (is_alu || op == OP_ADDI || op == OP_LDI || op == OP_IN);

    regfile #(.WIDTH(8), .NREGS(8), .ZERO_REG(1)) u_regs (
        .clk(clk),
        .we(we), .waddr(rd), .wdata(wb_data),
        .raddr1(raddr1), .rdata1(rs1_val),
        .raddr2(rs2), .rdata2(rs2_val));

    // ---- ALU (Step 07 の部品) ---------------------------------------------------
    wire [3:0] alu_op = is_alu ? {op[0], funct3} : 4'b0000;   // ALU 命令以外は足し算
    wire [7:0] alu_b  = is_alu          ? rs2_val :
                        (op == OP_ADDI) ? imm6    :
                                          imm8;               // ldi
    wire [7:0] alu_y;

    /* verilator lint_off PINCONNECTEMPTY */
    alu #(.WIDTH(8)) u_alu (.op(alu_op), .a(rs1_val), .b(alu_b), .y(alu_y), .zero());
    /* verilator lint_on PINCONNECTEMPTY */

    // 書き戻す値: in 命令なら入力、それ以外は ALU の結果
    assign wb_data = (op == OP_IN) ? in_data : alu_y;

    // ---- 次の PC ----------------------------------------------------------------
    wire       r_is_zero = (rs1_val == 8'd0);
    wire [7:0] next_pc   = (op == OP_JMP)                ? target :
                           (op == OP_BEQZ &&  r_is_zero) ? target :
                           (op == OP_BNEZ && !r_is_zero) ? target :
                                                           pc + 8'd1;

    // ---- 制御 (FSM) -------------------------------------------------------------
    always @(posedge clk) begin
        out_valid <= 1'b0;
        if (rst) begin
            pc    <= 8'd0;
            state <= S_FETCH;
        end else begin
            case (state)
                S_FETCH: begin                      // 命令メモリから 1 命令読む
                    ir    <= rom[pc];
                    state <= S_EXECUTE;
                end
                S_EXECUTE: begin                    // 解読・計算・書き戻し・PC 更新
                    // (レジスタへの書き戻しは、regfile が we を見てこのクロックで行う)
                    if (op == OP_OUT) begin
                        out_data  <= rs1_val;
                        out_valid <= 1'b1;
                    end
                    if (op == OP_HALT) begin
                        state <= S_HALT;
                    end else begin
                        pc    <= next_pc;
                        state <= S_FETCH;
                    end
                end
                S_HALT: ;                           // 止まったまま (リセットで再開)
                default: state <= S_FETCH;
            endcase
        end
    end

    assign halted = (state == S_HALT);
endmodule

`default_nettype wire
