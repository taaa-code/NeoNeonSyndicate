-- ============================================
-- GameData.luau
-- 役割：なかま（勢力）・ミッション・ペット・スター・NPC の定義
--
-- 【対象年齢】小学校低学年（6〜9歳）
--   ・表示文字はひらがな中心。漢字は最小限。
--   ・通貨は「⭐スター」。大きな数字は使わない（1〜200程度）。
--   ・失うものを作らない（死亡ペナルティ・指名手配は使わない）。
--
-- 【座標に関する重要な注意】
--   座標を変えたら必ず tools/verify_coords.ps1 を実行すること。
--   歩ける場所は以下に限られる：
--     ・南北メインストリート        X = -18 〜 18（X=0 は中央分離帯の木）
--     ・その両脇の歩道              X = ±18 〜 ±32（目標は X=±28 推奨）
--     ・東西の路地                  X = ±90 〜 ±110
--     ・各拠点の前庭
--   建物は X = ±37 〜 ±83 の帯に並んでいる。
-- ============================================

local GameData = {}

-- ============================================
-- なかま（勢力）
-- id は既存システムとの互換のため 1/2/3 のまま
-- ============================================
GameData.Factions = {
	[1] = {
		id           = 1,
		name         = "おまわりさん",
		nameEn       = "POLICE",
		color        = Color3.fromRGB(40, 120, 240),
		accentColor  = Color3.fromRGB(90, 170, 255),
		emoji        = "🚓",
		description  = "まちを パトロールして みんなを たすけよう！",
		-- 全員が まちの まんなか（交差点）から始まる。友だちと すぐ会えて、⭐も近い。
		spawnPos     = Vector3.new(9, 5, 12),
		lookAt       = Vector3.new(28, 0, -50),   -- 最初のミッションの方を向いて始まる
		basePos      = Vector3.new(0, 5, -200),
		startMoney   = 0,
		salaryPerMin = 0,
	},
	[2] = {
		id           = 2,
		name         = "たんけんか",
		nameEn       = "EXPLORER",
		color        = Color3.fromRGB(255, 140, 40),
		accentColor  = Color3.fromRGB(255, 190, 90),
		emoji        = "🧭",
		description  = "かくれた たからものを さがしに いこう！",
		spawnPos     = Vector3.new(0, 5, 14),
		lookAt       = Vector3.new(40, 0, 20),
		basePos      = Vector3.new(170, 5, 185),
		startMoney   = 0,
		salaryPerMin = 0,
	},
	[3] = {
		id           = 3,
		name         = "おみせやさん",
		nameEn       = "SHOP",
		color        = Color3.fromRGB(255, 110, 180),
		accentColor  = Color3.fromRGB(255, 170, 210),
		emoji        = "🍰",
		description  = "おみせの おてつだいを して みんなを えがおに！",
		spawnPos     = Vector3.new(-9, 5, 12),
		lookAt       = Vector3.new(-28, 0, -35),
		basePos      = Vector3.new(-170, 5, -185),
		startMoney   = 0,
		salaryPerMin = 0,
	},
}

-- ============================================
-- 領地（低学年向けでは使わない）
-- ※ サーバーのループが ipairs で回すので空テーブルで無効化できる
-- ============================================
GameData.Territories = {}

