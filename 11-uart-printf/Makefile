TOP  := rv32i_top
SRCS := ../lib/rv32i_top.v ../lib/rv32i_soc.v ../lib/rv32i_core.v ../lib/alu.v ../lib/regfile.v ../lib/debounce.v ../lib/uart_tx.v ../lib/uart_rx.v ../lib/fifo.v
CST  := ../common/tangnano9k.cst
TB   := tb_uart_printf.v

# 実機で動かすプログラム: make load PROG=xxx のように選ぶ (programs/xxx.c)
PROG ?= hello

EXTRA_DEPS := build/program.hex
SIM_DEPS   := build/test.hex build/hello.hex

include ../common/build.mk

# 全部のプログラムに、UART の関数と printf (console.c) を一緒にリンクする
EXTRA_C := console.c
EXTRA_H := console.h

include ../common/riscv_c.mk

# Mac のターミナルで UART につなぐ (Step 05 と同じ)。終わるときは Ctrl-a → k → y
# つながらなければもう片方を試す: make term PORT=/dev/cu.usbserial-XXXX1
PORT ?= $(lastword $(sort $(wildcard /dev/cu.usbserial-*)))
.PHONY: term
term:
	@test -n "$(PORT)" || (echo "シリアルポートが見つかりません。USB-C をつないでください"; exit 1)
	screen $(PORT) 115200
