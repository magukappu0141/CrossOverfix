#!/usr/bin/env python3
"""winegstreamer.dll の動画修正。

  1) Mac で NV12 映像形式を隠さない（CrossOver のみ）
  2) 映像を CPU メモリ経由で渡す（DXMT が NV12 テクスチャを作れないため）
  3) 音声(AAC)デコーダーの「残りを出す / 巻き戻す」命令を実装（動画のループが止まる問題）

使い方: patch_dll.py <crossover|wine> <winegstreamer.dll> <バックアップ先> [--restore]

ハッシュが一致する版だけを書き換える。違う版なら何も変えずに終わる。
"""
import hashlib
import os
import struct
import sys

BASE = 0x180000000


def forward(func, flush, drain):
    """ProcessMessage: flush(0) と drain(1) を各関数へ渡し、それ以外は S_OK を返す。"""
    code = bytes.fromhex("488b49284885c9740985d2740883fa01740831c0c3")
    code += b"\xe9" + struct.pack("<i", flush - (func + 26))
    code += b"\xe9" + struct.pack("<i", drain - (func + 31))
    return code


H = bytes.fromhex
TARGETS = {
    # CrossOver 26.3.0.39832
    "crossover": {
        "label": "CrossOver 26.3.0.39832",
        "orig": "cb57e60618c832a12521a6f188594a772f2117351a8592e197a0cd920b5d1b6e",
        "done": "4ba4aa67a07bf0851a71b78b5e3f06252c7fab59df36d2ceb711c68937a845aa",
        "offset": lambda va: va - BASE - 0x1000 + 0x400,
        "edits": [
            (0x18002C6B2, H("750c488b05"), b"\xeb"),
            (0x180033F72, H("41b801000000488d15"), H("41b800000000")),
            (0x18002E610, H("4883ec48f605d5ea000001750b31c04883c448c3"),
             forward(0x18002E610, 0x180037ED0, 0x180037E20).ljust(0x49, b"\xcc")),
        ],
    },
    # Gcenx wine-staging 11.23
    "wine": {
        "label": "wine-staging 11.23 (Gcenx)",
        "orig": "85f62aef6dd39eef1cb3017066ca46e692b4827dada1e67307d79cac54309467",
        "done": "f6627780748fdb25513062b932f5eb13812ee84abe1c3f8f7bbca406f26d8b73",
        "offset": lambda va: va - BASE,
        "edits": [
            (0x1800186BA, H("41b801000000ff90a8000000"), H("41b800000000")),
            (0x180002460, H("4883ec38f605c5fb040001742a"),
             forward(0x180002460, 0x180003CF0, 0x180003C60).ljust(0x3E, b"\xcc")),
        ],
    },
}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read(path):
    with open(path, "rb") as f:
        return f.read()


def stop(msg):
    print("× " + msg)
    sys.exit(1)


def write(path, data):
    try:
        with open(path, "wb") as f:
            f.write(data)
    except PermissionError:
        stop("書き換えを macOS に止められました。システム設定 → プライバシーとセキュリティ → "
             "アプリ管理 で「ターミナル」をオンにして、もう一度実行してください。")
    if read(path) != data:
        stop("正しく書き込めませんでした: " + path)


def main(argv):
    if len(argv) not in (4, 5) or argv[1] not in TARGETS or argv[4:] not in ([], ["--restore"]):
        stop(__doc__)
    t, dll, backup = TARGETS[argv[1]], argv[2], argv[3]
    if not os.path.isfile(dll):
        stop("動画部品が見つかりません: " + dll)
    data = read(dll)
    now = sha(data)

    if argv[4:]:
        if now == t["orig"]:
            print("○ 動画部品はもともと元のままです。")
            return
        if now != t["done"]:
            stop("動画部品が、この修正を当てたものとも元のものとも違います。何も変えていません。")
        if not os.path.isfile(backup) or sha(read(backup)) != t["orig"]:
            stop("バックアップが見つかりません: " + backup)
        write(dll, read(backup))
        print("○ 動画部品を元に戻しました。")
        return

    if now == t["done"]:
        print("○ 動画部品は修正済みです。")
        return
    if now != t["orig"]:
        stop("対応していない版です（%s 専用）。何も変えていません。" % t["label"])

    out = bytearray(data)
    for va, old, new in t["edits"]:
        o = t["offset"](va)
        if out[o:o + len(old)] != old:
            stop("想定と違う中身です。何も変えていません。")
        out[o:o + len(new)] = new
    if sha(out) != t["done"]:
        stop("修正結果が想定と違います。何も変えていません。")

    if not os.path.isfile(backup) or sha(read(backup)) != t["orig"]:
        os.makedirs(os.path.dirname(os.path.abspath(backup)), exist_ok=True)
        write(backup, data)
    write(dll, bytes(out))
    print("○ 動画部品を修正しました。")


if __name__ == "__main__":
    main(sys.argv)
