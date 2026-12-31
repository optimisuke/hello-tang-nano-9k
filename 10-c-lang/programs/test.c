// =============================================================================
// test.c: C 言語のいろいろな機能が、自作の CPU で正しく動くかのテスト
//
// Step 09 の test.S と同じく、1 つ確かめるごとにテスト番号 (1, 2, 3, ...) を DEBUG に書く。
//   全部通ったら   0x900D_0000 + テストの数
//   失敗したら     0xBAD0_0000 + テスト番号 (そこで止まる)
//
// 注意: GCC は、コンパイルするときに答えが分かる計算を先にやってしまう (3 * 4 → 12)。
// それでは CPU のテストにならないので、入力の値は volatile 変数から読む (GCC には値が分からない)。
// =============================================================================
#include <stddef.h>
#include <stdint.h>
#include "io.h"

// string.h は C のライブラリのヘッダなので、ここにはない (-nostdlib)。
// stdint.h や stddef.h はコンパイラに付いてくるので使える。memcpy の中身は crt.c にある
void *memcpy(void *dst, const void *src, size_t n);

static int test_no = 0;

static void check(int ok) {
    test_no++;
    if (ok) {
        DEBUG = test_no;
    } else {
        DEBUG = 0xBAD00000u | test_no;
        __asm__ volatile ("ebreak");          // 止まる
    }
}

// ---- テストに使う値 (volatile: GCC に値を知らせない) ----------------------------------
volatile int32_t  v_1234 = 1234, v_5678 = 5678, v_m7 = -7, v_6 = 6, v_m100 = -100, v_7 = 7;
volatile uint32_t v_ffffffff = 0xFFFFFFFFu, v_3 = 3, v_100000 = 100000;
volatile int      v_15 = 15, v_5 = 5;

// ---- グローバル変数 ------------------------------------------------------------------
int g_init = 12345;                 // 初期値あり → .data (プログラムと一緒にメモリに入っている)
int g_zero[8];                      // 初期値なし → .bss  (crt.c が 0 で埋める)
const char g_hello[] = "Hello, RISC-V!";   // 定数 → .rodata

// ---- 関数 ----------------------------------------------------------------------------
// 再帰呼び出し: 呼ぶたびに戻り番地 (ra) と n をスタックに積む
static int fib(int n) {
    return (n < 2) ? n : fib(n - 1) + fib(n - 2);
}

// case が多い switch は、GCC が「番地の表 (ジャンプテーブル)」にして jalr で飛ぶことが多い
static int __attribute__((noinline)) sw(int x) {
    switch (x) {
        case 0: return 11;  case 1: return 22;  case 2: return 33;  case 3: return 44;
        case 4: return 55;  case 5: return 66;  case 6: return 77;  case 7: return 88;
        default: return -1;
    }
}

static int add(int a, int b) { return a + b; }
static int sub(int a, int b) { return a - b; }

static unsigned my_strlen(const char *s) {
    unsigned n = 0;
    while (s[n]) n++;
    return n;
}

// 数値を 10 進数の文字列にする (1 文字ずつ書く → sb 命令)
static void to_dec(int v, char *buf) {
    char tmp[12];
    int n = 0, neg = v < 0;
    unsigned u = neg ? -(unsigned)v : (unsigned)v;
    do { tmp[n++] = '0' + u % 10; u /= 10; } while (u);
    if (neg) *buf++ = '-';
    while (n) *buf++ = tmp[--n];
    *buf = 0;
}

static int str_eq(const char *a, const char *b) {
    while (*a && *a == *b) { a++; b++; }
    return *a == *b;
}

struct point { int x, y; char name[16]; };

