#!/usr/bin/env python3
"""Step 08 のミニ CPU 用アセンブラ。

アセンブリ (人が読める命令) を、CPU が読む 16 ビットの機械語 (16 進数) に変換する。

使い方:
    python3 asm.py programs/counter.s -o build/counter.hex [-l build/counter.lst] [-D DELAY=1]

命令の形 (16 ビット):
    15  12 11  9 8   6 5   3 2   0
    [ op ][ rd ][ rs1 ][ rs2 ][ f3 ]   ALU 演算   (op = 0000 か 0001。{op[0], f3} が ALU の演算番号)
    [ op ][ rd ][ rs1 ][  imm6     ]   addi      (imm6 は -32〜31)
    [ op ][ rd ][0][     imm8      ]   ldi       (imm8 は 0〜255。-128〜-1 も書ける)
    [ op ][000 ][0][    target     ]   jmp       (target は 0〜255 番地)
    [ op ][ rs ][0][    target     ]   beqz/bnez (調べるレジスタは rd と同じ場所 [11:9] に置く)
    [ op ][ rs ][ 0 ...            ]   out
    [ op ][ rd ][ 0 ...            ]   in
    [1111][ 0 ...                  ]   halt

    分岐と out では、レジスタ番号を [11:9] に置く。[8:6] に置くと 8 ビットの target と重なるため。

文法:
    ; コメント
    label:                  ラベル (ジャンプ先の名前)
    .equ NAME value         定数に名前をつける (-D NAME=value で上書きできる)
    add rd, rs1, rs2        (sub, and, or, xor, sll, srl, sra, slt, sltu も同じ形)
    addi rd, rs1, imm
    ldi rd, imm
    mov rd, rs              addi rd, rs, 0 に置き換える (RISC-V と同じ)
    jmp label
    beqz rs, label
    bnez rs, label
    out rs
    in rd
    nop                     add r0, r0, r0 (何もしない)
    halt
"""
import argparse
import re
import sys

OP_ALU0, OP_ALU1, OP_ADDI, OP_LDI = 0x0, 0x1, 0x2, 0x3
OP_JMP, OP_BEQZ, OP_BNEZ, OP_OUT, OP_IN, OP_HALT = 0x4, 0x5, 0x6, 0x7, 0x8, 0xF

# ALU 命令: 名前 → (op の下位ビット = funct7[5], funct3)。RISC-V と同じ番号
ALU_OPS = {
    "add": (0, 0), "sub": (1, 0), "sll": (0, 1), "slt": (0, 2), "sltu": (0, 3),
    "xor": (0, 4), "srl": (0, 5), "sra": (1, 5), "or": (0, 6), "and": (0, 7),
}

MEM_WORDS = 256


class AsmError(Exception):
    pass


def parse_reg(tok):
    m = re.fullmatch(r"r([0-7])", tok.strip().lower())
    if not m:
        raise AsmError(f"レジスタ名が不正です: '{tok}' (r0〜r7)")
    return int(m.group(1))


def parse_value(tok, symbols):
    tok = tok.strip()
    if tok in symbols:
        return symbols[tok]
    try:
        return int(tok, 0)          # 10 進, 0x.., 0b.., 負の数
    except ValueError:
        raise AsmError(f"数値でもラベルでもありません: '{tok}'")


def check_range(val, lo, hi, what):
    if not lo <= val <= hi:
        raise AsmError(f"{what} が範囲外です: {val} ({lo}〜{hi})")
    return val


