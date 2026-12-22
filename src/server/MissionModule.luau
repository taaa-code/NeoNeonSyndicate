-- ============================================
-- MissionModule.luau
-- 役割：ミッション開始・進捗判定・報酬支給
--
-- 【重要な修正】
--  旧実装では completeMission() を呼ぶコードがどこにも無く、
--  ミッションは絶対にクリアできなかった（コアループが成立していなかった）。
--  本実装で「目標」の概念を導入し、0.5秒ごとに達成判定を行う。
--
-- 目標の型
--   reach     : 1地点に到達する
--   waypoints : 複数のチェックポイントを順に回る
--   deliver   : A地点で荷を受け取り B地点へ運ぶ
--   hold      : 1地点に一定時間留まる（強盗・勤務）
-- ============================================

local MissionModule = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameData  = require(ReplicatedStorage.Shared.GameData)
local Constants = require(ReplicatedStorage.Shared.Constants)
local Utils     = require(ReplicatedStorage.Shared.Utils)

-- 進行中ミッション  [userId] = { mission, startTime, objective, ... }
local activeMissions = {}

-- 依存の注入（init.server.luau から一度だけ渡される）
-- これによりモジュールが Remote を直接知らずに済み、テスト・差し替えが容易になる
local deps = nil

function MissionModule.init(dependencies)
	deps = dependencies
	MissionModule._startTicker()
end

-- ============================================
-- ミッション定義 → 目標オブジェクトを組み立てる
-- ============================================
local function buildObjective(mission)
	if mission.type == "patrol" and mission.checkpoints then
		return {
			kind    = "waypoints",
			points  = mission.checkpoints,
			index   = 1,
			total   = #mission.checkpoints,
			texts   = mission.texts,
		}
	elseif (mission.type == "smuggle" or mission.type == "deliver") and mission.startPos and mission.endPos then
		return {
			kind      = "deliver",
			pickupPos = mission.startPos,
			dropPos   = mission.endPos,
			hasCargo  = false,
			texts     = mission.texts,
		}
	elseif mission.type == "heist" then
		return {
			kind     = "hold",
			pos      = mission.location,
			required = 8,      -- しらべる時間
			elapsed  = 0,
		}
	elseif mission.type == "work" then
		return {
			kind     = "hold",
			pos      = mission.location,
			required = 10,     -- おてつだいの時間（低学年は20秒だと飽きるので短く）
			elapsed  = 0,
		}
	else
		-- arrest など：指定地点に到達
		return {
			kind = "reach",
			pos  = mission.location or Vector3.new(0, 0, 0),
		}
	end
end

-- ============================================
-- 目標の現在地（クライアントに矢印/マーカーを出すため）
-- ============================================
local function objectiveTarget(obj)
	if obj.kind == "waypoints" then
		return obj.points[obj.index]
	elseif obj.kind == "deliver" then
		return obj.hasCargo and obj.dropPos or obj.pickupPos
	else
		return obj.pos
	end
end

-- ============================================
-- 目標の進捗テキスト
-- ============================================
local function objectiveText(obj)
	-- 低学年向け：ひらがなで「いま何をすればいいか」だけを書く
	-- ミッションに texts があれば、そのミッション専用の文章を使う
	local texts = obj.texts or {}
	if obj.kind == "waypoints" then
		return string.format(texts.step or "🎯 チェックポイント %d / %d", obj.index - 1, obj.total)
	elseif obj.kind == "deliver" then
		if obj.hasCargo then
			return texts.carry or "🎯 とどけさきへ いこう！"
		end
		return texts.pickup or "📦 まずは にもつを もらいに いこう"
	elseif obj.kind == "hold" then
		if obj.elapsed <= 0 then
			return "🎯 めじるしの そばで まっていてね"
		end
		return string.format("⏳ あと %d びょう！", math.max(0, math.ceil(obj.required - obj.elapsed)))
	else
		return "🎯 めじるしへ いこう！"
	end
end

-- ============================================
-- 目標判定（dt秒ぶんの進行）
-- 戻り値: done(完了), changed(進捗が変化した)
-- ============================================
local function stepObjective(obj, rootPos, dt)
	local R = Constants.Mission.REACH_RADIUS

	if obj.kind == "reach" then
		if Utils.distanceXZ(rootPos, obj.pos) <= R then
			return true, true
		end

	elseif obj.kind == "waypoints" then
		local target = obj.points[obj.index]
		if target and Utils.distanceXZ(rootPos, target) <= R then
			obj.index += 1
			if obj.index > obj.total then return true, true end
			return false, true
		end

	elseif obj.kind == "deliver" then
		if not obj.hasCargo then
			if Utils.distanceXZ(rootPos, obj.pickupPos) <= R then
				obj.hasCargo = true
				return false, true
			end
		else
			if Utils.distanceXZ(rootPos, obj.dropPos) <= R then
				return true, true
			end
		end

	elseif obj.kind == "hold" then
		if Utils.distanceXZ(rootPos, obj.pos) <= R then
			local before = math.floor(obj.elapsed)
			obj.elapsed += dt
			if obj.elapsed >= obj.required then return true, true end
			return false, math.floor(obj.elapsed) ~= before
		else
			-- 離れたら進捗が少しずつ戻る（緊張感を出す）
			if obj.elapsed > 0 then
				obj.elapsed = math.max(0, obj.elapsed - dt * 0.5)
				return false, true
			end
		end
	end

	return false, false
end

