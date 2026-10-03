-- ============================================
-- DataModule.luau
-- 役割：プレイヤーデータの永続化（DataStore）
--
-- 設計方針
--  ・セッションキャッシュを唯一の真実とし、他モジュールはここ経由でのみ触る
--  ・保存はリトライ付き。失敗してもゲームは止めない
--  ・スキーマ変更に備えて applyDefaults でマージ移行する
--  ・Studio ではDataStoreが使えないためメモリのみで動作（警告を出して継続）
-- ============================================

local DataModule = {}

local DataStoreService = game:GetService("DataStoreService")
local RunService       = game:GetService("RunService")
local Players          = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local Utils     = require(ReplicatedStorage.Shared.Utils)

-- ============================================
-- セーブデータのスキーマ（新規プレイヤーの初期値）
-- ※ ここにキーを足すだけで既存プレイヤーにも自動で反映される
-- ============================================
local DEFAULT_DATA = {
	version       = 1,
	factionId     = 0,
	money         = 0,
	xp            = 0,
	wantedLevel   = 0,

	-- 統計（実績・リーダーボードの元データ）
	stats = {
		missionsCompleted = 0,
		missionsFailed    = 0,
		arrestsMade       = 0,
		timesArrested     = 0,
		totalEarned       = 0,
		playTime          = 0,
		starsCollected    = 0,
	},

	-- ペット  { dog = true, ... } と、いま連れているペットのID（"" = なし）
	-- ※ nil は applyDefaults で埋まらないので "" を「なし」として使う
	pets        = {},
	equippedPet = "",

	-- デイリー
	daily = {
		lastDayKey    = 0,   -- 最後にログインした日
		streak        = 0,   -- 連続ログイン日数
		claimedDayKey = 0,   -- 報酬を受け取った日
		missionsToday = 0,
		-- きょうの もくひょう
		starsToday       = 0,
		goalStarsDone    = false,
		goalMissionsDone = false,
	},

	-- 解除済み実績のIDリスト  { ["first_mission"] = true, ... }
	achievements = {},

	-- チュートリアルを一度でも完了したか
	-- ※ applyDefaults がマージするので、既存プレイヤーには自動で false が入る
	tutorialDone = false,
}

-- ============================================
-- 内部状態
-- ============================================
local store          = nil     -- DataStore（Studioでは nil のことがある）
local cache          = {}      -- [userId] = data
local loaded         = {}      -- [userId] = true  ロード完了フラグ
local dirty          = {}      -- [userId] = true  未保存の変更あり
local dataStoreOK    = true    -- DataStoreが使えるか

do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Constants.Data.STORE_NAME)
	end)
	if ok then
		store = result
	else
		dataStoreOK = false
		warn("[DataModule] DataStoreを取得できません（Studioテストでは正常）: " .. tostring(result))
	end
end

-- ============================================
-- ロード
-- ※ 失敗した場合は「初期値」ではなく nil を返し、
--   呼び出し側で「安全モード（保存しない）」に落とす。
--   これをやらないと通信エラーでセーブデータが初期化されて消える。
-- ============================================
local function loadFromStore(userId)
	if not dataStoreOK or not store then return nil, "nostore" end

	local key = "Player_" .. userId
	for attempt = 1, Constants.Data.MAX_RETRY do
		local ok, result = pcall(function()
			return store:GetAsync(key)
		end)
		if ok then
			return result, nil     -- result が nil = 新規プレイヤー（正常）
		end
		warn(string.format("[DataModule] ロード失敗 (%d/%d) userId=%d: %s",
			attempt, Constants.Data.MAX_RETRY, userId, tostring(result)))
		task.wait(Constants.Data.RETRY_DELAY * attempt)
	end
	return nil, "failed"
end

