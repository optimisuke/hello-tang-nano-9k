// =============================================================================
// test.S: RV32I の全命令を試すテスト
//
// 1 つ確かめるごとに、テスト番号 (1, 2, 3, ...) をデバッグ出力 (0x1000_0008) に書き込む。
//   全部通ったら   0x900D_0000 + テストの数 を書いて ecall で止まる
//   失敗したら     0xBAD0_0000 + テスト番号 を書いて ebreak で止まる
// テストベンチは「番号が 1 から順番に全部届いたか」を確かめる。
// プログラムの比較だけに頼ると、分岐命令が壊れていたときに失敗を見逃すかもしれないから。
//
// 使うレジスタ: s11 = I/O の番地、t4 = テスト番号、t6 = 期待値
// (コメントは // で書く。# で始まる行は C のプリプロセッサの命令になってしまうため)
// =============================================================================

    .section .text.start
    .globl _start

    .set TN, 0                  // テスト番号 (アセンブルするときに数える)

// 新しいテストを始める: t4 にテスト番号を入れる
.macro NEXT
    .set TN, TN + 1
    li   t4, TN
.endm

// 通ったことを報告する
.macro OK
    sw   t4, 8(s11)
.endm

// reg の値が exp か確かめる
.macro CHECK reg, exp
    NEXT
    li   t6, \exp
    bne  \reg, t6, fail
    OK
.endm

// 分岐するはず
.macro TAKEN op, a, b
    NEXT
    \op  \a, \b, 1f
    j    fail
1:  OK
.endm

// 分岐しないはず
.macro NOT_TAKEN op, a, b
    NEXT
    \op  \a, \b, fail
    OK
.endm

_start:
    lui  s11, 0x10000           // s11 = 0x1000_0000 (I/O)

// ---- LUI / ADDI / x0 --------------------------------------------------------
    lui  a0, 0x12345
    CHECK a0, 0x12345000
    addi a1, zero, -1
    CHECK a1, -1
    addi a2, a0, 0x678
    CHECK a2, 0x12345678
    addi a2, a2, -0x679         // 負の即値
    CHECK a2, 0x12344fff
    addi zero, zero, 5          // x0 に書いても 0 のまま
    CHECK zero, 0

// ---- AUIPC ------------------------------------------------------------------
    NEXT
here:
    auipc a0, 1                 // a0 = この命令の番地 + 0x1000
    lui  t6, %hi(here + 0x1000)
    addi t6, t6, %lo(here + 0x1000)
    bne  a0, t6, fail
    OK

// ---- JAL / JALR -------------------------------------------------------------
    NEXT
    jal  ra, jal_target         // ra = 次の命令の番地
jal_ret:
    j    fail                   // ここは飛ばされるはず
jal_target:
    lui  t6, %hi(jal_ret)
    addi t6, t6, %lo(jal_ret)
    bne  ra, t6, fail
    OK

    NEXT
    lui  a0, %hi(jalr_target - 3)
    addi a0, a0, %lo(jalr_target - 3)
    jalr ra, 4(a0)              // (target - 3) + 4 = target + 1。bit0 を 0 にして target へ
jalr_ret:
    j    fail
jalr_target:
    lui  t6, %hi(jalr_ret)
    addi t6, t6, %lo(jalr_ret)
    bne  ra, t6, fail
    OK

    // pc の bit0 が本当に 0 になったか。メモリは下位 2 ビットを捨てて読むので、pc が奇数でも
    // 同じ命令が読めてしまい、命令の動きだけでは気づけない。auipc で pc そのものを読んで確かめる
    NEXT
jalr_pc:
    auipc a0, 0
    lui  t6, %hi(jalr_pc)
    addi t6, t6, %lo(jalr_pc)
    bne  a0, t6, fail
    OK

// ---- 分岐 -------------------------------------------------------------------
    li   a0, 5
    li   a1, -3                 // 0xFFFF_FFFD (符号なしで見るととても大きい)
    li   a2, 5
    TAKEN     beq,  a0, a2
    NOT_TAKEN beq,  a0, a1
    TAKEN     bne,  a0, a1
    NOT_TAKEN bne,  a0, a2
    TAKEN     blt,  a1, a0      // -3 < 5
    NOT_TAKEN blt,  a0, a1
    NOT_TAKEN blt,  a0, a2      // 等しいときは分岐しない
    TAKEN     bge,  a0, a1
    TAKEN     bge,  a0, a2      // 等しいときは分岐する
    NOT_TAKEN bge,  a1, a0
    TAKEN     bltu, a0, a1      // 5 < 0xFFFF_FFFD
    NOT_TAKEN bltu, a1, a0
    TAKEN     bgeu, a1, a0
    NOT_TAKEN bgeu, a0, a1

    // 後ろへ戻る分岐 (ループ): 1 + 2 + ... + 10
    li   a3, 0
    li   a4, 10
sum_loop:
    add  a3, a3, a4
    addi a4, a4, -1
    bnez a4, sum_loop
    CHECK a3, 55

