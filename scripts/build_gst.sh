#!/bin/bash
# 公式 GStreamer 1.24.13 から FFmpeg 系の部品だけを取り出し、CrossOver で読める形にする。
# 使い方: build_gst.sh <作業用フォルダ> <出力先>
set -euo pipefail

VER=1.24.13
URL="https://gstreamer.freedesktop.org/data/pkg/osx/$VER/gstreamer-1.0-$VER-universal.pkg"
LIBS="libavcodec.60 libavfilter.9 libavformat.60 libavutil.58 libswresample.4 libbz2.1 libz.1"
CX=/opt/cxoffice/lib64   # CrossOver 内の部品が名乗っている場所（実在しなくてよい）

SRC="$(cd "$(dirname "$0")/.." && pwd)"
CACHE="$1"
OUT="$2"
die() { echo "× $*" >&2; exit 1; }

if [ -f "$OUT/.done-$VER" ]; then
    echo "○ 動画デコーダーは準備済みです。"
    exit 0
fi

mkdir -p "$CACHE"
PKG="$CACHE/gstreamer-$VER.pkg"
SUM="$(curl -fsSL --retry 3 "$URL.sha256sum" | awk '{print $1; exit}')"
[ "${#SUM}" -eq 64 ] || die "GStreamer のチェックサムを取得できませんでした。"
if ! echo "$SUM  $PKG" | shasum -a 256 -c - >/dev/null 2>&1; then
    echo "… 公式 GStreamer $VER をダウンロードしています（数百MB）"
    curl -fL --retry 3 --progress-bar -o "$PKG.part" "$URL"
    mv "$PKG.part" "$PKG"
    echo "$SUM  $PKG" | shasum -a 256 -c - >/dev/null || die "ダウンロードしたファイルが壊れています。"
fi

echo "… 必要な部品だけを取り出しています"
TMP="$(mktemp -d "$CACHE/work.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
pkgutil --expand-full "$PKG" "$TMP/pkg"
mkdir -p "$TMP/out/gstreamer-1.0"

pick() { # <ファイル名> <出力>: x86_64 の部分だけにする
    local f
    f="$(find "$TMP/pkg" -type f -name "$1" -not -path '*.dSYM/*' -print -quit)"
    [ -n "$f" ] || die "GStreamer の中に $1 が見つかりません。"
    lipo "$f" -thin x86_64 -output "$2" 2>/dev/null || cp "$f" "$2"
    [ "$(lipo -archs "$2")" = x86_64 ] || die "$1 に x86_64 版がありません。"
    chmod 755 "$2"
}
for l in $LIBS; do pick "$l.dylib" "$TMP/out/$l.dylib"; done

PLUGIN="$TMP/out/gstreamer-1.0/libgstlibav.dylib"
pick libgstlibav.dylib "$PLUGIN"

clang -arch x86_64 -mmacosx-version-min=10.15 -O2 -dynamiclib \
    -install_name @rpath/pbshim.dylib -o "$TMP/out/pbshim.dylib" "$SRC/src/pbshim.c"

# GStreamer/GLib 本体は CrossOver がすでに読み込んでいるものを使わせる
CHANGES=()
while read -r dep; do
    case "$dep" in
        */libgstpbutils-1.0.0.dylib) CHANGES+=(-change "$dep" @loader_path/../pbshim.dylib) ;;
        */libgst*-1.0.0.dylib | */libglib-2.0.0.dylib | */libgobject-2.0.0.dylib)
            CHANGES+=(-change "$dep" "$CX/$(basename "$dep")") ;;
    esac
done < <(otool -L "$PLUGIN" | awk 'NR>1 {print $1}')
[ "${#CHANGES[@]}" -gt 0 ] || die "プラグインの中身が想定と違います。"
install_name_tool "${CHANGES[@]}" "$PLUGIN" 2>/dev/null

for f in "$TMP"/out/*.dylib "$PLUGIN"; do codesign --force --sign - "$f" 2>/dev/null; done
for f in "$TMP"/out/*.dylib "$PLUGIN"; do codesign --verify "$f" || die "署名に失敗しました: $f"; done

touch "$TMP/out/.done-$VER"
rm -rf "$OUT"
mkdir -p "$(dirname "$OUT")"
mv "$TMP/out" "$OUT"
rm -f "$PKG"
echo "○ 動画デコーダーを用意しました。"
