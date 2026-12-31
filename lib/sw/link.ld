/* =============================================================================
 * リンカスクリプト: プログラムをメモリのどこに置くかを決める
 *
 *   0x0000 ┌─────────────────┐
 *          │ .text   命令      │  start.S の _start を先頭に置く (リセットで 0 番地から実行するため)
 *          │ .rodata 定数      │  文字列や const の配列
 *          │ .data   変数      │  初期値のあるグローバル変数
 *          │ .bss    変数      │  初期値のないグローバル変数 (crt.c が 0 で埋める)
 *          │   ↓ 空き          │
 *          │   ↑ スタック      │  関数のローカル変数や戻り番地。下へ伸びる
 *   0x2000 └─────────────────┘  ← _stack_top (sp の最初の値)
 * ============================================================================= */
OUTPUT_ARCH(riscv)
ENTRY(_start)

MEMORY {
    RAM (rwx) : ORIGIN = 0x00000000, LENGTH = 8K
}

SECTIONS {
    .text   : { *(.text.start) *(.text*) } > RAM
    .rodata : { *(.rodata*) *(.srodata*) } > RAM
    .data   : { *(.data*) *(.sdata*) } > RAM
    .bss (NOLOAD) : {
        . = ALIGN(4);
        __bss_start = .;
        *(.bss*) *(.sbss*) *(COMMON)
        . = ALIGN(4);
        __bss_end = .;
    } > RAM
    _stack_top = ORIGIN(RAM) + LENGTH(RAM);

    /* 例外処理 (C++) のための表などは使わないので捨てる */
    /DISCARD/ : { *(.eh_frame*) *(.comment) }
}
