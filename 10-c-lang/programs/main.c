// =============================================================================
// main.c: 流れる LED (C 言語版)
//
// 光が左右に往復する。S1 を押している間は速くなる。
// =============================================================================
#include <stdint.h>
#include "io.h"

#ifndef DELAY
#define DELAY 150000          // 1 コマの待ち時間 (ループの回数)。シミュレーションでは小さくする
#endif

// 何もしないループで待つ。volatile にしないと、GCC が「何もしていない」と気づいてループごと消す
static void delay(uint32_t n) {
    for (volatile uint32_t i = 0; i < n; i++) { }
}

int main(void) {
    int pos = 0;              // 光っている LED の場所 (0〜5)
    int dir = 1;              // 1: 左へ、-1: 右へ

    for (;;) {
        LED = 1u << pos;

        // S1 を押していると 4 倍速
        delay((BUTTON & 1) ? DELAY / 4 : DELAY);

        if (pos + dir < 0 || pos + dir > 5)
            dir = -dir;       // 端で向きを変える
        pos += dir;
    }
}
