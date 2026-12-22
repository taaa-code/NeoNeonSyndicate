-- ============================================
-- ProgressionModule.luau
-- 役割：報酬倍率・レベル・デイリー・実績
--
-- 設計意図（人気ゲームの分析より）
--  ・報酬は「額」より「倍率が伸びる体験」の方が中毒性が高い
--    → 連続クリアでコンボ倍率が上がる
--  ・毎日ログインする理由を作る
--    → 連続ログインストリークで初回クリア倍率が上がる
--  ・短期の達成感を刻む
--    → 実績を細かく置き、達成のたびに演出＋現金を出す
-- ============================================

local ProgressionModule = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Utils     = require(ReplicatedStorage.Shared.Utils)

-- セッション限定の状態（保存しない）
-- [userId] = { comboCount, lastCompleteAt }
local session = {}

-- ============================================
-- 実績定義
-- check(data) が true を返したら解除
-- ============================================
-- 【低学年向け】報酬は ⭐スター。名前はひらがなで、達成しやすい間隔に並べる。
-- id は既存セーブとの互換のため変えていない。
local function countPets(d)
	local n = 0
	for _ in pairs(d.pets or {}) do n += 1 end
	return n
end

ProgressionModule.Achievements = {
	{ id = "first_mission", name = "はじめての おしごと", desc = "ミッションを 1かい クリア", reward = 5,
	  check = function(d) return d.stats.missionsCompleted >= 1 end },
	{ id = "first_star",    name = "スター みつけた！",  desc = "⭐を 10こ ひろう",          reward = 5,
	  check = function(d) return (d.stats.starsCollected or 0) >= 10 end },
	{ id = "first_pet",     name = "ペットと なかよし",  desc = "ペットを なかまに する",     reward = 10,
	  check = function(d) return countPets(d) >= 1 end },
	{ id = "mission_10",    name = "おしごと めいじん",  desc = "ミッションを 10かい クリア", reward = 20,
	  check = function(d) return d.stats.missionsCompleted >= 10 end },
	{ id = "star_100",      name = "スター ハンター",    desc = "⭐を 100こ ひろう",         reward = 20,
	  check = function(d) return (d.stats.starsCollected or 0) >= 100 end },
	{ id = "all_pets",      name = "ペット はかせ",      desc = "ペットを ぜんぶ あつめる",   reward = 50,
	  check = function(d) return countPets(d) >= 4 end },
	{ id = "mission_50",    name = "まちの ヒーロー",    desc = "ミッションを 50かい クリア", reward = 50,
	  check = function(d) return d.stats.missionsCompleted >= 50 end },
	{ id = "streak_7",      name = "まいにち あそんだ",  desc = "7にち つづけて あそぶ",      reward = 30,
	  check = function(d) return (d.daily.streak or 0) >= 7 end },
	{ id = "level_10",      name = "レベル 10！",        desc = "レベル 10に なる",           reward = 30,
	  check = function(d)
	  	local lv = Utils.levelFromXP(d.xp, Constants.Progression.XP_CURVE_BASE,
	  		Constants.Progression.XP_CURVE_POW, Constants.Progression.MAX_LEVEL)
	  	return lv >= 10
	  end },
}

-- ============================================
-- デイリーログイン報酬（ストリーク日数 → ⭐）
-- ============================================
local DAILY_REWARDS = { 5, 6, 8, 10, 12, 15, 30 }

