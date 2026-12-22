-- ============================================
-- init.server.luau
-- 役割：サービス起動・Remote定義・全モジュールの配線
--
-- 【対象】小学校低学年（6〜9歳）
--   通貨は ⭐スター。拾う／ミッション／ログインで増え、ペットに使う。
--   ころんでも何も失わない。
--
-- 【維持している仕組み】
--   ・DataModule による永続化（セーフモード・オートセーブ・終了時保存）
--   ・全 Remote の型検証とレート制限
--   ・報酬計算・購入判定はすべてサーバー側（クライアントは信じない）
-- ============================================

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameData  = require(ReplicatedStorage.Shared.GameData)
local Constants = require(ReplicatedStorage.Shared.Constants)
local Utils     = require(ReplicatedStorage.Shared.Utils)

local DataModule        = require(script.DataModule)
local FactionModule     = require(script.FactionModule)
local MapModule         = require(script.MapModule)
local NPCModule         = require(script.NPCModule)
local MissionModule     = require(script.MissionModule)
local ProgressionModule = require(script.ProgressionModule)
local CollectModule     = require(script.CollectModule)
local PetModule         = require(script.PetModule)

-- ============================================
-- Remote 定義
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

-- クライアント → サーバー
local joinFactionEvent   = makeEvent("JoinFaction")
local startMissionEvent  = makeEvent("StartMission")
local abortMissionEvent  = makeEvent("AbortMission")
local tutorialDoneEvent  = makeEvent("TutorialDone")
local buyPetEvent        = makeEvent("BuyPet")
local equipPetEvent      = makeEvent("EquipPet")

-- サーバー → クライアント
local updateUIEvent      = makeEvent("UpdateUI")
local notifyEvent        = makeEvent("Notify")
local moneyEvent         = makeEvent("MoneyUpdate")
local missionStartEvent  = makeEvent("MissionStart")
local missionUpdateEvent = makeEvent("MissionUpdate")
local missionEndEvent    = makeEvent("MissionEnd")
local wantedEvent        = makeEvent("WantedUpdate")   -- 互換のため残す（低学年版では未使用）
local achievementEvent   = makeEvent("AchievementUnlocked")
local levelEvent         = makeEvent("LevelUpdate")
local sfxEvent           = makeEvent("SFX")

-- 双方向
local getPlayerDataFunc  = makeFunction("GetPlayerData")

-- ============================================
-- レート制限（Exploit対策）
-- ============================================
local rateBuckets = {}

local function passRateLimit(player)
	local id  = player.UserId
	local now = os.clock()
	local b   = rateBuckets[id]

	if not b or now - b.windowStart >= Constants.Net.RATE_LIMIT_WINDOW then
		rateBuckets[id] = { windowStart = now, count = 1 }
		return true
	end

	b.count += 1
	if b.count > Constants.Net.RATE_LIMIT_MAX then
		warn(string.format("[Security] %s のRemote呼び出しが上限を超えました (%d回/秒)",
			player.Name, b.count))
		return false
	end
	return true
end

-- ============================================
-- 実績の判定と付与
-- ⭐が増えたとき・ペットを手に入れたときなど、どこからでも呼べるようにまとめる
-- ============================================
local function grantAchievements(player, data)
	local unlocked = ProgressionModule.checkAchievements(data)
	for _, a in ipairs(unlocked) do
		data.money += a.reward
		DataModule.markDirty(player)
		achievementEvent:FireClient(player, { name = a.name, desc = a.desc, reward = a.reward })
		moneyEvent:FireClient(player, data.money, a.reward, "achievement")
		sfxEvent:FireClient(player, "mission_done")
	end
end

-- ============================================
-- ⭐の増減（整数のみ・変化があったときだけ送信）
-- ============================================
local function addMoney(player, amount, source)
	local data = DataModule.get(player)
	if not data then return end

	local delta = math.floor(amount)
	if delta == 0 then return end

	data.money = math.max(0, data.money + delta)
	if delta > 0 then
		data.stats.totalEarned += delta
	end
	DataModule.markDirty(player)

	moneyEvent:FireClient(player, data.money, delta, source)
	grantAchievements(player, data)
end

