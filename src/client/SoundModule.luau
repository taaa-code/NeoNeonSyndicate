-- ============================================
-- SoundModule.luau（クライアント）
-- BGM + 効果音管理
-- ============================================

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local SoundModule = {}

-- ============================================
-- 効果音 ID テーブル
-- ※ Roblox Studio の「ライブラリ」→「Audio」で差し替え可能
-- ============================================
local SFX_IDS = {
	join          = 4612334496,  -- 通知音
	mission_start = 131070686,   -- カウントダウン的な音
	mission_done  = 5853200186,  -- 成功音
	mission_fail  = 131180944,   -- 失敗ブザー
	death         = 131070686,   -- 倒れる音
	money         = 4590662766,  -- コイン音
	door_enter    = 131180944,   -- ドア開く
	police_siren  = 2645696970,  -- サイレン
	-- 【この版での修正】親子向けにするため "gunshot"（銃声）を削除した。
	--   現在どこからも呼ばれていない未使用エントリだったため、影響はない。
	levelup       = 5853200186,  -- レベルアップ
}

-- BGM（都市/ギャング系ヒップホップ雰囲気）
-- Roblox 公式の無料 BGM ID を使用（差し替え可）
local BGM_IDS = {
	main     = 1843673895,  -- ダーク ambient ループ
	police   = 1842834843,  -- 警察テーマ
	mafia    = 1838697871,  -- マフィアテーマ（暗め）
	citizen  = 1848354536,  -- 市街地 ambient
	interior = 1847993801,  -- 室内 BGM
}

-- ============================================
-- Sound インスタンス管理
-- ============================================
local bgmSound = nil
local sfxCache = {}

local function makeSFX(id)
	if sfxCache[id] then return sfxCache[id] end
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. id
	s.Volume  = 0.5
	s.Parent  = SoundService
	sfxCache[id] = s
	return s
end

-- ============================================
-- BGM 再生（フェードイン）
-- ============================================
function SoundModule.playBGM(key)
	local id = BGM_IDS[key] or BGM_IDS.main
	if bgmSound then
		TweenService:Create(bgmSound, TweenInfo.new(0.8), {Volume = 0}):Play()
		task.delay(0.8, function()
			if bgmSound then bgmSound:Stop(); bgmSound:Destroy() end
		end)
	end
	local s = Instance.new("Sound")
	s.SoundId  = "rbxassetid://" .. id
	s.Volume   = 0
	s.Looped   = true
	s.RollOffMaxDistance = 999999
	s.Parent   = SoundService
	s:Play()
	TweenService:Create(s, TweenInfo.new(1.5), {Volume = 0.35}):Play()
	bgmSound = s
end

-- ============================================
-- 効果音 再生
-- ============================================
function SoundModule.playSFX(key)
	local id = SFX_IDS[key]
	if not id then return end
	local s = makeSFX(id)
	s:Play()
end

-- ============================================
-- 環境音（雨・都市ノイズ）
-- ============================================
function SoundModule.startAmbient()
	-- 雨音（ループ）
	local rain = Instance.new("Sound")
	rain.SoundId = "rbxassetid://4612334496"
	rain.Volume  = 0.15
	rain.Looped  = true
	rain.Parent  = SoundService
	rain:Play()

	-- 遠くの街ノイズ
	local city = Instance.new("Sound")
	city.SoundId = "rbxassetid://1848354536"
	city.Volume  = 0.1
	city.Looped  = true
	city.Parent  = SoundService
	city:Play()
end

return SoundModule