-- ============================================
-- ログイン処理：ストリーク更新と報酬判定
-- 戻り値: claimed(受け取ったか), amount, streak
-- ============================================
function ProgressionModule.processLogin(data)
	local today = Utils.dayKey()
	local last  = data.daily.lastDayKey or 0

	-- 新しい日になったら「きょうの」カウントと もくひょうを まっさらにする
	local function resetToday()
		data.daily.missionsToday    = 0
		data.daily.starsToday       = 0
		data.daily.goalStarsDone    = false
		data.daily.goalMissionsDone = false
	end

	if last == today then
		-- 同じ日の再入室：ストリークも きょうの進み具合も そのまま
	elseif last == today - 1 then
		data.daily.streak = (data.daily.streak or 0) + 1
		resetToday()
	else
		-- 1日以上空いた → リセット
		data.daily.streak = 1
		resetToday()
	end
	data.daily.lastDayKey = today

	-- その日まだ報酬を受け取っていなければ支給
	if (data.daily.claimedDayKey or 0) < today then
		data.daily.claimedDayKey = today
		local idx = math.clamp(data.daily.streak, 1, #DAILY_REWARDS)
		return true, DAILY_REWARDS[idx], data.daily.streak
	end

	return false, 0, data.daily.streak
end

-- ============================================
-- きょうの もくひょう
-- 達成したものを判定して、新しく達成したものの一覧を返す。
-- 報酬の支給は呼び出し側（init.server）で行う。
-- ============================================
function ProgressionModule.checkDailyGoals(data)
	local D = Constants.Daily
	local done = {}
	if not data.daily.goalStarsDone and (data.daily.starsToday or 0) >= D.GOAL_STARS then
		data.daily.goalStarsDone = true
		table.insert(done, string.format("⭐を %dこ ひろう", D.GOAL_STARS))
	end
	if not data.daily.goalMissionsDone and (data.daily.missionsToday or 0) >= D.GOAL_MISSIONS then
		data.daily.goalMissionsDone = true
		table.insert(done, string.format("ミッションを %dかい クリア", D.GOAL_MISSIONS))
	end
	return done
end

-- クライアントに見せる「きょうの もくひょう」の進み具合
function ProgressionModule.dailyState(data)
	local D = Constants.Daily
	return {
		type         = "daily",
		stars        = math.min(data.daily.starsToday or 0, D.GOAL_STARS),
		starsGoal    = D.GOAL_STARS,
		starsDone    = data.daily.goalStarsDone == true,
		missions     = math.min(data.daily.missionsToday or 0, D.GOAL_MISSIONS),
		missionsGoal = D.GOAL_MISSIONS,
		missionsDone = data.daily.goalMissionsDone == true,
		reward       = D.GOAL_REWARD,
	}
end

-- ============================================
-- 報酬計算（コンボ倍率 × デイリー初回ボーナス）
-- 戻り値: 最終金額, 倍率, 説明テキスト
-- ============================================
function ProgressionModule.calcReward(userId, data, mission)
	local s = session[userId]
	if not s then
		s = { comboCount = 0, lastCompleteAt = 0 }
		session[userId] = s
	end

	local now = os.clock()
	local M   = Constants.Mission

	-- コンボ判定：前回クリアから COMBO_WINDOW 秒以内なら継続
	if now - s.lastCompleteAt <= M.COMBO_WINDOW then
		s.comboCount += 1
	else
		s.comboCount = 1
	end
	s.lastCompleteAt = now

	local multiplier = math.min(
		1 + (s.comboCount - 1) * M.COMBO_STEP,
		M.COMBO_MAX_MULT)

	local parts = {}
	if s.comboCount > 1 then
		table.insert(parts, string.format("🔥 %dれんぞく！", s.comboCount))
	end

	-- その日の初クリアはボーナス
	if (data.daily.missionsToday or 0) == 0 then
		multiplier *= M.DAILY_BONUS_MULT
		table.insert(parts, "☀️ きょう はじめての クリア！")
	end

	local final = math.floor(mission.reward * multiplier)
	return final, multiplier, table.concat(parts, " / ")
end

function ProgressionModule.getCombo(userId)
	local s = session[userId]
	if not s then return 0 end
	-- 期限切れなら0扱い
	if os.clock() - s.lastCompleteAt > Constants.Mission.COMBO_WINDOW then return 0 end
	return s.comboCount
end

function ProgressionModule.resetCombo(userId)
	if session[userId] then session[userId].comboCount = 0 end
end

-- ============================================
-- 実績チェック
-- 新しく解除されたものだけを配列で返す
-- ============================================
function ProgressionModule.checkAchievements(data)
	local unlocked = {}
	for _, a in ipairs(ProgressionModule.Achievements) do
		if not data.achievements[a.id] then
			local ok, result = pcall(a.check, data)
			if ok and result then
				data.achievements[a.id] = true
				table.insert(unlocked, a)
			end
		end
	end
	return unlocked
end

-- ============================================
-- レベル情報
-- ============================================
function ProgressionModule.getLevelInfo(data)
	local P = Constants.Progression
	local level, cur, need = Utils.levelFromXP(data.xp, P.XP_CURVE_BASE, P.XP_CURVE_POW, P.MAX_LEVEL)
	return { level = level, current = cur, needed = need }
end

-- ============================================
-- 退出時のセッション掃除（メモリリーク防止）
-- ============================================
function ProgressionModule.cleanup(userId)
	session[userId] = nil
end

return ProgressionModule
