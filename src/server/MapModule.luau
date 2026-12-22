-- ============================================
-- MapModule.luau  —  GTA スタイル歌舞伎町
-- ============================================

local MapModule = {}
local Lighting  = game:GetService("Lighting")
local Players   = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local Constants = require(game:GetService("ReplicatedStorage").Shared.Constants)
local GameData  = require(game:GetService("ReplicatedStorage").Shared.GameData)

-- ============================================
-- 生成スロットリング
--
-- 【修正】旧実装は数千パーツを一度に同期生成しており、
--   Studio が15〜60秒フリーズしていた（実測）。
--   一定数ごとに1フレーム譲ることで、フリーズせず段階的に街が現れる。
-- ============================================
local partsSinceYield = 0
local YIELD_EVERY     = 250

local function throttle()
	partsSinceYield += 1
	if partsSinceYield >= YIELD_EVERY then
		partsSinceYield = 0
		task.wait()
	end
end

-- ============================================
-- ヘルパー
-- ============================================
local function p(parent, size, pos, color3, mat, trans)
	local pt = Instance.new("Part")
	pt.Size = size; pt.CFrame = CFrame.new(pos)
	pt.Anchored = true; pt.Color = color3
	pt.Material = mat or Enum.Material.SmoothPlastic
	pt.Transparency = trans or 0
	pt.Parent = parent
	throttle()
	return pt
end

-- 装飾用ネオン。当たり判定・Raycast・影を全て切って描画負荷を下げる
local function neon(parent, size, pos, color3, trans)
	local pt = Instance.new("Part")
	pt.Size = size; pt.CFrame = CFrame.new(pos)
	pt.Anchored = true; pt.Color = color3
	pt.Material = Enum.Material.Neon
	pt.Transparency = trans or 0
	pt.CanCollide = false
	pt.CanQuery   = false   -- Raycast 対象から除外
	pt.CanTouch   = false   -- Touched を発火させない
	pt.CastShadow = false   -- Neon は発光体なので影は不要
	pt.Parent = parent
	throttle()
	return pt
end

-- PointLight は Shadows=true だと1個ごとに影マップを焼くため非常に重い。
-- 街灯・看板は雰囲気づくりが目的で影は要らないので明示的に切る。
local function light(part, range, brightness, col)
	local pl = Instance.new("PointLight")
	pl.Range = range; pl.Brightness = brightness; pl.Color = col
	pl.Shadows = false
	pl.Parent = part
end

-- 【実機検証で発見】文字の大きさをピクセルで固定していたため、遠くの店の名前も
--   近くと同じ大きさで重なり、画面がうるさかった。
--   → 大きさを stud 単位（Scale）にして遠いほど小さくし、maxDist より遠ければ消す。
-- textOffset を渡すと、文字を板の前ではなく、そのぶんずらした場所に出す（壁に埋もれるのを防ぐ）
local function neonSign(parent, pos, text, col, sz, maxDist, textOffset)
	sz = sz or Vector3.new(16,4,0.4)
	local board = neon(parent, sz, pos, col, 0.1)
	local bill = Instance.new("BillboardGui")
	bill.Size = UDim2.new(sz.X,0,sz.Y,0)
	if textOffset then
		bill.StudsOffsetWorldSpace = textOffset
	else
		bill.StudsOffset = Vector3.new(0,0,0.3)
	end
	bill.MaxDistance = maxDist or Constants.Label.SHOP_DIST
	bill.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1,0,1,0); label.BackgroundTransparency = 1
	label.Text = text
	-- 板と同じ色だと重なったときに読めないので、白い文字に暗いふちを付ける
	label.TextColor3 = Color3.new(1,1,1)
	label.TextStrokeColor3 = Color3.fromRGB(15,10,30); label.TextStrokeTransparency = 0.2
	label.TextScaled = true; label.Font = Enum.Font.GothamBold
	label.Parent = bill
	light(board, 22, 3, col)
	return board
end

-- 窓列（正面のみ）
local function windows(parent, size, pos)
	local cols   = math.floor(size.X / 6)
	local floors = math.floor(size.Y / 5)
	local litCol = Color3.fromRGB(255, 240, 180)
	local darkC  = Color3.fromRGB(20, 30, 60)
	for row = 1, floors do
		for col = 1, cols do
			if math.random() > 0.2 then
				local wx = pos.X - size.X/2 + col*6 - 2
				local wy = pos.Y - size.Y/2 + row*5 - 1
				local wz = pos.Z - size.Z/2 - 0.2
				local lit = math.random() > 0.4
				neon(parent, Vector3.new(2.5, 2.0, 0.25), Vector3.new(wx, wy, wz),
					lit and litCol or darkC, lit and 0.1 or 0.6)
				-- 窓枠
				p(parent, Vector3.new(2.9, 0.2, 0.3), Vector3.new(wx, wy+1.1, wz),
					Color3.fromRGB(50,50,50), Enum.Material.Metal)
			end
		end
	end
end

-- ============================================
-- GTAスタイル建物（フロアライン・屋上・庇付き）
-- ============================================
local function building(parent, size, pos, wallCol, accentCol)
	accentCol = accentCol or Color3.fromRGB(40,40,40)

	-- メイン本体
	p(parent, size, pos, wallCol)

	-- 1階ファサード（少し異なる色）
	local fCol = Color3.new(wallCol.R*0.7, wallCol.G*0.7, wallCol.B*0.7)
	p(parent, Vector3.new(size.X, 4, size.Z + 0.5), Vector3.new(pos.X, pos.Y-size.Y/2+2, pos.Z), fCol)

	-- フロア区切りライン
	for fl = 1, math.floor(size.Y/5) do
		local ly = pos.Y - size.Y/2 + fl*5
		p(parent, Vector3.new(size.X+0.6, 0.4, size.Z+0.6),
			Vector3.new(pos.X, ly, pos.Z), Color3.fromRGB(40,40,40), Enum.Material.Metal)
	end

	-- 屋上パラペット
	local ry = pos.Y + size.Y/2
	for _, d in ipairs({
		{Vector3.new(size.X+0.8,2,0.8), Vector3.new(pos.X, ry+1, pos.Z-size.Z/2-0.4)},
		{Vector3.new(size.X+0.8,2,0.8), Vector3.new(pos.X, ry+1, pos.Z+size.Z/2+0.4)},
		{Vector3.new(0.8,2,size.Z-0.8),  Vector3.new(pos.X-size.X/2-0.4, ry+1, pos.Z)},
		{Vector3.new(0.8,2,size.Z-0.8),  Vector3.new(pos.X+size.X/2+0.4, ry+1, pos.Z)},
	}) do
		p(parent, d[1], d[2], Color3.fromRGB(40,40,40))
	end

	-- 屋上水塔（高い建物のみ）
	if size.Y > 30 then
		local tx = pos.X + math.random(-3,3)
		local tz = pos.Z + math.random(-2,2)
		p(parent, Vector3.new(3,5,3), Vector3.new(tx, ry+2.5, tz), Color3.fromRGB(110,110,110), Enum.Material.Metal)
		p(parent, Vector3.new(4,0.6,4), Vector3.new(tx, ry+5.3, tz), Color3.fromRGB(80,80,80), Enum.Material.Metal)
		-- タンク支柱
		for _, sx in ipairs({-1,1}) do
			p(parent, Vector3.new(0.3,3,0.3), Vector3.new(tx+sx*1.2, ry+1.5, tz), Color3.fromRGB(80,80,80), Enum.Material.Metal)
		end
	end

	-- 非常階段（火災避難梯子）
	if math.random() > 0.5 then
		local ex = pos.X - size.X/2 - 0.5
		for fl = 0, math.floor(size.Y/5)-1 do
			-- 踊り場
			p(parent, Vector3.new(3,0.3,2), Vector3.new(ex-1.5, pos.Y-size.Y/2+fl*5+2.5, pos.Z-size.Z*0.3),
				Color3.fromRGB(60,60,60), Enum.Material.Metal)
		end
	end

	-- 日除け庇（1階）
	p(parent, Vector3.new(size.X+0.5, 0.3, 3),
		Vector3.new(pos.X, pos.Y-size.Y/2+5, pos.Z-size.Z/2-1.5),
		accentCol, Enum.Material.Metal)

	windows(parent, size, pos)
