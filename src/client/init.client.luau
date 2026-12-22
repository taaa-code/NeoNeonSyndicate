-- ============================================
-- init.client.luau
-- 役割：HUD・ミッション・ペットやさん・⭐演出・入力
--
-- 【対象】小学校低学年（6〜9歳）
--   ・文字はひらがな中心、短く。
--   ・ボタンは大きく。カードはどこを押しても反応する。
--   ・画面の左下に、いつでも押せる大きな丸ボタン（📋 ミッション / 🐾 ペット）。
--   ・通貨は ⭐。拾うたびに「+1⭐」がポンと出る。
--
-- 【維持している仕組み】
--   ・Remoteハンドラ内では yield しない（task.delay / task.spawn に逃がす）
--   ・ミッションタイマーはトークン方式（多重起動しない）
--   ・ミッションパネルの高さ下限（画面が低い端末でも2件以上見える）
-- ============================================

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService  = game:GetService("UserInputService")
local TweenService      = game:GetService("TweenService")
local RunService        = game:GetService("RunService")
local GuiService        = game:GetService("GuiService")
local CollectionService = game:GetService("CollectionService")
local StarterGui        = game:GetService("StarterGui")

local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local GameData       = require(ReplicatedStorage.Shared.GameData)
local Constants      = require(ReplicatedStorage.Shared.Constants)
local Utils          = require(ReplicatedStorage.Shared.Utils)
local UIModule       = require(script.UIModule)
local SoundModule    = require(script.SoundModule)
local TutorialModule = require(script.TutorialModule)
local MissionProps   = require(script.MissionProps)
local GuideModule    = require(script.GuideModule)

local C = UIModule.Colors

-- ============================================
-- Remote 取得
-- ============================================
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local joinFactionEvent   = remotes:WaitForChild("JoinFaction")
local startMissionEvent  = remotes:WaitForChild("StartMission")
local abortMissionEvent  = remotes:WaitForChild("AbortMission")
local tutorialDoneEvent  = remotes:WaitForChild("TutorialDone")
local buyPetEvent        = remotes:WaitForChild("BuyPet")
local equipPetEvent      = remotes:WaitForChild("EquipPet")

local updateUIEvent      = remotes:WaitForChild("UpdateUI")
local notifyEvent        = remotes:WaitForChild("Notify")
local moneyEvent         = remotes:WaitForChild("MoneyUpdate")
local missionStartEvent  = remotes:WaitForChild("MissionStart")
local missionUpdateEvent = remotes:WaitForChild("MissionUpdate")
local missionEndEvent    = remotes:WaitForChild("MissionEnd")
local achievementEvent   = remotes:WaitForChild("AchievementUnlocked")
local levelEvent         = remotes:WaitForChild("LevelUpdate")
local sfxEvent           = remotes:WaitForChild("SFX")

-- ============================================
-- 端末判定
-- ============================================
local isMobile  = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local isConsole = GuiService:IsTenFootInterface()

-- ============================================
-- ルート ScreenGui
-- ============================================
local screenGui = Instance.new("ScreenGui")
screenGui.Name            = "NeoNeonUI"
screenGui.ResetOnSpawn    = false
screenGui.IgnoreGuiInset  = true
screenGui.ZIndexBehavior  = Enum.ZIndexBehavior.Sibling
screenGui.DisplayOrder    = 10
screenGui.Parent          = playerGui

local notifier = UIModule.createNotifier(screenGui, isMobile)

-- 【実機検証で発見】Roblox 標準のプレイヤー一覧（右上）が ミッションパネルに重なって
--   文字が読めなかったので消す
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
end)

-- ============================================
-- クライアント状態
-- ============================================
local state = {
	factionId    = 0,
	money        = 0,
	displayMoney = 0,
	missionOpen  = true,
	timerToken   = 0,
	activeTarget = nil,
	petsOwned    = {},   -- [petId] = true
	petEquipped  = "",
}

-- 難しさの表示（risk の値を子供向けの言葉に）
local DIFFICULTY = {
	["低"] = { text = "かんたん",   stars = "★" },
	["中"] = { text = "ふつう",     stars = "★★" },
	["高"] = { text = "むずかしい", stars = "★★★" },
}

-- ============================================
-- トップバー：なかま名 / ⭐ / レベル
-- ============================================
local TOPBAR_H = isMobile and 50 or 58

local topBar = UIModule.frame({
	parent = screenGui,
	size   = UDim2.new(1, 0, 0, TOPBAR_H),
	color  = C.bg,
	transparency = 0.1,
	radius = 0,
	zIndex = 5,
})
UIModule.frame({
	parent = topBar,
	size   = UDim2.new(1, 0, 0, 3),
	pos    = UDim2.new(0, 0, 1, -3),
	color  = C.neonBlue,
	radius = 0,
	zIndex = 6,
})

-- 【実機検証で発見】左上には Roblox 標準のボタン（ロゴ・メニュー・チャット）が
--   約170px ぶん重なって表示されるため、なかま名が隠れていた。
--   その右側から始め、真ん中の ⭐ 表示とぶつからない幅にする。
local ROBLOX_BUTTONS_W = 180
local factionLabel = UIModule.label({
	parent = topBar,
	text   = "🌃 ネオンタウン",
	size   = UDim2.new(0.5, -(ROBLOX_BUTTONS_W + 100), 1, 0),
	pos    = UDim2.new(0, ROBLOX_BUTTONS_W, 0, 0),
	color  = C.neonBlue,
	align  = Enum.TextXAlignment.Left,
	bold   = true,
	textSize = isMobile and 16 or 20,
	zIndex = 7,
})

-- ⭐の数（いちばん大事な数字なので、真ん中に大きく）
local starHolder = UIModule.frame({
	parent = topBar,
	size   = UDim2.new(0, isMobile and 120 or 160, 0.76, 0),
	pos    = UDim2.new(0.5, 0, 0.12, 0),
	anchor = Vector2.new(0.5, 0),
	color  = Color3.fromRGB(60, 45, 10),
	transparency = 0.2,
	radius = 12,
	zIndex = 7,
})
UIModule.stroke(starHolder, C.gold, 2, 0.3)

