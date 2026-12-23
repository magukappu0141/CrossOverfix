#!/usr/bin/env python3
"""ボトル・ゲーム・Steam の設定を変える / 元に戻す。

使い方:
  settings.py apply   <ボトル> <状態ファイル> [--plugins DIR]
  settings.py restore <ボトル> <状態ファイル>

変える前の値は状態ファイル(JSON)に残し、restore ではその項目だけを戻す。
"""
import argparse
import glob
import json
import os
import re

APP_ID = "4150720"
GAME = "PUKEY_GODDESS_SHOT_TRICK"
CVAR = "Electra.Win.H264UseOldOutputPath"
# この行が無いと、ゲームが起動時に Engine.ini の中身を消してしまう
METADATA = ";METADATA=(Diff=true, UseCommands=true)"
# 動作を確認した環境と同じ値
BOTTLE_ENV = (("CX_GRAPHICS_BACKEND", "dxmt"), ("D3DM_ENABLE_METALFX", "0"), ("DXMT_ENABLE_NVEXT", "0"))


def read(path):
    with open(path, encoding="utf-8", errors="surrogateescape", newline="") as f:
        return f.read()


def write(path, text):
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    tmp = path + ".pukey-tmp"
    with open(tmp, "w", encoding="utf-8", errors="surrogateescape", newline="") as f:
        f.write(text)
    if os.path.exists(path):
        os.chmod(tmp, os.stat(path).st_mode & 0o7777)
    os.replace(tmp, path)


def eol(text):
    return "\r\n" if "\r\n" in text else "\n"


def set_ini(text, section, key, value, quoted):
    """[section] の key を value にする（None なら消す）。(新しい文, 前の値) を返す。"""
    nl = eol(text)
    lines = text.splitlines(keepends=True)
    if quoted:
        pat = re.compile(r'^\s*"%s"\s*=\s*"(.*)"\s*$' % re.escape(key))
        line = '"%s" = "%s"%s' % (key, value, nl)
    else:
        pat = re.compile(r"^\s*%s\s*=\s*(.*?)\s*$" % re.escape(key), re.I)
        line = "%s=%s%s" % (key, value, nl)
    start = None
    for i, l in enumerate(lines):
        s = l.strip()
        if s.startswith("[") and s.endswith("]"):
            if start is not None:
                break
            if s[1:-1].lower() == section.lower():
                start = i
        elif start is not None:
            m = pat.match(l)
            if m:
                lines[i:i + 1] = [] if value is None else [line]
                return "".join(lines), m.group(1)
    if value is None:
        return text, None
    if start is None:
        if lines and not lines[-1].endswith(("\n", "\r")):
            lines[-1] += nl
        lines += ["[%s]%s" % (section, nl), line]
    else:
        if not lines[start].endswith(("\n", "\r")):
            lines[start] += nl
        lines.insert(start + 1, line)
    return "".join(lines), None


PAIR = re.compile(r'^\s*"((?:[^"\\]|\\.)*)"\s+"((?:[^"\\]|\\.)*)"\s*$')
NAME = re.compile(r'^\s*"((?:[^"\\]|\\.)*)"\s*$')


def set_vdf(text, key, change):
    """localconfig.vdf の apps/APP_ID/key を書き換える。ゲームの欄が無ければ None。"""
    nl = eol(text)
    lines = text.splitlines(keepends=True)
    stack, name = [], None
    for i, l in enumerate(lines):
        s = l.strip()
        here = [x.lower() for x in stack[-2:]] == ["apps", APP_ID]
        if s == "{":
            stack.append(name or "")
        elif s == "}":
            if here:
                new = change(None)
                if new is not None:
                    lines.insert(i, '%s"%s"\t\t"%s"%s' % ("\t" * len(stack), key, new, nl))
                return "".join(lines), None
            if stack:
                stack.pop()
        elif here and PAIR.match(l):
            k, v = PAIR.match(l).groups()
            if k.lower() == key.lower():
                new = change(v)
                indent = l[:len(l) - len(l.lstrip())]
                lines[i:i + 1] = [] if new is None else ['%s"%s"\t\t"%s"%s' % (indent, k, new, nl)]
                return "".join(lines), v
        elif NAME.match(l):
            name = NAME.match(l).group(1)
    return None


