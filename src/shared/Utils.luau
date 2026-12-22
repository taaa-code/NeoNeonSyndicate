-- ============================================
-- Utils.luau
-- 役割：クライアント・サーバー共通のユーティリティ
-- ============================================

local Utils = {}

-- ============================================
-- 金額フォーマット  1234567 → "¥1,234,567"
-- ※ EconomyModule.format と重複していたのでこちらに集約
-- ============================================
function Utils.formatMoney(amount)
	local n = math.floor(tonumber(amount) or 0)
	local sign = n < 0 and "-" or ""
	local s = tostring(math.abs(n))
	local out = ""
	local count = 0
	for i = #s, 1, -1 do
		if count > 0 and count % 3 == 0 then out = "," .. out end
		out = s:sub(i, i) .. out
		count += 1
	end
	return sign .. "¥" .. out
end

-- ============================================
-- ⭐スター表記  12 → "⭐12"
-- 低学年向けの通貨表示。桁区切りが要らない小さな数だけを扱う
-- ============================================
function Utils.formatStars(amount)
	return "⭐" .. tostring(math.floor(tonumber(amount) or 0))
end

-- ============================================
-- 大きな数の短縮表記  1250000 → "1.25M"
-- （リーダーボード等の狭い枠用）
-- ============================================
function Utils.abbreviate(amount)
	local n = math.floor(tonumber(amount) or 0)
	local units = {
		{1e12, "T"}, {1e9, "B"}, {1e6, "M"}, {1e3, "K"},
	}
	for _, u in ipairs(units) do
		if math.abs(n) >= u[1] then
			return string.format("%.2f%s", n / u[1], u[2])
		end
	end
	return tostring(n)
end

-- ============================================
-- 秒 → "MM:SS"
-- ============================================
function Utils.formatTime(seconds)
	local s = math.max(0, math.floor(tonumber(seconds) or 0))
	return string.format("%02d:%02d", math.floor(s / 60), s % 60)
end

-- ============================================
-- 安全な数値化（Exploit対策：クライアント入力の検証用）
-- ============================================
function Utils.toSafeNumber(value, min, max, default)
	local n = tonumber(value)
	if not n or n ~= n then return default end        -- nil / NaN を弾く
	if n == math.huge or n == -math.huge then return default end
	if min and n < min then return default end
	if max and n > max then return default end
	return n
end

-- ============================================
-- 安全な文字列化（Exploit対策）
-- ============================================
function Utils.toSafeString(value, maxLen)
	if type(value) ~= "string" then return nil end
	if #value > (maxLen or 64) then return nil end
	return value
end

-- ============================================
-- テーブルの浅いコピー
-- ============================================
function Utils.shallowCopy(t)
	local out = {}
	for k, v in pairs(t) do out[k] = v end
	return out
end

-- ============================================
-- テーブルの深いコピー（DataStore保存前の分離に使用）
-- ============================================
function Utils.deepCopy(t)
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in pairs(t) do
		out[k] = type(v) == "table" and Utils.deepCopy(v) or v
	end
	return out
end

-- ============================================
-- デフォルト値のマージ（セーブデータのバージョン移行用）
-- 既存の値は保持し、不足しているキーだけを埋める
-- ============================================
function Utils.applyDefaults(data, defaults)
	data = type(data) == "table" and data or {}
	for k, v in pairs(defaults) do
		if data[k] == nil then
			data[k] = type(v) == "table" and Utils.deepCopy(v) or v
		elseif type(v) == "table" and type(data[k]) == "table" then
			Utils.applyDefaults(data[k], v)
		end
	end
	return data
end

-- ============================================
-- 水平距離（Y を無視）— 高さ違いで判定が外れるのを防ぐ
-- ============================================
function Utils.distanceXZ(a, b)
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

-- ============================================
-- プレイヤーの HumanoidRootPart を安全に取得
-- 生存チェック込み。取れなければ nil
-- ============================================
function Utils.getRoot(player)
	local char = player and player.Character
	if not char then return nil end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return nil end
	return char:FindFirstChild("HumanoidRootPart")
end

-- ============================================
-- レベル計算：累計XP → レベル
-- ============================================
function Utils.levelFromXP(xp, base, pow, maxLevel)
	base     = base or 500
	pow      = pow or 1.35
	maxLevel = maxLevel or 50
	local level, need, total = 1, base, 0
	while level < maxLevel and xp >= total + need do
		total += need
		level += 1
		need = math.floor(base * (level ^ (pow - 1)))
	end
	return level, xp - total, need   -- レベル / 現レベル内XP / 次レベルまでの必要XP
end

-- ============================================
-- 現在日付キー（デイリーリワード判定用・日本時間）
-- UTC のままだと「きょうの もくひょう」が朝9時に切り替わってしまうため、9時間足す
-- ============================================
function Utils.dayKey(unixTime)
	return math.floor(((unixTime or os.time()) + 9 * 3600) / 86400)
end

return Utils