local moneyLabel = UIModule.label({
	parent = starHolder,
	text   = "⭐0",
	color  = C.gold,
	bold   = true,
	textSize = isMobile and 22 or 28,
	zIndex = 8,
})

-- レベル
local levelHolder = UIModule.frame({
	parent = topBar,
	size   = UDim2.new(0, isMobile and 96 or 130, 0.7, 0),
	pos    = UDim2.new(1, -12, 0.15, 0),
	anchor = Vector2.new(1, 0),
	color  = C.bgCard,
	transparency = 0.2,
	radius = 10,
	zIndex = 7,
})
local levelLabel = UIModule.label({
	parent = levelHolder,
	text   = "レベル 1",
	size   = UDim2.new(1, 0, 0.62, 0),
	color  = C.neonGreen,
	bold   = true,
	textSize = isMobile and 13 or 16,
	zIndex = 8,
})
local levelBar = UIModule.progressBar({
	parent = levelHolder,
	size   = UDim2.new(0.86, 0, 0, 6),
	pos    = UDim2.new(0.07, 0, 0.7, 0),
	color  = C.neonGreen,
	radius = 3,
	zIndex = 8,
})

local function setLevel(info)
	if not info then return end
	levelLabel.Text = "レベル " .. info.level
	levelBar.set(info.needed > 0 and info.current / info.needed or 0)
end

-- 「+1⭐」がトップバーの⭐から ふわっと出る演出
local function popStarGain(delta)
	local pop = UIModule.label({
		parent = screenGui,
		text   = (delta > 0 and "+" or "") .. tostring(delta) .. "⭐",
		size   = UDim2.new(0, 120, 0, 34),
		pos    = UDim2.new(0.5, 0, 0, TOPBAR_H + 4),
		anchor = Vector2.new(0.5, 0),
		color  = delta > 0 and C.gold or C.danger,
		bold   = true,
		textSize = isMobile and 22 or 26,
		zIndex = 40,
	})
	pop.TextStrokeTransparency = 0.3
	TweenService:Create(pop, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, 0, 0, TOPBAR_H + 40),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	task.delay(0.85, function() pop:Destroy() end)

	-- ⭐の箱を ぴょこっと弾ませる
	local base = UDim2.new(0, isMobile and 120 or 160, 0.76, 0)
	starHolder.Size = UDim2.new(0, (isMobile and 120 or 160) * 1.12, 0.84, 0)
	TweenService:Create(starHolder,
		TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Size = base }):Play()
end

-- ============================================
-- なかま えらび
-- ============================================
local factionSelect = UIModule.frame({
	parent = screenGui,
	size   = UDim2.fromScale(1, 1),
	color  = Color3.fromRGB(0, 0, 0),
	transparency = 0.35,
	radius = 0,
	zIndex = 30,
	visible = false,
})
factionSelect.Name = "FactionSelect"

local selectPanel = UIModule.frame({
	parent = factionSelect,
	size   = isMobile and UDim2.fromScale(0.94, 0.84) or UDim2.fromScale(0.8, 0.8),
	pos    = UDim2.fromScale(0.5, 0.5),
	anchor = Vector2.new(0.5, 0.5),
	color  = C.bg,
	radius = 18,
	zIndex = 31,
})
UIModule.stroke(selectPanel, C.neonBlue, 3, 0.3)

UIModule.label({
	parent = selectPanel,
	text   = "🌃 ネオンタウンへ ようこそ！",
	size   = UDim2.new(1, 0, 0.1, 0),
	pos    = UDim2.new(0, 0, 0.03, 0),
	color  = C.neonBlue,
	bold   = true,
	textSize = isMobile and 22 or 32,
	zIndex = 32,
})
UIModule.label({
	parent = selectPanel,
	text   = "なにに なる？",
	size   = UDim2.new(1, 0, 0.07, 0),
	pos    = UDim2.new(0, 0, 0.13, 0),
	color  = C.white,
	bold   = true,
	textSize = isMobile and 18 or 24,
	zIndex = 32,
})

-- なかまを かえるために開いたときだけ出す「もどる」
local selectBackBtn = UIModule.button({
	parent = selectPanel,
	text   = "もどる",
	size   = UDim2.new(0, isMobile and 76 or 110, 0, isMobile and 32 or 42),
	pos    = UDim2.new(1, -12, 0, 12),
	anchor = Vector2.new(1, 0),
	color  = C.bgRaised,
	radius = 16,
	textSize = isMobile and 15 or 19,
	zIndex = 34,
})
selectBackBtn.Visible = false
selectBackBtn.Activated:Connect(function()
	factionSelect.Visible = false
end)

