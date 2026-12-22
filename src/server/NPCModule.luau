-- ============================================
-- NPCModule.luau  —  Minecraft スタイルNPC
-- ============================================

local NPCModule  = {}
local Players    = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameData  = require(ReplicatedStorage.Shared.GameData)
local Constants = require(ReplicatedStorage.Shared.Constants)
local Utils     = require(ReplicatedStorage.Shared.Utils)

local npcFolder = nil
local aiConns   = {}

-- ============================================
-- ブロック生成ヘルパー
-- ============================================
local function block(model, name, size, color3, cf)
	local p = Instance.new("Part")
	p.Name     = name
	p.Size     = size
	p.Color    = color3
	p.Material = Enum.Material.SmoothPlastic
	p.CFrame   = cf
	p.Anchored = false
	p.Parent   = model
	return p
end

local function weld(a, b)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a; w.Part1 = b; w.Parent = a
end

-- ============================================
-- Minecraft スタイルモデル生成
-- ============================================
local function makeNPCModel(data, parent)
	local model = Instance.new("Model")
	model.Name  = data.name
	model.Parent = parent

	-- スポーン位置
	local spawnPos = data.guardPos
		or (data.patrolPath and data.patrolPath[1])
		or Vector3.new(0, 3, 0)

	-- 勢力別カラー（Minecraft pixel art パレット）
	local headSkin, shirtCol, pantsCol, shoeCol

	if data.faction == 1 then        -- 警察（NYPD ブルー）
		headSkin = Color3.fromRGB(255, 213, 170)
		shirtCol = Color3.fromRGB(34, 71, 163)
		pantsCol = Color3.fromRGB(20, 42, 100)
		shoeCol  = Color3.fromRGB(30, 30, 30)
	elseif data.faction == 2 then    -- たんけんか（カーキのサファリ服）
		headSkin = Color3.fromRGB(235, 195, 150)
		shirtCol = Color3.fromRGB(196, 170, 110)
		pantsCol = Color3.fromRGB(110, 85, 55)
		shoeCol  = Color3.fromRGB(70, 45, 25)
	else                             -- 市民（カジュアル）
		headSkin = Color3.fromRGB(240, 200, 160)
		shirtCol = Color3.fromRGB(180, 100, 60)
		pantsCol = Color3.fromRGB(70, 55, 40)
		shoeCol  = Color3.fromRGB(40, 30, 20)
	end

	-- ============================================
	-- 各パーツ（Minecraft比率: 1px = 0.25 stud × 4x拡大）
	-- Head 8x8x8px → 2x2x2 studs
	-- Body 8x12x4px → 2x3x1 studs
	-- Arm  4x12x4px → 1x3x1 studs
	-- Leg  4x12x4px → 1x3x1 studs
	-- ============================================
	local S = Constants.NPC.SCALE  -- スケール係数（Constants で一元管理）

	local bodyH  = 3 * S
	local headS  = 2 * S
	local armW   = 1 * S
	local armH   = 3 * S
	local legW   = 1 * S
	local legH   = 3 * S
	local bodyW  = 2 * S
	local bodyD  = 1 * S

	-- 胴体（HumanoidRootPart）
	local torso = block(model, "HumanoidRootPart",
		Vector3.new(bodyW, bodyH, bodyD),
		shirtCol,
		CFrame.new(spawnPos + Vector3.new(0, legH + bodyH/2, 0)))
	model.PrimaryPart = torso

	-- 頭（正方形 = Minecraft的）
	local headCF = torso.CFrame * CFrame.new(0, bodyH/2 + headS/2, 0)
	local head = block(model, "Head", Vector3.new(headS, headS, headS), headSkin, headCF)
	weld(torso, head)

	-- 顔（SurfaceGui で pixel art 顔）
	local faceGui = Instance.new("SurfaceGui")
	faceGui.Face         = Enum.NormalId.Front
	faceGui.SizingMode   = Enum.SurfaceGuiSizingMode.FixedSize
	faceGui.CanvasSize   = Vector2.new(64, 64)
	faceGui.Parent       = head

	-- 目（左）
	local eyeL = Instance.new("Frame")
	eyeL.Position             = UDim2.new(0, 10, 0, 20)
	eyeL.Size                 = UDim2.new(0, 14, 0, 14)
	eyeL.BackgroundColor3     = Color3.fromRGB(50, 80, 200)
	eyeL.BorderSizePixel      = 0
	eyeL.Parent               = faceGui

	-- 目（右）
	local eyeR = eyeL:Clone()
	eyeR.Position             = UDim2.new(0, 40, 0, 20)
	eyeR.Parent               = faceGui

	-- 口
	local mouth = Instance.new("Frame")
	mouth.Position             = UDim2.new(0, 18, 0, 44)
	mouth.Size                 = UDim2.new(0, 28, 0, 8)
	mouth.BackgroundColor3     = Color3.fromRGB(120, 50, 30)
	mouth.BorderSizePixel      = 0
	mouth.Parent               = faceGui

	-- 低学年向け：サングラスは怖く見えるので使わない。
	-- 全員にこにこ顔（目は黒、口は笑顔の色）にする
	eyeL.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
	eyeR.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
	mouth.BackgroundColor3 = Color3.fromRGB(200, 80, 90)

	-- 帽子（警察キャップ / マフィアフェドーラ）
	if data.faction == 1 then
		-- キャップのつば
		local brim = block(model, "CapBrim",
			Vector3.new(headS + 0.6*S, 0.3*S, headS * 0.7),
			Color3.fromRGB(20, 50, 140),
			headCF * CFrame.new(0, headS/2 - 0.1*S, -headS*0.25))
		weld(torso, brim)
		-- キャップ本体
		local capTop = block(model, "CapTop",
			Vector3.new(headS - 0.2*S, 0.8*S, headS - 0.2*S),
			Color3.fromRGB(30, 65, 160),
			headCF * CFrame.new(0, headS/2 + 0.4*S, 0.05*S))
		weld(torso, capTop)
		-- バッジ（金）
		local badge = block(model, "Badge",
			Vector3.new(0.4*S, 0.4*S, 0.1),
			Color3.fromRGB(255, 215, 0),
			torso.CFrame * CFrame.new(-0.3*S, 0.5*S, -(bodyD/2 + 0.1)))
		badge.Material = Enum.Material.Neon
		weld(torso, badge)
	elseif data.faction == 2 then
		-- たんけん帽（サファリハット）
		local brim = block(model, "HatBrim",
			Vector3.new(headS + 1.0*S, 0.25*S, headS + 1.0*S),
			Color3.fromRGB(220, 195, 135),
			headCF * CFrame.new(0, headS/2 - 0.1*S, 0))
		weld(torso, brim)
		local hatTop = block(model, "HatTop",
			Vector3.new(headS - 0.1*S, 0.8*S, headS - 0.1*S),
			Color3.fromRGB(210, 185, 125),
			headCF * CFrame.new(0, headS/2 + 0.4*S, 0))
		weld(torso, hatTop)
		-- みどりのスカーフ
		local scarf = block(model, "Scarf",
			Vector3.new(bodyW + 0.1, 0.4*S, bodyD + 0.1),
			Color3.fromRGB(60, 170, 90),
			torso.CFrame * CFrame.new(0, bodyH/2 - 0.2*S, 0))
		weld(torso, scarf)
		-- リュック
		local pack = block(model, "Backpack",
			Vector3.new(bodyW * 0.8, bodyH * 0.6, 0.6*S),
			Color3.fromRGB(230, 120, 40),
			torso.CFrame * CFrame.new(0, 0.1*S, bodyD/2 + 0.3*S))
		weld(torso, pack)
	end

	-- 左腕
	local lArmCF = torso.CFrame * CFrame.new(-(bodyW/2 + armW/2), 0, 0)
	local lArm = block(model, "LeftArm", Vector3.new(armW, armH, bodyD), shirtCol, lArmCF)
	weld(torso, lArm)

	-- 右腕
	local rArmCF = torso.CFrame * CFrame.new(bodyW/2 + armW/2, 0, 0)
	local rArm = block(model, "RightArm", Vector3.new(armW, armH, bodyD), shirtCol, rArmCF)
	weld(torso, rArm)

	-- 左脚
	local lLegCF = torso.CFrame * CFrame.new(-legW/2, -(bodyH/2 + legH/2), 0)
	local lLeg = block(model, "LeftLeg", Vector3.new(legW, legH, bodyD), pantsCol, lLegCF)
	weld(torso, lLeg)

	-- 右脚
	local rLegCF = torso.CFrame * CFrame.new(legW/2, -(bodyH/2 + legH/2), 0)
	local rLeg = block(model, "RightLeg", Vector3.new(legW, legH, bodyD), pantsCol, rLegCF)
	weld(torso, rLeg)

	-- 靴（左右）
	local shoeSize = Vector3.new(legW + 0.2*S, 0.5*S, bodyD + 0.6*S)
	local lShoe = block(model, "LeftShoe", shoeSize, shoeCol,
		lLegCF * CFrame.new(0, -(legH/2 + 0.25*S), 0.2*S))
	weld(torso, lShoe)
	local rShoe = block(model, "RightShoe", shoeSize, shoeCol,
		rLegCF * CFrame.new(0, -(legH/2 + 0.25*S), 0.2*S))
	weld(torso, rShoe)

	-- ============================================
	-- パーツ最適化
	-- 装飾パーツは当たり判定も影も不要。
	-- NPC 1体あたり12パーツ × 10体 = 120パーツの物理・影計算を削減する
	-- ============================================
	for _, part in ipairs(model:GetChildren()) do
		if part:IsA("BasePart") then
			part.CastShadow = false
			if part.Name ~= "HumanoidRootPart" then
				part.CanCollide = false
				part.CanQuery   = false   -- Raycast の対象から外す
				part.CanTouch   = false   -- Touched イベントを発火させない
				part.Massless   = true    -- 移動時の物理負荷を下げる
			end
		end
	end

	-- Humanoid
	local hum = Instance.new("Humanoid")
	hum.MaxHealth = 100; hum.Health = 100
	hum.WalkSpeed = data.speed or 10
	hum.HipHeight = legH + bodyH/2  -- 地面→足底→胴体中心までの正確な距離
	hum.Parent    = model

	-- 名前タグ（BillboardGui）
	local nameColor = data.faction == 1 and Color3.fromRGB(80,160,255)
		or data.faction == 2 and Color3.fromRGB(255,60,60)
		or Color3.fromRGB(200,200,200)

	local bill = Instance.new("BillboardGui")
	bill.Size        = UDim2.new(0, 180, 0, 40)
	bill.StudsOffset = Vector3.new(0, headS/2 + 1.5, 0)
	bill.MaxDistance = Constants.Label.NPC_DIST
	bill.Parent      = head
	local nl = Instance.new("TextLabel")
	nl.Size                   = UDim2.new(1,0,1,0)
	nl.BackgroundTransparency = 1
	nl.Text                   = data.name
	nl.TextColor3             = nameColor
	nl.TextScaled             = true
	nl.Font                   = Enum.Font.GothamBold
	nl.Parent                 = bill

	return model