-- ============================================
-- XP / レベル
-- ============================================
local function addXP(player, amount)
	local data = DataModule.get(player)
	if not data then return end

	local before = ProgressionModule.getLevelInfo(data).level
	data.xp += math.floor(amount)
	DataModule.markDirty(player)

	local info = ProgressionModule.getLevelInfo(data)
	levelEvent:FireClient(player, info)

	if info.level > before then
		notifyEvent:FireClient(player,
			string.format("🎉 レベル %d に なった！", info.level), "success")
		sfxEvent:FireClient(player, "levelup")
		grantAchievements(player, data)
	end
end

-- ============================================
-- ペットの状態をクライアントへ送る
-- ============================================
local function petStatePayload(data)
	local owned = {}
	for id, has in pairs(data.pets or {}) do
		if has then table.insert(owned, id) end
	end
	return { type = "pets", owned = owned, equipped = data.equippedPet or "" }
end

local function sendPetState(player)
	local data = DataModule.get(player)
	if data then updateUIEvent:FireClient(player, petStatePayload(data)) end
end

-- ============================================
-- きょうの もくひょう：達成していたら⭐を渡し、進み具合を送る
-- ⭐を拾ったとき・ミッションをクリアしたときに呼ぶ
-- ============================================
local function updateDaily(player)
	local data = DataModule.get(player)
	if not data then return end

	for _, goalName in ipairs(ProgressionModule.checkDailyGoals(data)) do
		DataModule.markDirty(player)
		notifyEvent:FireClient(player, string.format("🎯 きょうの もくひょう たっせい！「%s」 %s",
			goalName, Utils.formatStars(Constants.Daily.GOAL_REWARD)), "success")
		sfxEvent:FireClient(player, "levelup")
		addMoney(player, Constants.Daily.GOAL_REWARD, "daily_goal")
	end

	updateUIEvent:FireClient(player, ProgressionModule.dailyState(data))
end

-- ============================================
-- 勢力参加・リスポーン時に送る HUD 一式
-- ============================================
local function hudPayload(data, needTutorial)
	return {
		type         = "factionJoined",
		factionId    = data.factionId,
		money        = data.money,
		missions     = MissionModule.getAvailable(data.factionId),
		level        = ProgressionModule.getLevelInfo(data),
		wanted       = 0,
		stats        = data.stats,
		needTutorial = needTutorial,
		pets         = petStatePayload(data),
		daily        = ProgressionModule.dailyState(data),
	}
end

-- ============================================
-- MissionModule への依存注入
-- ============================================
MissionModule.init({
	missionStartEvent  = missionStartEvent,
	missionUpdateEvent = missionUpdateEvent,
	missionEndEvent    = missionEndEvent,

	addMoney   = addMoney,
	addXP      = addXP,
	getData    = DataModule.get,
	markDirty  = DataModule.markDirty,

	getPlayerByUserId = function(userId)
		return Players:GetPlayerByUserId(userId)
	end,

	calcReward = function(player, mission)
		local data = DataModule.get(player)
		if not data then return mission.reward, 1, "" end
		return ProgressionModule.calcReward(player.UserId, data, mission)
	end,

	onMissionComplete = function(player, mission)
		sfxEvent:FireClient(player, "mission_done")
		updateDaily(player)

		-- ミッション一覧を再送して次の受注を促す（テンポ維持）
		local data = DataModule.get(player)
		if data then
			updateUIEvent:FireClient(player, {
				type     = "missionList",
				missions = MissionModule.getAvailable(data.factionId),
				combo    = ProgressionModule.getCombo(player.UserId),
			})
		end
	end,
})

-- ============================================
-- まちの まんなかに立たせる（最初のミッションの方を向く）
-- 友だちと重ならないよう、少しだけ場所をずらす
-- ============================================
local function placeInTown(root, faction)
	local pos  = faction.spawnPos + Vector3.new(math.random(-20, 20) / 10, 0, math.random(-15, 15) / 10)
	local look = Vector3.new(faction.lookAt.X, pos.Y, faction.lookAt.Z)
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = CFrame.lookAt(pos, look)
end