for i = 1, 3 do
	local f = GameData.Factions[i]
	local col = f.color

	local card
	if isMobile then
		card = UIModule.frame({
			parent = selectPanel,
			size   = UDim2.new(0.9, 0, 0.22, 0),
			pos    = UDim2.new(0.05, 0, 0.22 + (i - 1) * 0.245, 0),
			color  = C.bgCard, radius = 14, zIndex = 32,
		})
	else
		card = UIModule.frame({
			parent = selectPanel,
			size   = UDim2.new(0.29, 0, 0.66, 0),
			pos    = UDim2.new(0.035 + (i - 1) * 0.32, 0, 0.23, 0),
			color  = C.bgCard, radius = 14, zIndex = 32,
		})
	end
	UIModule.stroke(card, col, 2.5, 0.25)

	if isMobile then
		UIModule.label({
			parent = card, text = f.emoji,
			size = UDim2.new(0.22, 0, 0.9, 0), pos = UDim2.new(0.02, 0, 0.05, 0),
			textSize = 44, zIndex = 33,
		})
		UIModule.label({
			parent = card, text = f.name,
			size = UDim2.new(0.42, 0, 0.4, 0), pos = UDim2.new(0.24, 0, 0.08, 0),
			color = col, bold = true, textSize = 21,
			align = Enum.TextXAlignment.Left, zIndex = 33,
		})
		-- スマホ実寸で 11px は低学年には小さすぎたため 14px に（実機検証）
		UIModule.label({
			parent = card, text = f.description,
			size = UDim2.new(0.42, 0, 0.5, 0), pos = UDim2.new(0.24, 0, 0.46, 0),
			color = C.dimWhite, textSize = 14, wrap = true,
			align = Enum.TextXAlignment.Left, valign = Enum.TextYAlignment.Top, zIndex = 33,
		})
	else
		UIModule.label({
			parent = card, text = f.emoji,
			size = UDim2.new(1, 0, 0.28, 0), pos = UDim2.new(0, 0, 0.04, 0),
			textSize = 72, zIndex = 33,
		})
		UIModule.label({
			parent = card, text = f.name,
			size = UDim2.new(1, 0, 0.12, 0), pos = UDim2.new(0, 0, 0.33, 0),
			color = col, bold = true, textSize = 28, zIndex = 33,
		})
		UIModule.label({
			parent = card, text = f.description,
			size = UDim2.new(0.86, 0, 0.22, 0), pos = UDim2.new(0.07, 0, 0.47, 0),
			color = C.dimWhite, textSize = 16, wrap = true, zIndex = 33,
		})
	end

	local btn = UIModule.button({
		parent = card,
		text   = "これに する！",
		size   = isMobile and UDim2.new(0.3, 0, 0.6, 0) or UDim2.new(0.78, 0, 0.15, 0),
		pos    = isMobile and UDim2.new(0.67, 0, 0.2, 0) or UDim2.new(0.11, 0, 0.78, 0),
		color  = col,
		textSize = isMobile and 18 or 22,
		radius = 12,
		zIndex = 33,
	})
	local fid = i
	btn.MouseButton1Click:Connect(function()
		joinFactionEvent:FireServer(fid)
		factionSelect.Visible = false
	end)
end

-- ============================================
-- ミッションパネル
-- ============================================
-- スマホ：右下にはRobloxのジャンプボタンが出るので、その上でパネルを止める（実機検証）
local missionPanel = UIModule.frame({
	parent = screenGui,
	size   = isMobile and UDim2.new(0.44, 0, 1, -(TOPBAR_H + 10 + 125)) or UDim2.new(0.25, 0, 0.55, 0),
	pos    = UDim2.new(1, -10, 0, TOPBAR_H + 10),
	anchor = Vector2.new(1, 0),
	color  = C.bg,
	transparency = 0.08,
	radius = 14,
	zIndex = 8,
	visible = false,
})
missionPanel.Name = "MissionPanel"
UIModule.stroke(missionPanel, C.neonBlue, 2, 0.5)

-- 画面が低い端末でも常に2件以上見えるよう下限を設ける（実機検証で発見）
local panelSize = Instance.new("UISizeConstraint")
-- スマホ横持ち（高さ約400px）ではジャンプボタンを避けるため低めの下限にする
panelSize.MinSize = Vector2.new(0, isMobile and 200 or 280)
panelSize.Parent  = missionPanel

UIModule.label({
	parent = missionPanel,
	text   = "📋 ミッション",
	size   = UDim2.new(0.6, 0, 0, 30),
	pos    = UDim2.new(0.05, 0, 0, 6),
	color  = C.neonBlue,
	bold   = true,
	align  = Enum.TextXAlignment.Left,
	textSize = isMobile and 16 or 19,
	zIndex = 9,
})

local comboLabel = UIModule.label({
	parent = missionPanel,
	text   = "",
	size   = UDim2.new(0.38, 0, 0, 30),
	pos    = UDim2.new(0.58, 0, 0, 6),
	color  = C.neonPink,
	bold   = true,
	align  = Enum.TextXAlignment.Right,
	textSize = isMobile and 13 or 15,
	zIndex = 9,
})

-- ============================================
-- きょうの もくひょう（ミッションパネルの上部）
-- 毎日リセットされる小さな目標。達成すると⭐がもらえる
-- ============================================
local GOAL_H = isMobile and 38 or 42
local goalBox = UIModule.frame({
	parent = missionPanel,
	size   = UDim2.new(0.94, 0, 0, GOAL_H),
	pos    = UDim2.new(0.03, 0, 0, 38),
	color  = Color3.fromRGB(40, 32, 10),
	transparency = 0.15,
	radius = 10,
	zIndex = 9,
})
UIModule.stroke(goalBox, C.gold, 1.5, 0.4)

UIModule.label({
	parent = goalBox, text = "🎯 きょう",
	size = UDim2.new(0.26, 0, 1, 0), pos = UDim2.new(0, 8, 0, 0),
	color = C.gold, bold = true, align = Enum.TextXAlignment.Left,
	textSize = isMobile and 13 or 15, zIndex = 10,
})
local goalStarsLabel = UIModule.label({
	parent = goalBox, text = "",
	size = UDim2.new(0.36, 0, 1, 0), pos = UDim2.new(0.27, 0, 0, 0),
	color = C.white, bold = true,
	textSize = isMobile and 13 or 15, zIndex = 10,
})
local goalMissionsLabel = UIModule.label({
	parent = goalBox, text = "",
	size = UDim2.new(0.36, 0, 1, 0), pos = UDim2.new(0.63, 0, 0, 0),
	color = C.white, bold = true,
	textSize = isMobile and 13 or 15, zIndex = 10,
})

local function renderDaily(d)
	if not d then return end
	goalStarsLabel.Text = d.starsDone and "⭐ できた！"
		or string.format("⭐ %d/%d", d.stars, d.starsGoal)
	goalStarsLabel.TextColor3 = d.starsDone and C.neonGreen or C.white
	goalMissionsLabel.Text = d.missionsDone and "📋 できた！"
		or string.format("📋 %d/%d", d.missions, d.missionsGoal)
	goalMissionsLabel.TextColor3 = d.missionsDone and C.neonGreen or C.white
end

local missionList = Instance.new("ScrollingFrame")
missionList.Size                   = UDim2.new(0.94, 0, 1, -(44 + GOAL_H + 6))
missionList.Position               = UDim2.new(0.03, 0, 0, 40 + GOAL_H + 6)
missionList.BackgroundTransparency = 1
missionList.BorderSizePixel        = 0
missionList.ScrollBarThickness     = 8
missionList.ScrollBarImageColor3   = C.neonBlue
missionList.ScrollBarImageTransparency = 0.2
missionList.CanvasSize             = UDim2.new(0, 0, 0, 0)
missionList.ZIndex                 = 9
missionList.Parent                 = missionPanel