-- ============================================
-- ミッション
--
-- reward は ⭐スター の数。
-- timeLimit はたっぷり取る（低学年は寄り道するのが楽しい）。
-- risk は難しさ：低=かんたん / 中=ふつう / 高=むずかしい
--
-- 【追加できる項目（なくてもよい）】
--   prop  : めじるしの場所に出す見た目。"puppy" / "donut" / "gem"
--           （組み立ては src/client/MissionProps.luau。本人の画面にだけ出る）
--   texts : 画面下に出す文章
--           pickup = もらう前 / carry = はこんでいる間 / step = 「%d / %d」入りの進み具合
-- ============================================
GameData.Missions = {

	-- 🚓 おまわりさん
	{
		id = "patrol_rookie", name = "はじめての パトロール",
		faction = 1, type = "reach", tier = 1,
		description = "ちかくの みちまで あるいてみよう！",
		reward = 5, risk = "低", timeLimit = 300,
		location = Vector3.new(28, 0, -50),
	},
	{
		id = "find_lost", name = "おとしものを とどけよう",
		faction = 1, type = "reach", tier = 1,
		description = "おとしものが あったよ。🎯まで とどけてね。",
		reward = 10, risk = "低", timeLimit = 300,
		location = Vector3.new(-28, 0, 110),
	},
	{
		id = "patrol_district", name = "まちを ぐるっと パトロール",
		faction = 1, type = "patrol", tier = 2,
		description = "4つの 🎯を じゅんばんに まわろう！",
		reward = 20, risk = "中", timeLimit = 360,
		checkpoints = {
			Vector3.new(28, 0, -120),
			Vector3.new(28, 0, 0),
			Vector3.new(-28, 0, 0),
			Vector3.new(-28, 0, -120),
		},
	},
	{
		id = "lost_puppy", name = "まいごの わんこを さがそう",
		faction = 1, type = "deliver", tier = 2,
		description = "まいごの わんこを みつけて、ペットショップへ つれていこう！",
		reward = 15, risk = "中", timeLimit = 360,
		startPos = Vector3.new(-100, 0, 60),
		endPos   = Vector3.new(28, 0, 60),
		prop  = "puppy",
		texts = {
			pickup = "🐶 まいごの わんこを みつけよう！",
			carry  = "🐾 ペットショップへ つれていこう！",
		},
	},

	-- 🧭 たんけんか
	{
		id = "atm_check", name = "ひかる はこを しらべよう",
		faction = 2, type = "heist", tier = 1,
		description = "まちかどの ふしぎな はこ。🎯の そばで まってみよう。",
		reward = 8, risk = "低", timeLimit = 300,
		location = Vector3.new(40, 0, 20),
	},
	{
		id = "treasure_hunt", name = "たからものを さがそう",
		faction = 2, type = "heist", tier = 2,
		description = "ろじうらに たからものが かくれているよ！",
		reward = 15, risk = "中", timeLimit = 300,
		location = Vector3.new(100, 0, -60),
	},
	{
		id = "secret_delivery", name = "たからの ちずを とどけよう",
		faction = 2, type = "smuggle", tier = 3,
		description = "きちで ちずを もらって、ろじうらへ とどけよう！",
		reward = 25, risk = "高", timeLimit = 360,
		startPos = Vector3.new(170, 0, 150),
		endPos   = Vector3.new(100, 0, 60),
	},
	{
		id = "rainbow_gems", name = "ひかる いしを あつめよう",
		faction = 2, type = "patrol", tier = 2,
		description = "まちに かくれた ひかる いしを 3つ みつけよう！",
		reward = 20, risk = "中", timeLimit = 360,
		checkpoints = {
			Vector3.new(100, 0, 60),
			Vector3.new(28, 0, 70),
			Vector3.new(-100, 0, -20),
		},
		prop  = "gem",
		texts = { step = "💎 ひかる いし %d / %d こ" },
	},

	-- 🍰 おみせやさん
	{
		id = "work_shop", name = "おみせの おてつだい",
		faction = 3, type = "work", tier = 1,
		description = "おみせの まえで すこし おてつだいしよう。",
		reward = 8, risk = "低", timeLimit = 300,
		location = Vector3.new(-28, 0, -35),
	},
	{
		id = "work_bar", name = "ジュースを はこぼう",
		faction = 3, type = "work", tier = 2,
		description = "ダンスホールの まえで ジュースを くばろう！",
		reward = 15, risk = "中", timeLimit = 300,
		location = Vector3.new(-170, 0, -150),
	},
	{
		id = "explore_town", name = "まちを たんけん",
		faction = 3, type = "patrol", tier = 2,
		description = "まちの あちこちを みて まわろう！",
		reward = 20, risk = "中", timeLimit = 360,
		checkpoints = {
			Vector3.new(28, 0, 120),
			Vector3.new(-28, 0, 120),
			Vector3.new(-28, 0, -60),
			Vector3.new(28, 0, -60),
		},
	},
	{
		id = "donut_delivery", name = "ドーナツの おとどけもの",
		faction = 3, type = "deliver", tier = 2,
		description = "ドーナツを もらって、ゲームセンターへ とどけよう！",
		reward = 15, risk = "中", timeLimit = 360,
		startPos = Vector3.new(28, 0, 120),
		endPos   = Vector3.new(28, 0, -125),
		prop  = "donut",
		texts = {
			pickup = "🍩 ドーナツやさんへ もらいに いこう！",
			carry  = "🕹️ ゲームセンターへ とどけよう！",
		},
	},
}

