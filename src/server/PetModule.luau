-- ============================================
-- PetModule.luau
-- 役割：ペットの見た目を組み立て、プレイヤーの後ろをついてこさせる
--
-- 【低学年向けの狙い】
--   「自分だけの なかま」がいつも横にいる。
--   集めたくなる・見せたくなる → 毎日遊びに来る理由になる。
--
-- 【設計】
--   ・見た目は NPC と同じマイクラ風ブロック。外部アセットは使わない。
--   ・追従は AlignPosition / AlignOrientation（物理）。
--     サーバーが毎フレーム位置を書くとカクつき＆通信が増えるため。
--   ・ペットは Character の中に入れる。
--     → 死亡・リスポーンで自動的に片付く。復帰時は spawn し直す。
--   ・ネットワークオーナーを本人にして、本人の画面でなめらかに動かす。
-- ============================================

local PetModule = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameData  = require(ReplicatedStorage.Shared.GameData)
local Constants = require(ReplicatedStorage.Shared.Constants)

local active = {}   -- [userId] = Model

-- ============================================
-- パーツ生成ヘルパー
-- ============================================
local function part(model, name, size, color, cf, material)
	local p = Instance.new("Part")
	p.Name        = name
	p.Size        = size
	p.Color       = color
	p.Material    = material or Enum.Material.SmoothPlastic
	p.CFrame      = cf
	p.CanCollide  = false
	p.CanQuery    = false
	p.CanTouch    = false
	p.CastShadow  = false
	p.TopSurface  = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent      = model
	return p
end

local function weldTo(base, p)
	local w = Instance.new("WeldConstraint")
	w.Part0 = base; w.Part1 = p; w.Parent = p
	p.Massless = true
end

-- ============================================
-- 見た目の組み立て（前方 = -Z）
-- ============================================
local BLACK = Color3.fromRGB(25, 25, 30)
local PINK  = Color3.fromRGB(255, 150, 180)

local function buildPet(petDef, originCF)
	local model = Instance.new("Model")
	model.Name = "Pet_" .. petDef.id

	local col = petDef.color

	-- 胴体（これが物理の本体）
	local body = part(model, "Body", Vector3.new(1.4, 1.2, 1.8), col, originCF)
	body.CustomPhysicalProperties = PhysicalProperties.new(0.1, 0, 0)
	model.PrimaryPart = body

	-- 頭
	local headCF = originCF * CFrame.new(0, 0.7, -1.0)
	local head = part(model, "Head", Vector3.new(1.3, 1.2, 1.2), col, headCF)
	weldTo(body, head)

	-- 目（黒い小さなブロック）
	for _, x in ipairs({ -0.3, 0.3 }) do
		local eye = part(model, "Eye", Vector3.new(0.22, 0.28, 0.08), BLACK,
			headCF * CFrame.new(x, 0.12, -0.62))
		weldTo(body, eye)
	end

	-- ほっぺ（かわいさ担当）
	for _, x in ipairs({ -0.45, 0.45 }) do
		local cheek = part(model, "Cheek", Vector3.new(0.2, 0.12, 0.06), PINK,
			headCF * CFrame.new(x, -0.18, -0.62))
		weldTo(body, cheek)
	end

	-- 種類ごとの特徴
	if petDef.id == "dog" then
		for _, x in ipairs({ -0.55, 0.55 }) do      -- たれ耳
			local ear = part(model, "Ear", Vector3.new(0.3, 0.7, 0.5), col:Lerp(BLACK, 0.3),
				headCF * CFrame.new(x, 0.1, 0.05))
			weldTo(body, ear)
		end
		local nose = part(model, "Nose", Vector3.new(0.3, 0.2, 0.3), BLACK,
			headCF * CFrame.new(0, -0.15, -0.72))
		weldTo(body, nose)

	elseif petDef.id == "cat" then
		for _, x in ipairs({ -0.4, 0.4 }) do        -- とんがり耳
			local ear = part(model, "Ear", Vector3.new(0.35, 0.45, 0.2), col,
				headCF * CFrame.new(x, 0.78, 0) * CFrame.Angles(0, 0, math.rad(x > 0 and -15 or 15)))
			weldTo(body, ear)
		end

	elseif petDef.id == "bunny" then
		for _, x in ipairs({ -0.3, 0.3 }) do        -- ながい耳
			local ear = part(model, "Ear", Vector3.new(0.28, 1.3, 0.2), col,
				headCF * CFrame.new(x, 1.15, 0.1))
			weldTo(body, ear)
			local inner = part(model, "EarInner", Vector3.new(0.14, 1.0, 0.05), PINK,
				headCF * CFrame.new(x, 1.15, -0.03))
			weldTo(body, inner)
		end

	elseif petDef.id == "dragon" then
		for _, x in ipairs({ -0.35, 0.35 }) do      -- つの
			local horn = part(model, "Horn", Vector3.new(0.2, 0.5, 0.2), Color3.fromRGB(255, 230, 150),
				headCF * CFrame.new(x, 0.8, 0.15))
			weldTo(body, horn)
		end
		for _, x in ipairs({ -1, 1 }) do            -- つばさ（光る）
			local wing = part(model, "Wing", Vector3.new(1.4, 0.12, 1.0), Color3.fromRGB(120, 255, 200),
				originCF * CFrame.new(x * 1.2, 0.5, 0.2) * CFrame.Angles(0, 0, math.rad(x * -20)),
				Enum.Material.Neon)
			weldTo(body, wing)
		end
	end

	-- しっぽ
	local tail = part(model, "Tail", Vector3.new(0.3, 0.3, 0.7), col,
		originCF * CFrame.new(0, 0.3, 1.1) * CFrame.Angles(math.rad(-30), 0, 0))
	weldTo(body, tail)

	-- 名前タグ
	local bill = Instance.new("BillboardGui")
	bill.Size        = UDim2.new(0, 120, 0, 26)
	bill.StudsOffset = Vector3.new(0, 1.9, 0)
	bill.MaxDistance = 60
	bill.Parent      = head
	local lbl = Instance.new("TextLabel")
	lbl.Size                   = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Text                   = petDef.emoji .. " " .. petDef.name
	lbl.TextColor3             = Color3.fromRGB(255, 255, 255)
	lbl.TextStrokeTransparency = 0.4
	lbl.TextScaled             = true
	lbl.Font                   = Enum.Font.GothamBold
	lbl.Parent                 = bill

	return model, body