local listLayout = Instance.new("UIListLayout")
listLayout.Padding   = UDim.new(0, 8)
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Parent    = missionList
listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	missionList.CanvasSize = UDim2.new(0, 0, 0, listLayout.AbsoluteContentSize.Y + 8)
end)

-- ============================================
-- ミッションカード
-- 低学年向け：カードのどこを押しても始まる。「やる！」ボタンも大きく。
-- ============================================
local CARD_H = isMobile and 106 or 116

local function buildMissionCard(m, order)
	local diff  = DIFFICULTY[m.risk] or DIFFICULTY["低"]
	local accent = UIModule.RiskColors[m.risk] or C.neonBlue

	local card = UIModule.frame({
		parent = missionList,
		size   = UDim2.new(1, -10, 0, CARD_H),
		color  = C.bgCard,
		radius = 12,
		zIndex = 10,
	})
	card.LayoutOrder = order
	UIModule.stroke(card, accent, 1.5, 0.55)

	UIModule.frame({
		parent = card,
		size   = UDim2.new(0, 6, 0.8, 0),
		pos    = UDim2.new(0, 6, 0.1, 0),
		color  = accent,
		radius = 3,
		zIndex = 11,
	})

	UIModule.label({
		parent = card, text = m.name,
		size = UDim2.new(1, -24, 0, 24), pos = UDim2.new(0, 18, 0, 8),
		color = C.white, bold = true, align = Enum.TextXAlignment.Left,
		textSize = isMobile and 16 or 17, zIndex = 11,
	})
	UIModule.label({
		parent = card, text = m.description,
		size = UDim2.new(1, -28, 0, isMobile and 32 or 34), pos = UDim2.new(0, 18, 0, 33),
		color = C.dimWhite, wrap = true, align = Enum.TextXAlignment.Left,
		valign = Enum.TextYAlignment.Top,
		textSize = isMobile and 13 or 13, zIndex = 11,
	})
	UIModule.label({
		parent = card,
		text = string.format("⭐%d   %s %s", m.reward, diff.stars, diff.text),
		size = UDim2.new(0.6, 0, 0, 22), pos = UDim2.new(0, 18, 1, -30),
		color = C.gold, bold = true, align = Enum.TextXAlignment.Left,
		textSize = isMobile and 15 or 15, zIndex = 11,
	})

	local missionId = m.id
	local function start()
		startMissionEvent:FireServer(missionId)
	end

	-- カード全体を押せる透明ボタン（小さな子の指でも外さないように）
	local hit = Instance.new("TextButton")
	hit.Name                   = "CardHit"
	hit.Size                   = UDim2.fromScale(1, 1)
	hit.BackgroundTransparency = 1
	hit.Text                   = ""
	hit.ZIndex                 = 12
	hit.Parent                 = card
	hit.MouseButton1Click:Connect(start)

	local go = UIModule.button({
		parent = card, text = "やる！",
		size = UDim2.new(0, isMobile and 70 or 84, 0, isMobile and 32 or 36),
		pos  = UDim2.new(1, isMobile and -78 or -94, 1, isMobile and -40 or -44),
		color = C.success, radius = 10,
		textSize = isMobile and 17 or 18, zIndex = 13,
	})
	go.Name = "GoButton"
	go.MouseButton1Click:Connect(start)

	return card
end

local function renderMissions(missions, combo)
	for _, child in ipairs(missionList:GetChildren()) do
		if child:IsA("Frame") then child:Destroy() end
	end
	for i, m in ipairs(missions or {}) do
		buildMissionCard(m, i)
	end
	comboLabel.Text = (combo and combo > 1) and string.format("🔥 %dれんぞく！", combo) or ""
end

-- チュートリアルが光らせる「先頭カードの やる！ボタン」
local function getFirstMissionButton()
	local best, bestOrder = nil, math.huge
	for _, card in ipairs(missionList:GetChildren()) do
		if card:IsA("Frame") and card.LayoutOrder < bestOrder then
			local btn = card:FindFirstChild("GoButton")
			if btn then best, bestOrder = btn, card.LayoutOrder end
		end
	end
	return best
end

-- ============================================
-- 進行中ミッションバー（画面下）
-- ============================================
local activeBar = UIModule.frame({
	parent = screenGui,
	-- スマホ：左下の移動スティック・右下のジャンプボタンに被らない幅に
	size   = isMobile and UDim2.new(0.46, 0, 0, 70) or UDim2.new(0.42, 0, 0, 76),
	pos    = UDim2.new(0.5, 0, 1, isMobile and -84 or -92),
	anchor = Vector2.new(0.5, 0),
	color  = C.bgPanel,
	transparency = 0.06,
	radius = 14,
	zIndex = 12,
	visible = false,
})
activeBar.Name = "ActiveMission"
UIModule.stroke(activeBar, C.gold, 2, 0.4)

local activeName = UIModule.label({
	parent = activeBar, text = "",
	size = UDim2.new(0.66, 0, 0, 22), pos = UDim2.new(0, 14, 0, 8),
	color = C.white, bold = true, align = Enum.TextXAlignment.Left,
	textSize = isMobile and 14 or 17, zIndex = 13,
})
local activeObjective = UIModule.label({
	parent = activeBar, text = "",
	size = UDim2.new(0.7, 0, 0, 20), pos = UDim2.new(0, 14, 0, 31),
	color = C.neonBlue, bold = true, align = Enum.TextXAlignment.Left,
	textSize = isMobile and 12 or 15, zIndex = 13,
})
local activeTimer = UIModule.label({
	parent = activeBar, text = "00:00",
	-- 「やめる」ボタンの左どなり（割合で置くと画面幅しだいで重なる）
	size = UDim2.new(0, 72, 0, 28), pos = UDim2.new(1, -136, 0, 6),
	color = C.gold, bold = true,
	textSize = isMobile and 18 or 22, zIndex = 13,
})
local timeBar = UIModule.progressBar({
	parent = activeBar,
	size   = UDim2.new(0.94, 0, 0, 6),
	pos    = UDim2.new(0.03, 0, 1, -13),
	color  = C.gold,
	radius = 3,
	zIndex = 13,
})
local abortBtn = UIModule.button({
	parent = activeBar, text = "やめる",
	size = UDim2.new(0, 52, 0, 22), pos = UDim2.new(1, -58, 0, 8),
	color = C.bgRaised, textColor = C.dimWhite, radius = 11, textSize = 11, zIndex = 13,
})
abortBtn.MouseButton1Click:Connect(function()
	abortMissionEvent:FireServer()
end)

