-- ============================================
-- MapModule.luau
-- 役割：歌舞伎町風マップ生成（リアル建物・内部構造）
-- ============================================

local MapModule = {}
local Lighting  = game:GetService("Lighting")

-- ============================================
-- ヘルパー関数
-- ============================================
local function part(parent, size, pos, color, mat, transparency)
	local p = Instance.new("Part")
	p.Size         = size
	p.CFrame       = CFrame.new(pos)
	p.Anchored     = true
	p.BrickColor   = BrickColor.new(color)
	p.Material     = mat or Enum.Material.SmoothPlastic
	p.Transparency = transparency or 0
	p.Parent       = parent
	return p
end

local function colorPart(parent, size, pos, color3, mat, transparency)
	local p = Instance.new("Part")
	p.Size         = size
	p.CFrame       = CFrame.new(pos)
	p.Anchored     = true
	p.Color        = color3
	p.Material     = mat or Enum.Material.SmoothPlastic
	p.Transparency = transparency or 0
	p.Parent       = parent
	return p
end

local function neon(parent, size, pos, color3, transparency)
	local p = Instance.new("Part")
	p.Size         = size
	p.CFrame       = CFrame.new(pos)
	p.Anchored     = true
	p.Color        = color3
	p.Material     = Enum.Material.Neon
	p.Transparency = transparency or 0
	p.CanCollide   = false
	p.Parent       = parent
	return p
end

-- ネオン看板
local function neonSign(parent, pos, text, color3, size)
	local board = neon(parent, size or Vector3.new(14, 4, 0.5), pos, color3, 0.1)
	local bill = Instance.new("BillboardGui")
	bill.Size        = UDim2.new(0, 280, 0, 80)
	bill.StudsOffset = Vector3.new(0, 0, 0.4)
	bill.Parent      = board
	local label = Instance.new("TextLabel")
	label.Size                   = UDim2.new(1,0,1,0)
	label.BackgroundTransparency = 1
	label.Text                   = text
	label.TextColor3             = color3
	label.TextScaled             = true
	label.Font                   = Enum.Font.GothamBold
	label.Parent                 = bill
	local light = Instance.new("PointLight")
	light.Brightness = 3; light.Range = 20; light.Color = color3
	light.Parent     = board
	return board
end

-- ウィンドウグリッド生成
local function addWindows(parent, bldgSize, bldgPos, facing)
	-- facing: -1 = 正面がZ-側, 1 = Z+側
	local faceZ = facing or -1
	local winColor = Color3.fromRGB(255, 240, 180)
	local darkWin  = Color3.fromRGB(30, 40, 80)
	local cols  = math.floor(bldgSize.X / 6)
	local floors = math.floor(bldgSize.Y / 5)
	for row = 1, floors do
		for col = 1, cols do
			if math.random() > 0.25 then
				local wx = bldgPos.X - bldgSize.X/2 + col * 6 - 2
				local wy = bldgPos.Y - bldgSize.Y/2 + row * 5 - 1
				local wz = bldgPos.Z + faceZ * (bldgSize.Z/2 + 0.15)
				local isLit = math.random() > 0.35
				neon(parent, Vector3.new(2.5, 2.0, 0.25), Vector3.new(wx, wy, wz),
					isLit and winColor or darkWin, isLit and 0.15 or 0.6)
				-- 窓枠（金属）
				colorPart(parent, Vector3.new(2.8, 0.2, 0.3), Vector3.new(wx, wy+1.1, wz),
					Color3.fromRGB(60,60,60), Enum.Material.Metal)
				colorPart(parent, Vector3.new(2.8, 0.2, 0.3), Vector3.new(wx, wy-1.1, wz),
					Color3.fromRGB(60,60,60), Enum.Material.Metal)
			end
		end
	end
end