-- ============================================
-- なかま（勢力）を えらぶ・かえる
-- かえても ⭐・ペット・レベルは そのまま
-- ============================================
joinFactionEvent.OnServerEvent:Connect(function(player, factionId)
	if not passRateLimit(player) then return end

	local id = Utils.toSafeNumber(factionId, 1, 3, nil)
	if not id or id % 1 ~= 0 then return end

	local data = DataModule.get(player)
	if not data then return end

	if data.factionId == id then return end   -- 同じ なかまなら何もしない

	local faction = GameData.Factions[id]
	if not faction then return end

	-- べつの なかまに かえるときは、いまのミッションを終わらせてから
	if data.factionId ~= 0 then
		MissionModule.abort(player, "なかまを かえたよ")
		FactionModule.removeMember(data.factionId, player)
	end

	data.factionId = id
	DataModule.markDirty(player)
	FactionModule.addMember(id, player)

	local root = Utils.getRoot(player)
	if root then placeInTown(root, faction) end

	updateUIEvent:FireClient(player, hudPayload(data, not data.tutorialDone))

	notifyEvent:FireClient(player,
		faction.emoji .. " 「" .. faction.name .. "」に なったよ！", "success")
	sfxEvent:FireClient(player, "join")
end)

-- ============================================
-- ミッション開始
-- ============================================
startMissionEvent.OnServerEvent:Connect(function(player, missionId)
	if not passRateLimit(player) then return end

	local id = Utils.toSafeString(missionId, 48)
	if not id then return end

	local data = DataModule.get(player)
	if not data or data.factionId == 0 then return end

	local ok, msg = MissionModule.startMission(player, id, data.factionId)
	notifyEvent:FireClient(player, msg, ok and "success" or "warn")
	if ok then sfxEvent:FireClient(player, "mission_start") end
end)

abortMissionEvent.OnServerEvent:Connect(function(player)
	if not passRateLimit(player) then return end
	MissionModule.abort(player, "やめたよ")
end)

tutorialDoneEvent.OnServerEvent:Connect(function(player)
	if not passRateLimit(player) then return end
	local data = DataModule.get(player)
	if not data or data.tutorialDone then return end
	data.tutorialDone = true
	DataModule.markDirty(player)
end)

-- ============================================
-- ペットを かう
-- 値段の判定・⭐の引き落としはサーバーだけで行う
-- ============================================
buyPetEvent.OnServerEvent:Connect(function(player, petId)
	if not passRateLimit(player) then return end

	local id = Utils.toSafeString(petId, 24)
	local pet = id and GameData.PetById[id]
	if not pet then return end

	local data = DataModule.get(player)
	if not data or data.factionId == 0 then return end

	-- もう持っているなら「つれていく」と同じ扱い
	if data.pets[id] then
		data.equippedPet = id
		DataModule.markDirty(player)
		PetModule.spawn(player, id)
		sendPetState(player)
		return
	end

	if data.money < pet.price then
		notifyEvent:FireClient(player,
			string.format("⭐が あと %d こ たりないよ！", pet.price - data.money), "warn")
		return
	end

	-- 引き落とし → 付与 → 連れていく
	addMoney(player, -pet.price, "pet")
	data.pets[id]    = true
	data.equippedPet = id
	DataModule.markDirty(player)

	PetModule.spawn(player, id)
	sendPetState(player)

	notifyEvent:FireClient(player,
		string.format("%s %s が なかまに なった！", pet.emoji, pet.name), "success")
	sfxEvent:FireClient(player, "levelup")

	grantAchievements(player, data)
end)

-- ============================================
-- ペットを つれていく（持っているものの入れ替え）
-- ============================================
equipPetEvent.OnServerEvent:Connect(function(player, petId)
	if not passRateLimit(player) then return end

	local id = Utils.toSafeString(petId, 24)
	if not id then return end

	local data = DataModule.get(player)
	if not data or not data.pets[id] then return end

	data.equippedPet = id
	DataModule.markDirty(player)
	PetModule.spawn(player, id)
	sendPetState(player)
end)

-- ============================================
-- プレイヤーデータ取得（必要な値だけ詰め直して返す）
-- ============================================
getPlayerDataFunc.OnServerInvoke = function(player)
	local data = DataModule.get(player)
	if not data then return nil end
	return {
		factionId   = data.factionId,
		money       = data.money,
		wantedLevel = data.wantedLevel,
		level       = ProgressionModule.getLevelInfo(data),
		stats       = Utils.shallowCopy(data.stats),
		daily       = Utils.shallowCopy(data.daily),
		pets        = Utils.shallowCopy(data.pets),
		equippedPet = data.equippedPet,
	}
end

-- ============================================
-- プレイヤー参加
-- ============================================
local joined = setmetatable({}, { __mode = "k" })   -- 二重に処理しないための印

