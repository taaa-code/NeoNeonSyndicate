-- ============================================
-- init.server.luau
-- ============================================

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")

local GameData       = require(ReplicatedStorage.Shared.GameData)
local FactionModule  = require(script.FactionModule)
local MapModule      = require(script.MapModule)
local NPCModule      = require(script.NPCModule)
local MissionModule  = require(script.MissionModule)
local EconomyModule  = require(script.EconomyModule)

-- ============================================
-- RemoteEvent / RemoteFunction 作成
-- ============================================
local remotes = Instance.new("Folder")
remotes.Name   = "Remotes"
remotes.Parent = ReplicatedStorage

local function makeEvent(name)
	local e = Instance.new("RemoteEvent")
	e.Name = name; e.Parent = remotes
	return e
end
local function makeFunction(name)
	local f = Instance.new("RemoteFunction")
	f.Name = name; f.Parent = remotes
	return f
end

local joinFactionEvent   = makeEvent("JoinFaction")
local updateUIEvent      = makeEvent("UpdateUI")
local notifyEvent        = makeEvent("Notify")
local gameOverEvent      = makeEvent("GameOver")
local missionStartEvent  = makeEvent("MissionStart")
local missionUpdateEvent = makeEvent("MissionUpdate")
local missionEndEvent    = makeEvent("MissionEnd")
local startMissionEvent  = makeEvent("StartMission")
local crimeEvent         = makeEvent("CrimeCommitted")
local arrestEvent        = makeEvent("Arrest")
local damageEvent        = makeEvent("Damage")
local territoryEvent     = makeEvent("TerritoryUpdate")
local moneyEvent         = makeEvent("MoneyUpdate")
local sfxEvent           = makeEvent("SFX")
local getPlayerDataFunc  = makeFunction("GetPlayerData")

-- ============================================
-- プレイヤーデータ
-- ============================================
local playerData = {}

local function initPlayerData(player)
	playerData[player.UserId] = {
		factionId     = 0,
		money         = 0,
		wantedLevel   = 0,
		activeMission = nil,
		isArrested    = false,
	}
end

local function getPlayerFaction(player)
	local d = playerData[player.UserId]
	return d and d.factionId or 0
end

local function addMoney(player, amount)
	local d = playerData[player.UserId]
	if not d then return end
	d.money = math.max(0, d.money + amount)
	moneyEvent:FireClient(player, d.money)
end

-- ============================================
-- 勢力参加
-- ============================================
joinFactionEvent.OnServerEvent:Connect(function(player, factionId)
	local data = playerData[player.UserId]
	if not data then return end
	if data.factionId ~= 0 then
		notifyEvent:FireClient(player, "既に勢力に参加しています", "warn")
		return
	end
	local faction = GameData.Factions[factionId]
	if not faction then return end

	data.factionId = factionId
	data.money     = faction.startMoney
	FactionModule.addMember(factionId, player)

	local character = player.Character
	if character then
		local root = character:FindFirstChild("HumanoidRootPart")
		if root then
			root.CFrame = CFrame.new(faction.spawnPos + Vector3.new(0, 3, 0))
		end
	end

	updateUIEvent:FireClient(player, {
		type      = "factionJoined",
		factionId = factionId,
		money     = data.money,
		missions  = MissionModule.getAvailable(factionId),
	})

	notifyEvent:FireClient(player,
		faction.emoji .. " 「" .. faction.name .. "」に加入しました！", "success")
	sfxEvent:FireClient(player, "join")

	print(player.Name .. " が " .. faction.name .. " に参加")
end)

-- ============================================
-- ミッション開始リクエスト（ここに置く = addMoneyが定義済み）
-- ============================================
startMissionEvent.OnServerEvent:Connect(function(player, missionId)
	local data = playerData[player.UserId]
	if not data or data.factionId == 0 then return end
	local ok, msg = MissionModule.startMission(
		player, missionId, missionStartEvent, missionUpdateEvent, addMoney)
	notifyEvent:FireClient(player, msg, ok and "success" or "warn")
	if ok then sfxEvent:FireClient(player, "mission_start") end
end)

-- ============================================
-- プレイヤーデータ取得
-- ============================================
getPlayerDataFunc.OnServerInvoke = function(player)
	return playerData[player.UserId]
end

-- ============================================
-- プレイヤー参加・退出
-- ============================================
Players.PlayerAdded:Connect(function(player)
	initPlayerData(player)

	player.CharacterAdded:Connect(function(character)
		local data = playerData[player.UserId]
		if not data then return end

		local humanoid = character:WaitForChild("Humanoid")
		humanoid.MaxHealth = GameData.PLAYER_MAX_HP
		humanoid.Health    = GameData.PLAYER_MAX_HP

		task.wait(1.5)
		if data.factionId == 0 then
			updateUIEvent:FireClient(player, { type = "showFactionSelect" })
		else
			local faction = GameData.Factions[data.factionId]
			if faction then
				local root = character:FindFirstChild("HumanoidRootPart")
				if root then
					root.CFrame = CFrame.new(faction.spawnPos + Vector3.new(0, 3, 0))
				end
			end
		end

		humanoid.Died:Connect(function()
			data.money = math.max(0, data.money - 5000)
			moneyEvent:FireClient(player, data.money)
			notifyEvent:FireClient(player, "💀 やられた！¥5,000 没収", "warn")
			sfxEvent:FireClient(player, "death")
		end)
	end)

	print(player.Name .. " が入室")
end)

Players.PlayerRemoving:Connect(function(player)
	local data = playerData[player.UserId]
	if data and data.factionId ~= 0 then
		FactionModule.removeMember(data.factionId, player)
	end
	playerData[player.UserId] = nil
end)

-- ============================================
-- メインゲームループ
-- ============================================
local ticker = 0
RunService.Heartbeat:Connect(function(dt)
	ticker = ticker + dt
	if ticker < 1 then return end
	ticker = 0

	for _, player in ipairs(Players:GetPlayers()) do
		local data = playerData[player.UserId]
		if not data or data.factionId == 0 then continue end

		local faction = GameData.Factions[data.factionId]
		if faction and faction.salaryPerMin > 0 then
			addMoney(player, faction.salaryPerMin / 60)
		end

		local char = player.Character
		if char then
			local root = char:FindFirstChild("HumanoidRootPart")
			if root then
				for _, territory in ipairs(GameData.Territories) do
					if territory.controlledBy == data.factionId then
						local dist = (root.Position - territory.position).Magnitude
						if dist < territory.radius then
							addMoney(player, territory.incomeBonus / 60)
						end
					end
				end
			end
		end

		if data.wantedLevel > 0 then
			data.wantedLevel = math.max(0, data.wantedLevel - (1/GameData.WANTED_DECAY))
		end
	end
end)

-- ============================================
-- 起動
-- ============================================
print("🌃 Neo Neon Syndicate サーバー起動！")
MapModule.buildMap(workspace)
NPCModule.spawnAll(workspace)
print("✅ マップ・NPC生成完了")
