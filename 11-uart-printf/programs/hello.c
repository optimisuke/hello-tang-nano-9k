// =============================================================================
// hello.c: UART で printf。Mac のターミナル (make term) で見る
//
//   1. あいさつと、いくつかの計算の結果を表示する
//   2. あとは、打った 1 行をそのまま送り返す (LED に文字数を出す)
//
// S2 でリセットすると、最初から表示し直す。
// =============================================================================
#include <stdint.h>
#include "io.h"
#include "console.h"

volatile int v_a = 1234, v_b = 5678;   // GCC に値を教えない (CPU で計算させる)

static int fib(int n) { return n < 2 ? n : fib(n - 1) + fib(n - 2); }

int main(void) {
    printf("\n");
    printf("==========================================\n");
    printf(" Hello from my RISC-V CPU on Tang Nano 9K!\n");
    printf(" 自作の RV32I CPU (27MHz) で printf しています\n");
    printf("==========================================\n\n");

    printf("%d * %d = %d\n", v_a, v_b, v_a * v_b);
    printf("%d / 7 = %d あまり %d\n", v_a * v_b, v_a * v_b / 7, v_a * v_b % 7);
    printf("0x%08x, %X, %5d|, %-5d|, %c, %s, %%\n", 0xBEEFu * v_a, 255, v_b, -v_a, 'Z', "abc");
    int local = 0;
    printf("番地: main = %p, グローバル変数 v_a = %p, ローカル変数 = %p\n\n",
           (void *)main, (void *)&v_a, (void *)&local);   // 命令、.data、スタック

    for (int i = 1; i <= 15; i++)
        printf("fib(%2d) = %3d%s", i, fib(i), (i % 5 == 0) ? "\n" : "   ");

    printf("\n何か打って Enter (打った文字を送り返します)\n");
    for (int line = 1;; line++) {
        char buf[64];
        printf("%d> ", line);
        int n = getline_(buf, sizeof buf);
        printf("「%s」(%d バイト)\n", buf, n);
        LED = n;
    }
}