-- ============================================
-- ペット
-- ⭐で かうと うしろを ついてくる。
-- 最初の1匹は 5分くらい遊べば手が届く値段にしてある（いちばんのごほうび）。
-- 見た目は PetModule が style に応じて組み立てる。
--
-- magnet：連れていると、この半径（stud）の⭐を自動で拾ってくれる。
--   高いペットほど範囲が広い → 「つぎのペットがほしい」という目標になる。
-- ============================================
GameData.Pets = {
	{ id = "dog",    name = "わんこ",   emoji = "🐶", price = 20,  magnet = 10, color = Color3.fromRGB(200, 145, 95)  },
	{ id = "cat",    name = "にゃんこ", emoji = "🐱", price = 20,  magnet = 10, color = Color3.fromRGB(255, 170, 75)  },
	{ id = "bunny",  name = "うさぎ",   emoji = "🐰", price = 50,  magnet = 16, color = Color3.fromRGB(245, 245, 252) },
	{ id = "dragon", name = "ドラゴン", emoji = "🐲", price = 150, magnet = 24, color = Color3.fromRGB(80, 215, 125)  },
}

-- id から引けるように索引を作っておく
GameData.PetById = {}
for _, pet in ipairs(GameData.Pets) do
	GameData.PetById[pet.id] = pet
end

-- ============================================
-- ⭐スターの置き場所
-- 街を歩くだけで拾える。拾ってもしばらくすると また出てくる。
-- すべて tools/verify_coords.ps1 で建物に埋まっていないことを確認済み。
-- ============================================
GameData.StarSpots = {
	-- 東の歩道
	Vector3.new(28, 3, -150), Vector3.new(28, 3, -110), Vector3.new(28, 3, -70),
	Vector3.new(28, 3, -30),  Vector3.new(28, 3, 10),   Vector3.new(28, 3, 50),
	Vector3.new(28, 3, 90),   Vector3.new(28, 3, 130),  Vector3.new(28, 3, 170),
	-- 西の歩道
	Vector3.new(-28, 3, -150), Vector3.new(-28, 3, -110), Vector3.new(-28, 3, -70),
	Vector3.new(-28, 3, -30),  Vector3.new(-28, 3, 10),   Vector3.new(-28, 3, 50),
	Vector3.new(-28, 3, 90),   Vector3.new(-28, 3, 130),  Vector3.new(-28, 3, 170),
	-- まちの まんなか（始まってすぐ拾える）
	Vector3.new(9, 3, 24),   Vector3.new(-9, 3, 24),  Vector3.new(16, 3, 2),
	Vector3.new(-16, 3, 2),  Vector3.new(9, 3, -18),  Vector3.new(-9, 3, -18),
	-- トランポリンの上（とばないと とれない）
	Vector3.new(13, 17, 32),  Vector3.new(-13, 17, 32),
	Vector3.new(13, 17, -32), Vector3.new(-13, 17, -32),
	-- 大通りの車線
	Vector3.new(9, 3, -90),  Vector3.new(-9, 3, 30),  Vector3.new(9, 3, 150),
	Vector3.new(-9, 3, -60), Vector3.new(9, 3, 70),   Vector3.new(-9, 3, 110),
	-- 東の路地
	Vector3.new(100, 3, -140), Vector3.new(100, 3, -20),
	Vector3.new(100, 3, 20),   Vector3.new(100, 3, 100),
	-- 西の路地
	Vector3.new(-100, 3, -140), Vector3.new(-100, 3, -60),
	Vector3.new(-100, 3, 20),   Vector3.new(-100, 3, 100),
	-- 各きちの前
	Vector3.new(-15, 3, -168),  -- けいさつの まえ
	Vector3.new(160, 3, 145), Vector3.new(180, 3, 145),  -- たんけん きちの まえ
	Vector3.new(-160, 3, -145), Vector3.new(-180, 3, -145), -- ダンスホールの まえ
}