end

-- ============================================
-- 公開API
-- ============================================
function PetModule.despawn(player)
	local m = active[player.UserId]
	if m then m:Destroy() end
	active[player.UserId] = nil
end

function PetModule.spawn(player, petId)
	PetModule.despawn(player)

	local petDef = GameData.PetById[petId]
	if not petDef then return end

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then return end

	local offset = Constants.Pet.FOLLOW_OFFSET
	local startCF = root.CFrame * CFrame.new(offset)
	local model, body = buildPet(petDef, startCF)

	-- 追従用のアタッチメント
	local petAtt = Instance.new("Attachment")
	petAtt.Name   = "PetAttach"
	petAtt.Parent = body

	-- 古いアタッチメントが残っていれば使い回す（リスポーン時の重複防止）
	local rootAtt = root:FindFirstChild("PetFollowPoint")
	if not rootAtt then
		rootAtt = Instance.new("Attachment")
		rootAtt.Name   = "PetFollowPoint"
		rootAtt.Parent = root
	end
	rootAtt.Position = offset

	local alignPos = Instance.new("AlignPosition")
	alignPos.Attachment0    = petAtt
	alignPos.Attachment1    = rootAtt
	alignPos.Responsiveness = Constants.Pet.RESPONSIVENESS
	alignPos.MaxForce       = 20000
	alignPos.MaxVelocity    = 200       -- テレポート先にもすぐ追いつけるように
	alignPos.Parent         = body

	local alignOri = Instance.new("AlignOrientation")
	alignOri.Attachment0    = petAtt
	alignOri.Attachment1    = rootAtt
	alignOri.Responsiveness = 12
	alignOri.MaxTorque      = 20000
	alignOri.Parent         = body

	model.Parent = char

	-- 本人の画面でなめらかに動くように
	pcall(function() body:SetNetworkOwner(player) end)

	active[player.UserId] = model
end

function PetModule.cleanup(userId)
	local m = active[userId]
	if m then m:Destroy() end
	active[userId] = nil
end

return PetModule
