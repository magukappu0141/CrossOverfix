#!/bin/bash
# 偽の CrossOver とボトルを置いて、README のコマンドが
# 「検出 → デコーダー準備 → 版が違うので何も変えずに停止」まで進むことを確かめる（CI 専用）
set -euo pipefail
[ -n "${CI:-}" ] || { echo "CI 専用です"; exit 1; }
A="$HOME/Applications/CrossOver.app/Contents"
D="$A/SharedSupport/CrossOver/lib/wine/x86_64-windows"
B="$HOME/Library/Application Support/CrossOver/Bottles/Steam"
mkdir -p "$D" "$B/drive_c/Program Files (x86)/Steam/steamapps/common/PUKEY_GODDESS_SHOT_TRICK"
/usr/libexec/PlistBuddy -c 'Add :CFBundleVersion string 26.3.0.39832' "$A/Info.plist"
echo fake > "$D/winegstreamer.dll"
printf '[EnvironmentVariables]\n"WINEMSYNC" = "1"\n' > "$B/cxbottle.conf"
cp "$B/cxbottle.conf" /tmp/before.conf

URL="https://raw.githubusercontent.com/${GITHUB_REPOSITORY:-magukappu0141/CrossOverfix}/${GITHUB_SHA:-main}/install.sh"
OUT="$(/bin/bash -c "$(curl -fsSL "$URL")" 2>&1)" && { echo "止まるはずが成功した"; exit 1; }
echo "$OUT"
echo "::notice title=one-liner::$(tail -8 <<<"$OUT" | tr '\r\n' '  ' | tail -c 700)"
grep -q '動画デコーダーを用意しました' <<<"$OUT"
grep -q '対応していない版です' <<<"$OUT"
[ "$(cat "$D/winegstreamer.dll")" = fake ]
cmp "$B/cxbottle.conf" /tmp/before.conf
OUT="$(/bin/bash -c "$(curl -fsSL "$URL")" -- --app /nonexistent 2>&1 || true)"
grep -q 'CrossOver.app が見つかりません' <<<"$OUT"
echo OK
