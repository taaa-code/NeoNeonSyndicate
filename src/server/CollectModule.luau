-- ============================================
-- CollectModule.luau
-- 役割：街に散らばる ⭐スター の配置と拾得判定
--
-- 【低学年向けの狙い】
--   ミッションを読まなくても「光ってるものに走っていけば増える」。
--   歩くだけで報酬が出るので、文字が読めない子でも遊びが成立する。
--
-- 【設計】
--   ・判定はサーバーの Touched で行う（クライアントの申告は信じない）。
--   ・スターは全員で共有。拾われると消え、RESPAWN_TIME 後にまた出る。
--     → 親子で手分けして集める協力プレイになる。
--   ・くるくる回る演出はクライアント側（"Star" タグを見て回す）。
--     サーバーで毎フレーム CFrame を書くと全員に送信が走るため。
-- ============================================

local CollectModule = {}

local Players           = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameData  = require(ReplicatedStorage.Shared.GameData)
local Constants = require(ReplicatedStorage.Shared.Constants)

local STAR_TAG   = "Star"
local STAR_COLOR = Color3.fromRGB(255, 215, 40)

local folder = nil

-- ============================================
-- スター1こを作る
-- ひし形（45°傾けた板）にすると、回したときにキラッと見える
-- ============================================
local function makeStar(pos)
	local star = Instance.new("Part")
	star.Name         = "Star"
	star.Size         = Vector3.new(1.6, 1.6, 0.5)
	star.CFrame       = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(45))
	star.Anchored     = true
	star.CanCollide   = false
	star.CanQuery     = false
	star.CanTouch     = true
	star.CastShadow   = false
	star.Material     = Enum.Material.Neon
	star.Color        = STAR_COLOR
	star:SetAttribute("Available", true)
	CollectionService:AddTag(star, STAR_TAG)
	star.Parent = folder
	return star
end

local function setAvailable(star, on)
	star:SetAttribute("Available", on)
	star.Transparency = on and 0 or 1
	star.CanTouch     = on
end

-- ============================================
-- 公開API
-- deps.onCollect(player, star) : 拾ったときに呼ばれる（⭐加算などは呼び出し側）
-- ============================================
local stars    = {}    -- 配置したスター
local onCollect = nil

-- スターを1こ拾わせる（体で触れたとき・ペットが拾ったとき共通）
-- 先に消してから報酬を渡すので、同時に2人が触れても二重には渡らない
local function collect(star, player)
	if not star:GetAttribute("Available") then return false end
	setAvailable(star, false)
	onCollect(player, star)
	task.delay(Constants.Collect.RESPAWN_TIME, function()
		if star.Parent then setAvailable(star, true) end
	end)
	return true
end

function CollectModule.init(parent, deps)
	folder = Instance.new("Folder")
	folder.Name   = "Stars"
	folder.Parent = parent
	onCollect = deps.onCollect

	local spots = table.clone(GameData.StarSpots)
	table.move(GameData.InteriorStarSpots, 1, #GameData.InteriorStarSpots, #spots + 1, spots)

	for _, pos in ipairs(spots) do
		local star = makeStar(pos)
		table.insert(stars, star)

		star.Touched:Connect(function(hit)
			if not star:GetAttribute("Available") then return end

			-- プレイヤー本人の体が触れたときだけ（NPC・ペットは対象外）
			local char = hit.Parent
			local player = char and Players:GetPlayerFromCharacter(char)
			if not player then return end
			local hum = char:FindFirstChildOfClass("Humanoid")
			if not hum or hum.Health <= 0 then return end

			collect(star, player)
		end)
	end

	print(string.format("⭐ スター %d こ 配置完了", #spots))
end

-- ============================================
-- ペットが拾う：pos から radius 以内の⭐を まとめて拾う
-- 判定はサーバーの座標だけで行う（クライアントの申告は使わない）
-- 戻り値：拾った数
-- ============================================
function CollectModule.collectNear(player, pos, radius)
	if not onCollect then return 0 end
	local n = 0
	local r2 = radius * radius
	for _, star in ipairs(stars) do
		if star:GetAttribute("Available") then
			local d = star.Position - pos
			if d.X * d.X + d.Z * d.Z <= r2 and math.abs(d.Y) < 12 then
				if collect(star, player) then n += 1 end
			end
		end
	end
	return n
end

return CollectModule
