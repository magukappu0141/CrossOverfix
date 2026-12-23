# CrossOverfix

Mac の CrossOver で **PUKEY GODDESS SHOT TRICK** を遊ぶとき、OP ムービーと相手キャラが表示されず、ピンク色の画面になる問題を直すスクリプトです。

CrossOver 26.3 と M4 Pro の Mac で、OP とキャラの両方が表示されることを確認した修正を、自動で再現できるようにしたものです。

非公式です。CodeWeavers、ゲームの開発元、Valve とは関係ありません。

> **調査中**：実行後にゲームが起動しなくなったという報告があり、対策を入れましたが、まだ直ったことを確認できていません。前に実行した人は、もう一度同じコマンドを実行してください。それでも起動しなければ「元に戻す」を実行してください。

## 必要なもの

- Apple Silicon の Mac
- **CrossOver 26.3.0.39832**（[公式サイト](https://www.codeweavers.com/crossover)の製品版か無料体験版）
- CrossOver の Steam で購入・インストールしたゲーム本体（一度起動しておく）
- Apple の開発ツール（無ければ、実行したときにインストール画面が出ます）

## 使い方

CrossOver と Steam を全部終了してから、ターミナルに貼り付けて実行します。

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/magukappu0141/CrossOverfix/main/install.sh)"
```

「書き換えを macOS に止められました」と出たら、システム設定 → プライバシーとセキュリティ → アプリ管理 で「ターミナル」をオンにして、もう一度実行してください。

### 元に戻す

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/magukappu0141/CrossOverfix/main/install.sh)" -- --restore
```

### オプション

| オプション | 内容 |
|---|---|
| `--restore` | 変更した部品と設定を元に戻す |
| `--app PATH` | CrossOver.app の場所を指定する |
| `--bottle NAME` | ボトル名を指定する |
| `--diagnose` | 原因調べ用の情報を表示する（何も変更しない） |
| `--free` | 【実験的】CrossOver を使わず、無料の Wine で環境を作る |

## 何をしているか

このゲームのキャラと OP は動画として再生されますが、CrossOver の動画部品がうまく扱えていません。

1. **`winegstreamer.dll` の修正**
   - Mac で隠されている NV12 映像形式を使えるようにする
   - 映像を CPU メモリ経由で渡す（DXMT が NV12 テクスチャを作れないため）
   - AAC 音声デコーダーの「残りを出す / 巻き戻す」命令を実装する（動画のループが止まる問題）
2. **動画デコーダーの追加**：公式 GStreamer 1.24.13 の FFmpeg プラグインを、ボトルから使えるようにする
3. **設定の変更**
   - ボトル：描画方式を DXMT にする
   - ゲーム：`Electra.Win.H264UseOldOutputPath=1`
   - Steam：起動オプションを `-dx11` にし、このゲームのオーバーレイをオフにする

ファイルのハッシュを確かめてから書き換えるので、対応していない版の CrossOver には何もしません。バックアップと追加した部品は `~/.pukey-crossover-fix` に入ります。

## 注意

- CrossOver をアップデートすると修正は消えます。新しい版には対応していません。
- CrossOver.app の中身を書き換えるため、アプリの署名は無効になります。問題が出たら `--restore` を使うか、CrossOver を入れ直してください。
- `--free` は環境を作るところまでで、**ゲームが動くことは確認できていません**。

## 配布していないもの

CrossOver、ゲーム、GStreamer、FFmpeg、Wine、DXMT のファイルは、このリポジトリに入っていません。必要なものは実行時に各公式の配布元からダウンロードし、チェックサムを確かめます。

## ライセンス

このリポジトリのスクリプトは [MIT](LICENSE) です。ダウンロードされる各ソフトには、それぞれのライセンスが適用されます。
