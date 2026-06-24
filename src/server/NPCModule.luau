-- ============================================
-- NPCModule.luau
-- 役割：NPC生成・巡回AI・犯罪検知
-- ============================================

local NPCModule  = {}
local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")
local GameData   = require(game:GetService("ReplicatedStorage").Shared.GameData)

local npcFolder  = nil
local aiConns    = {}

-- ============================================
-- NPC モデル生成（勢力別デザイン）
-- ============================================
local function weldTo(torso, part)
	local w = Instance.new("WeldConstraint")
	w.Part0 = torso; w.Part1 = part; w.Parent = torso
end

local function makePart(model, name, size, color, cframe)
	local p = Instance.new("Part")
	p.Name     = name
	p.Size     = size
	p.Color    = color
	p.Material = Enum.Material.SmoothPlastic
	p.CFrame   = cframe
	p.Parent   = model
	return p
end

local function makeNPCModel(data, parent)
	local model = Instance.new("Model")
	model.Name  = data.name
	model.Parent = parent

	local spawnPos = data.guardPos
		or (data.patrolPath and data.patrolPath[1])
		or Vector3.new(0, 3, 0)
	local root = CFrame.new(spawnPos + Vector3.new(0, 3, 0))

	-- 勢力別カラー
	local skinColor  = Color3.fromRGB(255, 210, 180)
	local shirtColor, pantsColor, hatColor, nameColor

	if data.faction == 1 then  -- 警察
		shirtColor = Color3.fromRGB(30, 80, 160)
		pantsColor = Color3.fromRGB(15, 40, 100)
		hatColor   = Color3.fromRGB(10, 30, 90)
		nameColor  = Color3.fromRGB(80, 150, 255)
	elseif data.faction == 2 then  -- マフィア
		shirtColor = Color3.fromRGB(35, 35, 35)
		pantsColor = Color3.fromRGB(15, 15, 15)
		hatColor   = Color3.fromRGB(20, 20, 20)
		nameColor  = Color3.fromRGB(255, 80, 80)
	else  -- 市民
		shirtColor = Color3.fromRGB(150, 100, 60)
		pantsColor = Color3.fromRGB(70, 55, 40)
		hatColor   = Color3.fromRGB(0, 0, 0)
		nameColor  = Color3.fromRGB(200, 200, 200)
	end

	-- 胴体（HumanoidRootPart）
	local torso = makePart(model, "HumanoidRootPart",
		Vector3.new(2, 2, 1), shirtColor, root)
	model.PrimaryPart = torso

	-- 頭（肌色）
	local head = makePart(model, "Head",
		Vector3.new(1.5, 1.5, 1.5), skinColor, root * CFrame.new(0, 1.75, 0))
	weldTo(torso, head)

	-- 帽子（警察キャップ / マフィアフェドーラ）
	if data.faction == 1 or data.faction == 2 then
		local hatBrim = makePart(model, "HatBrim",
			Vector3.new(2.0, 0.25, 2.0), hatColor, root * CFrame.new(0, 2.7, 0))
		weldTo(torso, hatBrim)
		local hatTop = makePart(model, "HatTop",
			Vector3.new(1.6, data.faction == 1 and 0.5 or 0.9, 1.6),
			hatColor, root * CFrame.new(0, 3.0 + (data.faction == 1 and 0.25 or 0.45), 0))
		weldTo(torso, hatTop)
	end

	-- 警察：バッジ（金色）
	if data.faction == 1 then
		local badge = makePart(model, "Badge",
			Vector3.new(0.5, 0.5, 0.15), Color3.fromRGB(255, 215, 0),
			root * CFrame.new(-0.5, 0.3, -0.53))
		badge.Material  = Enum.Material.Neon
		badge.CanCollide = false
		weldTo(torso, badge)
	end

	-- マフィア：ネクタイ（赤）
	if data.faction == 2 then
		local tie = makePart(model, "Tie",
			Vector3.new(0.3, 1.5, 0.15), Color3.fromRGB(180, 10, 10),
			root * CFrame.new(0, 0.0, -0.53))
		tie.CanCollide = false
		weldTo(torso, tie)
	end

	-- 腕（左右）
	local lArm = makePart(model, "LeftArm",
		Vector3.new(0.9, 2, 0.9), shirtColor, root * CFrame.new(-1.45, 0, 0))
	weldTo(torso, lArm)
	local rArm = makePart(model, "RightArm",
		Vector3.new(0.9, 2, 0.9), shirtColor, root * CFrame.new(1.45, 0, 0))
	weldTo(torso, rArm)

	-- 手（肌色）
	local lHand = makePart(model, "LeftHand",
		Vector3.new(0.8, 0.8, 0.8), skinColor, root * CFrame.new(-1.45, -1.4, 0))
	weldTo(torso, lHand)
	local rHand = makePart(model, "RightHand",
		Vector3.new(0.8, 0.8, 0.8), skinColor, root * CFrame.new(1.45, -1.4, 0))
	weldTo(torso, rHand)

	-- 脚（左右）
	local lLeg = makePart(model, "LeftLeg",
		Vector3.new(0.9, 2, 0.9), pantsColor, root * CFrame.new(-0.55, -2, 0))
	weldTo(torso, lLeg)
	local rLeg = makePart(model, "RightLeg",
		Vector3.new(0.9, 2, 0.9), pantsColor, root * CFrame.new(0.55, -2, 0))
	weldTo(torso, rLeg)

	-- 靴
	local lShoe = makePart(model, "LeftShoe",
		Vector3.new(1.0, 0.5, 1.2), Color3.fromRGB(20,20,20),
		root * CFrame.new(-0.55, -3.25, 0.1))
	weldTo(torso, lShoe)
	local rShoe = makePart(model, "RightShoe",
		Vector3.new(1.0, 0.5, 1.2), Color3.fromRGB(20,20,20),
		root * CFrame.new(0.55, -3.25, 0.1))
	weldTo(torso, rShoe)

	-- Humanoid
	local hum = Instance.new("Humanoid")
	hum.MaxHealth = 100
	hum.Health    = 100
	hum.WalkSpeed = data.speed or 10
	hum.Parent    = model

	-- 名前ラベル
	local bill = Instance.new("BillboardGui")
	bill.Size        = UDim2.new(0, 160, 0, 36)
	bill.StudsOffset = Vector3.new(0, 5, 0)
	bill.Parent      = torso
	local nameLabel  = Instance.new("TextLabel")
	nameLabel.Size                   = UDim2.new(1, 0, 1, 0)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Text                   = data.name
	nameLabel.TextColor3             = nameColor
	nameLabel.TextScaled             = true
	nameLabel.Font                   = Enum.Font.GothamBold
	nameLabel.Parent                 = bill

	return model
