# =============================================================================
# C のプログラムを自作の RISC-V CPU 用にビルドするルール (Step 10, 11 から include する)
#
# 各ステップの Makefile で決めておくもの:
#   PROG       : 実機で動かすプログラム (programs/$(PROG).c)
#   EXTRA_C    : 全部のプログラムに一緒にリンクする C のファイル (省略可)
#   EXTRA_H    : そのヘッダ (省略可)
#   SIM_CFLAGS : シミュレーション用 (build/xxx_sim.hex) に足すオプション (例: -DDELAY=8)
#
# 作るもの:
#   build/xxx.hex      programs/xxx.c を $readmemh 用にしたもの
#   build/xxx_sim.hex  同じものを SIM_CFLAGS 付きで
#   build/xxx.s        GCC が出したアセンブリ (読む用)
#   build/xxx.dis      逆アセンブル (リンク後の番地つき)
#   build/program.hex  実機用 (PROG を変えたときだけ書き換わる)
# =============================================================================

# --- RISC-V の GCC ----------------------------------------------------------------
# スタートアップ (start.S, crt.c)、リンカスクリプト、io.h は Step 11 と共有している
SW      := ../lib/sw
RISCV   ?= riscv64-elf-
CC      := $(RISCV)gcc
OBJCOPY := $(RISCV)objcopy
OBJDUMP := $(RISCV)objdump
SIZE    := $(RISCV)size

#   -march=rv32i -mabi=ilp32 : 32 ビットの基本命令だけ (掛け算・割り算の命令もない)
#   -O2                      : 最適化する
#   -ffreestanding           : OS も標準ライブラリもない環境 (main が特別な関数でなくなる、など)
#   -fno-tree-loop-distribute-patterns : ループを勝手に memset / memcpy の呼び出しに変えない (crt.c 参照)
CFLAGS  := -march=rv32i -mabi=ilp32 -O2 -ffreestanding -fno-tree-loop-distribute-patterns -Wall -Wextra -I$(SW) -I.
#   -nostdlib : C の標準ライブラリと、標準のスタートアップ (crt0) を使わない
#   -lgcc     : libgcc (掛け算・割り算などの関数) だけは使う。ファイルの後ろに書く決まり
LDFLAGS := -nostdlib -T $(SW)/link.ld -Wl,--no-warn-rwx-segments
LIBS    := -lgcc
RUNTIME := $(SW)/start.S $(SW)/crt.c $(EXTRA_C)
MEM_WORDS := 2048

# .c → .elf (コンパイル + アセンブル + リンクを gcc がまとめてやる)
build/%.elf: programs/%.c $(SW)/io.h $(RUNTIME) $(EXTRA_H) $(SW)/link.ld | build
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ $(RUNTIME) $< $(LIBS)
	$(CC) $(CFLAGS) -S -o build/$*.s $<          # GCC が出したアセンブリ (読む用)
	$(OBJDUMP) -d $@ > build/$*.dis               # 逆アセンブル (リンクの後の番地つき)
	@$(SIZE) $@ | tail -1 | awk '{printf "==> %s: 命令 %d バイト、データ %d バイト、bss %d バイト\n", "$*", $$1, $$2, $$3}'
build/%_sim.elf: programs/%.c $(SW)/io.h $(RUNTIME) $(EXTRA_H) $(SW)/link.ld | build
	$(CC) $(CFLAGS) $(SIM_CFLAGS) $(LDFLAGS) -o $@ $(RUNTIME) $< $(LIBS)
build/%.hex: build/%.elf $(COMMON)bin2hex.py
	$(OBJCOPY) -O binary $< build/$*.bin
	python3 $(COMMON)bin2hex.py build/$*.bin $@ $(MEM_WORDS)

# 実機用: PROG を変えたときだけ program.hex を書き換える (中身が同じなら合成し直さない)
build/program.hex: build/$(PROG).hex FORCE
	@cmp -s $< $@ || (cp $< $@ && echo "==> プログラム: $(PROG) (build/$(PROG).s に GCC が出したアセンブリ)")

.PRECIOUS: build/%.elf build/%_sim.elf
.PHONY: FORCE
FORCE:
