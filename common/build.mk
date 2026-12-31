# =============================================================================
# 共通ビルドルール (各ステップの Makefile から include する)
#
# 各ステップの Makefile で次の変数を決めてから include する:
#   TOP   : トップモジュール名
#   SRCS  : 合成する Verilog ファイル
#   CST   : ピン制約ファイル
#   TB    : テストベンチ (省略可)
#   EXTRA_DEPS : 合成の前に必要なファイル (CPU のプログラムなど。省略可)
#   SIM_DEPS   : シミュレーションの前に必要なファイル (省略可)
#
# 使い方:
#   make          合成 → 配置配線 → ビットストリーム生成 (build/$(TOP).fs)
#   make sim      テストベンチを実行 (build/*.vcd に波形を出力)
#   make wave     波形ビューアで波形を開く
#   make load     FPGA の SRAM に書き込み (電源を切ると消える・速い)
#   make flash    SPI Flash に書き込み (電源を切っても残る)
#   make report   使用リソース (LUT や FF の数) を表示
#   make lint     Verilator で文法・ありがちなミスをチェック
#   make clean    build/ を削除
# =============================================================================

# --- ツールの場所 ------------------------------------------------------------
# OSS CAD Suite を ~/opt/oss-cad-suite に展開している前提。
# 別の場所なら `make OSS_CAD=/path/to/oss-cad-suite` で上書きできる。
OSS_CAD ?= $(HOME)/opt/oss-cad-suite
BIN     := $(OSS_CAD)/bin
YOSYS    := $(BIN)/yosys
NEXTPNR  := $(BIN)/nextpnr-himbaechel
PACK     := $(BIN)/gowin_pack
IVERILOG := $(BIN)/iverilog
VVP      := $(BIN)/vvp
LOADER   := $(BIN)/openFPGALoader
VERILATOR := $(BIN)/verilator

# --- ボード情報 --------------------------------------------------------------
# Tang Nano 9K に載っている FPGA: GW1NR-LV9QN88PC6/I5
DEVICE ?= GW1NR-LV9QN88PC6/I5
FAMILY ?= GW1N-9C
BOARD  ?= tangnano9k
# タイミング解析で「この周波数で動くか」を確認する (27MHz 水晶)
FREQ_MHZ ?= 27

BUILD := build
TB_TOP ?= $(basename $(notdir $(TB)))

.PHONY: all sim wave load flash report lint clean
all: $(BUILD)/$(TOP).fs

$(BUILD):
	@mkdir -p $(BUILD)

# 1) 論理合成: Verilog → Gowin の部品 (LUT, FF など) をつないだネットリスト
$(BUILD)/$(TOP).json: $(SRCS) $(EXTRA_DEPS) | $(BUILD)
	$(YOSYS) -q -l $(BUILD)/yosys.log \
		-p "read_verilog -sv $(SRCS); synth_gowin -top $(TOP) -json $@"

# 2) 配置配線: 部品をチップ上のどこに置くか・どう配線するかを決める
$(BUILD)/$(TOP)_pnr.json: $(BUILD)/$(TOP).json $(CST)
	$(NEXTPNR) -q -l $(BUILD)/nextpnr.log \
		--json $< --write $@ \
		--device $(DEVICE) --vopt family=$(FAMILY) --vopt cst=$(CST) \
		--freq $(FREQ_MHZ)

# 3) ビットストリーム生成: FPGA に書き込むファイル (.fs) を作る
$(BUILD)/$(TOP).fs: $(BUILD)/$(TOP)_pnr.json
	PYTHONWARNINGS=ignore $(PACK) -d $(FAMILY) -o $@ $<
	@echo "==> $@ ができました。'make load' で書き込めます"

# --- シミュレーション --------------------------------------------------------
# テストベンチと設計を Icarus Verilog でコンパイルして実行する
$(BUILD)/$(TB_TOP).vvp: $(TB) $(SRCS) | $(BUILD)
	$(IVERILOG) -g2012 -Wall -o $@ -s $(TB_TOP) $(TB) $(SRCS)

sim: $(BUILD)/$(TB_TOP).vvp $(SIM_DEPS)
	cd $(BUILD) && $(VVP) -n $(TB_TOP).vvp

# GTKWave で波形を開く。
# ステップのフォルダに tb_xxx.gtkw (自分で並べた表示設定) があればそれを使う。
# なければ common/gen_gtkw.py が主な信号を並べた設定を build/ に自動で作る。
# 自分で並べ直した表示を残したいときは、GTKWave の File → Write Save File で
# ステップのフォルダに tb_xxx.gtkw として保存する。
GTKWAVE := $(BIN)/gtkwave
COMMON  := $(dir $(lastword $(MAKEFILE_LIST)))
GTKW    := $(if $(wildcard $(TB_TOP).gtkw),$(TB_TOP).gtkw,$(BUILD)/$(TB_TOP).gtkw)

$(BUILD)/$(TB_TOP).gtkw: $(BUILD)/$(TB_TOP).vcd
	python3 $(COMMON)gen_gtkw.py $< $@

$(BUILD)/$(TB_TOP).vcd: $(BUILD)/$(TB_TOP).vvp $(SIM_DEPS)
	cd $(BUILD) && $(VVP) -n $(TB_TOP).vvp >/dev/null

wave: $(GTKW)
	$(GTKWAVE) $(BUILD)/$(TB_TOP).vcd $(GTKW) &

# --- 書き込み ----------------------------------------------------------------
load: $(BUILD)/$(TOP).fs
	$(LOADER) -b $(BOARD) $<

flash: $(BUILD)/$(TOP).fs
	$(LOADER) -b $(BOARD) -f $<

# --- その他 ------------------------------------------------------------------
report: $(BUILD)/$(TOP)_pnr.json
	@echo "--- 使用リソース (0 のものは省略) ---"
	@sed -n '/Device utilisation/,/^$$/p' $(BUILD)/nextpnr.log | grep -vE ' 0/ ' | sed 1d
	@echo "--- 動作可能な最大周波数 ---"
	@grep 'Max frequency' $(BUILD)/nextpnr.log | tail -n 1

# -Wall で全部の警告を出したうえで、このプロジェクトで意図的なものだけ止める:
#   PROCASSINIT : 宣言時の初期値 (reg x = 0;)。FPGA は電源投入時の初期値を持てるので、わざと使っている
#   WIDTHEXPAND : 小さいレジスタと 32bit の integer parameter の比較など。結果は正しい
LINT_FLAGS ?= -Wall -Wno-PROCASSINIT -Wno-WIDTHEXPAND
lint:
	$(VERILATOR) --lint-only $(LINT_FLAGS) --top-module $(TOP) $(SRCS)
	@echo "==> lint OK"

clean:
	rm -rf $(BUILD)