local function onPlayerAdded(player)
	if joined[player] then return end
	joined[player] = true

	local data, safeMode = DataModule.load(player)

	if not player.Parent then
		DataModule.release(player)
		return
	end

	if safeMode then
		notifyEvent:FireClient(player,
			"⚠️ データが よみこめなかったよ。きょうの きろくは のこらないよ", "danger")
	end

	local claimed, amount, streak = ProgressionModule.processLogin(data)
	DataModule.markDirty(player)

	local function onCharacter(character)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if not humanoid then return end

		humanoid.MaxHealth = GameData.PLAYER_MAX_HP
		humanoid.Health    = GameData.PLAYER_MAX_HP
		humanoid.WalkSpeed = Constants.Player.WALK_SPEED

		task.wait(1.5)

		if not player.Parent then return end
		local d = DataModule.get(player)
		if not d then return end

		if d.factionId == 0 then
			updateUIEvent:FireClient(player, { type = "showFactionSelect" })
		else
			local faction = GameData.Factions[d.factionId]
			local root = character:FindFirstChild("HumanoidRootPart")
			if faction and root then placeInTown(root, faction) end
			-- 復帰時はチュートリアルを出さない
			updateUIEvent:FireClient(player, hudPayload(d, false))
		end

		-- 連れているペットを呼び戻す
		if d.equippedPet ~= "" and d.pets[d.equippedPet] then
			task.delay(0.5, function()
				if player.Parent and player.Character == character then
					PetModule.spawn(player, d.equippedPet)
				end
			end)
		end

		-- ログインボーナス（1回だけ）
		if claimed then
			claimed = false
			addMoney(player, amount, "daily")
			notifyEvent:FireClient(player, string.format(
				"🎁 ログインボーナス %dにちめ！ %s", streak, Utils.formatStars(amount)), "success")
			sfxEvent:FireClient(player, "money")
		end

		humanoid.Died:Connect(function()
			MissionModule.abort(player, "ころんじゃった")
			ProgressionModule.resetCombo(player.UserId)
			-- 低学年向け：何も失わない。やさしい言葉だけ出す
			notifyEvent:FireClient(player, "😵 あいたた！ だいじょうぶ、もういっかい！", "warn")
			sfxEvent:FireClient(player, "death")
		end)
	end

	-- DataModule.load() の yield 中にスポーン済みの場合に備えて手動でも1回呼ぶ
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
-- この処理をつなぐ前に入室していた人も取りこぼさない
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

-- ============================================
-- プレイヤー退出
-- ============================================
Players.PlayerRemoving:Connect(function(player)
	local data = DataModule.get(player)
	if data and data.factionId ~= 0 then
		FactionModule.removeMember(data.factionId, player)
	end

	MissionModule.cleanup(player.UserId)
	ProgressionModule.cleanup(player.UserId)
	PetModule.cleanup(player.UserId)
	rateBuckets[player.UserId] = nil

	DataModule.release(player)
end)

-- ============================================
-- 起動
-- ============================================
print("🌃 ネオンタウン サーバー起動…")

DataModule.startAutosave()
DataModule.bindToClose()

MapModule.buildMap(workspace)
NPCModule.spawnAll(workspace)

-- ⭐スター：拾ったら +1、XPも少し入る
CollectModule.init(workspace, {
	onCollect = function(player)
		local data = DataModule.get(player)
		if not data or data.factionId == 0 then return end
		data.stats.starsCollected = (data.stats.starsCollected or 0) + 1
		data.daily.starsToday     = (data.daily.starsToday or 0) + 1
		addMoney(player, Constants.Collect.STAR_VALUE, "star")
		addXP(player, Constants.Progression.XP_PER_STAR)
		sfxEvent:FireClient(player, "money")
		updateDaily(player)
	end,
})

-- ============================================
-- ペットが まわりの⭐を ひろってくれる
-- 0.5秒ごとに、ペットを連れている人の周り（ペットごとの半径）を調べる。
-- 位置はサーバーが持っているキャラクター座標を使う。
-- ============================================
task.spawn(function()
	while true do
		task.wait(0.5)
		for _, player in ipairs(Players:GetPlayers()) do
			local data = DataModule.get(player)
			if data and data.factionId ~= 0 and data.equippedPet ~= "" then
				local pet  = GameData.PetById[data.equippedPet]
				local root = Utils.getRoot(player)
				if pet and pet.magnet and root and data.pets[data.equippedPet] then
					CollectModule.collectNear(player, root.Position, pet.magnet)
				end
			end
		end
	end
end)

print("✅ マップ・NPC・スター 生成完了")