-- ============================================
-- 3D のめじるし（🎯 と のこり距離）
-- ============================================
local marker = Instance.new("BillboardGui")
marker.Name        = "ObjectiveMarker"
marker.Size        = UDim2.new(0, 80, 0, 80)
marker.AlwaysOnTop = true
marker.MaxDistance = 1000
marker.Enabled     = false
marker.Parent      = screenGui

local markerAdorn = Instance.new("Part")
markerAdorn.Name         = "ObjectiveAnchor"
markerAdorn.Size         = Vector3.new(1, 1, 1)
markerAdorn.Transparency = 1
markerAdorn.Anchored     = true
markerAdorn.CanCollide   = false
markerAdorn.CanQuery     = false
markerAdorn.CanTouch     = false
markerAdorn.Parent       = workspace
marker.Adornee = markerAdorn

UIModule.label({
	parent = marker, text = "🎯",
	size = UDim2.new(1, 0, 0.62, 0), textSize = 40,
})
local markerDist = UIModule.label({
	parent = marker, text = "",
	size = UDim2.new(1, 0, 0.38, 0), pos = UDim2.new(0, 0, 0.62, 0),
	color = C.gold, bold = true, textSize = 16,
})
markerDist.TextStrokeTransparency = 0.3

-- 地面の光る輪（どこに立てばいいか一目でわかるように）
local targetRing = Instance.new("Part")
targetRing.Name         = "ObjectiveRing"
targetRing.Shape        = Enum.PartType.Cylinder
targetRing.Size         = Vector3.new(0.3, 16, 16)
targetRing.Material     = Enum.Material.Neon
targetRing.Color        = Color3.fromRGB(255, 220, 60)
targetRing.Transparency = 1
targetRing.Anchored     = true
targetRing.CanCollide   = false
targetRing.CanQuery     = false
targetRing.CanTouch     = false
targetRing.CastShadow   = false
targetRing.Parent       = workspace

local function setObjectiveTarget(pos)
	state.activeTarget = pos
	GuideModule.setTarget(pos)
	if pos then
		markerAdorn.Position = pos + Vector3.new(0, 7, 0)
		marker.Enabled = true
		targetRing.CFrame = CFrame.new(pos.X, 0.35, pos.Z) * CFrame.Angles(0, 0, math.rad(90))
		targetRing.Transparency = 0.55
	else
		marker.Enabled = false
		targetRing.Transparency = 1
	end
end

task.spawn(function()
	while true do
		task.wait(0.2)
		if state.activeTarget then
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root then
				local d = Utils.distanceXZ(root.Position, state.activeTarget)
				markerDist.Text = d < 12 and "ここ！" or string.format("あと %dm", math.floor(d))
			end
		end
	end
end)

-- ============================================
-- ミッションタイマー（トークン方式）
-- ============================================
local function startTimer(totalSeconds)
	state.timerToken += 1
	local myToken = state.timerToken
	local deadline = os.clock() + totalSeconds

	task.spawn(function()
		while state.timerToken == myToken do
			local remaining = deadline - os.clock()
			if remaining <= 0 then
				activeTimer.Text = "00:00"
				timeBar.set(0)
				break
			end
			activeTimer.Text = Utils.formatTime(remaining)
			timeBar.set(remaining / totalSeconds)
			local hurry = remaining <= 30
			activeTimer.TextColor3 = hurry and C.danger or C.gold
			timeBar.fill.BackgroundColor3 = hurry and C.danger or C.gold
			task.wait(0.25)
		end
	end)
end

local function stopTimer()
	state.timerToken += 1
end

-- ============================================
-- ペットやさん
-- ============================================
-- 【実機検証で発見】ZIndex 35 だとチュートリアル（55）の吹き出しが
--   ペットのカードに被って見えなかった。ショップは開いているあいだ最前面に出す。
local shop = UIModule.frame({
	parent = screenGui,
	size   = UDim2.fromScale(1, 1),
	color  = Color3.fromRGB(0, 0, 0),
	transparency = 0.4,
	radius = 0,
	zIndex = 70,
	visible = false,
})
shop.Name = "PetShop"

-- まわりの暗いところを押しても閉じられる（小さな子は✕を探さない）
local backdrop = Instance.new("TextButton")
backdrop.Name                   = "Backdrop"
backdrop.Size                   = UDim2.fromScale(1, 1)
backdrop.BackgroundTransparency = 1
backdrop.Text                   = ""
backdrop.AutoButtonColor        = false
backdrop.ZIndex                 = 71
backdrop.Parent                 = shop

local shopPanel = UIModule.frame({
	parent = shop,
	size   = isMobile and UDim2.fromScale(0.94, 0.86) or UDim2.fromScale(0.72, 0.74),
	pos    = UDim2.fromScale(0.5, 0.52),
	anchor = Vector2.new(0.5, 0.5),
	color  = C.bg,
	radius = 18,
	zIndex = 72,
})
UIModule.stroke(shopPanel, C.neonPink, 3, 0.3)

-- パネルの何もないところをタップしても、うしろの backdrop に抜けて閉じないよう
-- 透明なボタンを敷いておく（何もしないボタン）。
local panelBlocker = Instance.new("TextButton")
panelBlocker.Name                   = "PanelBlocker"
panelBlocker.Size                   = UDim2.fromScale(1, 1)
panelBlocker.BackgroundTransparency = 1
panelBlocker.Text                   = ""
panelBlocker.AutoButtonColor        = false
panelBlocker.ZIndex                 = 1
panelBlocker.Parent                 = shopPanel

