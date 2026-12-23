#!/bin/bash
# 【実験的】CrossOver を使わない版: Wine Staging + DXMT の専用環境を作る。
# 使い方: free.sh <作業用フォルダ> <環境の場所> [--no-steam]
set -euo pipefail

SRC="$(cd "$(dirname "$0")/.." && pwd)"
CACHE="$1"
ROOT="$2"
NO_STEAM="${3:-}"
WINE_URL=https://github.com/Gcenx/macOS_Wine_builds/releases/download/11.23/wine-staging-11.23-macos-x64.tar.xz
WINE_SHA=a0ed1eb91bdb90e255c62c4ad60521ac4b7b88bbb8759775c61d8921ef5eed63
DXMT_URL=https://github.com/3Shain/dxmt/releases/download/v0.81/dxmt-v0.81.tar.gz
DXMT_SHA=476e59eccd974c3dc74510ea8a9d8d923684414ff1a67c3c76d919cc05eccbe3
STEAM_URL=https://cdn.fastly.steamstatic.com/client/installer/SteamSetup.exe
EXE=PUKEY_GODDESS_SHOT_TRICK-Win64-Shipping.exe
die() { echo "× $*" >&2; exit 1; }

fetch() { # <URL> <sha256> <保存先>
    echo "$2  $3" | shasum -a 256 -c - >/dev/null 2>&1 && return
    echo "… ダウンロード中: $(basename "$1")"
    curl -fL --retry 3 --progress-bar -o "$3.part" "$1"
    mv "$3.part" "$3"
    echo "$2  $3" | shasum -a 256 -c - >/dev/null || die "ダウンロードしたファイルが壊れています: $3"
}

if [ "$(uname -m)" = arm64 ] && ! arch -x86_64 /usr/bin/true 2>/dev/null; then
    die "Rosetta が必要です。softwareupdate --install-rosetta を実行してから、もう一度試してください。"
fi

mkdir -p "$CACHE" "$ROOT"
R="$ROOT/wine/Wine Staging.app/Contents/Resources/wine"
if [ ! -f "$ROOT/.wine-11.23" ]; then
    fetch "$WINE_URL" "$WINE_SHA" "$CACHE/wine.tar.xz"
    fetch "$DXMT_URL" "$DXMT_SHA" "$CACHE/dxmt.tar.gz"
    echo "… 展開しています"
    rm -rf "$ROOT/wine" "$ROOT/dxmt"
    mkdir -p "$ROOT/wine" "$ROOT/dxmt"
    tar xJf "$CACHE/wine.tar.xz" -C "$ROOT/wine"
    tar xzf "$CACHE/dxmt.tar.gz" -C "$ROOT/dxmt" --strip-components 1
    cp "$ROOT/dxmt/x86_64-unix/winemetal.so" "$R/lib/wine/x86_64-unix/"
    cp "$ROOT/dxmt/x86_64-windows/winemetal.dll" "$R/lib/wine/x86_64-windows/"
    cp "$ROOT/dxmt/i386-windows/winemetal.dll" "$R/lib/wine/i386-windows/"
    rm -f "$CACHE/wine.tar.xz" "$CACHE/dxmt.tar.gz"
    touch "$ROOT/.wine-11.23"
fi
python3 "$SRC/scripts/patch_dll.py" wine "$R/lib/wine/x86_64-windows/winegstreamer.dll" "$ROOT/backup/winegstreamer.dll"

export WINEPREFIX="$ROOT/prefix" WINEESYNC=1 WINEDEBUG=-all
WINE="$R/bin/wine"
if [ ! -f "$WINEPREFIX/system.reg" ]; then
    echo "… Windows 環境を作っています（1〜2分）"
    WINEDLLOVERRIDES="mscoree,mshtml=" "$WINE" wineboot -u
    "$R/bin/wineserver" -w
fi

# DXMT をゲームだけに使わせる。Wine は「builtin」の印がある DLL を native 扱いしないので、印を書き換える
python3 - "$ROOT/dxmt" "$WINEPREFIX/drive_c/windows" <<'PY'
import os, shutil, sys
dxmt, win = sys.argv[1:]
for arch, dest in (("x86_64-windows", "system32"), ("i386-windows", "syswow64")):
    for name in ("d3d11", "d3d10core", "dxgi"):
        with open(os.path.join(dxmt, arch, name + ".dll"), "rb") as f:
            d = bytearray(f.read())
        if d[64:80] != b"Wine builtin DLL":
            sys.exit("× DXMT の中身が想定と違います: " + name)
        d[64:80] = b"DXMT native DLL\0"
        with open(os.path.join(win, dest, name + ".dll"), "wb") as f:
            f.write(d)
    shutil.copyfile(os.path.join(dxmt, arch, "winemetal.dll"), os.path.join(win, dest, "winemetal.dll"))
PY
for d in d3d11 d3d10core dxgi; do
    "$WINE" reg add "HKCU\\Software\\Wine\\AppDefaults\\$EXE\\DllOverrides" /v "$d" /d native /f >/dev/null
done
"$R/bin/wineserver" -w

if [ "$NO_STEAM" != --no-steam ] && [ ! -f "$WINEPREFIX/drive_c/Program Files (x86)/Steam/steam.exe" ]; then
    echo "… Steam を入れています"
    curl -fL --retry 3 --progress-bar -o "$CACHE/SteamSetup.exe" "$STEAM_URL"
    "$WINE" "$CACHE/SteamSetup.exe" /S
    "$R/bin/wineserver" -w
fi

cat > "$ROOT/Steamを起動.command" <<SH
#!/bin/bash
export WINEPREFIX="$WINEPREFIX" WINEESYNC=1 WINEDEBUG=-all
ulimit -n 10240 2>/dev/null
exec "$WINE" 'C:\\Program Files (x86)\\Steam\\steam.exe' -no-cef-sandbox -cef-disable-gpu -cef-disable-gpu-compositing
SH
chmod +x "$ROOT/Steamを起動.command"
echo "○ 無料版の環境を用意しました。"