-- ============================================
-- ミッション開始
-- ============================================
function MissionModule.startMission(player, missionId, factionId)
	local mission = nil
	for _, m in ipairs(GameData.Missions) do
		if m.id == missionId then mission = m; break end
	end
	if not mission then return false, "ミッションが みつからないよ" end

	-- 【Exploit対策】勢力チェック
	-- 旧実装ではこれが無く、市民がマフィアの高額ミッションを受け放題だった
	if mission.faction ~= factionId then
		return false, "この ミッションは ほかの なかまの だよ"
	end

	if activeMissions[player.UserId] then
		return false, "いまの ミッションを さきに おわらせよう！"
	end

	local objective = buildObjective(mission)

	activeMissions[player.UserId] = {
		mission   = mission,
		objective = objective,
		startTime = os.clock(),
		deadline  = os.clock() + mission.timeLimit,
	}

	deps.missionStartEvent:FireClient(player, {
		id          = mission.id,
		name        = mission.name,
		description = mission.description,
		timeLimit   = mission.timeLimit,
		reward      = mission.reward,
		risk        = mission.risk,
		type        = mission.type,
		target      = objectiveTarget(objective),
		progress    = objectiveText(objective),
		prop        = mission.prop,          -- めじるしに出す見た目（なければ nil）
		carrying    = false,
	})

	return true, "🎯 スタート！ " .. mission.name
end

-- ============================================
-- ミッション成功
-- ============================================
function MissionModule.completeMission(player)
	local active = activeMissions[player.UserId]
	if not active then return end
	activeMissions[player.UserId] = nil

	local mission = active.mission

	-- 【順序が重要】
	-- 1. 報酬計算 … daily.missionsToday == 0 を見て「本日初クリア」判定をするので
	--    カウントを増やす前に呼ぶ
	-- 2. 統計を更新 … 実績判定は addMoney の中で走るため、
	--    その前に missionsCompleted を確定させておく。
	--    （旧順序だと「初仕事」実績が1回ぶん遅れて解除されていた）
	-- 3. 報酬支給 … ここで実績チェックが走る
	local reward, multiplier, bonusText = deps.calcReward(player, mission)

	local data = deps.getData(player)
	if data then
		data.stats.missionsCompleted += 1
		data.daily.missionsToday += 1
		deps.markDirty(player)
	end

	deps.addMoney(player, reward, "mission")
	deps.addXP(player, Constants.Progression.XP_PER_MISSION)

	deps.missionEndEvent:FireClient(player, {
		success    = true,
		name       = mission.name,
		reward     = reward,
		multiplier = multiplier,
		bonusText  = bonusText,
	})

	deps.onMissionComplete(player, mission)
end

-- ============================================
-- ミッション失敗
-- ============================================
function MissionModule.failMission(player, reason)
	local active = activeMissions[player.UserId]
	if not active then return end
	activeMissions[player.UserId] = nil

	local data = deps.getData(player)
	if data then
		data.stats.missionsFailed += 1
		deps.markDirty(player)
	end

	-- 【修正】旧実装は missionUpdateEvent に送っており、
	-- クライアントが購読していないため失敗UIが永久に消えなかった
	deps.missionEndEvent:FireClient(player, {
		success = false,
		name    = active.mission.name,
		reason  = reason or "ざんねん",
	})
end

-- ============================================
-- 進捗ティッカー
-- 【修正】Heartbeat 毎フレームではなく 0.5 秒間隔。
--        判定内容は距離比較のみなので毎フレーム回す必要がない。
-- ============================================
function MissionModule._startTicker()
	task.spawn(function()
		local interval = Constants.Mission.CHECK_INTERVAL
		while true do
			task.wait(interval)
			local now = os.clock()

			for userId, active in pairs(activeMissions) do
				local player = deps.getPlayerByUserId(userId)

				-- プレイヤーが退出していたらエントリを掃除（メモリリーク防止）
				if not player then
					activeMissions[userId] = nil
					continue
				end

				-- タイムリミット
				-- 【修正】旧実装は task.wait(timeLimit) を spawn しており、
				--        ミッションを中断しても待機スレッドが残り続けていた
				if now >= active.deadline then
					MissionModule.failMission(player, "じかんぎれ")
					continue
				end

				local root = Utils.getRoot(player)
				if not root then continue end   -- 死亡中・ロード中はスキップ

				local done, changed = stepObjective(active.objective, root.Position, interval)

				if done then
					MissionModule.completeMission(player)
				elseif changed then
					deps.missionUpdateEvent:FireClient(player, {
						target   = objectiveTarget(active.objective),
						progress = objectiveText(active.objective),
						carrying = active.objective.hasCargo == true,
					})
				end
			end
		end
	end)
end

-- ============================================
-- プレイヤーの進行中ミッション取得
-- ============================================
function MissionModule.getActive(player)
	return activeMissions[player.UserId]
end

-- ============================================
-- 強制中断（死亡・逮捕・退出時）
-- ============================================
function MissionModule.abort(player, reason)
	if activeMissions[player.UserId] then
		MissionModule.failMission(player, reason or "おやすみ")
	end
end

function MissionModule.cleanup(userId)
	activeMissions[userId] = nil
end

-- ============================================
-- 利用可能なミッション一覧（勢力フィルタ）
-- ============================================
function MissionModule.getAvailable(factionId)
	local result = {}
	for _, m in ipairs(GameData.Missions) do
		if m.faction == factionId then
			table.insert(result, {
				id          = m.id,
				name        = m.name,
				description = m.description,
				reward      = m.reward,
				risk        = m.risk,
				type        = m.type,
				timeLimit   = m.timeLimit,
			})
		end
	end
	return result
end

return MissionModule