int main(void) {
    // 1-3. グローバル変数 (.data / .bss / .rodata)
    check(g_init == 12345);
    {
        int all_zero = 1;
        for (int i = 0; i < 8; i++) all_zero &= (g_zero[i] == 0);
        check(all_zero);
    }
    check(my_strlen(g_hello) == 14 && g_hello[7] == 'R');

    // 4. グローバル変数に書いて読む
    g_init += v_5;
    g_zero[3] = 42;
    check(g_init == 12350 && g_zero[3] == 42 && g_zero[2] == 0);

    // 5. ローカル変数の配列とループ
    {
        int a[10], sum = 0;
        for (int i = 0; i < 10; i++) a[i] = i * v_5;       // 0, 5, 10, ...
        for (int i = 0; i < 10; i++) sum += a[i];
        check(sum == 225);
    }

    // 6. 再帰呼び出し (スタック)
    check(fib(v_15) == 610);

    // 7-9. 掛け算 (RV32I には命令がないので、libgcc の __mulsi3 が呼ばれる)
    check(v_1234 * v_5678 == 7006652);
    check(v_m7 * v_6 == -42);
    check((uint32_t)v_ffffffff * v_3 == 0xFFFFFFFDu);       // あふれる

    // 10-13. 割り算と余り (libgcc の __divsi3 / __modsi3 / __udivsi3)
    check(v_100000 / v_7 == 14285 && v_100000 % v_7 == 5);
    check(v_m100 / v_7 == -14);                              // C の割り算は 0 の方へ切り捨て
    check(v_m100 % v_7 == -2);
    check(v_ffffffff / v_3 == 0x55555555u);

    // 14-15. 64 ビットの計算 (32 ビットのレジスタ 2 つで計算する)
    {
        uint64_t a = ((uint64_t)v_ffffffff << 8) + v_5;    // 0xFF_FFFF_FF05
        check((uint32_t)(a >> 32) == 0xFF && (uint32_t)a == 0xFFFFFF05u);
        uint64_t m = (uint64_t)v_100000 * v_100000;          // 10^10 (32 ビットを超える)
        check(m == 10000000000ull);
    }

    // 16. switch (ジャンプテーブル)
    {
        int ok = 1;
        for (int i = 0; i < 8; i++) ok &= (sw(i + (v_5 - 5)) == 11 * (i + 1));
        ok &= (sw(v_15) == -1);
        check(ok);
    }

    // 17. 関数ポインタ (jalr で飛ぶ)
    {
        int (*ops[2])(int, int) = { add, sub };
        check(ops[v_5 & 1](v_15, v_5) == 10 && ops[0](v_15, v_5) == 20);
    }

    // 18-19. 構造体 (GCC が memset / memcpy を呼ぶことがある)
    {
        struct point p = { 0 };
        check(p.x == 0 && p.y == 0 && p.name[15] == 0);
        p.x = v_5; p.y = v_7;
        memcpy(p.name, g_hello, 6);
        struct point q = p;                                  // 構造体のコピー
        check(q.x == 5 && q.y == 7 && q.name[0] == 'H' && q.name[4] == 'o' && q.name[6] == 0);
    }

    // 20. 符号付き / 符号なしの小さい型 (lb / lbu / lh / lhu)
    {
        volatile int8_t   c = -5;
        volatile uint8_t  uc = 250;
        volatile int16_t  s = -30000;
        volatile uint16_t us = 60000;
        check(c + uc == 245 && s + us == 30000);
    }

    // 21. 並べ替え (配列、ポインタ、比較)
    {
        int a[6] = { 5, -3, 9, 0, -8, 2 };
        a[0] += v_5 - 5;                                     // GCC に値を決めさせない
        for (int i = 0; i < 6; i++)
            for (int j = 0; j < 5 - i; j++)
                if (a[j] > a[j + 1]) { int t = a[j]; a[j] = a[j + 1]; a[j + 1] = t; }
        check(a[0] == -8 && a[1] == -3 && a[2] == 0 && a[3] == 2 && a[4] == 5 && a[5] == 9);
    }

    // 22. 数値を文字列にする (1 バイトずつの書き込み、割り算)
    {
        char buf[16];
        to_dec(v_m100 * v_1234 - v_5, buf);
        int ok = str_eq(buf, "-123405");
        // 書き終えた後で先頭の 1 文字だけ書き換える。後ろの文字が壊れていないか
        // (順番に書くだけだと、1 バイトの書き込みが隣のバイトを壊していても、後から上書きされて気づけない)
        buf[0] = '+';
        ok &= str_eq(buf, "+123405");
        to_dec(v_7 - 7, buf);
        ok &= str_eq(buf, "0");
        check(ok);
    }

    // 23. 右シフト (符号付きは算術シフト = srai / sra、符号なしは論理シフト = srli / srl)
    check((v_m100 >> 2) == -25 && (int32_t)(v_ffffffff >> 4) == 0x0FFFFFFF && (v_m7 >> v_5) == -1);

    DEBUG = 0x900D0000u | test_no;
    return 0;                                                // crt.c が ecall で止める
}