def add_dx11(old):
    if old is None or not old.strip():
        return "-dx11"
    return old if re.search(r"(^|\s)-dx11(\s|$)", old) else old + " -dx11"


def steam_configs(bottle):
    return glob.glob(os.path.join(glob.escape(bottle), "drive_c/Program Files (x86)/Steam/userdata/*/config/localconfig.vdf"))


def engine_inis(bottle):
    users = glob.glob(os.path.join(glob.escape(bottle), "drive_c/users/*"))
    return [os.path.join(u, "AppData/Local", GAME, "Saved/Config/Windows/Engine.ini")
            for u in users if os.path.isdir(u) and not os.path.islink(u)
            and os.path.basename(u).lower() not in ("public", "default", "all users")]


def apply(bottle, state_path, plugins):
    state = json.loads(read(state_path)) if os.path.isfile(state_path) else {}

    def record(kind, path, section, key, old, new):
        ident = "\t".join((kind, path, section, key))
        # 2回目以降の実行で、最初の値を上書きしない
        state.setdefault(ident, {"old": old})["new"] = new

    def ini(path, section, key, value, quoted):
        text = read(path) if os.path.isfile(path) else ""
        new, old = set_ini(text, section, key, value, quoted)
        record("conf" if quoted else "ini", path, section, key, old, value)
        if new != text:
            edits.append((path, new))

    edits = []

    def flush():
        write(state_path, json.dumps(state, ensure_ascii=False, indent=1))
        for path, text in edits:
            write(path, text)
        del edits[:]

    conf = os.path.join(bottle, "cxbottle.conf")
    if os.path.isfile(conf):
        for key, value in BOTTLE_ENV:
            ini(conf, "EnvironmentVariables", key, value, True)
            flush()
        if plugins:
            ini(conf, "EnvironmentVariables", "GST_PLUGIN_PATH", plugins, True)
            flush()
        print("○ ボトルの設定: 描画方式を DXMT に" + ("、動画デコーダーを追加" if plugins else ""))

    for path in engine_inis(bottle):
        text = read(path) if os.path.isfile(path) else ""
        if ";METADATA=" not in text:
            write(path, METADATA + eol(text) + text)
        for section in ("SystemSettings", "ConsoleVariables"):
            ini(path, section, CVAR, "1", False)
            flush()
        print("○ ゲームの設定: 動画の出力方法を変更")

    done = 0
    for path in steam_configs(bottle):
        # Steam オーバーレイは DXMT の描画に割り込むので、このゲームだけ切る
        for key, change in (("LaunchOptions", add_dx11), ("OverlayAppEnable", lambda old: "0")):
            text = read(path)
            result = set_vdf(text, key, change)
            if result is None:
                break
            new, old = result
            record("vdf", path, "", key, old, change(old))
            if new != text:
                edits.append((path, new))
            flush()
        else:
            done += 1
    if done:
        print("○ Steam の設定: 起動オプション -dx11、このゲームのオーバーレイをオフ")
    else:
        print("△ Steam の設定は自動で変えられませんでした。ゲームを右クリック → プロパティ → 一般 で、"
              "オーバーレイをオフにして、起動オプションに -dx11 と入れてください。")


def restore(bottle, state_path):
    if not os.path.isfile(state_path):
        print("○ 設定は変更されていません。")
        return
    state = json.loads(read(state_path))
    for ident, v in state.items():
        kind, path, section, key = ident.split("\t")
        if not os.path.isfile(path) or v["old"] == v["new"]:
            continue
        text = read(path)
        if kind == "vdf":
            # あとから本人が変えた値は、そのまま残す
            result = set_vdf(text, key, lambda cur: v["old"] if cur == v["new"] else cur)
            new = result[0] if result else text
        else:
            quoted = kind == "conf"
            _, cur = set_ini(text, section, key, None, quoted)
            new = set_ini(text, section, key, v["old"], quoted)[0] if cur == v["new"] else text
        if new != text:
            write(path, new)
    os.remove(state_path)
    print("○ 設定を元に戻しました。")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("mode", choices=("apply", "restore"))
    p.add_argument("bottle")
    p.add_argument("state")
    p.add_argument("--plugins")
    a = p.parse_args()
    if a.mode == "apply":
        apply(os.path.abspath(a.bottle), a.state, a.plugins)
    else:
        restore(os.path.abspath(a.bottle), a.state)


if __name__ == "__main__":
    main()