// ---- 即値との演算 -------------------------------------------------------------
    slti  a3, a1, 0
    CHECK a3, 1
    slti  a3, a0, -10
    CHECK a3, 0
    sltiu a3, a0, -1            // 5 < 0xFFFF_FFFF (即値も符号拡張してから符号なしで比べる)
    CHECK a3, 1
    sltiu a3, a1, 10
    CHECK a3, 0
    xori  a3, a0, -1            // ビット反転
    CHECK a3, 0xFFFFFFFA
    ori   a3, a0, 0x0F0
    CHECK a3, 0xF5
    andi  a3, a1, 0x7FF
    CHECK a3, 0x7FD
    slli  a3, a0, 4
    CHECK a3, 0x50
    slli  a3, a0, 31
    CHECK a3, 0x80000000
    srli  a3, a1, 28
    CHECK a3, 0xF
    srai  a3, a1, 1
    CHECK a3, -2
    srai  a3, a1, 31
    CHECK a3, -1

// ---- レジスタ同士の演算 ---------------------------------------------------------
    li   a4, 0x12345678
    li   a5, 0x0F0F0F0F
    li   a6, 4
    add  a3, a4, a5
    CHECK a3, 0x21436587
    li   a7, 0x7FFFFFFF
    addi t0, zero, 1
    add  a3, a7, t0             // あふれて負になる
    CHECK a3, 0x80000000
    sub  a3, a4, a5
    CHECK a3, 0x03254769
    sub  a3, zero, t0
    CHECK a3, -1
    sll  a3, a4, a6
    CHECK a3, 0x23456780
    li   t1, 36                 // シフト量は下位 5 ビットだけ使う: 36 → 4
    sll  a3, a4, t1
    CHECK a3, 0x23456780
    slt  a3, a1, a0
    CHECK a3, 1
    slt  a3, a0, a1
    CHECK a3, 0
    sltu a3, a1, a0
    CHECK a3, 0
    sltu a3, a0, a1
    CHECK a3, 1
    xor  a3, a4, a5
    CHECK a3, 0x1D3B5977
    srl  a3, a1, a6
    CHECK a3, 0x0FFFFFFF
    sra  a3, a1, a6
    CHECK a3, -1
    li   t1, 0x80000000
    sra  a3, t1, a6
    CHECK a3, 0xF8000000
    or   a3, a4, a5
    CHECK a3, 0x1F3F5F7F
    and  a3, a4, a5
    CHECK a3, 0x02040608
    add  a4, a4, a4             // 読むレジスタと書くレジスタが同じ
    CHECK a4, 0x2468ACF0

// ---- ロード ----------------------------------------------------------------
    lui  s10, %hi(data)
    addi s10, s10, %lo(data)    // s10 = data の番地
    lw   a3, 0(s10)
    CHECK a3, 0x8899AABB
    lb   a3, 0(s10)             // 0xBB を符号拡張
    CHECK a3, 0xFFFFFFBB
    lb   a3, 3(s10)
    CHECK a3, 0xFFFFFF88
    lbu  a3, 1(s10)
    CHECK a3, 0xAA
    lh   a3, 0(s10)
    CHECK a3, 0xFFFFAABB
    lh   a3, 2(s10)
    CHECK a3, 0xFFFF8899
    lhu  a3, 2(s10)
    CHECK a3, 0x8899
    lb   a3, 4(s10)             // 正の数のバイト
    CHECK a3, 0x7F
    lw   a3, -4(s10)            // 負のオフセット (data の前の語 = 0x1234_5678)
    CHECK a3, 0x12345678

// ---- ストア ----------------------------------------------------------------
    li   a4, 0x11223344
    sw   a4, 8(s10)
    lw   a3, 8(s10)
    CHECK a3, 0x11223344
    li   a4, 0xEE
    sb   a4, 9(s10)             // 2 バイト目だけ書き換える
    lw   a3, 8(s10)
    CHECK a3, 0x1122EE44
    li   a4, 0x5566
    sh   a4, 10(s10)            // 上位 2 バイトだけ書き換える
    lw   a3, 8(s10)
    CHECK a3, 0x5566EE44
    li   a4, 0xFFFFFF99
    sb   a4, 8(s10)             // 下位 1 バイトだけ (上位 24 ビットは無視される)
    lw   a3, 8(s10)
    CHECK a3, 0x5566EE99
    lw   a3, 0(s10)             // 隣の語が壊れていないか
    CHECK a3, 0x8899AABB

// ---- メモリマップド I/O ------------------------------------------------------
    li   a4, 0x2A
    sw   a4, 0(s11)             // LED に書く
    lw   a3, 0(s11)             // 読み戻す
    CHECK a3, 0x2A
    lw   a3, 4(s11)             // ボタン (テストベンチは押していない)
    CHECK a3, 0

// ---- FENCE (この CPU では何もしない) ------------------------------------------
    fence
    CHECK zero, 0

// ---- 全部通った ----------------------------------------------------------------
    li   t5, 0x900D0000 + TN
    sw   t5, 8(s11)
    ecall

fail:
    lui  t5, 0xBAD00
    or   t5, t5, t4
    sw   t5, 8(s11)
    ebreak

// ---- データ -----------------------------------------------------------------
    .data
    .align 2
    .word 0x12345678
data:
    .word 0x8899AABB
    .word 0x0000007F
    .word 0
