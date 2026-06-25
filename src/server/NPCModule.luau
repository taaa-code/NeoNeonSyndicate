-- ============================================
-- NPCModule.luau  —  Minecraft スタイルNPC
-- ============================================

local NPCModule  = {}
local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")
local GameData   = require(game:GetService("ReplicatedStorage").Shared.GameData)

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
	elseif data.faction == 2 then    -- マフィア（ブラックスーツ）
		headSkin = Color3.fromRGB(200, 160, 120)
		shirtCol = Color3.fromRGB(22, 22, 22)
		pantsCol = Color3.fromRGB(10, 10, 10)
		shoeCol  = Color3.fromRGB(20, 10, 5)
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
	local S = 1.5  -- スケール係数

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

	-- 警察 → サングラス
	if data.faction == 1 then
		eyeL.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		eyeR.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		local bridge = Instance.new("Frame")
		bridge.Position           = UDim2.new(0, 24, 0, 24)
		bridge.Size               = UDim2.new(0, 16, 0, 4)
		bridge.BackgroundColor3   = Color3.fromRGB(0, 0, 0)
		bridge.BorderSizePixel    = 0
		bridge.Parent             = faceGui
	end

	-- マフィア → サングラス（暗め）
	if data.faction == 2 then
		eyeL.BackgroundColor3 = Color3.fromRGB(10, 10, 10)
		eyeR.BackgroundColor3 = Color3.fromRGB(10, 10, 10)
	end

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
		-- フェドーラブリム
		local brim = block(model, "FedoraBrim",
			Vector3.new(headS + 1.2*S, 0.3*S, headS + 1.0*S),
			Color3.fromRGB(15, 15, 15),
			headCF * CFrame.new(0, headS/2 - 0.15*S, 0))
		weld(torso, brim)
		-- フェドーラトップ
		local fedTop = block(model, "FedoraTop",
			Vector3.new(headS - 0.2*S, 1.2*S, headS - 0.2*S),
			Color3.fromRGB(20, 20, 20),
			headCF * CFrame.new(0, headS/2 + 0.6*S, 0))
		weld(torso, fedTop)
		-- ネクタイ
		local tie = block(model, "Tie",
			Vector3.new(0.3*S, bodyH * 0.6, 0.1),
			Color3.fromRGB(180, 0, 0),
			torso.CFrame * CFrame.new(0, 0, -(bodyD/2 + 0.05)))
		weld(torso, tie)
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

	-- Humanoid
	local hum = Instance.new("Humanoid")
	hum.MaxHealth = 100; hum.Health = 100
	hum.WalkSpeed = data.speed or 10
	hum.HipHeight = (legH + bodyH/2)
	hum.Parent    = model

	-- 名前タグ（BillboardGui）
	local nameColor = data.faction == 1 and Color3.fromRGB(80,160,255)
		or data.faction == 2 and Color3.fromRGB(255,60,60)
		or Color3.fromRGB(200,200,200)

	local bill = Instance.new("BillboardGui")
	bill.Size        = UDim2.new(0, 180, 0, 40)
	bill.StudsOffset = Vector3.new(0, headS/2 + 1.5, 0)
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
-- ============================================
local function setupPatrolAI(model, npcData)
	local path = npcData.patrolPath
	if not path or #path == 0 then return end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root     = model.PrimaryPart
	if not humanoid or not root then return end

	local idx  = 1
	local conn
	conn = RunService.Heartbeat:Connect(function()
		if not model or not model.Parent then conn:Disconnect(); return end
		local target = path[idx]
		local dist   = (root.Position - Vector3.new(target.X, root.Position.Y, target.Z)).Magnitude
		if dist < 3 then
			idx = (idx % #path) + 1
		else
			humanoid:MoveTo(target)
		end

		if npcData.faction == 1 and npcData.detectionR > 0 then
			for _, player in ipairs(Players:GetPlayers()) do
				local char = player.Character
				if char then
					local pr = char:FindFirstChild("HumanoidRootPart")
					if pr and (root.Position - pr.Position).Magnitude < npcData.detectionR then
						model:SetAttribute("DetectedPlayer", player.Name)
					end
				end
			end
		end
	end)
	table.insert(aiConns, conn)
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
	for _, conn in ipairs(aiConns) do conn:Disconnect() end
	aiConns = {}
	if npcFolder then npcFolder:Destroy() end
end

return NPCModule
