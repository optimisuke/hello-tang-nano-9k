# Tang Nano 9K ってどんなボード?

Sipeed が作っている、小さくて安い FPGA ボードです。USB-C 1 本で書き込みも通信もできます。

## 主な仕様

| 項目 | 内容 |
|---|---|
| FPGA | Gowin **GW1NR-LV9QN88PC6/I5**(GW1NR-9 ファミリ) |
| ロジック | **8,640 LUT4** / 6,480 FF |
| ブロック RAM (BSRAM) | 26 個 × 18Kbit ≒ 468Kbit(≒ 58KB) |
| 分散 RAM (SSRAM) | 17Kbit |
| PSRAM | **64Mbit (8MB)** を FPGA と同じパッケージに内蔵 |
| DSP | 9×9 掛け算器 40 個(18×18 なら 20 個) |
| PLL | 2 個(27MHz から別の周波数を作れる) |
| ユーザー Flash | 608Kbit(FPGA 内蔵) |
| 外付け SPI Flash | 32Mbit(ビットストリームやデータを保存) |
| クロック | **27MHz** の水晶 |
| LED | 6 個(**負論理**:0 で点灯) |
| ボタン | 2 個(S1, S2。**負論理**:押すと 0) |
| USB-C | BL702 チップ経由で **JTAG(書き込み)+ UART(シリアル)** |
| 映像 | HDMI 端子、RGB LCD 用 40 ピン FPC コネクタ |
| その他 | SPI LCD 用コネクタ、microSD スロット、2.54mm ピッチのピンヘッダ |

## 今のところ使っているピン

全ステップ共通で [`common/tangnano9k.cst`](../common/tangnano9k.cst) に書いてあります。

| 信号 | ピン | 電圧 | 備考 |
|---|---|---|---|
| `clk` | 52 | 3.3V | 27MHz |
| `btn1_n` (S1) | 3 | 1.8V | 押すと 0 |
| `btn2_n` (S2) | 4 | 1.8V | 押すと 0 |
| `led_n[0]`〜`[5]` | 10, 11, 13, 14, 15, 16 | 1.8V | 0 で点灯 |
| `uart_tx` | 17 | 3.3V | FPGA → PC |
| `uart_rx` | 18 | 3.3V | PC → FPGA |

> **電圧に注意**:Tang Nano 9K は IO の Bank ごとに電圧が違います(1.8V と 3.3V)。
> 外部の部品をピンヘッダにつなぐときは、そのピンの Bank の電圧を回路図で確認してください。

## 「FPGA の中身」をざっくり

```
┌──────────────── GW1NR-9 ────────────────┐
│  CLU (LUT4 + FF) がたくさん  ← 論理回路    │
│  BSRAM  ← メモリ (CPU の命令・データ置き場)   │
│  DSP    ← 掛け算器                         │
│  PLL    ← クロック生成                      │
│  IOB    ← 外のピンとの出入り口               │
│  ─── 同じパッケージ内 ───                    │
│  PSRAM 8MB ← 大容量メモリ (使うには専用回路が必要) │
└─────────────────────────────────────────┘
```

- **LUT4**:4 入力の「なんでも論理関数」。真理値表を覚えておく小さなメモリ
- **FF**:1 ビットの記憶素子。`always @(posedge clk)` で作られる
- `make report` で、自分の回路が何個使っているか確認できる

8,640 LUT あれば、**簡単な RISC-V CPU(数千 LUT)**は十分に載ります。

## 書き込み先は 2 つ

| コマンド | 書き込み先 | 電源を切ると | 速さ |
|---|---|---|---|
| `make load` | SRAM(FPGA 内部の設定メモリ) | 消える | 速い |
| `make flash` | SPI Flash | 残る(電源投入時に自動で読み込む) | 遅め |

普段の試行錯誤は `make load`、完成したら `make flash` という使い分けがおすすめです。

## 参考リンク

- Sipeed Wiki(Tang Nano 9K):https://wiki.sipeed.com/hardware/en/tang/Tang-Nano-9K/Nano-9K.html
- 回路図・データシート:上の Wiki の「Resources」から
- Apicula(Gowin FPGA のオープンソース解析):https://github.com/YosysHQ/apicula
- Lushay Labs の Tang Nano 9K チュートリアル(英語、オープンソースツールで分かりやすい):https://learn.lushaylabs.com/