end

-- ============================================
-- 巡回 AI
--
-- 【修正】旧実装は RunService.Heartbeat（毎フレーム60fps）で
--   ・humanoid:MoveTo() を毎フレーム呼んでいた
--     → MoveTo は呼ぶたびに経路を再計算するため、毎フレーム呼ぶと
--       NPCが実質その場で足踏みし、CPUだけ食う状態だった（10体で600回/秒）
--   ・全NPC × 全プレイヤーの距離計算も毎フレーム行っていた
--
--   → 0.4秒間隔のループに変更し、MoveTo は「目標が変わった時だけ」呼ぶ。
--     さらに遠くのNPCはAIを休止させる（距離カリング）。
-- ============================================
local function setupPatrolAI(model, npcData)
	local path = npcData.patrolPath
	if not path or #path == 0 then return end

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root     = model.PrimaryPart
	if not humanoid or not root then return end

	local idx     = 1
	local running = true

	-- モデルが消えたらループを止める（接続の取りこぼしを防ぐ）
	local destroyConn = model.AncestryChanged:Connect(function(_, parent)
		if not parent then running = false end
	end)
	table.insert(aiConns, destroyConn)

	task.spawn(function()
		-- NPCごとに開始位相をずらし、全個体が同じフレームで
		-- 一斉に計算するのを防ぐ（フレームスパイク対策）
		task.wait(math.random() * Constants.NPC.AI_INTERVAL)

		local lastTarget = nil

		while running do
			task.wait(Constants.NPC.AI_INTERVAL)
			if not model.Parent then break end

			local myPos = root.Position

			-- 距離カリング：近くに誰もいなければ動かさない
			local nearestDist = math.huge
			local nearestPlayer = nil
			for _, player in ipairs(Players:GetPlayers()) do
				local pr = Utils.getRoot(player)
				if pr then
					local d = Utils.distanceXZ(myPos, pr.Position)
					if d < nearestDist then
						nearestDist   = d
						nearestPlayer = player
					end
				end
			end
			if nearestDist > Constants.NPC.MAX_RENDER_DIST then
				continue
			end

			-- 巡回：到達したら次のポイントへ
			local target = path[idx]
			if Utils.distanceXZ(myPos, target) < Constants.NPC.ARRIVE_DIST then
				idx = (idx % #path) + 1
				target = path[idx]
			end

			-- MoveTo は目標が変わった時だけ呼ぶ
			if target ~= lastTarget then
				humanoid:MoveTo(target)
				lastTarget = target
			end

			-- 警察NPCのプレイヤー検知
			if npcData.faction == 1 and (npcData.detectionR or 0) > 0
				and nearestPlayer and nearestDist < npcData.detectionR then
				model:SetAttribute("DetectedPlayer", nearestPlayer.Name)
			else
				model:SetAttribute("DetectedPlayer", nil)
			end
		end
	end)
end

-- ============================================
-- 全NPC生成
-- ============================================
function NPCModule.spawnAll(parent)
	npcFolder = Instance.new("Folder")
	npcFolder.Name   = "NPCs"
	npcFolder.Parent = parent

	for _, npcData in ipairs(GameData.NPCs) do
		local model = makeNPCModel(npcData, npcFolder)
		if npcData.task == "patrol" then
			setupPatrolAI(model, npcData)
		end
	end
	print("👮 NPC " .. #GameData.NPCs .. " 体スポーン完了 (Minecraft style)")
end

function NPCModule.clearAll()
	-- モデルを先に消すことで AI ループの running フラグが折れる
	if npcFolder then npcFolder:Destroy(); npcFolder = nil end
	for _, conn in ipairs(aiConns) do
		if conn.Connected then conn:Disconnect() end
	end
	aiConns = {}
end

return NPCModule
