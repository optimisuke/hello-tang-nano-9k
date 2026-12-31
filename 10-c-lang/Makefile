TOP  := rv32i_top
SRCS := ../lib/rv32i_top.v ../lib/rv32i_soc.v ../lib/rv32i_core.v ../lib/alu.v ../lib/regfile.v ../lib/debounce.v
CST  := ../common/tangnano9k.cst
TB   := tb_c.v

# 実機で動かすプログラム: make load PROG=xxx のように選ぶ (programs/xxx.c)
PROG ?= main

EXTRA_DEPS := build/program.hex
SIM_DEPS   := build/test.hex build/main_sim.hex

include ../common/build.mk

# --- RISC-V の GCC ----------------------------------------------------------------
RISCV   ?= riscv64-elf-
CC      := $(RISCV)gcc
OBJCOPY := $(RISCV)objcopy
OBJDUMP := $(RISCV)objdump
SIZE    := $(RISCV)size

#   -march=rv32i -mabi=ilp32 : 32 ビットの基本命令だけ (掛け算・割り算の命令もない)
#   -O2                      : 最適化する
#   -ffreestanding           : OS も標準ライブラリもない環境 (main が特別な関数でなくなる、など)
#   -fno-tree-loop-distribute-patterns : ループを勝手に memset / memcpy の呼び出しに変えない (crt.c 参照)
CFLAGS  := -march=rv32i -mabi=ilp32 -O2 -ffreestanding -fno-tree-loop-distribute-patterns -Wall -Wextra
#   -nostdlib : C の標準ライブラリと、標準のスタートアップ (crt0) を使わない
#   -lgcc     : libgcc (掛け算・割り算などの関数) だけは使う。ファイルの後ろに書く決まり
LDFLAGS := -nostdlib -T link.ld -Wl,--no-warn-rwx-segments
LIBS    := -lgcc
RUNTIME := start.S crt.c
MEM_WORDS := 2048

# .c → .elf (コンパイル + アセンブル + リンクを gcc がまとめてやる)
build/%.elf: programs/%.c programs/io.h $(RUNTIME) link.ld | build
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ $(RUNTIME) $< $(LIBS)
	$(CC) $(CFLAGS) -S -o build/$*.s $<          # GCC が出したアセンブリ (読む用)
	$(OBJDUMP) -d $@ > build/$*.dis               # 逆アセンブル (リンクの後の番地つき)
	@$(SIZE) $@ | tail -1 | awk '{printf "==> %s: 命令 %d バイト、データ %d バイト、bss %d バイト\n", "$*", $$1, $$2, $$3}'
build/%_sim.elf: programs/%.c programs/io.h $(RUNTIME) link.ld | build
	$(CC) $(CFLAGS) -DDELAY=8 $(LDFLAGS) -o $@ $(RUNTIME) $< $(LIBS)
build/%.hex: build/%.elf ../common/bin2hex.py
	$(OBJCOPY) -O binary $< build/$*.bin
	python3 ../common/bin2hex.py build/$*.bin $@ $(MEM_WORDS)

# 実機用: PROG を変えたときだけ program.hex を書き換える (中身が同じなら合成し直さない)
build/program.hex: build/$(PROG).hex FORCE
	@cmp -s $< $@ || (cp $< $@ && echo "==> プログラム: $(PROG) (build/$(PROG).s に GCC が出したアセンブリ)")

.PRECIOUS: build/%.elf build/%_sim.elf
.PHONY: FORCE
FORCE:
