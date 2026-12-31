# hello-tang-nano-9k

Tang Nano 9K(Gowin GW1NR-9 FPGA ボード)で、Lチカから CPU 自作まで、**理解しながら**段階的に進めていく学習リポジトリ。
Mac と**オープンソースのツールだけ**で開発する。

ボードの詳細は [docs/board.md](docs/board.md)、進めながら分かったことは [docs/learning-notes.md](docs/learning-notes.md) を参照。

## ステップ

| # | 内容 | 学ぶこと | 状態 |
|---|---|---|---|
| [01](01-blink) | Lチカ | 分周カウンタ、`always @(posedge clk)`、`<=`、制約ファイル | ✅ 実機 |
| [02](02-led-patterns) | LED パターン | クロックイネーブル、モジュール分割、シフト、自己チェック型テストベンチ | ✅ 実機 |
| [03](03-button) | ボタン入力 | 同期化(メタステーブル)、チャタリング除去、エッジ検出 | ✅ 実機 |
| [04](04-pwm-fsm) | PWM とステートマシン | PWM、FSM、`always @(*)`、`generate`、DSP | ✅ 実機 |
| [05](05-uart-echo) | UART エコーバック | シリアル通信、オーバーサンプリング、`fork/join` | ✅ 実機 ⚠️ |
| [06](06-uart-fifo) | FIFO 付き UART | FIFO、リングバッファ、分散 RAM、弱点を突くテスト | ✅ 実機 |
| [07](07-alu-regfile) | ALU とレジスタファイル | データパスと制御、符号付き/符号なし、網羅テスト | ✅ sim |
| [08](08-mini-cpu) | 超ミニ 8 ビット CPU | 命令セット、フェッチ・デコード・実行、アセンブラ、リセット | ✅ sim |
| [09](09-rv32i) | RISC-V (RV32I) CPU | 本物の命令セット、マルチサイクル、メモリマップド I/O、GCC | ✅ 実機 |
| [10](10-c-lang) | C 言語で動かす | スタートアップ、リンカスクリプト、libgcc、volatile | ✅ 実機 |
| [11](11-uart-printf) | UART で printf | 周辺回路を足す、ポーリング、printf の中身 | ✅ 実機 |
| 発展 | HDMI / PSRAM / LCD | PLL、映像タイミング、メモリコントローラ | 💭 |

✅ 実機 = 実機で動作確認済み / ✅ sim = シミュレーションと合成は通っている(実機はまだ)
⚠️ 05:キーボード入力は OK。連続して送ると 1 文字おきに抜ける(わざと残している。06 で FIFO を入れて直した)

各ステップのフォルダに README があり、そのステップで学ぶことを説明している。

## 環境構築(macOS / Apple Silicon)

[OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build) を `~/opt/oss-cad-suite` に展開する。必要なツールが全部入っている。

```sh
# https://github.com/YosysHQ/oss-cad-suite-build/releases から darwin-arm64 版を落とす
mkdir -p ~/opt
tar -xzf oss-cad-suite-darwin-arm64-YYYYMMDD.tgz -C ~/opt
```

Makefile がフルパスでツールを呼ぶので、PATH の設定はいらない。別の場所に置いた場合は `make OSS_CAD=/path/to/oss-cad-suite` で指定する。

| ツール | 役割 |
|---|---|
| **Yosys** | 論理合成(Verilog → 回路の部品表) |
| **nextpnr-himbaechel** | 配置配線(部品をチップのどこに置き、どうつなぐか) |
| **Apicula** (`gowin_pack`) | Gowin 用のビットストリーム生成 |
| **openFPGALoader** | ボードへの書き込み |
| **Icarus Verilog** | シミュレーション |
| **Verilator** | lint(静的チェック)。将来は高速シミュレーションにも使う |
| **GTKWave** | 波形ビューア |

## 使い方

各ステップのフォルダで:

```sh
make sim      # シミュレーション (PASS / FAIL が出る)
make wave     # 波形を見る (主な信号が並んだ状態で GTKWave が開く)
make lint     # Verilator で静的チェック
make          # ビットストリームを作る (build/*.fs)
make report   # 使ったリソース (LUT・FF の数) と最大周波数
make load     # FPGA に書き込む (SRAM。電源を切ると消える)
make flash    # Flash に書き込む (電源を切っても残る)
```

リポジトリのルートで:

```sh
make test     # 全ステップのシミュレーション
make lint     # 全ステップの lint
make build    # 全ステップのビルド
```

## ビルドの流れ

```
 *.v ──Yosys──▶ build/top.json ──nextpnr──▶ build/top_pnr.json ──gowin_pack──▶ build/top.fs ──openFPGALoader──▶ 🔌 Tang Nano 9K
       論理合成                  配置配線 (+ .cst でピン指定)        ビットストリーム          書き込み
```

## ディレクトリ構成

```
common/
  build.mk          全ステップ共通のビルドルール (各ステップの Makefile が include する)
  tangnano9k.cst    ピン制約 (全ステップ共通)
lib/                ステップをまたいで使い回すモジュール
  tick.v            一定間隔のパルス
  debounce.v        ボタンの同期化・チャタリング除去・エッジ検出
  pwm.v             8bit PWM
  uart_tx.v         UART 送信
  uart_rx.v         UART 受信
  fifo.v            同期 FIFO (リングバッファ)
  alu.v             ALU (演算の番号は RISC-V に合わせてある)
  regfile.v         レジスタファイル (2 読み出し + 1 書き込み)
  rv32i_core.v      RISC-V (RV32I) CPU
  rv32i_soc.v       CPU + メモリ 8KB + I/O (LED、ボタン、UART。メモリマップド I/O)
  rv32i_top.v       RISC-V CPU のトップ (Step 09〜11)
  sw/               C のスタートアップ (start.S, crt.c)、リンカスクリプト、I/O の番地 (Step 10〜11)
NN-xxx/             各ステップ (設計 *.v, テストベンチ tb_*.v, Makefile, README.md)
docs/               ボード解説、CPU ロードマップ、学びのメモ
```

## つまずいたら

- **`make load` でボードが見つからない**:USB-C ケーブルが充電専用でないか確認する。`~/opt/oss-cad-suite/bin/openFPGALoader --detect` で認識されるか見る
- **書き込んでも動かない**:`make report` で最大周波数が 27MHz を超えているか(PASS か)を見る。ポート名が `common/tangnano9k.cst` と合っているかも確認する
- **macOS の古い make で PATH が効かない**:そのため `build.mk` ではツールをフルパスで呼んでいる