UIModule.label({
	parent = shopPanel,
	text   = "🐾 ペットやさん",
	size   = UDim2.new(1, -80, 0, 44),
	pos    = UDim2.new(0, 20, 0, 10),
	color  = C.neonPink,
	bold   = true,
	align  = Enum.TextXAlignment.Left,
	textSize = isMobile and 22 or 30,
	zIndex = 37,
})

local shopStars = UIModule.label({
	parent = shopPanel,
	text   = "",
	size   = UDim2.new(0, 170, 0, 30),
	pos    = UDim2.new(1, -190, 0, 18),
	color  = C.gold,
	bold   = true,
	align  = Enum.TextXAlignment.Right,
	textSize = isMobile and 18 or 22,
	zIndex = 37,
})

-- 「✕」は Gotham フォントに字形がなく □ で表示されていたため、ことばにする。
-- 低学年には「下のまんなかの大きなボタン」の方が押しやすいので、
-- パネル下中央に大きく置く。背景タップでも閉じられる。
-- ※ 検証中に右上のボタンが押せないことがあったが、原因はゲームではなく
--   検証用PC上で画面右側に重なっていた別ウィンドウだった（ゲームの不具合ではない）。
local closeBtn = UIModule.button({
	parent = shopPanel,
	text   = "とじる",
	size   = UDim2.new(0, isMobile and 160 or 200, 0, isMobile and 44 or 50),
	pos    = UDim2.new(0.5, 0, 1, -12),
	anchor = Vector2.new(0.5, 1),
	color  = C.bgRaised,
	radius = 25,
	textSize = isMobile and 18 or 22,
	zIndex = 40,
})
closeBtn.Name = "CloseButton"
UIModule.stroke(closeBtn, C.white, 2, 0.5)

local shopGrid = Instance.new("Frame")
shopGrid.Size                   = UDim2.new(1, -40, 1, isMobile and -120 or -140)  -- 下に「とじる」ぶんの余白
shopGrid.Position               = UDim2.new(0, 20, 0, 66)
shopGrid.BackgroundTransparency = 1
shopGrid.ZIndex                 = 37
shopGrid.Parent                 = shopPanel

local grid = Instance.new("UIGridLayout")
grid.CellPadding = UDim2.new(0, 12, 0, 12)
-- スマホは横持ちで横長なので、2×2より横一列の方がカードを大きくできる（実機検証）
grid.CellSize    = UDim2.new(0.25, -9, 1, 0)
grid.SortOrder   = Enum.SortOrder.LayoutOrder
grid.Parent      = shopGrid

local petCards = {}   -- [petId] = { button = TextButton, tag = TextLabel }

local function refreshShop()
	shopStars.Text = "もっている " .. Utils.formatStars(state.money)
	for _, pet in ipairs(GameData.Pets) do
		local ui = petCards[pet.id]
		if ui then
			local owned    = state.petsOwned[pet.id]
			local equipped = state.petEquipped == pet.id
			if equipped then
				ui.button.Text = "いっしょ！"
				ui.button.BackgroundColor3 = C.success
				ui.tag.Text = "💖 いっしょに いるよ"
			elseif owned then
				ui.button.Text = "つれていく"
				ui.button.BackgroundColor3 = C.police
				ui.tag.Text = "なかま"
			elseif state.money >= pet.price then
				ui.button.Text = "かう " .. Utils.formatStars(pet.price)
				ui.button.BackgroundColor3 = Color3.fromRGB(230, 170, 20)
				ui.tag.Text = "✨ かえるよ！"
			else
				ui.button.Text = Utils.formatStars(pet.price)
				ui.button.BackgroundColor3 = C.bgRaised
				ui.tag.Text = string.format("あと ⭐%d", pet.price - state.money)
			end
		end
	end
end

for i, pet in ipairs(GameData.Pets) do
	local card = UIModule.frame({
		parent = shopGrid,
		color  = C.bgCard,
		radius = 14,
		zIndex = 38,
	})
	card.LayoutOrder = i
	UIModule.stroke(card, pet.color, 2, 0.3)

	UIModule.label({
		parent = card, text = pet.emoji,
		size = UDim2.new(1, 0, 0.36, 0), pos = UDim2.new(0, 0, 0.03, 0),
		textSize = isMobile and 40 or 64, zIndex = 39,
	})
	UIModule.label({
		parent = card, text = pet.name,
		size = UDim2.new(1, 0, 0.13, 0), pos = UDim2.new(0, 0, 0.4, 0),
		color = C.white, bold = true,
		textSize = isMobile and 17 or 22, zIndex = 39,
	})
	-- どれくらいの範囲の⭐を拾ってくれるか（高いペットほど広い）
	local reach = (pet.magnet or 0) >= 24 and "ひろい！"
		or (pet.magnet or 0) >= 16 and "ふつう"
		or "ちかく"
	UIModule.label({
		parent = card, text = "🧲 ⭐を ひろう：" .. reach,
		size = UDim2.new(1, 0, 0.09, 0), pos = UDim2.new(0, 0, 0.53, 0),
		color = C.gold,
		textSize = isMobile and 12 or 14, zIndex = 39,
	})
	local tag = UIModule.label({
		parent = card, text = "",
		size = UDim2.new(1, 0, 0.1, 0), pos = UDim2.new(0, 0, 0.62, 0),
		color = C.dimWhite,
		textSize = isMobile and 13 or 14, zIndex = 39,
	})
	local btn = UIModule.button({
		parent = card, text = "",
		size = UDim2.new(0.86, 0, 0.22, 0), pos = UDim2.new(0.07, 0, 0.74, 0),
		color = C.bgRaised, radius = 12,
		textSize = isMobile and 15 or 18, zIndex = 39,
	})

	local petId = pet.id
	btn.MouseButton1Click:Connect(function()
		if state.petEquipped == petId then return end
		if state.petsOwned[petId] then
			equipPetEvent:FireServer(petId)
		else
			buyPetEvent:FireServer(petId)
		end
	end)

	petCards[pet.id] = { button = btn, tag = tag }
end

