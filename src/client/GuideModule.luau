-- ============================================
-- GuideModule.luau（クライアント）
-- 役割：めじるしまでの道を、地面の やじるしで案内する
--
-- 【ねらい】
--   空の 🎯 だけだと、建物の向こうにあるとき どこを通ればいいか分からない。
--   → 足もとから前へ流れる やじるしを出し、建物の すきまを通る道を教える。
--
-- 【設計】
--   ・本人の画面にだけ出す飾り。判定はサーバー（MissionModule）が行う。
--   ・街は「大通り」「東の路地がわ」「西の路地がわ」の3つに分かれ、
--     建物の帯（X=±37〜±83）の すきまで行き来できる。その すきまを選ぶだけの
--     軽い計算なので、毎フレームの経路探索はしない。
--   ・建物の位置（MapModule の bldgs）を変えたら GAPS も見直すこと。
-- ============================================

local GuideModule = {}

local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")

local ARROWS     = 6      -- 出す やじるしの数
local SPACING    = 4      -- やじるしの間隔（stud）
local FIRST      = 5      -- いちばん手前の やじるしまでの距離
local FLOW_SPEED = 5      -- 前へ流れる速さ
local HIDE_DIST  = 12     -- めじるしに着いたら消す
local ARROW_Y    = 0.85
local COLOR      = Color3.fromRGB(255, 220, 60)

-- 建物の すきま（Z座標）
local GAPS = {
	[-1] = { -155, -95, 20, 88, 152 },   -- 西
	[1]  = { -152, -95, 29, 88, 155 },   -- 東
}

local target = nil
local arrows = nil
local folder = nil

-- -1 = 西の路地がわ / 0 = 大通り / 1 = 東の路地がわ
local function zoneOf(x)
	if x > 60 then return 1 elseif x < -60 then return -1 end
	return 0
end

-- いま向かうべき地点（つぎの曲がり角 または めじるし）
local function nextPoint(p, t)
	local pz, tz = zoneOf(p.X), zoneOf(t.X)
	local inBand = math.abs(p.X) > 34 and math.abs(p.X) < 86

	if pz == tz then
		-- すきまの途中なら、まず建物の帯から抜ける
		if inBand and (Vector3.new(p.X - t.X, 0, p.Z - t.Z)).Magnitude > 25 then
			local edge = pz == 0 and 30 or 90
			return Vector3.new(math.sign(p.X) * edge, 0, p.Z)
		end
		return t
	end

	local side   = pz == 0 and tz or pz
	local nearX  = side * (pz == 0 and 31 or 90)
	local farX   = side * (pz == 0 and 90 or 31)

	local best, bestCost = nil, math.huge
	for _, z in ipairs(GAPS[side]) do
		-- 同じ長さなら近い すきまを選ぶ（やじるしが迷わないように）
		local cost = math.abs(p.Z - z) * 1.01 + math.abs(t.Z - z)
		if cost < bestCost then best, bestCost = z, cost end
	end

	if math.abs(p.Z - best) > 7 then
		if inBand then return Vector3.new(nearX, 0, p.Z) end
		return Vector3.new(nearX, 0, best)
	end
	return Vector3.new(farX, 0, best)
end

local function makeBar(parent)
	local bar = Instance.new("Part")
	bar.Name         = "GuideArrow"
	bar.Size         = Vector3.new(2.6, 0.15, 0.8)
	bar.Material     = Enum.Material.Neon
	bar.Color        = COLOR
	bar.Transparency = 1
	bar.Anchored     = true
	bar.CanCollide   = false
	bar.CanQuery     = false
	bar.CanTouch     = false
	bar.CastShadow   = false
	bar.Parent       = parent
	return bar
end

local function build()
	folder = Instance.new("Folder")
	folder.Name   = "GuideArrows"
	folder.Parent = workspace
	arrows = {}
	for i = 1, ARROWS do
		arrows[i] = { left = makeBar(folder), right = makeBar(folder) }
	end
end

local function setArrow(arrow, transparency)
	arrow.left.Transparency  = transparency
	arrow.right.Transparency = transparency
end

local function hideAll()
	for _, arrow in ipairs(arrows) do setArrow(arrow, 1) end
end

-- 「＾」の形になるよう、2本の棒を左右に傾ける
local LEFT_CF  = CFrame.new(-0.85, 0, 0.75) * CFrame.Angles(0, math.rad(42), 0)
local RIGHT_CF = CFrame.new(0.85, 0, 0.75) * CFrame.Angles(0, math.rad(-42), 0)

local function step()
	local char = Players.LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	-- 建物の中（上空の部屋）にいるあいだは出さない
	if not target or not root or root.Position.Y > 100 then
		hideAll()
		return
	end

	local p = root.Position
	if Vector3.new(p.X - target.X, 0, p.Z - target.Z).Magnitude <= HIDE_DIST then
		hideAll()
		return
	end

	local goal  = nextPoint(p, target)
	local delta = Vector3.new(goal.X - p.X, 0, goal.Z - p.Z)
	local dist  = delta.Magnitude
	if dist < 0.5 then
		hideAll()
		return
	end

	local dir  = delta.Unit
	local flow = (os.clock() * FLOW_SPEED) % SPACING
	local span = ARROWS * SPACING

	for i, arrow in ipairs(arrows) do
		local along = (i - 1) * SPACING + flow
		local d = FIRST + along
		if d > dist + 2 then
			setArrow(arrow, 1)
		else
			local pos = Vector3.new(p.X + dir.X * d, ARROW_Y, p.Z + dir.Z * d)
			local cf  = CFrame.lookAt(pos, pos + dir)
			arrow.left.CFrame  = cf * LEFT_CF
			arrow.right.CFrame = cf * RIGHT_CF
			setArrow(arrow, 0.6 * (along / span))   -- 先へいくほど うすく
		end
	end
end

-- ============================================
-- 公開API：pos = nil で案内をやめる
-- ============================================
function GuideModule.setTarget(pos)
	target = pos
	if pos and not arrows then
		build()
		RunService.RenderStepped:Connect(step)
	end
end

return GuideModule
