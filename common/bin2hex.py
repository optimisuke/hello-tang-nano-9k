#!/usr/bin/env python3
"""バイナリファイルを、Verilog の $readmemh で読める 32 ビットごとの 16 進数に変換する。

RISC-V はリトルエンディアン (番地の小さいバイトが、32 ビットの下位に入る) なので、
4 バイトずつ下位から組み立てる。残りは 0 で埋めて、メモリの語数ちょうどにする。

使い方: bin2hex.py <入力.bin> <出力.hex> <語数>
"""
import sys

src, dst, words = sys.argv[1], sys.argv[2], int(sys.argv[3])
data = open(src, "rb").read()
if len(data) > words * 4:
    sys.exit(f"{src}: プログラムが大きすぎます ({len(data)} バイト、メモリは {words * 4} バイト)")
data += b"\0" * (words * 4 - len(data))
with open(dst, "w") as f:
    for i in range(0, len(data), 4):
        f.write(f"{int.from_bytes(data[i:i+4], 'little'):08X}\n")