local function openShop()
	refreshShop()
	shop.Visible = true
	UIModule.popIn(shopPanel, shopPanel.Size)
end
local function closeShop()
	shop.Visible = false
end
-- Activated はマウス・タッチ・ゲームパッドのどれでも発火する
closeBtn.Activated:Connect(closeShop)
backdrop.Activated:Connect(closeShop)

local function applyPetState(p)
	if not p then return end
	state.petsOwned = {}
	for _, id in ipairs(p.owned or {}) do state.petsOwned[id] = true end
	state.petEquipped = p.equipped or ""
	if shop.Visible then refreshShop() end
end

-- ============================================
-- 左下の大きな丸ボタン（いつでも押せる）
-- ============================================
local function toggleMissionPanel()
	state.missionOpen = not state.missionOpen
	missionPanel.Visible = state.missionOpen and state.factionId ~= 0
	if missionPanel.Visible then
		UIModule.popIn(missionPanel, missionPanel.Size)
	end
end

local BIG = isMobile and 60 or 72

-- 置き場所
--   PC  ：左下に横並び
--   スマホ：左上に縦並び
--     【実機検証で発見】スマホの左下は Roblox の移動スティックが出る場所で、
--     そこにボタンがあると歩こうとした指でボタンを押してしまう。
local function roundButtonPos(index)
	if isMobile then
		-- 3つめを縦に並べると移動スティックの場所に入るので、2列目に置く
		if index == 3 then
			return UDim2.new(0, 12 + BIG + 10, 0, TOPBAR_H + 8)
		end
		return UDim2.new(0, 12, 0, TOPBAR_H + 8 + (index - 1) * (BIG + 10))
	end
	return UDim2.new(0, 16 + (index - 1) * (BIG + 14), 1, -(BIG + 24))
end

local function roundButton(icon, label, index, color)
	local b = UIModule.button({
		parent = screenGui,
		text   = "",
		size   = UDim2.new(0, BIG, 0, BIG),
		pos    = roundButtonPos(index),
		color  = color,
		radius = BIG / 2,
		zIndex = 14,
	})
	UIModule.stroke(b, C.white, 2, 0.4)
	UIModule.label({
		parent = b, text = icon,
		size = UDim2.new(1, 0, 0.7, 0), pos = UDim2.new(0, 0, 0.02, 0),
		textSize = isMobile and 26 or 30, zIndex = 15,
	})
	UIModule.label({
		parent = b, text = label,
		size = UDim2.new(1, 0, 0.3, 0), pos = UDim2.new(0, 0, 0.66, 0),
		color = C.white, bold = true, textSize = isMobile and 11 or 12, zIndex = 15,
	})
	b.Visible = false
	return b
end

local missionBtn = roundButton("📋", "ミッション", 1, C.bgCard)
local petBtn     = roundButton("🐾", "ペット", 2, Color3.fromRGB(150, 40, 110))

local changeBtn  = roundButton("😊", "なかま", 3, Color3.fromRGB(30, 100, 150))

-- なかまを かえる（⭐・ペット・レベルは そのまま）
changeBtn.MouseButton1Click:Connect(function()
	if TutorialModule.isActive() then return end
	if factionSelect.Visible then
		factionSelect.Visible = false
		return
	end
	shop.Visible = false
	selectBackBtn.Visible = true
	factionSelect.Visible = true
	UIModule.popIn(selectPanel, selectPanel.Size)
end)

missionBtn.MouseButton1Click:Connect(toggleMissionPanel)
petBtn.MouseButton1Click:Connect(function()
	if shop.Visible then closeShop() else openShop() end
end)

if isConsole then
	GuiService.AutoSelectGuiEnabled = false
	missionBtn.Selectable = true
	petBtn.Selectable = true
	changeBtn.Selectable = true
end

-- ============================================
-- ⭐スターを くるくる回す（見た目だけ。判定はサーバー）
-- ============================================
local starBase = setmetatable({}, { __mode = "k" })

RunService.RenderStepped:Connect(function()
	local t = os.clock()
	for _, star in ipairs(CollectionService:GetTagged("Star")) do
		local base = starBase[star]
		if not base then
			base = star.CFrame
			starBase[star] = base
		end
		local phase = base.Position.X * 0.13 + base.Position.Z * 0.07
		star.CFrame = CFrame.new(base.Position + Vector3.new(0, math.sin(t * 2 + phase) * 0.45, 0))
			* CFrame.Angles(0, t * 2.2 + phase, math.rad(45))
	end
end)

-- ============================================
-- トランポリン（自分のキャラは自分の画面で動いているので、ここで はねさせる）
-- ============================================
local lastBounce = 0
local function setupTrampoline(pad)
	if not pad:IsA("BasePart") then return end
	pad.Touched:Connect(function(hit)
		local char = player.Character
		if not char or not hit:IsDescendantOf(char) then return end
		-- ペットも Character の中にいるので、ペットが触れただけでは はねない
		if hit.Parent ~= char then return end
		local root = char:FindFirstChild("HumanoidRootPart")
		local hum  = char:FindFirstChildOfClass("Humanoid")
		if not root or not hum or hum.Health <= 0 then return end
		if os.clock() - lastBounce < 0.5 then return end
		lastBounce = os.clock()

		local v = root.AssemblyLinearVelocity
		hum:ChangeState(Enum.HumanoidStateType.Freefall)
		root.AssemblyLinearVelocity = Vector3.new(v.X * 0.4, Constants.Player.BOUNCE_SPEED, v.Z * 0.4)
		SoundModule.playSFX("bounce")
	end)
end
for _, pad in ipairs(CollectionService:GetTagged("Trampoline")) do setupTrampoline(pad) end
CollectionService:GetInstanceAddedSignal("Trampoline"):Connect(setupTrampoline)

