# 全ステップをまとめて扱う
#   make test    全ステップのシミュレーションを実行し、PASS したか確認する
#   make lint    全ステップを Verilator でチェック
#   make build   全ステップのビットストリームを作る
#   make clean   全ステップの build/ を削除

STEPS := $(sort $(dir $(wildcard [0-9][0-9]-*/Makefile)))

.PHONY: test lint build clean
test:
	@fail=0; for d in $(STEPS); do \
		if $(MAKE) -s -C $$d sim 2>&1 | grep -q '^PASS'; then echo "PASS  $$d"; \
		else echo "FAIL  $$d"; fail=1; fi; \
	done; exit $$fail

lint:
	@for d in $(STEPS); do $(MAKE) -s -C $$d lint >/dev/null 2>&1 && echo "OK    $$d" || { echo "NG    $$d"; exit 1; }; done

build:
	@for d in $(STEPS); do $(MAKE) -s -C $$d >/dev/null 2>&1 && echo "OK    $$d" || { echo "NG    $$d"; exit 1; }; done

clean:
	@for d in $(STEPS); do $(MAKE) -s -C $$d clean; done
