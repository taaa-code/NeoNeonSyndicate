-- ============================================
-- MissionProps.luau
-- 役割：ミッションの「見つけるもの・はこぶもの」を画面に出す
--
--   puppy : まいごの わんこ。みつけると うしろを ついてくる
--   donut : ドーナツの はこ。もらうと あたまの上に のせて はこぶ
--   gem   : ひかる いし。とると つぎの場所に あらわれる
--
-- 【設計】
--   ・本人の画面にだけ出す飾り。クリア判定はサーバー（MissionModule）が行うので、
--     ここを書きかえられても ⭐ は増えない。
--   ・本人にしか見えないので、同じミッションを遊ぶ友だちのものと重ならない。
--   ・すべて Anchored のブロック。外部アセットは使わない。
--   ・動かす処理は、ミッションで見た目を出しているあいだだけ走る。
-- ============================================

local MissionProps = {}

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")

local PetBuilder = require(ReplicatedStorage.Shared.PetBuilder)

local GROUND_Y     = 0.6                         -- 歩道の高さ
local PUPPY_OFFSET = CFrame.new(-2.8, -1.8, 2.8) -- 左うしろ（買ったペットは右うしろ）
local BOX_OFFSET   = CFrame.new(0, 3.4, 0)       -- あたまの上
local FOLLOW_SPEED = 10                          -- わんこが ついてくる速さ
local SNAP_DIST    = 60                          -- これより離れたら すぐそばへ呼ぶ

local PUPPY = {
	id = "dog", name = "まいごの わんこ", emoji = "🐶",
	color = Color3.fromRGB(245, 215, 160),
}

local GEM_COLORS = {
	Color3.fromRGB(255, 90, 160),
	Color3.fromRGB(80, 210, 255),
	Color3.fromRGB(130, 255, 120),
}

local current = nil   -- { kind, model, target, carrying, connection, gemIndex }

-- ============================================
-- 見た目の組み立て
-- ============================================
local function block(model, name, size, color, cf, material)
	local p = Instance.new("Part")
	p.Name       = name
	p.Size       = size
	p.Color      = color
	p.Material   = material or Enum.Material.SmoothPlastic
	p.CFrame     = cf
	p.Anchored   = true
	p.CanCollide = false
	p.CanQuery   = false
	p.CanTouch   = false
	p.CastShadow = false
	p.Parent     = model
	return p
end

local function buildDonutBox()
	local model = Instance.new("Model")
	model.Name = "MissionDonut"
	local pink = Color3.fromRGB(255, 150, 200)

	model.PrimaryPart = block(model, "Box", Vector3.new(2.4, 1, 2.4),
		Color3.fromRGB(255, 245, 250), CFrame.new())
	block(model, "Ribbon", Vector3.new(2.5, 1.05, 0.4), pink, CFrame.new())
	block(model, "Ribbon", Vector3.new(0.4, 1.05, 2.5), pink, CFrame.new())

	-- 上にのった ドーナツ（ブロック8こを わっかに ならべる）
	for i = 0, 7 do
		block(model, "Donut", Vector3.new(0.6, 0.45, 0.6),
			i % 2 == 0 and Color3.fromRGB(255, 120, 180) or Color3.fromRGB(205, 140, 80),
			CFrame.new(0, 0.75, 0) * CFrame.Angles(0, math.rad(i * 45), 0) * CFrame.new(0, 0, 0.7))
	end
	return model
end

local function buildGem(index)
	local model = Instance.new("Model")
	model.Name = "MissionGem"
	local color = GEM_COLORS[(index - 1) % #GEM_COLORS + 1]
	-- ひし形に見えるよう かたむける。回す中心（Pivot）は まっすぐのままにする
	local tilt = CFrame.Angles(math.rad(45), 0, math.rad(35))
	local gem = block(model, "Gem", Vector3.new(1.7, 1.7, 1.7), color, tilt, Enum.Material.Neon)
	gem.PivotOffset   = tilt:Inverse()
	model.PrimaryPart = gem

	local light = Instance.new("PointLight")
	light.Color      = color
	light.Range      = 14
	light.Brightness = 2
	light.Parent     = gem
	return model
end

local function buildModel(kind, gemIndex)
	if kind == "puppy" then
		local model = PetBuilder.build(PUPPY, CFrame.new())
		model.Name = "MissionPuppy"
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then d.Anchored = true end
		end
		return model
	elseif kind == "donut" then
		return buildDonutBox()
	elseif kind == "gem" then
		return buildGem(gemIndex)
	end
	return nil
end

-- ============================================
-- 毎フレームの動き
-- ============================================
local function getRoot()
	local char = Players.LocalPlayer.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function step(dt)
	local c = current
	if not c then return end
	local now = os.clock()

	if c.carrying then
		local root = getRoot()
		if not root then return end
		if c.kind == "puppy" then
			local goal = root.CFrame * PUPPY_OFFSET
			local from = c.model:GetPivot()
			if (from.Position - goal.Position).Magnitude > SNAP_DIST then
				c.model:PivotTo(goal)
			else
				c.model:PivotTo(from:Lerp(goal, 1 - math.exp(-FOLLOW_SPEED * dt)))
			end
		else
			c.model:PivotTo(root.CFrame * BOX_OFFSET)
		end
		return
	end

	-- めじるしの場所で まっている
	local base = CFrame.new(c.target.X, GROUND_Y, c.target.Z)
	if c.kind == "puppy" then
		-- ぴょんぴょん はねて「ここだよ」と教える
		local hop = math.abs(math.sin(now * 5)) * 0.8
		c.model:PivotTo(base * CFrame.new(0, 0.7 + hop, 0) * CFrame.Angles(0, now * 0.8, 0))
	else
		-- ふわふわ うきながら まわる
		local float = math.sin(now * 2) * 0.3
		c.model:PivotTo(base * CFrame.new(0, 2.4 + float, 0) * CFrame.Angles(0, now * 1.5, 0))
	end
end

-- ============================================
-- 公開API
-- ============================================
function MissionProps.clear()
	local c = current
	current = nil
	if not c then return end
	c.connection:Disconnect()
	c.model:Destroy()
end

-- kind が nil のミッション（見た目なし）では何も出さない
function MissionProps.start(kind, target)
	MissionProps.clear()
	if not kind or not target then return end

	local model = buildModel(kind, 1)
	if not model then return end

	current = {
		kind = kind, model = model, target = target,
		carrying = false, gemIndex = 1,
	}
	step(0)
	model.Parent = workspace
	current.connection = RunService.Heartbeat:Connect(step)
end

-- 目標が進んだとき（もらった・つぎの場所へ）
function MissionProps.update(target, carrying)
	local c = current
	if not c then return end
	c.carrying = carrying == true

	if c.kind == "gem" and target ~= c.target then
		-- つぎの いしは 色を かえる
		c.gemIndex += 1
		c.model:Destroy()
		c.model = buildModel("gem", c.gemIndex)
		c.target = target
		step(0)
		c.model.Parent = workspace
	else
		c.target = target
	end
end

return MissionProps
