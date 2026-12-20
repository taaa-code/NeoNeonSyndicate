# 新しいPCで「ネオンタウン」の作業を続ける手順

前のPCで作ったものは GitHub に保存してあります。新しいPCでは次の順に準備してください。
（1回だけの作業です。30分ほどかかります）

---

## 1. 必要なものを入れる

| もの | 入手先 | メモ |
|---|---|---|
| **Roblox Studio** | https://create.roblox.com/ から「作成を開始」 | 前と同じ Roblox アカウントでログイン |
| **Git** | https://git-scm.com/download/win | インストール中の選択肢はすべて初期設定のままでOK |
| **Rojo**（本体） | https://github.com/rojo-rbx/rojo/releases | 最新版の `rojo-x.x.x-windows-x86_64.zip` を開き、`rojo.exe` を `C:\Users\（名前）\bin` などに置いて PATH を通す。前のPCは本体 7.6.0／プラグイン 7.6.1。新しい 7.7 系でもよい |
| **Rojo**（Studio プラグイン） | Studio の「プラグイン」→「プラグインを管理」でもよいが、いちばん簡単なのはコマンド `rojo plugin install` | 本体とプラグインの版をそろえる |
| **Claude（デスクトップアプリ）** | https://claude.ai/download | Claude Code タブで作業を続けられる |

入ったか確認（PowerShell で）：

```
git --version
rojo --version
```

## 2. プロジェクトを持ってくる

```
cd $HOME
git clone https://github.com/taaa-code/NeoNeonSyndicate.git
cd NeoNeonSyndicate
git checkout kids-version
```

- `kids-version` が低学年向けに作り替えた最新版です（`main` は作り替える前の版）。
- GitHub のログインを聞かれたら、前と同じ GitHub アカウント（taaa-code）でログインしてください。

## 3. 動くか確かめる

```
rojo build --output NeonTown_test.rbxl
```

できた `NeonTown_test.rbxl` をダブルクリック（または Studio の「ファイル」→「ファイルから開く」）→ **Play**。
「ネオンタウンへ ようこそ！ なにに なる？」が出れば成功です。

## 4. Claude に続きを頼む

1. Claude デスクトップアプリの **Code** タブで、`NeoNeonSyndicate` フォルダを開く
2. 「続きをやって」と伝える

前のPCでの会話の履歴そのものは引き継がれませんが、
プロジェクトの中の **`CLAUDE.md`** に、これまでの経緯・決まりごと・注意点をまとめてあり、
Claude は作業のはじめに自動でこれを読みます。

> 大事な決まり（CLAUDE.md にも書いてあります）
> 外部から取ってきたものはメッシュ・モデル・テクスチャ・音だけ使い、
> 怪しいスクリプトやバックドアは絶対に実行しない。

---

## うまくいかないとき

- **`rojo` が見つからない**：`rojo.exe` を置いたフォルダが PATH に入っていない。PCの再起動でも直ることがある
- **Studio で「Rojo」ボタンが出ない**：`rojo plugin install` を実行してから Studio を開き直す
- **ライブ同期（Connect）が途中で止まる**：前のPCでも起きた。`rojo build` でファイルを作って開き直せば確実
