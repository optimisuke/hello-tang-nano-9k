# AGENTS.md

Tang Nano 9K (Gowin GW1NR-LV9QN88PC6/I5) で FPGA を学ぶリポジトリ。
オーナーは FPGA の経験はあるがブランクがあり、**理解しながら**進めたい。最終目標は CPU 自作 (RISC-V で C 言語を動かす)。

## 進め方の方針

- **学習が目的**。コードを書く前に「何をするか・なぜそう書くか」を説明し、書いた後に動作を確認する
- 1 ステップ = 1 つの新しい概念。一度に詰め込みすぎない
- 各ステップの README.md に「学ぶこと」と「やってみよう」(練習問題) を書く
- 練習問題の答えは、聞かれるまで書かない
- 説明・コメント・README は**日本語**。識別子は英語

## 開発環境

- macOS (Apple Silicon)。ツールは OSS CAD Suite を `~/opt/oss-cad-suite` に置いている
- macOS 標準の make (3.81) は `export PATH` が直接実行されるコマンドに効かないので、`common/build.mk` ではツールを `$(BIN)/yosys` のようにフルパスで呼ぶ。新しいツールを足すときも同じようにする
- RISC-V のプログラムは Homebrew の `riscv64-elf-gcc` (`-march=rv32i -mabi=ilp32`) で作る
- フロー:Yosys (`synth_gowin`) → nextpnr-himbaechel (`--vopt family=GW1N-9C`) → gowin_pack → openFPGALoader (`-b tangnano9k`)

## コマンド

```sh
make test     # ルート: 全ステップのシミュレーションが PASS するか
make lint     # ルート: 全ステップを Verilator で lint
make build    # ルート: 全ステップを合成・配置配線

# 各ステップのフォルダで
make sim / make wave / make lint / make / make report / make load / make flash
```

変更したら最低でも `make test && make lint && make build` をルートで通す。
実機での確認 (`make load`) はオーナーが行う。ボードがつながっていないときは「実機未確認」と明記する。

## ディレクトリの約束

- `NN-name/`:ステップ。`<top>.v`、`tb_<top>.v`、`Makefile`、`README.md` を置く
- ステップの `Makefile` は `TOP` `SRCS` `CST` `TB` を決めて `../common/build.mk` を include するだけにする。合成やシミュレーションの前に生成するファイル (CPU のプログラムなど) があるときは `EXTRA_DEPS` / `SIM_DEPS` に書く
- `lib/`:2 つ以上のステップで使うモジュール。動作を変えるときは、それを使う全ステップのテストを通す
- `lib/sw/`:RISC-V の C プログラム用のスタートアップ、リンカスクリプト、`io.h`。C のビルドの手順は `common/riscv_c.mk`
- `common/tangnano9k.cst`:全ステップ共通のピン制約。トップのポート名はここに合わせる
  (`clk`, `btn1_n`, `btn2_n`, `led_n[5:0]`, `uart_tx`, `uart_rx`)。新しいピンはここに追記する
- `docs/`:ボード解説 (`board.md`) と CPU ロードマップ (`cpu-roadmap.md`)
- `build/` は生成物。コミットしない

## Verilog のコーディング規約

- Verilog-2005 + 必要に応じて SystemVerilog の一部 (`iverilog -g2012`, `read_verilog -sv`)
- 各ファイルの先頭に `` `timescale 1ns / 1ps `` と `` `default_nettype none ``、末尾に `` `default_nettype wire ``
- 順序回路は `always @(posedge clk)` + `<=`、組み合わせ回路は `always @(*)` + `=`
- **クロックは 27MHz の 1 系統だけ**。遅い処理はクロックイネーブル (`lib/tick.v`) で作る。PLL を使うときはその理由を説明する
- リセットは使わず、宣言時の初期値 (`reg x = 0;`) で初期化している (FPGA は電源投入時の初期値を持てる)。CPU のように途中でリセットしたい回路を作るときに、リセットを導入して説明する
- 負論理の信号は `_n` をつける (LED とボタン)。内部では正論理に直して扱う
- 外部からの非同期入力は必ず 2 段 FF で同期化する
- 状態は `localparam` で名前をつけ、`case` には `default` を書く
- テストに使う値 (分周比など) は `parameter` にして、テストベンチで小さい値に差し替える
- 組み合わせ回路の出力が宣言時の初期値の信号だけで決まるとき (`pc` → `mem_addr` など) は `assign` で書く。`always @(*)` は入力が変わるまで計算されず、シミュレーションで `x` のままになる
- 意図的な lint 警告は `/* verilator lint_off XXX */` で理由のコメントをつけて止める

## テストベンチ

- **自己チェック型**にする:期待値と比べ、最後に `PASS: ...` か `FAIL: ...` を 1 行出す (ルートの `make test` が `^PASS` を見ている)
- `$dumpfile("tb_<top>.vcd")` で波形を出す (`make sim` は `build/` の中で実行される)
- タイムアウト用の `initial` を入れて、無限に待ち続けないようにする
- task の `output` / `inout` 引数は task 終了時にまとめて書き戻される。途中の変化を外に見せたいときは使わない
- 日本語の文字列を task に渡すときは `input string`。ビット列 (`input [8*N-1:0]`) や `? :` で選んだ文字列は文字化けする
- 「1 つ送って返事を待つ」だけでなく、連続・同時・境界 (満杯/空など) の**弱点を突くケース**を入れる (Step 05 はこれがなくてバグを見逃した)
- `$dumpvars` で generate の階層 (`dut.g_xxx[0]`) を丸ごと指定すると iverilog が落ちる。信号を個別に指定する