-- リアル建物（詳細ファサード・庇・屋上構造物付き）
local function building(parent, size, pos, wallCol, accentCol)
	accentCol = accentCol or "Dark stone grey"

	-- メイン本体
	local b = part(parent, size, pos, wallCol, Enum.Material.SmoothPlastic)

	-- 1階ファサード（やや濃い色）
	part(parent, Vector3.new(size.X, 4, size.Z + 0.4),
		Vector3.new(pos.X, pos.Y - size.Y/2 + 2, pos.Z),
		accentCol, Enum.Material.SmoothPlastic)

	-- フロア区切りの水平ライン（各5スタッドごと）
	for floor = 1, math.floor(size.Y / 5) do
		local ly = pos.Y - size.Y/2 + floor * 5
		colorPart(parent, Vector3.new(size.X + 0.8, 0.5, size.Z + 0.8),
			Vector3.new(pos.X, ly, pos.Z),
			Color3.fromRGB(50,50,50), Enum.Material.Metal)
	end

	-- 屋上のパラペット（縁壁）
	local roofY = pos.Y + size.Y/2
	for _, d in ipairs({
		{Vector3.new(size.X + 1, 2, 1), Vector3.new(pos.X, roofY+1, pos.Z - size.Z/2 - 0.5)},
		{Vector3.new(size.X + 1, 2, 1), Vector3.new(pos.X, roofY+1, pos.Z + size.Z/2 + 0.5)},
		{Vector3.new(1, 2, size.Z - 1), Vector3.new(pos.X - size.X/2 - 0.5, roofY+1, pos.Z)},
		{Vector3.new(1, 2, size.Z - 1), Vector3.new(pos.X + size.X/2 + 0.5, roofY+1, pos.Z)},
	}) do
		colorPart(parent, d[1], d[2], Color3.fromRGB(45,45,45), Enum.Material.SmoothPlastic)
	end

	-- 屋上の冷却塔（水塔）
	if size.Y > 35 and math.random() > 0.4 then
		local tx = pos.X + math.random(-4, 4)
		local tz = pos.Z + math.random(-3, 3)
		colorPart(parent, Vector3.new(4, 6, 4), Vector3.new(tx, roofY+3, tz),
			Color3.fromRGB(120,120,120), Enum.Material.Metal)
		colorPart(parent, Vector3.new(4.5, 0.8, 4.5), Vector3.new(tx, roofY+6.4, tz),
			Color3.fromRGB(80,80,80), Enum.Material.Metal)
	end

	-- 正面の日除け庇（1階）
	colorPart(parent, Vector3.new(size.X + 1, 0.5, 3),
		Vector3.new(pos.X, pos.Y - size.Y/2 + 4.5, pos.Z - size.Z/2 - 1.5),
		Color3.fromRGB(30,30,30), Enum.Material.Metal)

	-- 正面の窓
	addWindows(parent, size, pos, -1)
	-- 側面の窓（ランダムに）
	if math.random() > 0.5 then
		addWindows(parent, Vector3.new(size.Z, size.Y, size.X),
			Vector3.new(pos.Z, pos.Y, pos.X), -1)
	end

	return b
end

-- ============================================
-- 建物内部（空中に浮かせた部屋）
-- ============================================
local interiorY = 400  -- 地上の建物と干渉しない高さ

local function makeInterior(parent, name, centerX, centerZ, width, depth, ceilingH, wallCol, floorCol)
	local folder = Instance.new("Folder")
	folder.Name  = name .. "_Interior"
	folder.Parent = parent

	local bx, by, bz = centerX, interiorY + ceilingH/2, centerZ
	-- 床
	colorPart(folder, Vector3.new(width, 0.5, depth), Vector3.new(bx, interiorY + 0.25, bz),
		floorCol, Enum.Material.WoodPlanks)
	-- 天井
	colorPart(folder, Vector3.new(width, 0.5, depth), Vector3.new(bx, interiorY + ceilingH + 0.25, bz),
		wallCol, Enum.Material.SmoothPlastic)
	-- 壁（4面）
	colorPart(folder, Vector3.new(width, ceilingH, 0.5), Vector3.new(bx, by, bz - depth/2),
		wallCol, Enum.Material.SmoothPlastic)
	colorPart(folder, Vector3.new(width, ceilingH, 0.5), Vector3.new(bx, by, bz + depth/2),
		wallCol, Enum.Material.SmoothPlastic)
	colorPart(folder, Vector3.new(0.5, ceilingH, depth), Vector3.new(bx - width/2, by, bz),
		wallCol, Enum.Material.SmoothPlastic)
	colorPart(folder, Vector3.new(0.5, ceilingH, depth), Vector3.new(bx + width/2, by, bz),
		wallCol, Enum.Material.SmoothPlastic)
	-- 照明
	local lamp = neon(folder, Vector3.new(width - 4, 0.5, 2), Vector3.new(bx, interiorY + ceilingH - 0.5, bz),
		Color3.fromRGB(255, 240, 200), 0.1)
	local pl = Instance.new("PointLight")
	pl.Range = width + depth; pl.Brightness = 2
	pl.Color = Color3.fromRGB(255, 220, 150)
	pl.Parent = lamp

	return folder, Vector3.new(bx, interiorY + 2, bz)  -- 返値: フォルダ, 内部スポーン位置