end

-- ============================================
-- 建物内部（空中浮遊ルーム）
-- ============================================
local INTERIOR_Y = 500

local function makeInterior(parent, name, cx, cz, w, d, h, wallC, floorC)
	local folder = Instance.new("Folder")
	folder.Name  = name .. "_Interior"
	folder.Parent = parent

	local by = INTERIOR_Y + h/2
	-- 床
	p(folder, Vector3.new(w, 0.5, d), Vector3.new(cx, INTERIOR_Y+0.25, cz), floorC, Enum.Material.WoodPlanks)
	-- 天井
	p(folder, Vector3.new(w, 0.5, d), Vector3.new(cx, INTERIOR_Y+h+0.25, cz), Color3.fromRGB(40,40,40))
	-- 壁
	p(folder, Vector3.new(w,h,0.5),   Vector3.new(cx, by, cz-d/2), wallC)
	p(folder, Vector3.new(w,h,0.5),   Vector3.new(cx, by, cz+d/2), wallC)
	p(folder, Vector3.new(0.5,h,d),   Vector3.new(cx-w/2, by, cz), wallC)
	p(folder, Vector3.new(0.5,h,d),   Vector3.new(cx+w/2, by, cz), wallC)
	-- 天井照明
	local lamp = neon(folder, Vector3.new(w-4, 0.4, 1.5), Vector3.new(cx, INTERIOR_Y+h-0.5, cz),
		Color3.fromRGB(255,240,200), 0.1)
	light(lamp, w+d, 2, Color3.fromRGB(255,220,150))

	-- 部屋のまんなかには机やカウンターがあるので、少し手前・少し上に出す
	return folder, Vector3.new(cx, INTERIOR_Y+4, cz+6)
end

-- テレポートドア
local function makeDoor(parent, groundPos, interiorSpawn, exitGroundPos, interiorFolder, doorColor)
	doorColor = doorColor or Color3.fromRGB(0, 180, 255)

	-- 地上ドアトリガー（大きめで当たりやすい）
	local trigger = Instance.new("Part")
	trigger.Size = Vector3.new(8,8,2); trigger.CFrame = CFrame.new(groundPos)
	trigger.Anchored = true; trigger.CanCollide = false
	trigger.Color = doorColor; trigger.Material = Enum.Material.Neon
	trigger.Transparency = 0.5; trigger.Parent = parent
	-- ドア枠
	p(parent, Vector3.new(4.4,0.4,1.2), groundPos+Vector3.new(0,2.7,0), Color3.fromRGB(40,40,40), Enum.Material.Metal)
	p(parent, Vector3.new(0.4,5,1.2),   groundPos+Vector3.new(-2.2,0,0), Color3.fromRGB(40,40,40), Enum.Material.Metal)
	p(parent, Vector3.new(0.4,5,1.2),   groundPos+Vector3.new(2.2,0,0),  Color3.fromRGB(40,40,40), Enum.Material.Metal)

	local bill = Instance.new("BillboardGui")
	bill.Size = UDim2.new(0,120,0,28); bill.StudsOffset = Vector3.new(0,3.5,0)
	bill.MaxDistance = Constants.Label.DOOR_DIST; bill.Parent = trigger
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1,0,1,0); lbl.BackgroundTransparency = 1
	lbl.Text = "🚪 はいる"; lbl.TextColor3 = Color3.fromRGB(0,255,200)
	lbl.TextScaled = true; lbl.Font = Enum.Font.GothamBold; lbl.Parent = bill

	-- 室内出口トリガー
	local exitT = Instance.new("Part")
	exitT.Size = Vector3.new(4,5,1); exitT.CFrame = CFrame.new(interiorSpawn + Vector3.new(0,0,-16))
	exitT.Anchored = true; exitT.CanCollide = false
	exitT.Color = Color3.fromRGB(255,120,0); exitT.Material = Enum.Material.Neon
	exitT.Transparency = 0.7; exitT.Parent = interiorFolder
	local eBill = Instance.new("BillboardGui")
	eBill.Size = UDim2.new(0,120,0,28); eBill.StudsOffset = Vector3.new(0,3.5,0)
	eBill.MaxDistance = Constants.Label.EXIT_DIST; eBill.Parent = exitT
	local eLbl = Instance.new("TextLabel")
	eLbl.Size = UDim2.new(1,0,1,0); eLbl.BackgroundTransparency = 1
	eLbl.Text = "🚪 でる"; eLbl.TextColor3 = Color3.fromRGB(255,150,0)
	eLbl.TextScaled = true; eLbl.Font = Enum.Font.GothamBold; eLbl.Parent = eBill

	-- ============================================
	-- テレポート処理
	--
	-- 【修正1】旧実装は cooldowns[char] = true と Character を強参照でキーにしており、
	--   死亡・リスポーンで破棄された Character が永久にテーブルに残っていた
	--   （メモリリーク：Character丸ごとGCされない）。
	--   → 弱参照テーブル（__mode="k"）にして、Characterが消えたら自動で外れるようにする。
	--
	-- 【修正2】Touched ハンドラ内で task.wait(2) しており、
	--   ハンドラがyieldするとその間の Touched が取りこぼされていた。
	--   → クールダウン解除は task.delay に逃がし、ハンドラは即座に返す。
	-- ============================================
	local cooldowns = setmetatable({}, { __mode = "k" })

	local function teleport(hit, destination)
		local char = hit.Parent
		if not char then return end

		-- NPC は対象外（プレイヤーのみ通す）
		local player = Players:GetPlayerFromCharacter(char)
		if not player then return end

		local hum = char:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then return end
		local root = char:FindFirstChild("HumanoidRootPart")
		if not root then return end

		if cooldowns[char] then return end
		cooldowns[char] = true

		-- 【実機検証で発見】移動中に転送されると慣性が残ったままになり、
		--   転送先で歩き続けて床の外へ出てしまうことがあった。
		--   転送前に速度と移動指示を打ち消しておく。
		hum:Move(Vector3.zero)
		root.AssemblyLinearVelocity  = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero

		root.CFrame = CFrame.new(destination)

		task.delay(2, function()
			cooldowns[char] = nil
		end)
	end

	trigger.Touched:Connect(function(hit)
		teleport(hit, interiorSpawn)
	end)
	exitT.Touched:Connect(function(hit)
		teleport(hit, exitGroundPos + Vector3.new(0, 3, 0))
	end)
