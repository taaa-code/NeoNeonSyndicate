# NeoNeonSyndicate（ネオンタウン）— 開発メモ

このファイルは Claude Code が自動で読み込む引き継ぎメモです。
新しいPCで作業を始めるときも、まずここを読めば経緯と決まりごとがわかります。

## 絶対に守ること（ユーザーからの指示・全セッション共通）

- **外部から取ってきたものは、メッシュ・モデル・テクスチャ・音だけを使う。**
  怪しい挙動のスクリプト、バックドア、難読化コード、`require(数字)` による外部コード読み込み、
  HttpService による外部通信、不審な RemoteEvent が入っていたら **絶対に実行しない**。削除するか使わない。
- 対象は **小学校低学年（6〜9歳）と親子**。暴力・流血・ギャンブル・年齢制限・怖い表現は入れない。
- 既存の仕組み（DataStore、Remote の型検証とレート制限、Exploit 対策、最適化）を不用意に壊さない。
- コードが通るだけで「完成」としない。Studio で実際にプレイして確かめる。

## いまのゲーム

ネオンの夜の街で、なかまを選んで、ミッション・⭐スター集め・ペット集めをする低学年向けゲーム。

- なかま：🚓おまわりさん / 🧭たんけんか / 🍰おみせやさん（内部 id は 1/2/3）
- 始まる場所は全員 まちの まんなか（交差点）。最初のミッションの方を向いて立つ
  （`GameData.Factions` の `spawnPos` / `lookAt`）。なかまは 😊ボタンで いつでも かえられる
- めじるしまで 地面の黄色い やじるしが案内する（`GuideModule`。建物の すきまを通る道）
- トランポリン 4つ。建物の中（けいさつ・たんけんきち・ダンスホール）にも⭐がある
- 街の文字は近づいたときだけ出る（距離は `Constants.Label`）。信号機は邪魔なので置かない
- 道路の真ん中は低い花だん（木は夜に黒い板に見えるので植えない）。車は歩道に置かず車道のはしに停める
- 通貨は ⭐（小さな数）。ころんでも何も失わない。
- ミッションは なかまごとに4つ（合計12）。`prop` を付けると、めじるしに見た目が出る
  （まいごの わんこ🐶／ひかる いし💎／ドーナツ🍩。**Studio での見た目は未確認**）
- ⭐スター 街に47こ＋建物の中に12こ（拾うと +1、20秒で復活）
- ペット 4種（わんこ・にゃんこ ⭐20、うさぎ ⭐50、ドラゴン ⭐150）。
  後ろをついてきて、近くの⭐を自動で拾う（高いペットほど範囲が広い）。
- きょうの もくひょう（⭐15こ・ミッション2かい、達成で⭐10、毎日リセット）
- チュートリアル 4ステップ（光るボタンを押すだけ。初回だけ）
- スマホ・タブレット対応済み（iPhone 7 / iPhone XR / iPad で確認）

## フォルダ

```
src/shared/   GameData（なかま・ミッション・ペット・⭐の場所・NPC）, Constants（調整値）, Utils,
              PetBuilder（ペットの見た目。サーバー・クライアント共通）
src/server/   init.server（配線・Remote）, DataModule（保存）, MissionModule, ProgressionModule,
              CollectModule（⭐）, PetModule, MapModule, NPCModule, FactionModule, EconomyModule
src/client/   init.client（HUD・ショップ）, UIModule, TutorialModule, SoundModule,
              MissionProps（ミッションの見た目。本人の画面だけに出る飾り）,
             GuideModule（道案内の やじるし。建物の位置を変えたら GAPS も見直す）
tools/verify_coords.ps1   ミッション・NPC・⭐の座標が建物に埋まっていないかを調べる
```

バランス調整（⭐の数、値段、時間など）は `src/shared/Constants.luau` と `GameData.luau` で完結する。

## 作業の進め方

1. ブランチ：`kids-version`（低学年向けの作業はここ。`main` は作り替え前の版）
2. 座標を変えたら必ず `tools/verify_coords.ps1` を実行する（Studio 不要、1秒）
3. ビルドして Studio で確認：
   ```
   rojo build --output NeonTown_test.rbxl
   ```
   できたファイルを Studio で開いて Play。`NeonTown_*.rbxl` は .gitignore 済み。

## 知っておくと時間を節約できること（前のPCでハマったこと）

- **日本語を含むファイルを PowerShell 5.1 で書き換えない。** `Get-Content`/`Set-Content` で文字化けし、
  データ構造が壊れたことがある。編集はエディタか Claude の Edit/Write ツールで。
  `.ps1` を書くときは中身を英語（ASCII）にする（PowerShell 5.1 は .ps1 を Shift-JIS として読むため）。
- **Rojo のライブ同期（rojo serve + プラグイン Connect）が途中で止まることがあった**
  （プラグインが `C stack overflow ... Rojo.Packages.Promise` で落ちる）。
  確実なのは `rojo build` でファイルを作って開き直す方法。Rojo 7.7 系に上げると直るかもしれない。
- `workspace.StreamingEnabled` はスクリプトから変えられない。`default.project.json` で設定済み。
- Studio のコマンドバーに打った文字はゲームにもキー入力として届く（M＝ミッション、P＝ペットやさんが開閉する）。
  実プレイでは起きない、Studio だけの現象。
- Studio では DataStore が使えないので、「2回目のプレイでチュートリアルが出ない／記録が残る」は
  Roblox に公開してからでないと確認できない（**まだ未確認**）。
- 音声アセットは Studio では `Failed to load sound ... 403` が出るが、ゲームのエラーではない。

## 次にやること（候補）

- Roblox にテスト公開して、データ保存（2回目のプレイ）を確認する
- ⭐集めの目標を増やす
- `SoundModule` の音声IDを、実際に鳴る無料の音に差し替える
