// =============================================================================
// crt.c: main の前と後の処理 (C ランタイム) と、GCC が勝手に呼ぶ関数
//
// crt = C RunTime。普通は C のライブラリが用意してくれるが、-nostdlib なので自分で書く。
// =============================================================================
#include <stddef.h>
#include <stdint.h>

int main(void);

// link.ld で決めた番地 (中身ではなく、番地だけに意味がある)
extern uint32_t __bss_start[], __bss_end[];

// start.S から呼ばれる
void crt_main(void) {
    // .bss (初期値のないグローバル変数) を 0 で埋める。
    // C では「初期値を書かなかったグローバル変数は 0」と決まっている
    for (uint32_t *p = __bss_start; p < __bss_end; p++)
        *p = 0;

    main();

    // main から戻ったら、ecall で CPU を止める (この CPU は ecall で止まるように作った)
    __asm__ volatile ("ecall");
    for (;;) { }
}

// ---- GCC が勝手に呼ぶことがある関数 -------------------------------------------------
// 構造体や配列をまとめて 0 にしたり、コピーしたりするとき、GCC は memset / memcpy の
// 呼び出しにする。-nostdlib でも呼ぶので、自分で用意しておく。
//
// 注意: この中のループも、GCC は「memset を呼べば速い」と考えて memset の呼び出しに
// 変えてしまう (無限の呼び出しになる)。Makefile の -fno-tree-loop-distribute-patterns で止めている。
void *memset(void *dst, int c, size_t n) {
    uint8_t *d = dst;
    while (n--) *d++ = (uint8_t)c;
    return dst;
}

void *memcpy(void *dst, const void *src, size_t n) {
    uint8_t *d = dst;
    const uint8_t *s = src;
    while (n--) *d++ = *s++;
    return dst;
}