end

-- 入口テレポートトリガー
local function makeDoor(parent, groundPos, interiorSpawnPos, exitGroundPos, interiorFolder)
	-- 地上の入口（触れると室内へ）
	local doorTrigger = Instance.new("Part")
	doorTrigger.Name           = "DoorTrigger"
	doorTrigger.Size           = Vector3.new(4, 5, 1)
	doorTrigger.CFrame         = CFrame.new(groundPos)
	doorTrigger.Anchored       = true
	doorTrigger.CanCollide     = false
	doorTrigger.Transparency   = 0.7
	doorTrigger.Color          = Color3.fromRGB(0, 200, 255)
	doorTrigger.Material       = Enum.Material.Neon
	doorTrigger.Parent         = parent

	-- ドア枠（装飾）
	colorPart(parent, Vector3.new(4.5, 0.4, 1.2), Vector3.new(groundPos.X, groundPos.Y + 2.7, groundPos.Z),
		Color3.fromRGB(50,50,50), Enum.Material.Metal)
	colorPart(parent, Vector3.new(0.4, 5, 1.2), Vector3.new(groundPos.X - 2.1, groundPos.Y, groundPos.Z),
		Color3.fromRGB(50,50,50), Enum.Material.Metal)
	colorPart(parent, Vector3.new(0.4, 5, 1.2), Vector3.new(groundPos.X + 2.1, groundPos.Y, groundPos.Z),
		Color3.fromRGB(50,50,50), Enum.Material.Metal)

	-- [入る] 看板
	local bill = Instance.new("BillboardGui")
	bill.Size        = UDim2.new(0, 120, 0, 30)
	bill.StudsOffset = Vector3.new(0, 3.5, 0)
	bill.Parent      = doorTrigger
	local label = Instance.new("TextLabel")
	label.Size                   = UDim2.new(1,0,1,0)
	label.BackgroundTransparency = 1
	label.Text                   = "🚪 入る"
	label.TextColor3             = Color3.fromRGB(0, 255, 200)
	label.TextScaled             = true
	label.Font                   = Enum.Font.GothamBold
	label.Parent                 = bill

	-- 室内の出口トリガー
	local exitTrigger = Instance.new("Part")
	exitTrigger.Name         = "ExitTrigger"
	exitTrigger.Size         = Vector3.new(4, 5, 1)
	exitTrigger.CFrame       = CFrame.new(interiorSpawnPos + Vector3.new(0, 0, -4))
	exitTrigger.Anchored     = true
	exitTrigger.CanCollide   = false
	exitTrigger.Transparency = 0.8
	exitTrigger.Color        = Color3.fromRGB(255, 100, 0)
	exitTrigger.Material     = Enum.Material.Neon
	exitTrigger.Parent       = interiorFolder

	local exitBill = Instance.new("BillboardGui")
	exitBill.Size        = UDim2.new(0, 120, 0, 30)
	exitBill.StudsOffset = Vector3.new(0, 3.5, 0)
	exitBill.Parent      = exitTrigger
	local exitLabel = Instance.new("TextLabel")
	exitLabel.Size                   = UDim2.new(1,0,1,0)
	exitLabel.BackgroundTransparency = 1
	exitLabel.Text                   = "🚪 出る"
	exitLabel.TextColor3             = Color3.fromRGB(255, 150, 0)
	exitLabel.TextScaled             = true
	exitLabel.Font                   = Enum.Font.GothamBold
	exitLabel.Parent                 = exitBill

	-- テレポート処理（サーバー側）
	local cooldowns = {}
	doorTrigger.Touched:Connect(function(hit)
		local char = hit.Parent
		local hum  = char and char:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then return end
		local root = char:FindFirstChild("HumanoidRootPart")
		if not root then return end
		if cooldowns[char] then return end
		cooldowns[char] = true
		root.CFrame = CFrame.new(interiorSpawnPos)
		task.wait(2)
		cooldowns[char] = nil
	end)

	exitTrigger.Touched:Connect(function(hit)
		local char = hit.Parent
		local hum  = char and char:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then return end
		local root = char:FindFirstChild("HumanoidRootPart")
		if not root then return end
		if cooldowns[char] then return end
		cooldowns[char] = true
		root.CFrame = CFrame.new(exitGroundPos + Vector3.new(0, 3, 6))
		task.wait(2)
		cooldowns[char] = nil
	end)