end

-- ============================================
-- 静的な車（GTAパーキング）
-- ============================================
local function car(parent, pos, rot, bodyCol, roofCol)
	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(rot), 0)
	-- ボディ
	local body = Instance.new("Part")
	body.Size = Vector3.new(8,2,4); body.CFrame = cf
	body.Anchored = true; body.Color = bodyCol
	body.Material = Enum.Material.SmoothPlastic; body.Parent = parent
	-- ルーフ
	local roof = Instance.new("Part")
	roof.Size = Vector3.new(5,1.5,3.5); roof.CFrame = cf * CFrame.new(0,1.75,0)
	roof.Anchored = true; roof.Color = roofCol or bodyCol
	roof.Material = Enum.Material.SmoothPlastic; roof.Parent = parent
	-- 車の前は +X がわ（長いほうの向き）
	-- フロントガラス（暗い）
	local wind = Instance.new("Part")
	wind.Size = Vector3.new(0.1,1.2,3.2); wind.CFrame = cf * CFrame.new(2.55,1.75,0)
	wind.Anchored = true; wind.Color = Color3.fromRGB(30,50,80)
	wind.Material = Enum.Material.SmoothPlastic; wind.Transparency = 0.3; wind.Parent = parent
	-- ヘッドライト
	for _, z in ipairs({-1.3, 1.3}) do
		local at = cf * CFrame.new(4.05, 0.2, z)
		neon(parent, Vector3.new(0.2,0.6,0.9), at.Position, Color3.fromRGB(255,250,200)).CFrame = at
	end
	-- テールライト
	for _, z in ipairs({-1.3, 1.3}) do
		local at = cf * CFrame.new(-4.05, 0.2, z)
		neon(parent, Vector3.new(0.2,0.5,0.9), at.Position, Color3.fromRGB(255,20,20)).CFrame = at
	end
	-- タイヤ（4輪）
	for _, offset in ipairs({
		Vector3.new(-2.6,-0.4,-1.8), Vector3.new(2.6,-0.4,-1.8),
		Vector3.new(-2.6,-0.4,1.8),  Vector3.new(2.6,-0.4,1.8),
	}) do
		local tire = Instance.new("Part")
		tire.Size = Vector3.new(0.8,1.8,1.8); tire.CFrame = cf * CFrame.new(offset) * CFrame.Angles(0, math.rad(90), 0)
		tire.Anchored = true; tire.Color = Color3.fromRGB(20,20,20)
		tire.Material = Enum.Material.SmoothPlastic; tire.Shape = Enum.PartType.Cylinder
		tire.Parent = parent
	end
end

-- 警察車両（ブルー＋ライトバー）
local function policeCar(parent, pos, rot)
	car(parent, pos, rot, Color3.fromRGB(30,70,160), Color3.fromRGB(20,50,130))
	-- ライトバー
	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(rot), 0)
	neon(parent, Vector3.new(4,0.4,0.8), (cf*CFrame.new(0,3.5,0)).Position,
		Color3.fromRGB(0,120,255))
	neon(parent, Vector3.new(2,0.4,0.8), (cf*CFrame.new(-1,3.5,0)).Position,
		Color3.fromRGB(255,30,30))
end

-- 街灯（GTAスタイル）
local function streetLight(parent, pos)
	p(parent, Vector3.new(0.4,12,0.4), pos+Vector3.new(0,6,0),
		Color3.fromRGB(80,80,80), Enum.Material.Metal)
	-- アーム
	p(parent, Vector3.new(0.3,0.3,5), pos+Vector3.new(0,12,-2.5),
		Color3.fromRGB(70,70,70), Enum.Material.Metal)
	local lamp = neon(parent, Vector3.new(2,0.6,2), pos+Vector3.new(0,12,-5),
		Color3.fromRGB(255,230,160))
	-- 【実機検証で発見】明るさ2.5・半径30の街灯を35stud間隔で並べていたため、
	--   光が重なって路面が白飛びし、「ネオンの夜の街」に見えなくなっていた。
	--   1本あたりを弱めて、足元だけを照らす街灯にする。
	--   暗くなったぶん、看板のネオンが相対的に際立つ。
	light(lamp, 24, 1.1, Color3.fromRGB(255,205,120))
end

-- 消火栓
local function hydrant(parent, pos)
	p(parent, Vector3.new(0.8,1.5,0.8), pos+Vector3.new(0,0.75,0), Color3.fromRGB(220,30,30))
	p(parent, Vector3.new(1.2,0.4,1.2), pos+Vector3.new(0,1.6,0),  Color3.fromRGB(200,20,20))
end

-- ゴミ箱（GTA的）
local function dumpster(parent, pos)
	p(parent, Vector3.new(3,2,2), pos+Vector3.new(0,1,0), Color3.fromRGB(40,80,40), Enum.Material.Metal)
	p(parent, Vector3.new(3.2,0.4,2.2), pos+Vector3.new(0,2.2,0), Color3.fromRGB(30,60,30), Enum.Material.Metal)
end

