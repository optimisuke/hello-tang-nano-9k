// =============================================================================
// console.h: UART で文字を読み書きする関数と、小さい printf
// =============================================================================
#pragma once

void uart_putc(char c);           // 1 文字送る (送信 FIFO が満杯なら空くまで待つ)
int  uart_getc(void);             // 1 文字受け取る (届くまで待つ)
int  uart_has_data(void);         // 受け取った文字があれば 1

void puts_(const char *s);        // 文字列を送る (改行は足さない)
int  getline_(char *buf, int size);  // 1 行受け取る (打った文字は送り返す)。文字数を返す

// 使える書式: %d %i %u %x %X %c %s %p %%
//   幅と 0 埋め (%5d、%08x)、左寄せ (%-5d) も使える
int printf(const char *fmt, ...);
