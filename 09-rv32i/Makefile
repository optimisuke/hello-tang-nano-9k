TOP  := rv32i_top
SRCS := ../lib/rv32i_top.v ../lib/rv32i_soc.v ../lib/rv32i_core.v ../lib/alu.v ../lib/regfile.v ../lib/debounce.v ../lib/uart_tx.v ../lib/uart_rx.v ../lib/fifo.v
CST  := ../common/tangnano9k.cst
TB   := tb_rv32i.v

# 実機で動かすプログラム: make load PROG=xxx のように選ぶ (programs/xxx.S)
PROG ?= counter

EXTRA_DEPS := build/program.hex
SIM_DEPS   := build/test.hex build/illegal.hex build/counter_sim.hex

include ../common/build.mk

# --- RISC-V の GCC (Homebrew の riscv64-elf-gcc。32 ビット用も作れる) ---------
RISCV  ?= riscv64-elf-
CC     := $(RISCV)gcc
OBJCOPY := $(RISCV)objcopy
OBJDUMP := $(RISCV)objdump
#   -march=rv32i -mabi=ilp32 : 32 ビットの基本命令だけを使う
#   -nostdlib                : C の標準ライブラリを使わない (まだ C ではないので)
#   -T link.ld               : メモリのどこに置くかを決めるリンカスクリプト
#   --no-warn-rwx-segments   : 命令とデータを同じメモリに置く (書き込める場所に命令がある) ことへの警告を止める
ASFLAGS := -march=rv32i -mabi=ilp32 -nostdlib -T link.ld -Wl,--no-warn-rwx-segments
MEM_WORDS := 2048

# .S (アセンブリ) → .elf (実行ファイル) → .bin (機械語だけ) → .hex ($readmemh 用)
build/%.elf: programs/%.S link.ld | build
	$(CC) $(ASFLAGS) -o $@ $<
	$(OBJDUMP) -d $@ > build/$*.dis
build/%_sim.elf: programs/%.S link.ld | build
	$(CC) $(ASFLAGS) -DDELAY=4 -o $@ $<
build/%.hex: build/%.elf ../common/bin2hex.py
	$(OBJCOPY) -O binary $< build/$*.bin
	python3 ../common/bin2hex.py build/$*.bin $@ $(MEM_WORDS)

# 実機用: PROG を変えたときだけ program.hex を書き換える (中身が同じなら合成し直さない)
build/program.hex: build/$(PROG).hex FORCE
	@cmp -s $< $@ || (cp $< $@ && echo "==> プログラム: $(PROG) (build/$(PROG).dis に逆アセンブル)")

.PRECIOUS: build/%.elf build/%_sim.elf
.PHONY: FORCE
FORCE:
