-- ============================================
-- TutorialModule.luau（クライアント）
-- 役割：はじめて遊ぶ人が「何をすればいいか」を体で覚えるための案内
--
-- 【設計方針】
--  ・長い説明文を読ませない。1ステップ1行、10文字前後。
--  ・読ませるのではなく「光っている所を押す」「光っている所へ歩く」だけで進む。
--  ・既存のミッションシステムに相乗りする。
--    チュートリアル専用のミッションは作らず、
--    普通の「はじめてのパトロール」をそのまま教材にする。
--    → 覚えた操作がそのまま本編で通用する。
--  ・スキップ可能。大人が2回目以降に遊ぶとき邪魔をしない。
--  ・一度クリアしたらサーバーに記録し、二度と出さない。
--
-- 【他モジュールへの影響】
--  この module は UI を「足す」だけで、既存の UI・Remote・
--  ゲームロジックには一切触らない。失敗しても本編は動く。
-- ============================================

local TutorialModule = {}

local TweenService      = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players           = game:GetService("Players")

local Constants = require(ReplicatedStorage.Shared.Constants)
local Utils     = require(ReplicatedStorage.Shared.Utils)

local player = Players.LocalPlayer

-- ============================================
-- 内部状態
-- ============================================
local ui        = nil    -- 生成した UI の参照をまとめて持つ
local active    = false
local step      = 0
local finishCb  = nil
local ringConn  = nil

local C = nil            -- UIModule.Colors（init から渡される）
local UI = nil           -- UIModule 本体
local getPetButton = nil -- 最後のステップで光らせる 🐾 ボタン
local getFirstButton = nil -- 最初のステップで光らせる「やる！」ボタン

-- ============================================
-- ステップ定義
--  text   : 吹き出しに出す一行（短く！）
--  sub    : 補足（さらに短く。無くてもよい）
-- ============================================
local STEPS = {
	[1] = { text = "ようこそ！",           sub = "きいろく ひかっている「やる！」を おしてね" },
	[2] = { text = "🎯 めじるしへ いこう！", sub = "じめんの きいろい やじるしに ついていこう" },
	[3] = { text = "やったね！",           sub = "⭐スターを もらったよ！" },
	[4] = { text = "⭐で ペットを ゲット！", sub = "まちの ⭐を ひろって 🐾ボタンから ペットを かおう" },
}

-- ============================================
-- 光るリング（押してほしい場所を指し示す）
-- ============================================
local function makeRing(parent)
	local ring = Instance.new("Frame")
	ring.Name                   = "TutorialRing"
	ring.BackgroundTransparency = 1
	ring.BorderSizePixel        = 0
	ring.ZIndex                 = 60
	ring.Parent                 = parent

	local stroke = Instance.new("UIStroke")
	stroke.Color        = Color3.fromRGB(255, 220, 60)
	stroke.Thickness    = 3
	stroke.Transparency = 0
	stroke.Parent       = ring

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent       = ring

	return ring, stroke
end

-- 指定した GuiObject の上にリングを重ね、脈打たせる
--
-- 【実機検証で発見 その1】以前は AbsolutePosition から座標を計算して重ねていたが、
--   AbsolutePosition は Roblox のトップバー分（GuiInset）を除いた座標のため、
--   リングがボタンの約58px上にずれていた。
--   → リングを対象ボタンの「子」にする。座標計算が不要になる。
--
-- 【実機検証で発見 その2】子にしたリングは、ミッションクリア後に一覧が
--   作り直されるとボタンごと破棄される。それを使い回そうとして
--   「Parent property is locked」エラーになっていた。
--   → リングは使い回さず、指すたびに新しく作る。
local function pointAt(target)
	if not ui then return end

	if ringConn then ringConn:Disconnect(); ringConn = nil end
	if ui.ring then ui.ring:Destroy() end   -- 既に破棄済みでもエラーにならない
	ui.ring, ui.ringStroke = nil, nil

	if not target or not target.Parent then return end

	local ring, stroke = makeRing(nil)
	local pad = 6
	ring.Position = UDim2.new(0, -pad, 0, -pad)
	ring.Size     = UDim2.new(1, pad * 2, 1, pad * 2)
	ring.ZIndex   = target.ZIndex + 5

	-- 角の丸みを対象に合わせる（丸いボタンなら丸いリングに）
	local targetCorner = target:FindFirstChildOfClass("UICorner")
	local ringCorner   = ring:FindFirstChildOfClass("UICorner")
	if targetCorner and ringCorner then
		ringCorner.CornerRadius = UDim.new(targetCorner.CornerRadius.Scale,
			targetCorner.CornerRadius.Offset + pad)
	end

	ring.Parent = target
	ui.ring, ui.ringStroke = ring, stroke

	-- 脈動（このリングが現役のあいだだけ）
	task.spawn(function()
		while active and ui and ui.ring == ring and ring.Parent do
			TweenService:Create(stroke, TweenInfo.new(0.6), { Thickness = 6, Transparency = 0.25 }):Play()
			task.wait(0.6)
			if not (active and ui and ui.ring == ring and ring.Parent) then break end
			TweenService:Create(stroke, TweenInfo.new(0.6), { Thickness = 3, Transparency = 0 }):Play()
			task.wait(0.6)
		end
	end)
end

-- ============================================
-- 吹き出しの表示
-- ============================================
local function say(index)
	local d = STEPS[index]
	if not d or not ui then return end

	ui.title.Text = d.text
	ui.sub.Text   = d.sub or ""
	ui.stepLabel.Text = string.format("%d / %d", index, #STEPS)

	-- 出るたびに軽く弾ませる（子供が「変わった」と気づけるように）
	local base = ui.bubble.Size
	ui.bubble.Visible = true
	ui.bubble.Size = UDim2.new(base.X.Scale * 0.9, base.X.Offset, base.Y.Scale, base.Y.Offset * 0.9)
	TweenService:Create(ui.bubble,
		TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Size = base }):Play()
end

