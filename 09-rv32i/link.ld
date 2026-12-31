/* =============================================================================
 * リンカスクリプト: プログラムをメモリのどこに置くかを決める
 *   0x0000_0000 から 8KB のメモリに、命令 (.text) → 定数 (.rodata) → 変数 (.data, .bss) の順に置く
 *   CPU はリセットすると 0 番地から実行するので、_start を先頭に置く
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
    .bss    : { *(.bss*) *(.sbss*) *(COMMON) } > RAM
    _stack_top = ORIGIN(RAM) + LENGTH(RAM);   /* スタックはメモリの最後から下へ伸ばす (Step 10 で使う) */
}