-- 街に立ったとき、カメラもキャラと同じ方（最初のミッションの方）へ向ける
-- 【実機検証で発見】決まった時間だけ待つと、通信が遅いスマホでは キャラが移動する前に
--   カメラを合わせてしまい、向きがずれた。→ 街のまんなかに着くまで待つ。
local function faceForward(faction)
	if not faction then return end
	task.spawn(function()
		local root
		local limit = os.clock() + 4
		repeat
			task.wait(0.1)
			root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		until (root and (root.Position - faction.spawnPos).Magnitude < 8) or os.clock() > limit

		local camera = workspace.CurrentCamera
		if not root or not camera then return end
		task.wait(0.1)
		local to = faction.lookAt - root.Position
		local look = Vector3.new(to.X, 0, to.Z)
		if look.Magnitude < 1 then return end
		look = look.Unit

		-- スマホの標準カメラは「前の向き」を覚えていて、CFrame を変えるだけでは元に戻される。
		-- いったん Scriptable にして覚えた向きを捨てさせてから、標準（Custom）に返す
		camera.CameraType = Enum.CameraType.Scriptable
		task.wait(0.1)
		camera.CFrame = CFrame.lookAt(
			root.Position - look * 14 + Vector3.new(0, 6, 0),
			root.Position + Vector3.new(0, 2, 0))
		camera.CameraType = Enum.CameraType.Custom
	end)
end

-- ============================================
-- イベント受信（すべて yield しない）
-- ============================================
updateUIEvent.OnClientEvent:Connect(function(data)
	if data.type == "showFactionSelect" then
		selectBackBtn.Visible = false
		factionSelect.Visible = true
		UIModule.popIn(selectPanel, selectPanel.Size)

	elseif data.type == "factionJoined" then
		state.factionId = data.factionId
		local f = GameData.Factions[data.factionId]
		factionLabel.Text       = f and (f.emoji .. " " .. f.name) or "?"
		factionLabel.TextColor3 = f and f.color or C.white

		state.money        = data.money or 0
		state.displayMoney = state.money
		moneyLabel.Text    = Utils.formatStars(state.money)

		setLevel(data.level)
		applyPetState(data.pets)
		renderDaily(data.daily)

		factionSelect.Visible = false
		missionPanel.Visible  = true
		state.missionOpen     = true
		missionBtn.Visible    = true
		petBtn.Visible        = true
		UIModule.popIn(missionPanel, missionPanel.Size)

		renderMissions(data.missions, 0)
		faceForward(f)

		local bgmKey = data.factionId == 1 and "police"
			or data.factionId == 2 and "mafia" or "citizen"
		SoundModule.playBGM(bgmKey)

		-- はじめての人だけ チュートリアル
		if data.needTutorial and not TutorialModule.isActive() then
			TutorialModule.start({
				screenGui = screenGui,
				isMobile  = isMobile,
				UIModule  = UIModule,
				getFirstMissionButton = getFirstMissionButton,
				getPetButton = function() return petBtn end,
				onComplete = function()
					tutorialDoneEvent:FireServer()
					changeBtn.Visible = true
				end,
			})
		end
		-- 案内のあいだは「なかま」ボタンを隠して、押す所を迷わせない
		changeBtn.Visible = not TutorialModule.isActive()

	elseif data.type == "missionList" then
		renderMissions(data.missions, data.combo)

	elseif data.type == "pets" then
		applyPetState(data)

	elseif data.type == "daily" then
		renderDaily(data)
	end
end)

moneyEvent.OnClientEvent:Connect(function(amount, delta, source)
	local from = state.displayMoney
	state.money        = amount
	state.displayMoney = amount

	UIModule.countUp(moneyLabel, from, amount, Utils.formatStars, 0.35)
	if delta and delta ~= 0 then
		popStarGain(delta)
	end
	if shop.Visible then refreshShop() end
end)

notifyEvent.OnClientEvent:Connect(function(text, kind)
	notifier.show(text, kind)
end)

levelEvent.OnClientEvent:Connect(setLevel)

achievementEvent.OnClientEvent:Connect(function(a)
	notifier.show(string.format("🏆 「%s」 %s ゲット！", a.name, Utils.formatStars(a.reward)), "success")
end)

missionStartEvent.OnClientEvent:Connect(function(m)
	activeBar.Visible    = true
	activeName.Text      = "🎯 " .. m.name
	activeObjective.Text = m.progress or ""
	setObjectiveTarget(m.target)
	MissionProps.start(m.prop, m.target)
	startTimer(m.timeLimit)
	UIModule.popIn(activeBar, activeBar.Size)
	TutorialModule.onMissionStarted()

	-- 画面が狭い端末では、歩き出しやすいようにパネルを閉じる
	if isMobile then
		state.missionOpen = false
		missionPanel.Visible = false
	end
end)

missionUpdateEvent.OnClientEvent:Connect(function(update)
	if update.progress then
		activeObjective.Text = update.progress
		UIModule.flash(activeObjective, C.neonGreen, C.neonBlue)
		TutorialModule.onMissionProgress(update.progress)
	end
	if update.target then
		setObjectiveTarget(update.target)
		MissionProps.update(update.target, update.carrying)
	end
end)

missionEndEvent.OnClientEvent:Connect(function(result)
	activeBar.Visible = false
	stopTimer()
	setObjectiveTarget(nil)
	MissionProps.clear()
	activeTimer.TextColor3 = C.gold

	if result.success then
		local text = string.format("🎉 %s クリア！ +%s", result.name, Utils.formatStars(result.reward))
		if result.bonusText and result.bonusText ~= "" then
			text = text .. "\n" .. result.bonusText
		end
		notifier.show(text, "success")
	else
		notifier.show(string.format("😢 %s：%s", result.name, result.reason or ""), "warn")
	end

	if isMobile and not state.missionOpen then
		state.missionOpen = true
		missionPanel.Visible = true
	end

	TutorialModule.onMissionEnded(result.success)
end)

sfxEvent.OnClientEvent:Connect(function(key)
	SoundModule.playSFX(key)
end)

-- ============================================
-- キーボード（PC）
-- ============================================
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == Enum.KeyCode.M then
		toggleMissionPanel()
	elseif input.KeyCode == Enum.KeyCode.P and state.factionId ~= 0 then
		if shop.Visible then closeShop() else openShop() end
	end
end)

-- ============================================
-- 起動
-- ============================================
SoundModule.preload()
SoundModule.playBGM("main")

print("🌃 ネオンタウン クライアント起動！")