end

-- ============================================
-- マップ生成メイン
-- ============================================
function MapModule.buildMap(mapParent)
	local mapFolder = Instance.new("Folder")
	mapFolder.Name  = "NeoNeonMap"
	mapFolder.Parent = mapParent

	-- ============================================
	-- ライティング設定（深夜・ネオン街）
	-- ============================================
	Lighting.Ambient        = Color3.fromRGB(50, 30, 70)
	Lighting.Brightness     = 0.4
	Lighting.FogColor       = Color3.fromRGB(30, 10, 50)
	Lighting.FogEnd         = 250
	Lighting.FogStart       = 80
	Lighting.GlobalShadows  = true
	Lighting.OutdoorAmbient = Color3.fromRGB(20, 10, 40)
	Lighting.TimeOfDay      = "23:00:00"

	-- ============================================
	-- SpawnLocation
	-- ============================================
	local spawn = Instance.new("SpawnLocation")
	spawn.Size                  = Vector3.new(6, 1, 6)
	spawn.CFrame                = CFrame.new(0, 1, 0)
	spawn.Anchored              = true
	spawn.BrickColor            = BrickColor.new("Bright blue")
	spawn.Material              = Enum.Material.Neon
	spawn.Transparency          = 0.5
	spawn.TeamColor             = BrickColor.new("White")
	spawn.Neutral               = true
	spawn.AllowTeamChangeOnTouch = false
	spawn.Duration              = 0
	spawn.Parent                = mapParent  -- Workspace直下

	-- ============================================
	-- 地面（濡れたアスファルト）
	-- ============================================
	local ground = part(mapFolder, Vector3.new(500, 2, 500),
		Vector3.new(0, -1, 0), "Dark stone grey", Enum.Material.SmoothPlastic)
	ground.Name = "Ground"
	neon(mapFolder, Vector3.new(500, 0.1, 500), Vector3.new(0, 0.05, 0),
		Color3.fromRGB(30, 30, 80), 0.92)

	-- ============================================
	-- 境界壁
	-- ============================================
	for _, d in ipairs({
		{Vector3.new(500,40,4), Vector3.new(0,20,250)},
		{Vector3.new(500,40,4), Vector3.new(0,20,-250)},
		{Vector3.new(4,40,500), Vector3.new(250,20,0)},
		{Vector3.new(4,40,500), Vector3.new(-250,20,0)},
	}) do
		part(mapFolder, d[1], d[2], "Really black", Enum.Material.SmoothPlastic)
	end

	-- ============================================
	-- 中央大通り
	-- ============================================
	part(mapFolder, Vector3.new(30, 0.5, 400), Vector3.new(0, 0.25, 0),
		"Sand yellow", Enum.Material.Concrete)
	-- 中央分離帯の植込み
	for z = -180, 180, 40 do
		part(mapFolder, Vector3.new(4, 1.5, 8), Vector3.new(0, 0.75, z),
			"Forest green", Enum.Material.Grass)
	end
	-- 街灯
	for z = -200, 200, 40 do
		for _, x in ipairs({18, -18}) do
			local pole = part(mapFolder, Vector3.new(0.5, 10, 0.5),
				Vector3.new(x, 5, z), "Mid gray", Enum.Material.Metal)
			local lamp = neon(mapFolder, Vector3.new(2, 0.8, 2),
				Vector3.new(x, 10.5, z), Color3.fromRGB(255, 220, 150))
			local pl = Instance.new("PointLight")
			pl.Range = 25; pl.Brightness = 2; pl.Color = Color3.fromRGB(255,200,100)
			pl.Parent = lamp
			-- 街灯アーム
			colorPart(mapFolder, Vector3.new(0.3, 0.3, 3), Vector3.new(x + (x > 0 and -1.5 or 1.5), 10.2, z),
				Color3.fromRGB(80,80,80), Enum.Material.Metal)
		end
	end

	-- 横断歩道
	for z = -160, 160, 80 do
		for stripe = -2, 2 do
			colorPart(mapFolder, Vector3.new(2, 0.3, 14), Vector3.new(stripe * 5, 0.15, z),
				Color3.fromRGB(230,230,230), Enum.Material.SmoothPlastic)
		end
	end

	-- ============================================
	-- 建物群（詳細ファサード付き）
	-- ============================================
	local buildingConfigs = {
		-- 左側ブロック
		{Vector3.new(40, 50, 30), Vector3.new(-60, 25, -80),  "Dark stone grey", "Really black"},
		{Vector3.new(35, 35, 30), Vector3.new(-65, 17, -30),  "Reddish brown",   "Dark stone grey"},
		{Vector3.new(45, 60, 35), Vector3.new(-55, 30, 40),   "Dark stone grey", "Mid gray"},
		{Vector3.new(30, 40, 25), Vector3.new(-70, 20, 100),  "Really black",    "Dark stone grey"},
		{Vector3.new(50, 70, 40), Vector3.new(-55, 35, 170),  "Dark stone grey", "Reddish brown"},
		-- 右側ブロック
		{Vector3.new(40, 45, 30), Vector3.new(60, 22, -80),   "Dark stone grey", "Mid gray"},
		{Vector3.new(35, 55, 35), Vector3.new(65, 27, -20),   "Reddish brown",   "Dark stone grey"},
		{Vector3.new(45, 35, 25), Vector3.new(55, 17, 50),    "Really black",    "Mid gray"},
		{Vector3.new(30, 50, 30), Vector3.new(70, 25, 120),   "Dark stone grey", "Reddish brown"},
		{Vector3.new(50, 65, 40), Vector3.new(60, 32, 190),   "Dark stone grey", "Mid gray"},
	}

	for _, bc in ipairs(buildingConfigs) do
		building(mapFolder, bc[1], bc[2], bc[3], bc[4])
	end

	-- ============================================
	-- ネオンサイン群
	-- ============================================
	local signs = {
		{Vector3.new(-35, 12, -90), "🍺 BAR NEON",            Color3.fromRGB(0, 200, 255)},
		{Vector3.new(-35, 18, -40), "💃 CLUB 極",             Color3.fromRGB(255, 0, 150)},
		{Vector3.new(-35, 10, 30),  "🎰 PACHINKO 夢王",       Color3.fromRGB(255, 220, 0)},
		{Vector3.new(-35, 15, 90),  "🍜 ラーメン 深夜営業",   Color3.fromRGB(255, 100, 0)},
		{Vector3.new(35, 12, -80),  "💹 両替 EXCHANGE",       Color3.fromRGB(0, 255, 100)},
		{Vector3.new(35, 20, -20),  "🕹️ ARCADE UNDERGROUND",  Color3.fromRGB(150, 0, 255)},
		{Vector3.new(35, 14, 60),   "💊 PHARMACY 24H",        Color3.fromRGB(100, 255, 255)},
		{Vector3.new(35, 16, 130),  "🔪 質屋 PAWN",           Color3.fromRGB(255, 50, 50)},
	}
	for _, s in ipairs(signs) do
		neonSign(mapFolder, s[1], s[2], s[3])
	end

	-- ============================================
	-- 路地裏
	-- ============================================
	for _, cfg in ipairs({
		{Vector3.new(12, 0.5, 200), Vector3.new(-95, 0.25, 10)},
		{Vector3.new(12, 0.5, 200), Vector3.new(95, 0.25, 10)},
	}) do
		part(mapFolder, cfg[1], cfg[2], "Really black", Enum.Material.SmoothPlastic)
	end
	-- ゴミ箱・バリケード
	for z = -80, 160, 30 do
		for _, x in ipairs({-90, 90}) do
			part(mapFolder, Vector3.new(2,3,2), Vector3.new(x,1.5,z),
				"Dark stone grey", Enum.Material.Metal)
		end
	end
	-- 路地裏の電線
	for z = -80, 140, 40 do
		colorPart(mapFolder, Vector3.new(0.15, 0.15, 12), Vector3.new(-95, 12, z),
			Color3.fromRGB(20,20,20), Enum.Material.Metal)
		colorPart(mapFolder, Vector3.new(0.15, 0.15, 12), Vector3.new(95, 12, z),
			Color3.fromRGB(20,20,20), Enum.Material.Metal)
	end

	-- ============================================
	-- 警察本部（北側）
	-- ============================================
	local policeHQ = Instance.new("Folder")
	policeHQ.Name  = "PoliceHQ"
	policeHQ.Parent = mapFolder

	-- メイン建物
	colorPart(policeHQ, Vector3.new(60, 30, 40), Vector3.new(0, 15, -170),
		Color3.fromRGB(80, 90, 100), Enum.Material.SmoothPlastic)
	-- 柱（玄関前）
	for _, cx in ipairs({-22, -11, 0, 11, 22}) do
		colorPart(policeHQ, Vector3.new(2, 14, 2), Vector3.new(cx, 7, -151),
			Color3.fromRGB(200, 200, 210), Enum.Material.SmoothPlastic)
	end
	-- 階段
	for step = 1, 4 do
		colorPart(policeHQ, Vector3.new(50, 0.5, 2), Vector3.new(0, step * 0.5, -150 + step * 1.5),
			Color3.fromRGB(180,180,190), Enum.Material.SmoothPlastic)
	end
	-- 入口の青いライン
	neon(policeHQ, Vector3.new(60, 0.5, 40.5), Vector3.new(0, 0.5, -150),
		Color3.fromRGB(30, 100, 255), 0.3)
	neonSign(policeHQ, Vector3.new(0, 32, -170), "🚔 POLICE STATION",
		Color3.fromRGB(50, 130, 255))
	-- 国旗ポール
	colorPart(policeHQ, Vector3.new(0.5, 15, 0.5), Vector3.new(-25, 7.5, -151),
		Color3.fromRGB(100,100,100), Enum.Material.Metal)
	neon(policeHQ, Vector3.new(5, 3, 0.2), Vector3.new(-22.5, 14, -151),
		Color3.fromRGB(255,50,50), 0.2)

	-- 警察署内部
	local policeInt, policeSpawn = makeInterior(mapFolder, "PoliceHQ",
		0, -170, 50, 35, 12, Color3.fromRGB(80,90,100), Color3.fromRGB(160,160,170))
	-- 取調室の机・椅子
	colorPart(policeInt, Vector3.new(6, 1, 3), Vector3.new(10, interiorY + 1.5, -170),
		Color3.fromRGB(100,70,40), Enum.Material.WoodPlanks)
	colorPart(policeInt, Vector3.new(6, 1, 3), Vector3.new(-10, interiorY + 1.5, -170),
		Color3.fromRGB(100,70,40), Enum.Material.WoodPlanks)
	-- セル（牢屋）格子
	for i = 0, 4 do
		colorPart(policeInt, Vector3.new(0.2, 10, 0.2), Vector3.new(-20, interiorY + 5, -160 + i * 3),
			Color3.fromRGB(80,80,80), Enum.Material.Metal)
	end
	neonSign(policeInt, Vector3.new(0, interiorY + 10, -185), "🚔 POLICE HQ INTERIOR",
		Color3.fromRGB(50,130,255), Vector3.new(16,3,0.5))
	makeDoor(policeHQ, Vector3.new(0, 2.5, -150), policeSpawn, Vector3.new(0, 0, -150), policeInt)

	-- ============================================
	-- マフィアアジト（南東）
	-- ============================================
	local mafia = Instance.new("Folder")
	mafia.Name   = "MafiaBase"
	mafia.Parent = mapFolder

	colorPart(mafia, Vector3.new(40, 25, 40), Vector3.new(130, 12, 130),
		Color3.fromRGB(25,25,25), Enum.Material.SmoothPlastic)
	-- 窓（暗い）
	for row = 1, 4 do
		for col = 1, 5 do
			local wlit = math.random() > 0.6
			neon(mafia, Vector3.new(3, 2, 0.3),
				Vector3.new(110 + col * 6, 5 + row * 5, 111),
				wlit and Color3.fromRGB(255,180,80) or Color3.fromRGB(30,30,30),
				wlit and 0.2 or 0.7)
		end
	end
	-- 入口の赤いライン
	neon(mafia, Vector3.new(40, 0.5, 40.5), Vector3.new(130, 0.5, 110),
		Color3.fromRGB(200, 20, 20), 0.3)
	neonSign(mafia, Vector3.new(130, 27, 130), "🔪 SYNDICATE HQ",
		Color3.fromRGB(255, 30, 30))
	-- フェンス
	for i = 0, 8 do
		colorPart(mafia, Vector3.new(0.3, 5, 0.3), Vector3.new(110 + i * 5, 2.5, 109),
			Color3.fromRGB(50,50,50), Enum.Material.Metal)
	end

	-- マフィアアジト内部
	local mafiaInt, mafiaSpawn = makeInterior(mapFolder, "MafiaBase",
		130, 130, 35, 30, 10, Color3.fromRGB(20,15,15), Color3.fromRGB(60,40,20))
	colorPart(mafiaInt, Vector3.new(8, 1, 5), Vector3.new(130, interiorY + 1.5, 130),
		Color3.fromRGB(60,40,20), Enum.Material.WoodPlanks)
	colorPart(mafiaInt, Vector3.new(10, 8, 0.5), Vector3.new(130, interiorY + 5, 143),
		Color3.fromRGB(20,20,20), Enum.Material.SmoothPlastic)  -- 壁金庫
	neon(mafiaInt, Vector3.new(6, 4, 0.3), Vector3.new(130, interiorY + 5, 143.3),
		Color3.fromRGB(200,10,10), 0.3)
	neonSign(mafiaInt, Vector3.new(130, interiorY + 8, 116), "🔪 SYNDICATE OFFICE",
		Color3.fromRGB(255,30,30), Vector3.new(16,3,0.5))
	makeDoor(mafia, Vector3.new(130, 2.5, 110), mafiaSpawn, Vector3.new(130, 0, 110), mafiaInt)

	-- ============================================
	-- ナイトクラブ街（南西）
	-- ============================================
	local club = Instance.new("Folder")
	club.Name   = "NightclubDistrict"
	club.Parent = mapFolder

	colorPart(club, Vector3.new(50, 20, 50), Vector3.new(-130, 10, -130),
		Color3.fromRGB(20,15,30), Enum.Material.SmoothPlastic)
	-- クラブ外壁装飾ライン
	for i = 1, 4 do
		local clr = ({Color3.fromRGB(255,0,150), Color3.fromRGB(0,200,255),
			Color3.fromRGB(150,0,255), Color3.fromRGB(255,150,0)})[i]
		neon(club, Vector3.new(50, 0.5, 51), Vector3.new(-130, i*4, -130), clr, 0.1)
	end
	neonSign(club, Vector3.new(-130, 23, -130), "💃 NIGHTCLUB DISTRICT",
		Color3.fromRGB(255, 0, 200))
	local clubColors = {
		Color3.fromRGB(255,0,150), Color3.fromRGB(0,200,255),
		Color3.fromRGB(150,0,255), Color3.fromRGB(255,150,0),
	}
	for i, c in ipairs(clubColors) do
		local a = math.rad((i-1) * 90)
		local lp = neon(club, Vector3.new(1,1,1),
			Vector3.new(-130 + math.cos(a)*20, 2, -130 + math.sin(a)*20), c)
		local pl = Instance.new("PointLight")
		pl.Range = 30; pl.Brightness = 4; pl.Color = c
		pl.Parent = lp
	end
	-- 入口アーチ
	colorPart(club, Vector3.new(10, 0.5, 1), Vector3.new(-130, 9, -106),
		Color3.fromRGB(40,20,40), Enum.Material.SmoothPlastic)
	for _, x in ipairs({-135, -125}) do
		colorPart(club, Vector3.new(1, 9, 1), Vector3.new(x, 4.5, -106),
			Color3.fromRGB(40,20,40), Enum.Material.SmoothPlastic)
	end

	-- ナイトクラブ内部
	local clubInt, clubSpawn = makeInterior(mapFolder, "Nightclub",
		-130, -130, 45, 40, 10, Color3.fromRGB(20,10,30), Color3.fromRGB(30,20,40))
	-- ダンスフロア（光るタイル）
	for row = -2, 2 do
		for col = -2, 2 do
			local tileClr = ({Color3.fromRGB(255,0,150), Color3.fromRGB(0,200,255),
				Color3.fromRGB(150,0,255), Color3.fromRGB(255,100,0), Color3.fromRGB(0,255,100)})[math.random(1,5)]
			neon(clubInt, Vector3.new(4,0.3,4), Vector3.new(-130+col*5, interiorY+0.65, -130+row*5),
				tileClr, 0.2)
		end
	end
	-- バーカウンター
	colorPart(clubInt, Vector3.new(20, 1, 3), Vector3.new(-130, interiorY + 1.5, -148),
		Color3.fromRGB(80,50,20), Enum.Material.WoodPlanks)
	colorPart(clubInt, Vector3.new(20, 5, 2), Vector3.new(-130, interiorY + 4, -149),
		Color3.fromRGB(20,10,30), Enum.Material.SmoothPlastic)
	-- クラブライト
	for i, c in ipairs(clubColors) do
		local lp = neon(clubInt, Vector3.new(1,1,1),
			Vector3.new(-130 + (i-2.5)*10, interiorY + 9, -130), c)
		local pl = Instance.new("PointLight")
		pl.Range = 20; pl.Brightness = 3; pl.Color = c
		pl.Parent = lp
	end
	neonSign(clubInt, Vector3.new(-130, interiorY + 8, -112), "💃 CLUB FLOOR",
		Color3.fromRGB(255,0,200), Vector3.new(14,3,0.5))
	makeDoor(club, Vector3.new(-130, 2.5, -106), clubSpawn, Vector3.new(-130, 0, -106), clubInt)

	-- ============================================
	-- ATM（強盗ターゲット）
	-- ============================================
	local atm = colorPart(mapFolder, Vector3.new(2, 4, 1.5),
		Vector3.new(40, 2, 0), Color3.fromRGB(60,60,60), Enum.Material.Metal)
	atm.Name = "ATM_Target"
	atm:SetAttribute("type", "heist_atm")
	colorPart(mapFolder, Vector3.new(1.8, 2, 0.2), Vector3.new(40, 2.5, -0.65),
		Color3.fromRGB(0,150,80), Enum.Material.Neon)
	local atmSign = Instance.new("BillboardGui")
	atmSign.Size = UDim2.new(0, 100, 0, 30)
	atmSign.StudsOffset = Vector3.new(0, 3, 0)
	atmSign.Parent = atm
	local atmLabel = Instance.new("TextLabel")
	atmLabel.Size                   = UDim2.new(1,0,1,0)
	atmLabel.BackgroundTransparency = 1
	atmLabel.Text                   = "🏧 ATM"
	atmLabel.TextColor3             = Color3.fromRGB(0,255,100)
	atmLabel.TextScaled             = true
	atmLabel.Font                   = Enum.Font.GothamBold
	atmLabel.Parent                 = atmSign

	print("🗺️ 歌舞伎町マップ生成完了（内部構造・詳細建物付き）！")
end

return MapModule
