-- ============================================
-- SoundModule.luau（クライアント）
-- BGM + 効果音管理
--
-- 音声ID は権限などの理由で読み込めないことがある（403）。
-- 効果音は、読み込めなければ Roblox に最初から入っている音へ自動で切り替える。
-- ============================================

local SoundService    = game:GetService("SoundService")
local TweenService    = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")

local SoundModule = {}

-- ============================================
-- 効果音
--   id       : 使いたい音声ID（なければ最初から内蔵音を使う）
--   fallback : 読み込めなかったときの内蔵音（rbxasset:// は必ず入っている音）
--   speed    : 内蔵音の高さ（1 = そのまま。大きいほど高い音）
-- ============================================
local TICK = "rbxasset://sounds/volume_slider.ogg"
local JUMP = "rbxasset://sounds/action_jump.mp3"

local SFX = {
	join          = { id = 4612334496, fallback = TICK, speed = 1.2 },
	mission_start = { id = 131070686,  fallback = TICK, speed = 1.0 },
	mission_done  = { id = 5853200186, fallback = TICK, speed = 1.6 },
	death         = { fallback = "rbxasset://sounds/action_get_up.mp3", speed = 1.0 },
	money         = { id = 4590662766, fallback = TICK, speed = 1.9 },
	levelup       = { id = 5853200186, fallback = TICK, speed = 1.8 },
	bounce        = { fallback = JUMP, speed = 0.8 },
}

-- BGM（Roblox 上の音声ID。読み込めないときは無音になるだけで、遊びには影響しない）
local BGM_IDS = {
	main     = 1843673895,
	police   = 1842834843,
	mafia    = 1838697871,   -- たんけんか
	citizen  = 1848354536,
}

local BGM_VOLUME = 0.35

-- ============================================
-- 内部状態
-- ============================================
local bgmSound = nil
local bgmKey   = nil
local sfxCache = {}

local function useFallback(sound, def)
	sound.SoundId       = def.fallback
	sound.PlaybackSpeed = def.speed
end

local function getSFX(key)
	if sfxCache[key] then return sfxCache[key] end
	local def = SFX[key]
	if not def then return nil end

	local s = Instance.new("Sound")
	s.Name   = "SFX_" .. key
	s.Volume = 0.5
	if def.id then
		s.SoundId = "rbxassetid://" .. def.id
	else
		useFallback(s, def)
	end
	s.Parent = SoundService
	sfxCache[key] = s
	return s
end

-- ============================================
-- 起動時に効果音を読み込み、だめなものは内蔵音に替える
-- ============================================
function SoundModule.preload()
	for key, def in pairs(SFX) do
		local s = getSFX(key)
		if def.id then
			task.spawn(function()
				local failed = false
				local ok = pcall(function()
					ContentProvider:PreloadAsync({ s }, function(_, status)
						if status ~= Enum.AssetFetchStatus.Success then failed = true end
					end)
				end)
				if not ok or failed then useFallback(s, def) end
			end)
		end
	end
end

-- ============================================
-- BGM 再生（フェードイン）。同じ曲なら鳴らし直さない
-- ============================================
function SoundModule.playBGM(key)
	if bgmKey == key then return end
	bgmKey = key

	-- 【修正】以前は 0.8秒後に「いま鳴っている曲」を消しており、
	--   切り替えた新しい曲のほうが止まっていた。消す相手を先に覚えておく。
	local old = bgmSound
	if old then
		TweenService:Create(old, TweenInfo.new(0.8), { Volume = 0 }):Play()
		task.delay(0.8, function() old:Destroy() end)
	end

	local s = Instance.new("Sound")
	s.Name    = "BGM"
	s.SoundId = "rbxassetid://" .. (BGM_IDS[key] or BGM_IDS.main)
	s.Volume  = 0
	s.Looped  = true
	s.Parent  = SoundService
	s:Play()
	TweenService:Create(s, TweenInfo.new(1.5), { Volume = BGM_VOLUME }):Play()
	bgmSound = s
end

function SoundModule.playSFX(key)
	local s = getSFX(key)
	if s then s:Play() end
end

return SoundModule
