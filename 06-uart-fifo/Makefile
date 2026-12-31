TOP  := uart_fifo_echo
SRCS := uart_fifo_echo.v ../lib/fifo.v ../lib/uart_rx.v ../lib/uart_tx.v
CST  := ../common/tangnano9k.cst
TB   := tb_uart_fifo_echo.v

include ../common/build.mk

# シリアル端末を開く (終了は Ctrl-A → K → y)。番号の大きい方が UART
PORT ?= $(lastword $(sort $(wildcard /dev/cu.usbserial-*)))
.PHONY: term
term:
	@test -n "$(PORT)" || (echo "シリアルポートが見つかりません。USB-C をつないでください"; exit 1)
	screen $(PORT) 115200
