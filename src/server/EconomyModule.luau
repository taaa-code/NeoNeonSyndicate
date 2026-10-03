-- ============================================
-- EconomyModule.luau
-- 役割：通貨管理・取引・ゲームパス収益化
-- ============================================

local EconomyModule  = {}
local MarketplaceService = game:GetService("MarketplaceService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameData = require(ReplicatedStorage.Shared.GameData)
local Utils    = require(ReplicatedStorage.Shared.Utils)

-- ============================================
-- 金額フォーマット
-- 【修正】旧実装はここに独自実装を持っていたが、
--   クライアント側は "¥" .. tostring() で桁区切り無しの別表示になっており
--   サーバーとクライアントで金額の見た目が食い違っていた。
--   Utils.formatMoney に一本化し、双方で同じ表示になるようにする。
--   （既存の呼び出し元との互換のため関数自体は残す）
-- ============================================
function EconomyModule.format(amount)
	return Utils.formatMoney(amount)
end

-- ============================================
-- ゲームパス確認（VIPなど）
-- ============================================
function EconomyModule.hasGamePass(player, passId)
	if passId == 0 then return false end
	local success, result = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
	end)
	return success and result
end

-- ============================================
-- VIP Car パス特典
-- ============================================
function EconomyModule.checkVIPStatus(player)
	local status = {
		hasCar    = EconomyModule.hasGamePass(player, GameData.GamePasses.VIP_CAR),
		hasSuite  = EconomyModule.hasGamePass(player, GameData.GamePasses.VIP_SUITE),
		hasFit    = EconomyModule.hasGamePass(player, GameData.GamePasses.PREMIUM_FIT),
	}
	return status
end

-- ============================================
-- 送金（プレイヤー間）
-- ============================================
function EconomyModule.transfer(fromData, toData, amount, moneyEvent, fromPlayer, toPlayer)
	if fromData.money < amount then
		return false, "所持金が不足しています"
	end
	fromData.money = fromData.money - amount
	toData.money   = toData.money   + amount
	moneyEvent:FireClient(fromPlayer, fromData.money)
	moneyEvent:FireClient(toPlayer,   toData.money)
	return true, "送金完了"
end

return EconomyModule
