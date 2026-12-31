// =============================================================================
// console.c: UART で文字を読み書きする関数と、小さい printf
//
// 標準ライブラリの printf は使えない (-nostdlib) ので、よく使う書式だけを自分で作る。
// printf は文字列を組み立てて、最後は uart_putc で 1 文字ずつ送るだけ。
// =============================================================================
#include <stdarg.h>         // 可変個の引数 (va_list)。コンパイラに付いてくるヘッダなので使える
#include <stdint.h>
#include "io.h"
#include "console.h"

void uart_putc(char c) {
    while (UART_STATUS & UART_TX_FULL) { }      // 送信 FIFO が満杯なら、空くまで待つ
    UART_DATA = (uint8_t)c;
}

int uart_has_data(void) {
    return (UART_STATUS & UART_RX_READY) != 0;
}

int uart_getc(void) {
    while (!uart_has_data()) { }                // 届くまで待つ
    return UART_DATA & 0xFF;                    // 読むと受信 FIFO から 1 文字取り出される
}

// 改行は \r\n にして送る (ターミナルは \r で行の先頭に戻り、\n で次の行に進む)
static void put_char(char c) {
    if (c == '\n') uart_putc('\r');
    uart_putc(c);
}

void puts_(const char *s) {
    while (*s) put_char(*s++);
}

int getline_(char *buf, int size) {
    int n = 0;
    for (;;) {
        int c = uart_getc();
        if (c == '\r' || c == '\n') {           // Enter (screen は \r を送ってくる)
            put_char('\n');
            break;
        } else if ((c == 0x7F || c == '\b') && n > 0) {   // Backspace: 1 バイト消す (英数字だけ)
            n--;
            puts_("\b \b");                     // 1 文字戻って、空白で消して、また戻る
        } else if (c >= 0x20 && c != 0x7F && n < size - 1) {
            buf[n++] = (char)c;
            uart_putc((char)c);                 // 打った文字を送り返す (エコー)
        }
    }
    buf[n] = 0;
    return n;
}

// ---- printf --------------------------------------------------------------------------
// 数値を、base 進数の文字列にして送る。width に足りなければ pad (' ' か '0') で埋める
static int put_number(uint32_t u, int neg, unsigned base, int upper, int width, char pad, int left) {
    char tmp[12];
    const char *digits = upper ? "0123456789ABCDEF" : "0123456789abcdef";
    int n = 0, count = 0;
    do { tmp[n++] = digits[u % base]; u /= base; } while (u);   // 下の桁から作る
    int len = n + neg;

    if (neg && pad == '0') { put_char('-'); count++; neg = 0; }   // -0005 のように、- は 0 の前
    if (!left) for (; len < width; width--) { put_char(pad); count++; }
    if (neg) { put_char('-'); count++; }
    while (n) { put_char(tmp[--n]); count++; }                    // 上の桁から送る
    if (left) for (; len < width; width--) { put_char(' '); count++; }
    return count;
}

int printf(const char *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    int count = 0;

    for (; *fmt; fmt++) {
        if (*fmt != '%') { put_char(*fmt); count++; continue; }

        // %[-][0][幅]変換
        fmt++;
        int left = 0, width = 0;
        char pad = ' ';
        if (*fmt == '-') { left = 1; fmt++; }
        if (*fmt == '0') { pad = '0'; fmt++; }
        while (*fmt >= '0' && *fmt <= '9') width = width * 10 + (*fmt++ - '0');
        if (*fmt == 'l') fmt++;                 // %ld は %d と同じ (long も 32 ビット)

        switch (*fmt) {
            case 'd': case 'i': {
                int v = va_arg(ap, int);
                uint32_t u = v < 0 ? -(uint32_t)v : (uint32_t)v;
                count += put_number(u, v < 0, 10, 0, width, pad, left);
                break;
            }
            case 'u': count += put_number(va_arg(ap, unsigned), 0, 10, 0, width, pad, left); break;
            case 'x': count += put_number(va_arg(ap, unsigned), 0, 16, 0, width, pad, left); break;
            case 'X': count += put_number(va_arg(ap, unsigned), 0, 16, 1, width, pad, left); break;
            case 'p':
                puts_("0x"); count += 2;
                count += put_number((uint32_t)va_arg(ap, void *), 0, 16, 0, 8, '0', 0);
                break;
            case 'c': put_char((char)va_arg(ap, int)); count++; break;
            case 's': {
                const char *s = va_arg(ap, const char *);
                int len = 0;
                while (s[len]) len++;
                if (!left) for (; len < width; width--) { put_char(' '); count++; }
                puts_(s); count += len;
                if (left) for (; len < width; width--) { put_char(' '); count++; }
                break;
            }
            case '%': put_char('%'); count++; break;
            case 0:   fmt--; break;             // 文字列の最後が % だった
            default:  put_char('%'); put_char(*fmt); count += 2; break;   // 知らない書式はそのまま出す
        }
    }
    va_end(ap);
    return count;
}