end

-- ============================================
-- 巡回AIのセットアップ
-- ============================================
local function setupPatrolAI(model, npcData)
	local path      = npcData.patrolPath
	if not path or #path == 0 then return end

	local humanoid  = model:FindFirstChildOfClass("Humanoid")
	local root      = model.PrimaryPart
	if not humanoid or not root then return end

	local idx = 1
	local conn
	conn = RunService.Heartbeat:Connect(function()
		if not model or not model.Parent then
			conn:Disconnect()
			return
		end

		local target = path[idx]
		local dist   = (root.Position - Vector3.new(target.X, root.Position.Y, target.Z)).Magnitude

		if dist < 3 then
			idx = (idx % #path) + 1
		else
			humanoid:MoveTo(target)
		end

		-- 犯罪行為中のプレイヤーを検知
		if npcData.faction == 1 and npcData.detectionR > 0 then
			for _, player in ipairs(Players:GetPlayers()) do
				local char = player.Character
				if char then
					local pr = char:FindFirstChild("HumanoidRootPart")
					if pr then
						local d = (root.Position - pr.Position).Magnitude
						if d < npcData.detectionR then
							-- 検知時の処理はMissionModuleに委譲
							model:SetAttribute("DetectedPlayer", player.Name)
						end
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

	print("👮 NPC " .. #GameData.NPCs .. " 体スポーン完了")
end

-- 全AI接続解除
function NPCModule.clearAll()
	for _, conn in ipairs(aiConns) do
		conn:Disconnect()
	end
	aiConns = {}
	if npcFolder then npcFolder:Destroy() end
end

return NPCModule
