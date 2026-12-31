TOP  := rv32i_top
SRCS := ../lib/rv32i_top.v ../lib/rv32i_soc.v ../lib/rv32i_core.v ../lib/alu.v ../lib/regfile.v ../lib/debounce.v ../lib/uart_tx.v ../lib/uart_rx.v ../lib/fifo.v
CST  := ../common/tangnano9k.cst
TB   := tb_c.v

# 実機で動かすプログラム: make load PROG=xxx のように選ぶ (programs/xxx.c)
PROG ?= main

EXTRA_DEPS := build/program.hex
SIM_DEPS   := build/test.hex build/main_sim.hex

include ../common/build.mk

# シミュレーション用は待ち時間を短くする
SIM_CFLAGS := -DDELAY=8

include ../common/riscv_c.mk
