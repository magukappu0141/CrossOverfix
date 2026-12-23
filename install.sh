#!/bin/bash
# PUKEY GODDESS SHOT TRICK を Mac の CrossOver で正しく表示させる修正
#
#   bash -c "$(curl -fsSL https://raw.githubusercontent.com/magukappu0141/CrossOverfix/main/install.sh)"
#
# オプション（末尾に  -- --restore  のように付ける）
#   --restore        全部元に戻す
#   --app PATH       CrossOver.app の場所を指定
#   --bottle NAME    ボトル名を指定
#   --diagnose       原因調べ用の情報を表示する（何も変更しない）
#   --free           【実験的】CrossOver を使わず、無料の Wine で環境を作る
set -euo pipefail

REPO="magukappu0141/CrossOverfix"
HOME_DIR="$HOME/.pukey-crossover-fix"
BOTTLES="$HOME/Library/Application Support/CrossOver/Bottles"
GAME_DIR="drive_c/Program Files (x86)/Steam/steamapps/common/PUKEY_GODDESS_SHOT_TRICK"
CX_VERSION=26.3.0.39832

say() { printf '%s\n' "$*"; }
die() { printf '× %s\n' "$*" >&2; exit 1; }

MODE=install APP="" BOTTLE="" FREE_ARG=""
while [ $# -gt 0 ]; do
    case "$1" in
        --) ;;
        --restore) MODE=restore ;;
        --free) MODE=free ;;
        --diagnose) MODE=diagnose ;;
        --no-steam) FREE_ARG=--no-steam ;;
        --app) [ $# -ge 2 ] || die "--app の後に場所を書いてください。"; APP="${2%/}"; shift ;;
        --bottle) [ $# -ge 2 ] || die "--bottle の後に名前を書いてください。"; BOTTLE="$2"; shift ;;
        *) die "知らないオプションです: $1" ;;
    esac
    shift
done

[ "$(uname -s)" = Darwin ] || die "Mac 専用です。"
[ "$(id -u)" -ne 0 ] || die "sudo を付けずに実行してください。"
if ! xcode-select -p >/dev/null 2>&1; then
    xcode-select --install >/dev/null 2>&1 || true
    die "Apple の開発ツールが必要です。出てきた画面でインストールしてから、もう一度実行してください。"
fi

# curl から直接実行されたときは、残りのファイルを取ってくる
SELF="${BASH_SOURCE[0]:-}"
if [ -n "$SELF" ] && [ -f "$(dirname "$SELF")/scripts/patch_dll.py" ]; then
    SRC="$(cd "$(dirname "$SELF")" && pwd)"
else
    SRC="$HOME_DIR/src"
    rm -rf "$SRC"
    mkdir -p "$SRC"
    curl -fsSL --retry 3 -o "$HOME_DIR/src.tar.gz" "https://codeload.github.com/$REPO/tar.gz/refs/heads/main"
    tar xzf "$HOME_DIR/src.tar.gz" -C "$SRC" --strip-components 1
    rm -f "$HOME_DIR/src.tar.gz"
fi

if [ "$MODE" = diagnose ]; then
    bash "$SRC/scripts/diagnose.sh" "$HOME_DIR"
    exit 0
fi

if [ "$MODE" = free ]; then
    bash "$SRC/scripts/free.sh" "$HOME_DIR/cache" "$HOME_DIR/free" "$FREE_ARG"
    PREFIX="$HOME_DIR/free/prefix"
    python3 "$SRC/scripts/settings.py" apply "$PREFIX" "$HOME_DIR/state/free.json"
    say "" "次の手順:" \
        "  1. 開いたフォルダの「Steamを起動.command」をダブルクリックして、ログインとゲームのインストールをする" \
        "  2. ゲームの起動オプションに -dx11 と入れる"
    [ -n "${CI:-}" ] || open "$HOME_DIR/free"
    exit 0
fi

choose() { # <質問> <候補...>: 選ばれたものを CHOICE に入れる
    local q="$1" i=1 n x
    shift
    if [ $# -eq 1 ]; then CHOICE="$1"; return; fi
    say "$q"
    for x in "$@"; do say "  $i) $x"; i=$((i + 1)); done
    while :; do
        printf '番号: '
        read -r n </dev/tty || die "選べませんでした。--app / --bottle で指定してください。"
        case "$n" in '' | *[!0-9]*) continue ;; esac
        if [ "$n" -ge 1 ] && [ "$n" -le $# ]; then CHOICE="${!n}"; return; fi
    done
}

app_version() { /usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$1/Contents/Info.plist" 2>/dev/null || true; }

# 設定は全部の CrossOver で共通なので、見つかったもの全部に同じ修正を当てる
APPS=()
if [ -n "$APP" ]; then
    [ -d "$APP" ] || die "CrossOver.app が見つかりません: $APP"
    APPS=("$APP")
else
    OTHER=""
    for a in "/Applications/CrossOver.app" "$HOME/Applications/CrossOver.app" "$HOME/Downloads/CrossOver.app"; do
        [ -d "$a" ] || continue
        v="$(app_version "$a")"
        if [ "$v" = "$CX_VERSION" ]; then APPS+=("$a"); else OTHER="$OTHER $a($v)"; fi
    done
    [ "${#APPS[@]}" -gt 0 ] || die "CrossOver $CX_VERSION が見つかりません。${OTHER:+別の版ならありました:$OTHER}"
fi

if [ -z "$BOTTLE" ]; then
    FOUND=()
    for b in "$BOTTLES"/*/; do
        [ -d "$b$GAME_DIR" ] && FOUND+=("$(basename "$b")")
    done
    [ "${#FOUND[@]}" -gt 0 ] || die "ゲームの入ったボトルが見つかりません。先に CrossOver の Steam でゲームをインストールしてください。"
    choose "ゲームの入ったボトルが複数あります。" "${FOUND[@]}"
    BOTTLE="$CHOICE"
fi
[ -f "$BOTTLES/$BOTTLE/cxbottle.conf" ] || die "ボトルが見つかりません: $BOTTLE"

if pgrep -q wineserver || pgrep -xq CrossOver; then
    die "CrossOver（Steam やゲームも）を全部終了してから、もう一度実行してください。"
fi

say "ボトル: $BOTTLE" ""
DLL=Contents/SharedSupport/CrossOver/lib/wine/x86_64-windows/winegstreamer.dll
BACKUP="$HOME_DIR/backup/winegstreamer.dll"
STATE="$HOME_DIR/state/$BOTTLE.json"

if [ "$MODE" = restore ]; then
    python3 "$SRC/scripts/settings.py" restore "$BOTTLES/$BOTTLE" "$STATE"
    for a in "${APPS[@]}"; do
        say "CrossOver: $a"
        python3 "$SRC/scripts/patch_dll.py" crossover "$a/$DLL" "$BACKUP" --restore
    done
    say "" "元に戻しました。"
    exit 0
fi

bash "$SRC/scripts/build_gst.sh" "$HOME_DIR/cache" "$HOME_DIR/gst"
for a in "${APPS[@]}"; do
    say "CrossOver: $a"
    python3 "$SRC/scripts/patch_dll.py" crossover "$a/$DLL" "$BACKUP"
done
python3 "$SRC/scripts/settings.py" apply "$BOTTLES/$BOTTLE" "$STATE" --plugins "$HOME_DIR/gst/gstreamer-1.0"
say "" "完了しました。CrossOver から Steam を開いて、ゲームを起動してください。"