-- ============================================
-- 終了
-- ============================================
local function finish(completed)
	if not active then return end
	active = false

	if ringConn then ringConn:Disconnect(); ringConn = nil end
	if ui then
		-- リングはボタンの子になっているので root と一緒には消えない。個別に片付ける
		if ui.ring then ui.ring:Destroy(); ui.ring = nil end
		-- 吹き出しをフェードアウトさせてから片付ける
		TweenService:Create(ui.bubble, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
		for _, d in ipairs(ui.bubble:GetDescendants()) do
			if d:IsA("TextLabel") or d:IsA("TextButton") then
				TweenService:Create(d, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
			end
		end
		task.delay(0.35, function()
			if ui and ui.root then ui.root:Destroy() end
			ui = nil
		end)
	end

	if completed and finishCb then finishCb() end
end

-- ============================================
-- UI 構築
-- ============================================
local function build(screenGui, isMobile)
	local root = Instance.new("Frame")
	root.Name                   = "Tutorial"
	root.Size                   = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.ZIndex                 = 55
	root.Parent                 = screenGui

	-- 吹き出し（画面下中央。ミッションバーとぶつからない高さに置く）
	local bubble = UI.frame({
		parent = root,
		-- スマホ：右側のミッションパネルに重なって題名が隠れていた（実機検証）。
		--   左のボタン列とミッションパネルの間の空きに置く
		size   = isMobile and UDim2.new(0.56, -100, 0, 80) or UDim2.new(0.40, 0, 0, 80),
		pos    = isMobile and UDim2.new(0, 84, 0, 56) or UDim2.new(0.5, 0, 0, 74),
		anchor = isMobile and Vector2.new(0, 0) or Vector2.new(0.5, 0),
		color  = C.bgCard,
		transparency = 0.04,
		radius = 14,
		zIndex = 56,
	})
	UI.stroke(bubble, Color3.fromRGB(255, 220, 60), 2, 0.25)

	local title = UI.label({
		parent = bubble,
		text   = "",
		size   = UDim2.new(1, -80, 0, 28),
		pos    = UDim2.new(0, 14, 0, 8),
		color  = Color3.fromRGB(255, 220, 60),
		align  = Enum.TextXAlignment.Left,
		bold   = true,
		textSize = isMobile and 17 or 20,
		zIndex = 57,
	})

	local sub = UI.label({
		parent = bubble,
		text   = "",
		size   = UDim2.new(1, -28, 0, 34),
		pos    = UDim2.new(0, 14, 0, 36),
		color  = C.white,
		align  = Enum.TextXAlignment.Left,
		valign = Enum.TextYAlignment.Top,
		wrap   = true,
		textSize = isMobile and 14 or 14,
		zIndex = 57,
	})

	local stepLabel = UI.label({
		parent = bubble,
		text   = "",
		size   = UDim2.new(0, 44, 0, 18),
		pos    = UDim2.new(1, -96, 0, 10),
		color  = C.faint,
		bold   = true,
		textSize = isMobile and 10 or 12,
		zIndex = 57,
	})

	-- スキップ（大人が2回目以降に遊ぶとき用）
	local skip = UI.button({
		parent = bubble,
		text   = "スキップ",
		size   = UDim2.new(0, isMobile and 44 or 50, 0, 20),
		pos    = UDim2.new(1, isMobile and -50 or -56, 0, 9),
		color  = C.bgRaised,
		textColor = C.dimWhite,
		radius = 10,
		textSize = isMobile and 11 or 10,
		zIndex = 57,
	})
	skip.Activated:Connect(function()
		finish(true)   -- スキップも「見た」扱いにして二度と出さない
	end)

	-- リングは pointAt() が指すたびに作る（ここでは作らない）
	ui = {
		root = root, bubble = bubble, title = title, sub = sub,
		stepLabel = stepLabel, ring = nil, ringStroke = nil,
	}
end

-- ============================================
-- 公開API
--
-- deps:
--   screenGui, isMobile, UIModule
--   getFirstMissionButton() -> TextButton | nil   最初のミッションの「受ける」
--   onComplete()                                  完了をサーバーへ伝える
-- ============================================
function TutorialModule.start(deps)
	if active then return end

	UI = deps.UIModule
	C  = UI.Colors
	finishCb = deps.onComplete
	getPetButton = deps.getPetButton
	getFirstButton = deps.getFirstMissionButton

	build(deps.screenGui, deps.isMobile)
	active = true
	step   = 1

	say(1)

	-- STEP1: 「受ける」ボタンを光らせる
	-- ミッションカードは勢力参加の直後に生成されるので、出揃うまで少し待つ
	task.spawn(function()
		local deadline = os.clock() + 8
		local btn = nil
		while active and os.clock() < deadline do
			btn = deps.getFirstMissionButton()
			if btn then break end
			task.wait(0.2)
		end
		if active and btn then pointAt(btn) end
	end)
end

-- ミッションを受注した → STEP2
function TutorialModule.onMissionStarted()
	if not active then return end
	step = 2
	pointAt(nil)      -- ボタンの案内は役目を終えた
	say(2)
end

-- 目標が進んだ（巡回の途中など）→ 文言だけ更新
function TutorialModule.onMissionProgress(text)
	if not active or step ~= 2 then return end
	if ui and text and text ~= "" then
		ui.sub.Text = text
	end
end

-- ミッション終了 → STEP3 →（少し見せてから）STEP4 → 終了
function TutorialModule.onMissionEnded(success)
	if not active then return end

	if not success then
		-- 失敗・中断したらミッションは終わっているので、STEP1 に戻して受け直してもらう
		step = 1
		say(1)
		if ui then
			ui.title.Text = "もういちど やってみよう！"
		end
		if getFirstButton then pointAt(getFirstButton()) end
		return
	end

	step = 3
	say(3)

	task.delay(3, function()
		if not active then return end
		step = 4
		say(4)
		-- 次の目標（ペット）につなげるため、🐾ボタンを光らせる
		if getPetButton then pointAt(getPetButton()) end
		task.delay(6, function()
			finish(true)
		end)
	end)
end

function TutorialModule.isActive()
	return active
end

function TutorialModule.stop()
	finish(false)
end

return TutorialModule
