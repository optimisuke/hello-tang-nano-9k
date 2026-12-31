// illegal.S: 知らない命令で止まるかのテスト
// 1 を出力してから、メモリの空いているところ (0 で埋まっている) へ飛ぶ。
// 命令 0x0000_0000 は RISC-V では「不正な命令」と決められているので、CPU は illegal = 1 で止まるはず。
    .section .text.start
    .globl _start
_start:
    lui  s11, 0x10000
    li   t0, 1
    sw   t0, 8(s11)
    j    empty
    li   t0, 2              // ここは実行されない
    sw   t0, 8(s11)
    .balign 64
empty:
    .word 0