def encode(mnem, args, symbols):
    def need(n):
        if len(args) != n:
            raise AsmError(f"'{mnem}' の引数は {n} 個です (今は {len(args)} 個)")

    if mnem in ALU_OPS:
        need(3)
        f7, f3 = ALU_OPS[mnem]
        rd, rs1, rs2 = (parse_reg(a) for a in args)
        return ((OP_ALU0 | f7) << 12) | (rd << 9) | (rs1 << 6) | (rs2 << 3) | f3
    if mnem == "addi":
        need(3)
        rd, rs1 = parse_reg(args[0]), parse_reg(args[1])
        imm = check_range(parse_value(args[2], symbols), -32, 31, "addi の定数")
        return (OP_ADDI << 12) | (rd << 9) | (rs1 << 6) | (imm & 0x3F)
    if mnem == "mov":
        need(2)
        return encode("addi", [args[0], args[1], "0"], symbols)
    if mnem == "ldi":
        need(2)
        rd = parse_reg(args[0])
        imm = check_range(parse_value(args[1], symbols), -128, 255, "ldi の定数")
        return (OP_LDI << 12) | (rd << 9) | (imm & 0xFF)
    if mnem == "jmp":
        need(1)
        target = check_range(parse_value(args[0], symbols), 0, MEM_WORDS - 1, "ジャンプ先")
        return (OP_JMP << 12) | target
    if mnem in ("beqz", "bnez"):
        need(2)
        rs = parse_reg(args[0])
        target = check_range(parse_value(args[1], symbols), 0, MEM_WORDS - 1, "ジャンプ先")
        op = OP_BEQZ if mnem == "beqz" else OP_BNEZ
        return (op << 12) | (rs << 9) | target
    if mnem == "out":
        need(1)
        return (OP_OUT << 12) | (parse_reg(args[0]) << 9)
    if mnem == "in":
        need(1)
        return (OP_IN << 12) | (parse_reg(args[0]) << 9)
    if mnem == "nop":
        need(0)
        return 0x0000
    if mnem == "halt":
        need(0)
        return OP_HALT << 12
    raise AsmError(f"知らない命令です: '{mnem}'")


def assemble(lines, defines):
    """2 回読む。1 回目でラベルの番地を数え、2 回目で機械語にする。"""
    symbols = {}
    program = []                    # (番地, 命令名, 引数, 行番号, 元の行)

    # --- 1 回目: ラベルと .equ を集める --------------------------------------
    addr = 0
    for lineno, raw in enumerate(lines, 1):
        line = raw.split(";", 1)[0].strip()
        if not line:
            continue
        try:
            while True:             # 1 行に「label:」と命令が両方あってもよい
                m = re.match(r"([A-Za-z_]\w*):\s*(.*)", line)
                if not m:
                    break
                name, line = m.group(1), m.group(2)
                if name in symbols:
                    raise AsmError(f"ラベル '{name}' が 2 回定義されています")
                symbols[name] = addr
            if not line:
                continue
            parts = line.split(None, 1)
            mnem = parts[0].lower()
            args = [a.strip() for a in parts[1].split(",")] if len(parts) > 1 else []
            if mnem == ".equ":
                name, val = line.split(None, 2)[1:]
                symbols[name] = defines.get(name, parse_value(val, symbols))
                continue
            program.append((addr, mnem, args, lineno, raw.rstrip()))
            addr += 1
        except AsmError as e:
            raise AsmError(f"{lineno} 行目: {e}")
    if addr > MEM_WORDS:
        raise AsmError(f"プログラムが長すぎます: {addr} 命令 (最大 {MEM_WORDS})")

    # --- 2 回目: 機械語にする -------------------------------------------------
    words = []
    listing = []
    for addr, mnem, args, lineno, raw in program:
        try:
            w = encode(mnem, args, symbols)
        except AsmError as e:
            raise AsmError(f"{lineno} 行目: {e}")
        words.append(w)
        listing.append(f"{addr:02X}: {w:04X}    {raw.strip()}")
    return words, listing


def main():
    ap = argparse.ArgumentParser(description="ミニ CPU 用アセンブラ")
    ap.add_argument("source")
    ap.add_argument("-o", "--output", required=True, help="出力する .hex ファイル")
    ap.add_argument("-l", "--listing", help="番地と機械語の対応表を出力する")
    ap.add_argument("-D", action="append", default=[], metavar="NAME=VALUE",
                    help=".equ の値を上書きする (シミュレーション用に短くするなど)")
    a = ap.parse_args()

    defines = {}
    for d in a.D:
        name, val = d.split("=", 1)
        defines[name] = int(val, 0)

    with open(a.source) as f:
        try:
            words, listing = assemble(f.readlines(), defines)
        except AsmError as e:
            sys.exit(f"{a.source}: {e}")

    # 残りは nop (0000) で埋めて、メモリ 256 語分を必ず出力する
    words += [0] * (MEM_WORDS - len(words))
    with open(a.output, "w") as f:
        f.write("\n".join(f"{w:04X}" for w in words) + "\n")
    if a.listing:
        with open(a.listing, "w") as f:
            f.write("\n".join(listing) + "\n")


if __name__ == "__main__":
    main()
