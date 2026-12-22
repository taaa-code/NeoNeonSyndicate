-- ============================================
-- PetModule.luau
-- 役割：ペットをプレイヤーの後ろについてこさせる
--       （見た目の組み立ては src/shared/PetBuilder.luau）
--
-- 【低学年向けの狙い】
--   「自分だけの なかま」がいつも横にいる。
--   集めたくなる・見せたくなる → 毎日遊びに来る理由になる。
--
-- 【設計】
--   ・見た目は NPC と同じマイクラ風ブロック。外部アセットは使わない。
--   ・追従は AlignPosition / AlignOrientation（物理）。
--     サーバーが毎フレーム位置を書くとカクつき＆通信が増えるため。
--   ・ペットは Character の中に入れる。
--     → 死亡・リスポーンで自動的に片付く。復帰時は spawn し直す。
--   ・ネットワークオーナーを本人にして、本人の画面でなめらかに動かす。
-- ============================================

local PetModule = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameData  = require(ReplicatedStorage.Shared.GameData)
local Constants = require(ReplicatedStorage.Shared.Constants)
local PetBuilder = require(ReplicatedStorage.Shared.PetBuilder)

local active = {}   -- [userId] = Model

-- ============================================
-- 公開API
-- ============================================
function PetModule.despawn(player)
	local m = active[player.UserId]
	if m then m:Destroy() end
	active[player.UserId] = nil
end

function PetModule.spawn(player, petId)
	PetModule.despawn(player)

	local petDef = GameData.PetById[petId]
	if not petDef then return end

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then return end

	local offset = Constants.Pet.FOLLOW_OFFSET
	local startCF = root.CFrame * CFrame.new(offset)
	local model, body = PetBuilder.build(petDef, startCF)

	-- 追従用のアタッチメント
	local petAtt = Instance.new("Attachment")
	petAtt.Name   = "PetAttach"
	petAtt.Parent = body

	-- 古いアタッチメントが残っていれば使い回す（リスポーン時の重複防止）
	local rootAtt = root:FindFirstChild("PetFollowPoint")
	if not rootAtt then
		rootAtt = Instance.new("Attachment")
		rootAtt.Name   = "PetFollowPoint"
		rootAtt.Parent = root
	end
	rootAtt.Position = offset

	local alignPos = Instance.new("AlignPosition")
	alignPos.Attachment0    = petAtt
	alignPos.Attachment1    = rootAtt
	alignPos.Responsiveness = Constants.Pet.RESPONSIVENESS
	alignPos.MaxForce       = 20000
	alignPos.MaxVelocity    = 200       -- テレポート先にもすぐ追いつけるように
	alignPos.Parent         = body

	local alignOri = Instance.new("AlignOrientation")
	alignOri.Attachment0    = petAtt
	alignOri.Attachment1    = rootAtt
	alignOri.Responsiveness = 12
	alignOri.MaxTorque      = 20000
	alignOri.Parent         = body

	model.Parent = char

	-- 本人の画面でなめらかに動くように
	pcall(function() body:SetNetworkOwner(player) end)

	active[player.UserId] = model
end

function PetModule.cleanup(userId)
	local m = active[userId]
	if m then m:Destroy() end
	active[userId] = nil
end

return PetModule
