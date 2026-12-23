#!/bin/bash
# 動く環境と動かない環境を比べるための情報を表示する。何も変更しない。
# ユーザー名と Steam の ID は伏せる。
set -u
HOME_DIR="$1"
BOTTLES="$HOME/Library/Application Support/CrossOver/Bottles"
GAME=PUKEY_GODDESS_SHOT_TRICK
STEAM="drive_c/Program Files (x86)/Steam"

section() { printf '\n== %s\n' "$*"; }

app_settings() { # localconfig.vdf のうち、このゲームの起動オプションとオーバーレイだけ
    awk '
        tolower($0) ~ /"enablegameoverlay"/ { print "全体:", $0 }
        $0 ~ /^[ \t]*"4150720"[ \t\r]*$/ { want = 1; next }
        want && /\{/ { depth++; inside = 1; next }
        inside && /^[ \t]*\}/ { depth--; if (depth == 0) { want = 0; inside = 0 } next }
        inside && depth == 1 && tolower($0) ~ /"(launchoptions|overlayappenable)"/ { print "ゲーム:", $0 }
    ' "$1" | tr '\t' ' '
}

report() {
    section "Mac"
    sw_vers -productVersion
    sysctl -n machdep.cpu.brand_string

    section "CrossOver"
    for a in "/Applications/CrossOver.app" "$HOME/Applications/CrossOver.app" "$HOME/Downloads/CrossOver.app"; do
        [ -d "$a" ] || continue
        echo "$a $(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$a/Contents/Info.plist" 2>/dev/null)"
        case "$(shasum -a 256 "$a/Contents/SharedSupport/CrossOver/lib/wine/x86_64-windows/winegstreamer.dll" 2>/dev/null)" in
            cb57e606*) echo "  動画部品: 元のまま" ;;
            4ba4aa67*) echo "  動画部品: 修正済み" ;;
            *) echo "  動画部品: 不明" ;;
        esac
    done

    section "追加デコーダー"
    find "$HOME_DIR/gst" -type f 2>/dev/null

    for b in "$BOTTLES"/*/; do
        [ -d "$b$STEAM/steamapps/common/$GAME" ] || continue
        section "ボトル: $(basename "$b")"
        grep -E '^"(Version|Template|WindowsVersion)"' "$b/cxbottle.conf"
        awk '/^\[/ { on = /^\[EnvironmentVariables\]/ } on && /^"/' "$b/cxbottle.conf"
        echo "-- DLL の指定"
        awk '/^\[/ { on = /DllOverrides\]/; if (on) print; next } on && /^"/' "$b/user.reg"
        echo "-- Steam"
        for f in "$b$STEAM"/userdata/*/config/localconfig.vdf; do
            [ -f "$f" ] && app_settings "$f"
        done
        for u in "$b"drive_c/users/*/; do
            s="${u}AppData/Local/$GAME/Saved"
            if [ ! -d "$s" ] || [ -L "${u%/}" ]; then continue; fi
            echo "-- Engine.ini"
            if [ -f "$s/Config/Windows/Engine.ini" ]; then cat "$s/Config/Windows/Engine.ini"; else echo "(ファイルなし)"; fi
            c="$(find "$s/Crashes" -name 'CrashContext.runtime-xml' -exec ls -t {} + 2>/dev/null | head -1)"
            if [ -n "$c" ]; then
                echo "-- 最後のクラッシュ $(date -r "$c" '+%m/%d %H:%M')"
                grep -E '<(ErrorMessage|CrashType|EngineVersion)>' "$c" | cut -c1-400
                sed -n '/<CallStack>/,/<\/CallStack>/p' "$c" | head -25 | cut -c1-200
            fi
        done
    done

    section "macOS のクラッシュ記録（新しい順に3件）"
    find "$HOME/Library/Logs/DiagnosticReports" \( -iname '*wine*' -o -iname '*PUKEY*' \) -exec ls -t {} + 2>/dev/null |
        head -3 | while read -r f; do
        basename "$f"
        grep -m6 -E '"(captureTime|termination|exception|procName)"|Reason' "$f" | cut -c1-400
    done
}

report 2>&1 | sed -E -e "s#$HOME#~#g" -e "s#$(id -un)#USER#g" -e 's/7656119[0-9]{10}/STEAMID/g'
