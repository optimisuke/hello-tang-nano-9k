// =============================================================================
// io.h: メモリマップド I/O の番地 (lib/rv32i_soc.v のメモリマップと同じ)
//
// volatile: 「この番地の値は、プログラムの知らないところで変わる / 書くと何かが起きる」。
// GCC が読み書きを省略したり、まとめたり、順番を入れ替えたりしないようにする。
// =============================================================================
#pragma once
#include <stdint.h>

#define LED     (*(volatile uint32_t *)0x10000000)   // 書くと LED に出る
#define BUTTON  (*(volatile uint32_t *)0x10000004)   // bit0 = S1 を押しているか
#define DEBUG   (*(volatile uint32_t *)0x10000008)   // テストベンチへの出力
#define UART_DATA   (*(volatile uint32_t *)0x1000000C)   // 書くと送信、読むと受信した 1 文字 (Step 11)
#define UART_STATUS (*(volatile uint32_t *)0x10000010)   // bit0 = 送信 FIFO が満杯、bit1 = 受信した文字がある
#define UART_TX_FULL  (1u << 0)
#define UART_RX_READY (1u << 1)
