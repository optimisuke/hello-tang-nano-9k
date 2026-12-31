// =============================================================================
// rv32i_core: RISC-V (RV32I) マルチサイクル CPU
//
//   32 ビット / レジスタ 32 個 (x0 は常に 0) / RV32I の 37 命令
//   1 命令を 4〜5 クロックで実行する
//
//   FETCH   : メモリに pc を渡す
//   DECODE  : 命令を ir に取り込み、レジスタを 2 つ読んで a, b に置く
//   EXECUTE : ALU で計算して alu_out に置く。分岐するかどうかを決めて take に置く
//   MEM     : (ロード・ストアだけ) メモリを読み書きする
//   WB      : 結果をレジスタに書き戻し、pc を更新する
//
//   途中の値をレジスタ (ir, a, b, alu_out, take) に置くことで、1 クロックで通る回路を短くしている。
//
// メモリ (命令とデータ共通) と I/O は外に出してある。
//   mem_addr  : バイト番地
//   mem_rdata : mem_addr を渡した次のクロックで出てくる (BSRAM と同じ)
//   mem_wstrb : 書き込むバイトの印 (4 ビット。1 のバイトだけ書き込む)
//
// 対応していないもの: CSR 命令、割り込み、番地がそろっていないロード・ストア
//   ecall / ebreak / 知らない命令 → 止まる (halted = 1)。テストの終わりに使う
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module rv32i_core (
    input  wire        clk,
    input  wire        rst,

    output wire [31:0] mem_addr,
    output wire [31:0] mem_wdata,
    output wire [3:0]  mem_wstrb,     // 0000 なら読み出し
    input  wire [31:0] mem_rdata,

    output wire        halted,
    output wire        illegal        // 知らない命令で止まったら 1
);
    // ---- 命令の種類 (opcode = 命令の下位 7 ビット) -------------------------------
    localparam [6:0] OPC_LUI    = 7'b0110111, OPC_AUIPC  = 7'b0010111,
                     OPC_JAL    = 7'b1101111, OPC_JALR   = 7'b1100111,
                     OPC_BRANCH = 7'b1100011, OPC_LOAD   = 7'b0000011,
                     OPC_STORE  = 7'b0100011, OPC_OPIMM  = 7'b0010011,
                     OPC_OP     = 7'b0110011, OPC_FENCE  = 7'b0001111,
                     OPC_SYSTEM = 7'b1110011;

    // ---- 状態 -----------------------------------------------------------------
    localparam [2:0] S_FETCH = 3'd0, S_DECODE = 3'd1, S_EXECUTE = 3'd2,
                     S_MEM   = 3'd3, S_WB     = 3'd4, S_LOADWB  = 3'd5,
                     S_HALT  = 3'd6;
    reg [2:0] state = S_FETCH;

    // ---- 途中の値を置くレジスタ ----------------------------------------------------
    reg [31:0] pc      = 32'd0;
    reg [31:0] ir      = 32'h0000_0013;   // nop (addi x0, x0, 0)
    reg [31:0] a       = 32'd0;           // rs1 の値
    reg [31:0] b       = 32'd0;           // rs2 の値
    reg [31:0] alu_out = 32'd0;
    reg        take    = 1'b0;            // 分岐する / ジャンプする
    reg        is_illegal = 1'b0;

    // ---- 解読 (ir のビットを切り分ける) ---------------------------------------------
    wire [6:0] opcode = ir[6:0];
    wire [4:0] rd     = ir[11:7];
    wire [2:0] funct3 = ir[14:12];
    wire       f7_5   = ir[30];           // funct7 の bit5 (SUB と SRA を見分ける)

    // 即値: 命令の形ごとに、ビットの場所がばらばらなので並べ直す。符号拡張もする
    wire [31:0] imm_i = {{21{ir[31]}}, ir[30:20]};
    wire [31:0] imm_s = {{21{ir[31]}}, ir[30:25], ir[11:7]};
    wire [31:0] imm_b = {{20{ir[31]}}, ir[7], ir[30:25], ir[11:8], 1'b0};
    wire [31:0] imm_u = {ir[31:12], 12'b0};
    wire [31:0] imm_j = {{12{ir[31]}}, ir[19:12], ir[20], ir[30:21], 1'b0};

    reg [31:0] imm;
    always @(*) begin
        case (opcode)
            OPC_LUI, OPC_AUIPC: imm = imm_u;
            OPC_JAL:            imm = imm_j;
            OPC_BRANCH:         imm = imm_b;
            OPC_STORE:          imm = imm_s;
            default:            imm = imm_i;   // JALR, LOAD, OP-IMM
        endcase
    end

    // ---- レジスタファイル (Step 07 の部品) -------------------------------------------
    // DECODE のクロックでは、ir はまだ前の命令なので、メモリから届いたばかりの命令
    // (mem_rdata) のビットで読む番号を決める。
    wire [31:0] rf_rdata1, rf_rdata2;
    reg         rf_we;
    reg  [31:0] rf_wdata;

    regfile #(.WIDTH(32), .NREGS(32), .ZERO_REG(1)) u_regs (
        .clk(clk),
        .we(rf_we), .waddr(rd), .wdata(rf_wdata),
        .raddr1(mem_rdata[19:15]), .rdata1(rf_rdata1),
        .raddr2(mem_rdata[24:20]), .rdata2(rf_rdata2));

    // ---- ALU (Step 07 の部品) -------------------------------------------------------
    reg  [3:0]  alu_op;
    reg  [31:0] alu_a, alu_b;
    wire [31:0] alu_y;

    always @(*) begin
        // 演算の種類
        case (opcode)
            OPC_OP:    alu_op = {f7_5, funct3};
            OPC_OPIMM: alu_op = {(funct3 == 3'b101) ? f7_5 : 1'b0, funct3};  // SRAI だけ bit30 を見る
            default:   alu_op = 4'b0000;                                       // 番地の計算などは足し算
        endcase
        // 入力 a: pc を使う命令と、0 を使う命令 (LUI) がある
        case (opcode)
            OPC_AUIPC, OPC_JAL, OPC_BRANCH: alu_a = pc;
            OPC_LUI:                        alu_a = 32'd0;
            default:                        alu_a = a;
        endcase
        // 入力 b: レジスタ同士の演算だけ b、それ以外は即値
        alu_b = (opcode == OPC_OP) ? b : imm;
    end

    /* verilator lint_off PINCONNECTEMPTY */
    alu #(.WIDTH(32)) u_alu (.op(alu_op), .a(alu_a), .b(alu_b), .y(alu_y), .zero());
    /* verilator lint_on PINCONNECTEMPTY */

    // ---- 分岐の条件 ---------------------------------------------------------------
    reg branch_cond;
    always @(*) begin
        case (funct3)
            3'b000:  branch_cond = (a == b);                     // BEQ
            3'b001:  branch_cond = (a != b);                     // BNE
            3'b100:  branch_cond = ($signed(a) <  $signed(b));   // BLT
            3'b101:  branch_cond = ($signed(a) >= $signed(b));   // BGE
            3'b110:  branch_cond = (a <  b);                     // BLTU
            3'b111:  branch_cond = (a >= b);                     // BGEU
            default: branch_cond = 1'b0;
        endcase
    end

    // ---- ロード: 読んだ 32 ビットから、必要なバイトを取り出して広げる -------------------
    wire [1:0]  byte_off = alu_out[1:0];
    /* verilator lint_off UNUSEDSIGNAL */   // ずらした後の上位 16 ビットは、LW では使わない (LW はずらす前の値を使う)
    wire [31:0] shifted  = mem_rdata >> (byte_off * 8);
    /* verilator lint_on UNUSEDSIGNAL */
    reg  [31:0] load_data;
    always @(*) begin
        case (funct3)
            3'b000:  load_data = {{24{shifted[7]}},  shifted[7:0]};    // LB  (符号拡張)
            3'b001:  load_data = {{16{shifted[15]}}, shifted[15:0]};   // LH  (符号拡張)
            3'b100:  load_data = {24'd0, shifted[7:0]};                // LBU (0 で拡張)
            3'b101:  load_data = {16'd0, shifted[15:0]};               // LHU (0 で拡張)
            default: load_data = mem_rdata;                            // LW
        endcase
    end

    // ---- 知らない命令かどうか -----------------------------------------------------------
    reg known;
    always @(*) begin
        case (opcode)
            OPC_LUI, OPC_AUIPC, OPC_JAL, OPC_OPIMM, OPC_OP, OPC_FENCE: known = 1'b1;
            OPC_JALR:   known = (funct3 == 3'b000);
            OPC_BRANCH: known = (funct3 != 3'b010) && (funct3 != 3'b011);
            OPC_LOAD:   known = (funct3 == 3'b000) || (funct3 == 3'b001) || (funct3 == 3'b010) ||
                                (funct3 == 3'b100) || (funct3 == 3'b101);
            OPC_STORE:  known = (funct3 == 3'b000) || (funct3 == 3'b001) || (funct3 == 3'b010);
            default:    known = 1'b0;      // SYSTEM (ecall / ebreak) もここで止まる
        endcase
    end

    // ---- 制御 (FSM) -------------------------------------------------------------------
    // メモリへの指示 (組み合わせ回路)
    // always @(*) ではなく assign で書いている。always @(*) は「入力が変わったとき」にしか
    // 計算しないので、シミュレーションでは、pc が初期値 0 のまま変わらない間、mem_addr が x のままに
    // なってしまう (最初の命令を読めない)。assign は時刻 0 にも必ず計算される。合成結果は同じ。
    wire       is_store = (state == S_MEM) && (opcode == OPC_STORE);
    wire [3:0] store_mask = (funct3 == 3'b000) ? 4'b0001 :     // SB
                            (funct3 == 3'b001) ? 4'b0011 :     // SH
                                                 4'b1111;      // SW
    assign mem_addr  = (state == S_MEM) ? alu_out : pc;
    assign mem_wdata = b << (alu_out[1:0] * 8);                  // 書き込むバイトの位置までずらす
    assign mem_wstrb = is_store ? (store_mask << alu_out[1:0]) : 4'b0000;

    // レジスタへの書き戻し (組み合わせ回路)
    wire writes_rd = (opcode == OPC_LUI) || (opcode == OPC_AUIPC) || (opcode == OPC_JAL) ||
                     (opcode == OPC_JALR) || (opcode == OPC_OPIMM) || (opcode == OPC_OP);
    always @(*) begin
        rf_we    = 1'b0;
        rf_wdata = alu_out;
        if (state == S_WB && writes_rd) begin
            rf_we    = 1'b1;
            rf_wdata = (opcode == OPC_JAL || opcode == OPC_JALR) ? pc + 32'd4 : alu_out;
        end
        if (state == S_LOADWB) begin
            rf_we    = 1'b1;
            rf_wdata = load_data;
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            pc    <= 32'd0;
            state <= S_FETCH;
            is_illegal <= 1'b0;
        end else begin
            case (state)
                S_FETCH: state <= S_DECODE;                 // メモリに pc を渡している

                S_DECODE: begin                             // 命令が届いた
                    ir    <= mem_rdata;
                    a     <= rf_rdata1;
                    b     <= rf_rdata2;
                    state <= S_EXECUTE;
                end

                S_EXECUTE: begin
                    alu_out <= alu_y;
                    take    <= (opcode == OPC_JAL) || (opcode == OPC_JALR) ||
                               (opcode == OPC_BRANCH && branch_cond);
                    if (!known) begin
                        is_illegal <= (opcode != OPC_SYSTEM);   // ecall / ebreak は正常な停止
                        state      <= S_HALT;
                    end else if (opcode == OPC_LOAD || opcode == OPC_STORE)
                        state <= S_MEM;
                    else
                        state <= S_WB;
                end

                S_MEM: begin                                // 読み書きしている
                    if (opcode == OPC_LOAD) begin
                        state <= S_LOADWB;
                    end else begin
                        pc    <= pc + 32'd4;
                        state <= S_FETCH;
                    end
                end

                S_LOADWB: begin                             // 読んだ値が届いた (書き戻しは rf_we で)
                    pc    <= pc + 32'd4;
                    state <= S_FETCH;
                end

                S_WB: begin                                 // 書き戻し (rf_we で) と pc の更新
                    // JALR は番地の bit0 を 0 にする決まり。JAL と分岐の番地は元から bit0 = 0
                    pc    <= take ? {alu_out[31:1], 1'b0} : pc + 32'd4;
                    state <= S_FETCH;
                end

                S_HALT: ;
                default: state <= S_FETCH;
            endcase
        end
    end

    assign halted  = (state == S_HALT);
    assign illegal = is_illegal;
endmodule

`default_nettype wire
