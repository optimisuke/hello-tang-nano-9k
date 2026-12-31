TOP  := mini_cpu_top
SRCS := mini_cpu_top.v mini_cpu.v ../lib/alu.v ../lib/regfile.v ../lib/debounce.v
CST  := ../common/tangnano9k.cst
TB   := tb_mini_cpu.v

# 実機で動かすプログラム: make load PROG=fib のように選ぶ (programs/*.s)
PROG ?= counter

# プログラム (build/program.hex) を合成の前に用意する
EXTRA_DEPS := build/program.hex
# シミュレーション用のプログラム (待ち時間を短くしたもの)
SIM_DEPS   := build/test.hex build/fib_sim.hex build/counter_sim.hex

include ../common/build.mk

ASM := python3 asm.py

# 実機用: PROG を変えたときだけ program.hex を書き換える (中身が同じなら合成し直さない)
build/program.hex: programs/$(PROG).s asm.py FORCE | build
	@$(ASM) $< -o build/program.tmp -l build/program.lst
	@cmp -s build/program.tmp $@ || (mv build/program.tmp $@ && echo "==> プログラム: $(PROG) (build/program.lst に番地と機械語の対応表)")
	@rm -f build/program.tmp

# シミュレーション用
build/test.hex: programs/test.s asm.py | build
	$(ASM) $< -o $@ -l build/test.lst
build/%_sim.hex: programs/%.s asm.py | build
	$(ASM) $< -o $@ -D DELAY=1 -D DELAY_MID=1

.PHONY: FORCE
FORCE:
