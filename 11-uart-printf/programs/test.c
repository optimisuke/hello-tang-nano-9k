// =============================================================================
// test.c: printf と 1 行入力のテスト (シミュレーション用)
//
// テストベンチが UART の出力を受け取り、期待どおりの文字列かを 1 バイトずつ比べる。
// 入力は、テストベンチが UART に送ってくる。
// =============================================================================
#include "console.h"

int main(void) {
    // 書式いろいろ
    printf("A:%d|%i|%u|%x|%X|%c|%s|%%\n", -123, 456, 4000000000u, 0xbeefu, 0xBEEFu, 'Z', "abc");
    printf("B:[%5d][%-5d][%05d][%08x][%3s][%-3s]\n", 42, 42, -42, 0x1234, "a", "b");
    printf("C:%d %d %d\n", 0, 2147483647, (int)0x80000000u);   // 0、一番大きい数、一番小さい数
    printf("D:%p 日本語\n", (void *)0x1234);
    // 送信 FIFO (16 文字) より長い行。満杯のときに CPU が待てるか (1 文字も落とさないか)
    printf("E:0123456789abcdefghijklmnopqrstuvwxyz0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ\n");

    // 1 行入力
    char buf[16];
    int n;
    n = getline_(buf, sizeof buf);
    printf("F:[%s](%d)\n", buf, n);
    n = getline_(buf, sizeof buf);          // Backspace を含む
    printf("G:[%s](%d)\n", buf, n);
    n = getline_(buf, sizeof buf);          // 一気に 20 文字 (入りきらない分は捨てる)
    printf("H:[%s](%d)\n", buf, n);

    printf("END\n");
    return 0;
}