-- ============================================
-- 建物の中の⭐（とびらに入った ごほうび）
-- 部屋は上空（Y=500）にあるので、街の座標チェックの対象にはしない
-- ============================================
GameData.InteriorStarSpots = {
	-- おまわりさんの へや
	Vector3.new(12, 503, -205), Vector3.new(-14, 503, -210),
	Vector3.new(20, 503, -225), Vector3.new(-20, 503, -228),
	-- たからの ちず ルーム
	Vector3.new(155, 503, 180), Vector3.new(158, 503, 198),
	Vector3.new(182, 503, 198), Vector3.new(190, 503, 175),
	-- ダンスホール
	Vector3.new(-185, 503, -175), Vector3.new(-155, 503, -175),
	Vector3.new(-185, 503, -192), Vector3.new(-155, 503, -192),
}

-- ============================================
-- トランポリン（のると 高く とべる）
-- ============================================
GameData.Trampolines = {
	Vector3.new(13, 0, 32),  Vector3.new(-13, 0, 32),
	Vector3.new(13, 0, -32), Vector3.new(-13, 0, -32),
}

-- ============================================
-- NPC
-- ============================================
GameData.NPCs = {
	-- おまわりさん
	{
		id = 1, name = "おまわりさん", faction = 1,
		task = "patrol", speed = 12, detectionR = 0,
		patrolPath = {
			Vector3.new(10, 0, -50), Vector3.new(10, 0, 50),
			Vector3.new(-10, 0, 50), Vector3.new(-10, 0, -50),
		},
	},
	{
		id = 2, name = "おまわりさん", faction = 1,
		task = "patrol", speed = 10, detectionR = 0,
		patrolPath = {
			Vector3.new(10, 0, -120), Vector3.new(10, 0, -175),
			Vector3.new(-10, 0, -175), Vector3.new(-10, 0, -120),
		},
	},
	{
		id = 3, name = "おまわりさん", faction = 1,
		task = "guard", speed = 8, detectionR = 0,
		guardPos = Vector3.new(20, 0, -178),
	},
	{
		id = 4, name = "おまわりさん", faction = 1,
		task = "guard", speed = 8, detectionR = 0,
		guardPos = Vector3.new(-20, 0, -178),
	},

	-- たんけんか
	{
		id = 5, name = "たんけんか", faction = 2,
		task = "patrol", speed = 10, detectionR = 0,
		patrolPath = {
			Vector3.new(155, 0, 150), Vector3.new(185, 0, 150),
			Vector3.new(185, 0, 158), Vector3.new(155, 0, 158),
		},
	},
	{
		id = 6, name = "たんけんか", faction = 2,
		task = "guard", speed = 10, detectionR = 0,
		guardPos = Vector3.new(170, 0, 155),
	},

	-- まちの ひと
	{
		id = 7, name = "まちの ひと", faction = 3,
		task = "patrol", speed = 7, detectionR = 0,
		patrolPath = {
			Vector3.new(-28, 0, -60), Vector3.new(-28, 0, 60),
			Vector3.new(-30, 0, 60),  Vector3.new(-30, 0, -60),
		},
	},
	{
		id = 8, name = "まちの ひと", faction = 3,
		task = "patrol", speed = 6, detectionR = 0,
		patrolPath = {
			Vector3.new(28, 0, 30), Vector3.new(28, 0, -80),
			Vector3.new(30, 0, -80), Vector3.new(30, 0, 30),
		},
	},
	{
		id = 9, name = "まちの ひと", faction = 3,
		task = "patrol", speed = 8, detectionR = 0,
		patrolPath = {
			Vector3.new(-28, 0, 80), Vector3.new(-28, 0, 130),
			Vector3.new(-30, 0, 130), Vector3.new(-30, 0, 80),
		},
	},
	{
		id = 10, name = "おみせの ひと", faction = 3,
		task = "guard", speed = 5, detectionR = 0,
		guardPos = Vector3.new(-28, 0, -30),
	},
}

-- ============================================
-- 定数
-- ============================================
GameData.MAX_PLAYERS   = 8
GameData.PLAYER_MAX_HP = 100
GameData.ARREST_TIME   = 180
GameData.WANTED_DECAY  = 30

GameData.GamePasses = {
	VIP_CAR     = 0,
	VIP_SUITE   = 0,
	PREMIUM_FIT = 0,
}

return GameData