-- ============================================
-- 保存（リトライ付き）
-- UpdateAsync を使い、他サーバーとの同時書き込みでも破損しないようにする
-- ============================================
local function saveToStore(userId, data)
	if not dataStoreOK or not store then return false end

	local key = "Player_" .. userId
	local payload = Utils.deepCopy(data)

	for attempt = 1, Constants.Data.MAX_RETRY do
		local ok, err = pcall(function()
			store:UpdateAsync(key, function(old)
				-- 古いデータの方が新しい（別サーバーが後で書いた）場合は上書きしない
				if type(old) == "table" and type(old.savedAt) == "number"
					and type(payload.savedAt) == "number"
					and old.savedAt > payload.savedAt then
					return nil   -- 中断
				end
				return payload
			end)
		end)
		if ok then return true end
		warn(string.format("[DataModule] 保存失敗 (%d/%d) userId=%d: %s",
			attempt, Constants.Data.MAX_RETRY, userId, tostring(err)))
		task.wait(Constants.Data.RETRY_DELAY * attempt)
	end
	return false
end

-- ============================================
-- 公開API：プレイヤーのデータをロードしてキャッシュに載せる
-- 戻り値: data, isSafeMode
--   isSafeMode = true のとき保存は行わない（データ破壊を防ぐため）
-- ============================================
function DataModule.load(player)
	local userId = player.UserId
	local raw, err = loadFromStore(userId)

	local safeMode = (err == "failed")
	if safeMode then
		warn("[DataModule] " .. player.Name .. " をセーフモードで開始します（保存無効）")
	end

	-- 既存データにデフォルトをマージ（スキーマ移行）
	local data = Utils.applyDefaults(raw, DEFAULT_DATA)
	data.safeMode  = safeMode
	data.sessionAt = os.time()

	cache[userId]  = data
	loaded[userId] = true
	dirty[userId]  = false

	return data, safeMode
end

-- ============================================
-- 公開API：キャッシュ取得
-- ロード未完了なら nil（呼び出し側で必ず nil チェックすること）
-- ============================================
function DataModule.get(player)
	if not player then return nil end
	return cache[player.UserId]
end

function DataModule.isLoaded(player)
	return player and loaded[player.UserId] == true
end

-- ============================================
-- 公開API：変更マーク
-- 値を書き換えたモジュールはこれを呼ぶ。次のオートセーブで書き込まれる
-- ============================================
function DataModule.markDirty(player)
	if player then dirty[player.UserId] = true end
end

-- ============================================
-- 公開API：保存
-- ============================================
function DataModule.save(player, force)
	local userId = player.UserId
	local data   = cache[userId]
	if not data then return false end
	if data.safeMode then return false end          -- ロード失敗時は絶対に書かない
	if not force and not dirty[userId] then return true end

	-- プレイ時間を確定
	data.stats.playTime = (data.stats.playTime or 0) + (os.time() - (data.sessionAt or os.time()))
	data.sessionAt = os.time()
	data.savedAt   = os.time()

	local ok = saveToStore(userId, data)
	if ok then dirty[userId] = false end
	return ok
end

-- ============================================
-- 公開API：解放（退出時）
-- ============================================
function DataModule.release(player)
	local userId = player.UserId
	DataModule.save(player, true)
	cache[userId]  = nil
	loaded[userId] = nil
	dirty[userId]  = nil
end

-- ============================================
-- オートセーブループ
-- ※ 全員を同時に保存すると DataStore のスループット上限に当たるため
--   プレイヤーごとに間隔を空けて順番に保存する
-- ============================================
function DataModule.startAutosave()
	task.spawn(function()
		while true do
			task.wait(Constants.Data.AUTOSAVE_INTERVAL)
			for _, player in ipairs(Players:GetPlayers()) do
				if dirty[player.UserId] then
					DataModule.save(player, false)
					task.wait(1)   -- スロットリング
				end
			end
		end
	end)
end

-- ============================================
-- サーバーシャットダウン時の一括保存
-- BindToClose が返るまで Roblox はサーバーを落とさない
-- ============================================
function DataModule.bindToClose()
	game:BindToClose(function()
		if RunService:IsStudio() then return end

		local pending = 0
		for _, player in ipairs(Players:GetPlayers()) do
			pending += 1
			task.spawn(function()
				DataModule.save(player, true)
				pending -= 1
			end)
		end

		-- 最大25秒まで待つ（Robloxの猶予は30秒）
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.2)
		end
		print("[DataModule] シャットダウン保存完了")
	end)
end

return DataModule
