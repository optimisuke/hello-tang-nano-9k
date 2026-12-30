TOP  := uart_echo
SRCS := uart_echo.v ../lib/uart_rx.v ../lib/uart_tx.v
CST  := ../common/tangnano9k.cst
TB   := tb_uart_echo.v

include ../common/build.mk

# シリアル端末を開く (終了は Ctrl-A → K → y)
# Tang Nano 9K をつなぐと /dev/cu.usbserial-XXXX が 2 つ出てくる。片方が JTAG、もう片方が UART。
# つながらなければもう片方を試す: make term PORT=/dev/cu.usbserial-XXXX1
PORT ?= $(lastword $(sort $(wildcard /dev/cu.usbserial-*)))
.PHONY: term
term:
	@test -n "$(PORT)" || (echo "シリアルポートが見つかりません。USB-C をつないでください"; exit 1)
	screen $(PORT) 115200