-- ============================================
-- マップ生成メイン
-- ============================================
function MapModule.buildMap(mapParent)
	local map = Instance.new("Folder"); map.Name = "NeoNeonMap"; map.Parent = mapParent

	-- ============================================
	-- ストリーミングについて
	--
	-- 【実機検証で判明】ここで workspace.StreamingEnabled = true としても
	--   実行時には反映されない（Roblox が実行時の変更を許可していない）。
	--   pcall で握りつぶしていたため「設定できたつもり」になっていたが、
	--   実測すると StreamingEnabled = false のままだった。
	--   → 正しい設定場所は default.project.json の Workspace プロパティ。
	--     そちらへ移したので、ここでは何もしない。
	-- ============================================

	-- ============================================
	-- ライティング（ネオンの夜）
	--
	-- 【実機検証で発見】街灯の光が重なって路面が白飛びし、
	--   ネオン街というより霧の中の明るい空き地に見えていた。
	--   露出を少し下げ、色補正で彩度と締まりを足すことで、
	--   「暗い街に色つきの看板が浮かぶ」絵に寄せる。
	-- ============================================
	-- 【実機検証で発見】暗すぎて道路や植木が真っ黒に見え、小さい子には怖い印象だった。
	--   夜の雰囲気は残しつつ、地面や建物の形が見える明るさまで上げている。
	Lighting.Ambient        = Color3.fromRGB(112, 98, 150)
	Lighting.Brightness     = 0.6
	Lighting.FogColor       = Color3.fromRGB(18, 9, 36)
	Lighting.FogEnd         = 300
	Lighting.FogStart       = 110
	Lighting.GlobalShadows  = true
	Lighting.OutdoorAmbient = Color3.fromRGB(108, 96, 148)
	Lighting.TimeOfDay      = "23:30:00"
	Lighting.ExposureCompensation = -0.1   -- 全体の露出を少し下げて白飛びを止める

	-- 既存のエフェクトが残っていると二重にかかるので、一度片付けてから足す
	for _, fx in ipairs(Lighting:GetChildren()) do
		if fx:IsA("ColorCorrectionEffect") or fx:IsA("BloomEffect") then
			fx:Destroy()
		end
	end

	-- 色補正：暗部を締めて、ネオンの色を鮮やかに見せる
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name       = "NeonGrade"
	cc.Brightness = -0.02
	cc.Contrast   = 0.06
	cc.Saturation = 0.22
	cc.TintColor  = Color3.fromRGB(226, 232, 255)   -- ごくわずかに青寄り
	cc.Parent     = Lighting

	-- ブルーム：しきい値を高めにして、看板やネオンだけを光らせる
	-- （low にすると路面まで滲んで、また白飛びして見える）
	local bloom = Instance.new("BloomEffect")
	bloom.Name      = "NeonBloom"
	bloom.Intensity = 0.8
	bloom.Size      = 20
	bloom.Threshold = 1.6
	bloom.Parent    = Lighting

	-- SpawnLocation（Workspace直下）
	local spawn = Instance.new("SpawnLocation")
	spawn.Size = Vector3.new(6,1,6); spawn.CFrame = CFrame.new(0,1,0)
	spawn.Anchored = true; spawn.BrickColor = BrickColor.new("Bright blue")
	spawn.Material = Enum.Material.Neon; spawn.Transparency = 0.5
	spawn.TeamColor = BrickColor.new("White"); spawn.Neutral = true
	spawn.AllowTeamChangeOnTouch = false; spawn.Duration = 0
	spawn.Parent = mapParent

	-- ============================================
	-- 地面（アスファルト + 反射）
	-- ============================================
	p(map, Vector3.new(600,2,600), Vector3.new(0,-1,0), Color3.fromRGB(74,70,94))
	-- 濡れたアスファルト反射
	neon(map, Vector3.new(600,0.05,600), Vector3.new(0,0.03,0), Color3.fromRGB(20,20,60), 0.94)

	-- 境界壁
	for _, d in ipairs({
		{Vector3.new(600,60,4), Vector3.new(0,30,300)},
		{Vector3.new(600,60,4), Vector3.new(0,30,-300)},
		{Vector3.new(4,60,600), Vector3.new(300,30,0)},
		{Vector3.new(4,60,600), Vector3.new(-300,30,0)},
	}) do
		p(map, d[1], d[2], Color3.fromRGB(10,10,10))
	end

	-- ============================================
	-- 道路グリッド（GTAスタイル）
	-- メイン南北通り：X=0、幅36
	-- 東西交差点：Z=-120, Z=0, Z=120
	-- ============================================

	-- 南北メインストリート
	p(map, Vector3.new(36,0.3,600), Vector3.new(0,0.15,0), Color3.fromRGB(62,60,78), Enum.Material.SmoothPlastic)
	-- 東西道路
	for _, z in ipairs({-120, 0, 120}) do
		p(map, Vector3.new(600,0.3,28), Vector3.new(0,0.15,z), Color3.fromRGB(62,60,78), Enum.Material.SmoothPlastic)
	end

	-- 車線マーキング（黄色センターライン）
	for z = -280, 280, 12 do
		neon(map, Vector3.new(0.4,0.1,6), Vector3.new(0,0.31,z), Color3.fromRGB(255,200,0), 0.0)
	end
	-- 東西道路 白破線
	for _, z in ipairs({-120, 0, 120}) do
		for x = -280, 280, 12 do
			neon(map, Vector3.new(6,0.1,0.4), Vector3.new(x,0.31,z), Color3.fromRGB(220,220,220), 0.0)
		end
	end

	-- 歩道（縁石付き）
	local sidewalkC = Color3.fromRGB(160,158,155)
	local curbC     = Color3.fromRGB(200,200,200)
	for _, d in ipairs({
		-- 南北道路の両脇
		{Vector3.new(14,0.6,600), Vector3.new(-25,0.3,0)},
		{Vector3.new(14,0.6,600), Vector3.new(25,0.3,0)},
		-- 東西道路の両脇
		{Vector3.new(600,0.6,12), Vector3.new(0,0.3,-134)},
		{Vector3.new(600,0.6,12), Vector3.new(0,0.3,134)},
		{Vector3.new(600,0.6,12), Vector3.new(0,0.3,-106)},
		{Vector3.new(600,0.6,12), Vector3.new(0,0.3,106)},
	}) do
		p(map, d[1], d[2], sidewalkC, Enum.Material.Concrete)
	end
	-- 縁石
	for _, d in ipairs({
		{Vector3.new(0.6,1,600), Vector3.new(-18,0.5,0)},
		{Vector3.new(0.6,1,600), Vector3.new(18,0.5,0)},
	}) do
		p(map, d[1], d[2], curbC, Enum.Material.SmoothPlastic)
	end

	-- 横断歩道
	for _, z in ipairs({-120, 0, 120}) do
		for stripe = -2, 2 do
			p(map, Vector3.new(2,0.2,14), Vector3.new(stripe*4, 0.4, z), Color3.fromRGB(230,230,230))
		end
	end

	-- 中央分離帯の花だん（南北）
	-- 以前は木を植えていたが、夜は道の真ん中の黒い板に見えて邪魔だったので低い花だんにした
	local flowerCols = {
		Color3.fromRGB(255,120,190), Color3.fromRGB(255,225,90), Color3.fromRGB(150,215,255),
	}
	for z = -260, 260, 50 do
		-- 交差点の中には置かない
		if math.min(math.abs(z), math.abs(z-120), math.abs(z+120)) > 22 then
			p(map, Vector3.new(3,0.8,10), Vector3.new(0,0.4,z), Color3.fromRGB(80,170,90), Enum.Material.Grass)
			for i = -2, 2 do
				local flower = p(map, Vector3.new(0.9,0.9,0.9), Vector3.new(i % 2 == 0 and 0.7 or -0.7, 1.2, z + i*2),
					flowerCols[(i + 2) % #flowerCols + 1])
				flower.Shape = Enum.PartType.Ball
				flower.CanCollide = false
			end
		end
	end

	-- ============================================
	-- 街灯・消火栓・ゴミ箱
	-- ============================================
	for z = -260, 260, 35 do
		streetLight(map, Vector3.new(-22,0,z))
		streetLight(map, Vector3.new(22,0,z))
	end
	-- 【実機検証で発見】建物のうらと すきまが真っ暗で、小さい子には怖く、道も分からなかった。
	--   → うかぶ ちょうちんで照らす（当たり判定なし。すきまの位置は GuideModule の GAPS と同じ）
	local lanternCols = {
		Color3.fromRGB(255,190,110), Color3.fromRGB(255,150,190), Color3.fromRGB(150,210,255),
	}
	local lanternNo = 0
	local function lantern(x, z)
		lanternNo += 1
		local col  = lanternCols[lanternNo % #lanternCols + 1]
		local ball = neon(map, Vector3.new(2.4,2.4,2.4), Vector3.new(x,11,z), col, 0.1)
		ball.Shape = Enum.PartType.Ball
		light(ball, 34, 1.6, col)
	end
	for z = -210, 210, 60 do
		lantern(-100, z)
		lantern(100, z)
	end
	for _, z in ipairs({-155, -95, 20, 88, 152}) do lantern(-60, z) end
	for _, z in ipairs({-152, -95, 29, 88, 155}) do lantern(60, z) end

	for z = -240, 240, 60 do
		hydrant(map, Vector3.new(-22,0,z+10))
		hydrant(map, Vector3.new(22,0,z-10))
		dumpster(map, Vector3.new(-110,0,z))
		dumpster(map, Vector3.new(110,0,z))
	end

	-- ============================================
	-- 駐車車両（GTAスタイル）
	-- ============================================
	local carColors = {
		Color3.fromRGB(200,30,30), Color3.fromRGB(30,30,180),
		Color3.fromRGB(240,120,170), Color3.fromRGB(200,200,205),
		Color3.fromRGB(230,170,0), Color3.fromRGB(0,140,80),
	}
	-- 【実機検証で発見】歩道に横向きで置いていたため、やじるし通りに歩くと車にぶつかった。
	--   → 車道のはしに、道にそって停める。交差点・トランポリン・けいさつの前はあける。
	for z = -136, 220, 28 do
		if math.abs(z) > 45 and math.abs(math.abs(z) - 120) > 22 then
			car(map, Vector3.new(-15.3,1.3,z), 90,  carColors[math.random(#carColors)])
			car(map, Vector3.new(15.3,1.3,z),  -90, carColors[math.random(#carColors)])
		end
	end

	-- 交差点の信号機は置かない。片面にしかランプがなく、反対側からは
	-- 視界をふさぐ黒い箱に見えて邪魔だったため（飾りなので遊びには影響しない）

	-- ============================================
	-- トランポリン（とびあがる処理は本人の画面側。"Trampoline" タグを見る）
	-- ============================================
	for i, pos in ipairs(GameData.Trampolines) do
		local col = i % 2 == 0 and Color3.fromRGB(0,210,255) or Color3.fromRGB(255,80,200)
		local pad = Instance.new("Part")
		pad.Name = "Trampoline"; pad.Shape = Enum.PartType.Cylinder
		pad.Size = Vector3.new(0.5, 7, 7)
		pad.CFrame = CFrame.new(pos + Vector3.new(0,0.5,0)) * CFrame.Angles(0,0,math.rad(90))
		pad.Anchored = true; pad.CanCollide = false; pad.CanQuery = false
		pad.CastShadow = false
		pad.Material = Enum.Material.Neon; pad.Color = col; pad.Transparency = 0.15
		pad.Parent = map
		CollectionService:AddTag(pad, "Trampoline")

		local bill = Instance.new("BillboardGui")
		-- 台は横倒しの円柱なので、台から見た X がわ が上になる
		bill.Size = UDim2.new(7,0,1.6,0); bill.StudsOffsetWorldSpace = Vector3.new(4,0,0)
		bill.MaxDistance = Constants.Label.NPC_DIST; bill.Parent = pad
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1,0,1,0); lbl.BackgroundTransparency = 1
		lbl.Text = "ぴょーん！"; lbl.TextColor3 = Color3.new(1,1,1)
		lbl.TextStrokeTransparency = 0.2; lbl.TextScaled = true
		lbl.Font = Enum.Font.GothamBold; lbl.Parent = bill
	end

	-- ============================================
	-- 建物群（GTAスタイル — 道路に面して配置）
	-- ============================================
	local bldgs = {
		-- 左ブロック（X < -20）
		{Vector3.new(38,55,28), Vector3.new(-57,27,-180), Color3.fromRGB(65,65,70)},
		{Vector3.new(32,38,25), Vector3.new(-54,19,-130), Color3.fromRGB(80,60,50)},
		{Vector3.new(45,65,32), Vector3.new(-60,32,-70),  Color3.fromRGB(55,55,60)},
		{Vector3.new(36,42,28), Vector3.new(-56,21,-10),  Color3.fromRGB(75,50,40)},
		{Vector3.new(42,50,30), Vector3.new(-58,25,50),   Color3.fromRGB(60,60,65)},
		{Vector3.new(38,60,28), Vector3.new(-56,30,120),  Color3.fromRGB(50,50,55)},
		{Vector3.new(44,45,30), Vector3.new(-59,22,185),  Color3.fromRGB(70,55,45)},
		-- 右ブロック（X > 20）
		{Vector3.new(40,50,28), Vector3.new(57,25,-180),  Color3.fromRGB(60,60,65)},
		{Vector3.new(34,62,25), Vector3.new(55,31,-125),  Color3.fromRGB(50,50,55)},
		{Vector3.new(46,40,32), Vector3.new(60,20,-60),   Color3.fromRGB(75,60,50)},
		{Vector3.new(38,55,28), Vector3.new(56,27,-5),    Color3.fromRGB(65,65,70)},
		{Vector3.new(42,48,30), Vector3.new(59,24,55),    Color3.fromRGB(55,55,60)},
		{Vector3.new(36,65,26), Vector3.new(55,32,125),   Color3.fromRGB(60,50,45)},
		{Vector3.new(44,42,30), Vector3.new(60,21,188),   Color3.fromRGB(70,70,75)},
	}
	for _, b in ipairs(bldgs) do
		building(map, b[1], b[2], b[3])
	end

	-- ============================================
	-- ネオンサイン
	-- ============================================
	-- ============================================
	-- 【この版での修正】親子で遊べるゲームにするため、
	--   Roblox のコンテンツポリシーに抵触しうる看板を差し替えた：
	--     ・"🔞 ADULT CLUB"    → 年齢制限コンテンツの表示。審査で止まる可能性がある
	--     ・"🎰 PACHINKO 夢王" → ギャンブルの表現
	--     ・"🔪 質屋 PAWN SHOP" → 刃物の絵文字
	--   ネオン街の景観そのものは維持し、店の種類だけを健全なものへ変えている
	-- ============================================
	local signs = {
		-- 低学年向け：子供が「行ってみたい」と思えるお店に。文字はカタカナ・ひらがな中心
		{Vector3.new(-37,14,-185), "🍹 ジュースバー",         Color3.fromRGB(0,210,255)},
		{Vector3.new(-37,20,-130), "🎤 カラオケ",             Color3.fromRGB(255,0,160)},
		{Vector3.new(-37,12,-70),  "🎳 ボウリング",           Color3.fromRGB(255,220,0)},
		{Vector3.new(-37,16,-10),  "🍜 ラーメンやさん",       Color3.fromRGB(255,120,0)},
		{Vector3.new(-37,14,50),   "📚 ほんやさん",           Color3.fromRGB(80,255,255)},
		{Vector3.new(-37,18,120),  "🎬 えいがかん",           Color3.fromRGB(255,0,100)},
		{Vector3.new(37,14,-180),  "🍦 アイスクリーム",       Color3.fromRGB(0,255,80)},
		{Vector3.new(37,22,-125),  "🕹️ ゲームセンター",       Color3.fromRGB(180,0,255)},
		{Vector3.new(37,14,-60),   "🧸 おもちゃやさん",       Color3.fromRGB(255,60,60)},
		{Vector3.new(37,18,-5),    "🍣 おすしやさん",         Color3.fromRGB(255,180,0)},
		{Vector3.new(37,14,55),    "🐾 ペットショップ",       Color3.fromRGB(255,80,200)},
		{Vector3.new(37,20,125),   "🍩 ドーナツやさん",       Color3.fromRGB(0,180,255)},
	}
	-- 板の半分は店の壁に埋まっているので、文字は板のすぐ上・道路側へ7studずらして出す
	for _, s in ipairs(signs) do
		local towardRoad = s[1].X < 0 and 7 or -7
		neonSign(map, s[1], s[2], s[3], nil, nil, Vector3.new(towardRoad, 4.2, 0))
	end

	-- ============================================
	-- 路地裏（両脇）
	-- ============================================
	for _, x in ipairs({-100, 100}) do
		p(map, Vector3.new(20,0.3,600), Vector3.new(x,0.15,0), Color3.fromRGB(25,25,28), Enum.Material.SmoothPlastic)
		-- 路地ネオン・ドラム缶
		for z = -200, 200, 40 do
			-- ドラム缶（赤く光る）
			local drum = neon(map, Vector3.new(1.5,2,1.5), Vector3.new(x,1,z), Color3.fromRGB(180,30,0), 0.1)
			light(drum, 8, 1.5, Color3.fromRGB(255,80,0))
			-- 電線
			p(map, Vector3.new(0.15,0.15,20), Vector3.new(x,14,z), Color3.fromRGB(15,15,15), Enum.Material.Metal)
		end
		-- 路地グラフィティ（neonで代用）
		for z = -180, 160, 70 do
			local grfColor = ({
				Color3.fromRGB(255,0,100), Color3.fromRGB(0,200,255), Color3.fromRGB(255,200,0)
			})[math.random(3)]
			neon(map, Vector3.new(8,3,0.2), Vector3.new(x + (x>0 and -8 or 8), 3, z), grfColor, 0.2)
		end
	end

	-- ============================================
	-- 警察本部（北側）GTAスタイル
	-- ============================================
	local policeFolder = Instance.new("Folder"); policeFolder.Name = "PoliceHQ"; policeFolder.Parent = map

	-- メイン庁舎
	p(policeFolder, Vector3.new(70,35,50), Vector3.new(0,17,-215), Color3.fromRGB(100,105,115))
	-- 柱（玄関前）
	for _, cx in ipairs({-24,-12,0,12,24}) do
		p(policeFolder, Vector3.new(2,18,2), Vector3.new(cx,9,-191), Color3.fromRGB(200,205,210), Enum.Material.SmoothPlastic)
	end
	-- 階段
	for st = 1, 5 do
		p(policeFolder, Vector3.new(55,0.5,2), Vector3.new(0,(6-st)*0.6,-191+st*2), Color3.fromRGB(190,190,195))
	end
	-- 窓
	for row = 1, 5 do
		for col = 1, 8 do
			local wx = -28 + col*7
			local wy = -215 + 17 - 35/2 + row*5 + 1
			neon(policeFolder, Vector3.new(3,2.5,0.2), Vector3.new(wx, wy, -191.1), Color3.fromRGB(200,220,255), 0.2)
		end
	end
	-- 入口ネオン
	-- 【実機検証で発見】70×51studの発光板を敷いていたため、
	--   スポーン直後の視界がほぼ真っ白になっていた。
	--   建物の輪郭をなぞる細い青ラインに置き換える。
	neon(policeFolder, Vector3.new(70,0.4,1.2), Vector3.new(0,0.5,-190), Color3.fromRGB(30,100,255), 0.35)
	neonSign(policeFolder, Vector3.new(0,37,-215), "🚓 けいさつ", Color3.fromRGB(60,140,255), Vector3.new(20,4,0.4),
		Constants.Label.BASE_DIST, Vector3.new(0,4.2,0))
	-- 国旗
	p(policeFolder, Vector3.new(0.4,18,0.4), Vector3.new(-28,9,-192), Color3.fromRGB(100,100,100), Enum.Material.Metal)
	-- 駐車中のパトカー
	policeCar(policeFolder, Vector3.new(-18,1,-192), 0)
	policeCar(policeFolder, Vector3.new(-26,1,-192), 0)
	policeCar(policeFolder, Vector3.new(18,1,-192), 180)

	-- 警察署内部
	local policeInt, policeSpawn = makeInterior(map, "PoliceHQ",
		0, -215, 60, 45, 14, Color3.fromRGB(90,95,105), Color3.fromRGB(160,160,165))
	-- 受付カウンター
	p(policeInt, Vector3.new(25,1.5,4), Vector3.new(0,INTERIOR_Y+1.5,-215), Color3.fromRGB(100,80,60), Enum.Material.WoodPlanks)
	-- 証拠ロッカー
	for i = -2, 2 do
		p(policeInt, Vector3.new(3,8,1.5), Vector3.new(i*4, INTERIOR_Y+4.5, -238), Color3.fromRGB(60,70,80))
		neon(policeInt, Vector3.new(2.5,0.3,0.3), Vector3.new(i*4, INTERIOR_Y+8.5, -237.5), Color3.fromRGB(0,100,255), 0.1)
	end
	neonSign(policeInt, Vector3.new(0,INTERIOR_Y+12,-235), "🚓 おまわりさんの へや", Color3.fromRGB(60,140,255), Vector3.new(14,3,0.4))
	makeDoor(policeFolder, Vector3.new(6,2.5,-188.5), policeSpawn, Vector3.new(6,1,-172), policeInt, Color3.fromRGB(0,100,255))

	-- ============================================
	-- マフィアアジト（南東）
	-- ============================================
	local mafiaFolder = Instance.new("Folder"); mafiaFolder.Name = "MafiaBase"; mafiaFolder.Parent = map

	p(mafiaFolder, Vector3.new(55,30,45), Vector3.new(170,15,185), Color3.fromRGB(20,18,18))
	-- 防弾シャッター風外壁
	for i = 0, 4 do
		p(mafiaFolder, Vector3.new(55,1.5,0.5), Vector3.new(170, 2+i*3, 163), Color3.fromRGB(35,35,35), Enum.Material.Metal)
	end
	-- セキュリティカメラ
	p(mafiaFolder, Vector3.new(0.6,0.6,1), Vector3.new(143,26,163), Color3.fromRGB(20,20,20))
	p(mafiaFolder, Vector3.new(0.6,0.6,1), Vector3.new(197,26,163), Color3.fromRGB(20,20,20))
	-- フェンス
	for i = 0, 10 do
		p(mafiaFolder, Vector3.new(0.3,6,0.3), Vector3.new(143+i*5.5,3,162), Color3.fromRGB(40,40,40), Enum.Material.Metal)
		neon(mafiaFolder, Vector3.new(5,0.1,0.1), Vector3.new(143+i*5.5+2.75,5.8,162), Color3.fromRGB(255,0,0), 0.1)
	end
	neon(mafiaFolder, Vector3.new(55,0.4,45.5), Vector3.new(170,0.5,163), Color3.fromRGB(180,0,0), 0.15)
	neonSign(mafiaFolder, Vector3.new(170,32,185), "🧭 たんけん きち", Color3.fromRGB(255,150,40), Vector3.new(18,4,0.4),
		Constants.Label.BASE_DIST, Vector3.new(0,4.2,0))
	-- 黒いSUV
	car(mafiaFolder, Vector3.new(155,1,165), 90, Color3.fromRGB(15,15,15), Color3.fromRGB(10,10,10))
	car(mafiaFolder, Vector3.new(185,1,165), 90, Color3.fromRGB(15,15,15), Color3.fromRGB(10,10,10))

	-- マフィアアジト内部
	local mafiaInt, mafiaSpawn = makeInterior(map, "MafiaBase",
		170, 185, 50, 40, 12, Color3.fromRGB(18,12,12), Color3.fromRGB(50,35,20))
	p(mafiaInt, Vector3.new(12,1.5,5), Vector3.new(170,INTERIOR_Y+1.5,185), Color3.fromRGB(50,35,20), Enum.Material.WoodPlanks)
	-- 金庫（大型）
	p(mafiaInt, Vector3.new(8,10,2), Vector3.new(170,INTERIOR_Y+5.5,204), Color3.fromRGB(30,30,30))
	neon(mafiaInt, Vector3.new(5,3,0.3), Vector3.new(170,INTERIOR_Y+6,203.1), Color3.fromRGB(200,0,0), 0.2)
	-- ============================================
	-- 【この版での修正】アジト内部から以下を差し替えた：
	--   ・武器ラック            → 荷物棚（暴力的な小道具を除去）
	--   ・ルーレットテーブル    → 作戦テーブル（ギャンブル表現を除去）
	-- ============================================
	-- 荷物棚
	for i = -2, 2 do
		p(mafiaInt, Vector3.new(2.5,4,1), Vector3.new(145+i*4, INTERIOR_Y+3, 168), Color3.fromRGB(70,55,35), Enum.Material.WoodPlanks)
	end
	-- 作戦テーブル
	neon(mafiaInt, Vector3.new(10,0.3,6), Vector3.new(185,INTERIOR_Y+1.6,185), Color3.fromRGB(0,120,30), 0.1)
	neonSign(mafiaInt, Vector3.new(170,INTERIOR_Y+10,167), "🗺️ たからの ちず ルーム", Color3.fromRGB(255,150,40), Vector3.new(16,3,0.4))
	-- 出口は建物の外（道がわ）。以前は壁の中に出てしまっていた
	makeDoor(mafiaFolder, Vector3.new(170,2.5,160.5), mafiaSpawn, Vector3.new(162,1,146), mafiaInt, Color3.fromRGB(220,0,0))

	-- ============================================
	-- ナイトクラブ街（南西）
	-- ============================================
	local clubFolder = Instance.new("Folder"); clubFolder.Name = "NightclubDistrict"; clubFolder.Parent = map

	p(clubFolder, Vector3.new(60,22,55), Vector3.new(-170,11,-185), Color3.fromRGB(18,12,25))
	-- 外壁カラーストライプ
	local stripeCols = {Color3.fromRGB(255,0,160), Color3.fromRGB(0,180,255), Color3.fromRGB(150,0,255), Color3.fromRGB(255,120,0)}
	for i, c in ipairs(stripeCols) do
		neon(clubFolder, Vector3.new(60,0.4,55.3), Vector3.new(-170,i*4,-185), c, 0.05)
	end
	-- 入口アーチ
	p(clubFolder, Vector3.new(12,0.8,1),  Vector3.new(-170,11,-162.6), Color3.fromRGB(30,20,40))
	p(clubFolder, Vector3.new(1,10,1),    Vector3.new(-176,5,-162.6),  Color3.fromRGB(30,20,40))
	p(clubFolder, Vector3.new(1,10,1),    Vector3.new(-164,5,-162.6),  Color3.fromRGB(30,20,40))
	-- 看板
	neonSign(clubFolder, Vector3.new(-170,25,-185), "🎵 ダンスホール", Color3.fromRGB(255,0,200), Vector3.new(20,4,0.4),
		Constants.Label.BASE_DIST, Vector3.new(0,4.2,0))
	-- クラブライト（外）
	for i, c in ipairs(stripeCols) do
		local a = math.rad((i-1)*90)
		local lp = neon(clubFolder, Vector3.new(1,1,1), Vector3.new(-170+math.cos(a)*22,2,-185+math.sin(a)*22), c)
		light(lp, 35, 5, c)
	end
	-- 車（クラブ前）
	car(clubFolder, Vector3.new(-155,1,-164), 90, Color3.fromRGB(200,30,30))
	car(clubFolder, Vector3.new(-185,1,-164), 90, Color3.fromRGB(255,200,0))

	-- ナイトクラブ内部
	local clubInt, clubSpawn = makeInterior(map, "Nightclub",
		-170, -185, 55, 48, 12, Color3.fromRGB(15,8,25), Color3.fromRGB(25,15,35))
	-- ダンスフロア（光るグリッド）
	for row = -3, 3 do
		for col = -3, 3 do
			local tc = stripeCols[math.random(#stripeCols)]
			neon(clubInt, Vector3.new(4.5,0.2,4.5), Vector3.new(-170+col*5,INTERIOR_Y+0.6,-185+row*5), tc, 0.1)
		end
	end
	-- バーカウンター
	p(clubInt, Vector3.new(25,1.5,4), Vector3.new(-170,INTERIOR_Y+1.5,-207), Color3.fromRGB(60,40,20), Enum.Material.WoodPlanks)
	p(clubInt, Vector3.new(25,6,3.5), Vector3.new(-170,INTERIOR_Y+4.5,-208.5), Color3.fromRGB(20,10,30))
	-- バーグラス棚（ネオン）
	for i = -3, 3 do
		neon(clubInt, Vector3.new(0.6,0.6,0.6), Vector3.new(-170+i*4,INTERIOR_Y+6,-207.2), Color3.fromRGB(255,220,100), 0.1)
	end
	-- ミラーボール
	neon(clubInt, Vector3.new(2.5,2.5,2.5), Vector3.new(-170,INTERIOR_Y+11,-185), Color3.fromRGB(255,255,255), 0.3)
	for i, c in ipairs(stripeCols) do
		light(neon(clubInt, Vector3.new(0.5,0.5,0.5),
			Vector3.new(-170+math.cos(math.rad(i*90))*5, INTERIOR_Y+11, -185+math.sin(math.rad(i*90))*5), c, 0.2),
			20, 6, c)
	end
	neonSign(clubInt, Vector3.new(-170,INTERIOR_Y+10,-163), "🎵 おどろう！", Color3.fromRGB(255,0,200), Vector3.new(14,3,0.4))
	-- 以前は とびらが壁の中にあって入れなかったので、壁の外へ出した
	makeDoor(clubFolder, Vector3.new(-170,2.5,-156), clubSpawn, Vector3.new(-162,1,-142), clubInt, Color3.fromRGB(255,0,200))

	-- ============================================
	-- ひかる はこ（たんけんかの 最初のミッションの めじるし）
	-- ============================================
	local atm = p(map, Vector3.new(2,4,1.5), Vector3.new(40,2.5,20), Color3.fromRGB(130,90,190))
	atm.Name = "ATM_Target"; atm:SetAttribute("type", "heist_atm")
	neon(map, Vector3.new(1.6,2.2,0.2), Vector3.new(40,2.6,19.3), Color3.fromRGB(0,160,80), 0.1)
	local atmBill = Instance.new("BillboardGui"); atmBill.Size = UDim2.new(0,100,0,28)
	atmBill.StudsOffset = Vector3.new(0,3,0)
	atmBill.MaxDistance = Constants.Label.DOOR_DIST; atmBill.Parent = atm
	local atmLbl = Instance.new("TextLabel"); atmLbl.Size = UDim2.new(1,0,1,0)
	atmLbl.BackgroundTransparency = 1; atmLbl.Text = "✨ ひかる はこ"
	atmLbl.TextColor3 = Color3.fromRGB(0,255,100); atmLbl.TextScaled = true
	atmLbl.Font = Enum.Font.GothamBold; atmLbl.Parent = atmBill

	-- ============================================
	-- 外周エリア（空き地解消 — 低層建物・倉庫・工場）
	-- ============================================
	local outerBldgs = {
		-- 北エリア（Z < -150, 警察署エリア外）
		{Vector3.new(50,18,35), Vector3.new(-120,9,-230), Color3.fromRGB(70,60,50)},
		{Vector3.new(40,12,30), Vector3.new(120,6,-230),  Color3.fromRGB(60,55,50)},
		{Vector3.new(60,22,40), Vector3.new(-180,11,-220), Color3.fromRGB(55,50,45)},
		{Vector3.new(55,15,35), Vector3.new(200,7,-200),  Color3.fromRGB(65,55,45)},
		-- 南エリア（Z > 150, マフィア・クラブ外）
		{Vector3.new(45,14,30), Vector3.new(-120,7,220),  Color3.fromRGB(60,50,40)},
		{Vector3.new(50,20,35), Vector3.new(120,10,230),  Color3.fromRGB(55,55,50)},
		{Vector3.new(60,16,40), Vector3.new(-220,8,200),  Color3.fromRGB(50,45,40)},
		{Vector3.new(55,24,38), Vector3.new(240,12,210),  Color3.fromRGB(65,60,55)},
		-- 東エリア（X > 100）
		{Vector3.new(40,18,50), Vector3.new(180,9,-80),   Color3.fromRGB(60,55,50)},
		{Vector3.new(45,14,45), Vector3.new(200,7,20),    Color3.fromRGB(70,60,50)},
		{Vector3.new(50,22,40), Vector3.new(220,11,-150), Color3.fromRGB(55,50,45)},
		-- 西エリア（X < -100）
		{Vector3.new(42,16,48), Vector3.new(-180,8,-80),  Color3.fromRGB(65,55,45)},
		{Vector3.new(48,20,42), Vector3.new(-200,10,20),  Color3.fromRGB(55,50,45)},
		{Vector3.new(52,12,44), Vector3.new(-220,6,130),  Color3.fromRGB(60,55,50)},
		-- 四隅エリア（コーナー補填）
		{Vector3.new(60,10,55), Vector3.new(-220,5,-220), Color3.fromRGB(50,45,40)},
		{Vector3.new(60,10,55), Vector3.new(220,5,-220),  Color3.fromRGB(50,45,40)},
		{Vector3.new(60,10,55), Vector3.new(-220,5,220),  Color3.fromRGB(50,45,40)},
		{Vector3.new(60,10,55), Vector3.new(220,5,220),   Color3.fromRGB(50,45,40)},
	}
	for _, b in ipairs(outerBldgs) do
		building(map, b[1], b[2], b[3])
	end

	-- 外周路地・工場ゾーン（ネオン・ドラム缶）
	local outerNeons = {
		{Vector3.new(-120,12,-230), "🏭 WAREHOUSE", Color3.fromRGB(200,120,0)},
		{Vector3.new(120,10,-230),  "🚛 DEPOT",      Color3.fromRGB(150,150,0)},
		{Vector3.new(-180,15,-220), "🔧 GARAGE",     Color3.fromRGB(0,180,100)},
		{Vector3.new(200,12,-200),  "⛽ GAS STATION", Color3.fromRGB(255,100,0)},
		{Vector3.new(-120,12,220),  "📦 STORAGE",    Color3.fromRGB(180,80,0)},
		{Vector3.new(120,14,230),   "🏗️ FACTORY",    Color3.fromRGB(150,100,0)},
	}
	for _, s in ipairs(outerNeons) do neonSign(map, s[1], s[2], s[3]) end

	-- 外周にも街灯
	for _, pos in ipairs({
		Vector3.new(-120,0,-215), Vector3.new(120,0,-215),
		Vector3.new(-180,0,-205), Vector3.new(200,0,-205),
		Vector3.new(-120,0,215),  Vector3.new(120,0,215),
		Vector3.new(-200,0,0),    Vector3.new(200,0,0),
		Vector3.new(-200,0,-100), Vector3.new(200,0,-100),
		Vector3.new(-200,0,100),  Vector3.new(200,0,100),
	}) do streetLight(map, pos) end

	-- 外周フェンス（境界の代わりに低いフェンス）
	for x = -280, 280, 30 do
		p(map, Vector3.new(0.4,4,0.4), Vector3.new(x,2,295), Color3.fromRGB(60,60,60), Enum.Material.Metal)
		p(map, Vector3.new(0.4,4,0.4), Vector3.new(x,2,-295), Color3.fromRGB(60,60,60), Enum.Material.Metal)
		neon(map, Vector3.new(29,0.15,0.15), Vector3.new(x+15,3.5,295), Color3.fromRGB(80,80,80), 0.5)
		neon(map, Vector3.new(29,0.15,0.15), Vector3.new(x+15,3.5,-295), Color3.fromRGB(80,80,80), 0.5)
	end
	for z = -280, 280, 30 do
		p(map, Vector3.new(0.4,4,0.4), Vector3.new(295,2,z), Color3.fromRGB(60,60,60), Enum.Material.Metal)
		p(map, Vector3.new(0.4,4,0.4), Vector3.new(-295,2,z), Color3.fromRGB(60,60,60), Enum.Material.Metal)
	end

	print("🗺️ GTAスタイル歌舞伎町マップ生成完了！")
end

return MapModule
