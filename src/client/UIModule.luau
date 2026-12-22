-- ============================================
-- UIModule.luau（クライアント）
-- 役割：UIコンポーネントの生成と共通演出
--
-- 旧実装では init.client.luau が380行のモノリスで、
-- Frame/Label/Button の生成コードが各所に重複していた。
-- ここに集約することで見た目の統一と保守性を確保する。
-- ============================================

local UIModule = {}

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)

-- ============================================
-- デザイントークン
-- 色・角丸・余白をここだけで管理する（UI統一のため）
-- ============================================
UIModule.Colors = {
	bg        = Color3.fromRGB(12, 9, 20),
	bgPanel   = Color3.fromRGB(20, 15, 35),
	bgCard    = Color3.fromRGB(26, 20, 44),
	bgRaised  = Color3.fromRGB(34, 26, 56),

	police    = Color3.fromRGB(40, 110, 235),
	mafia     = Color3.fromRGB(215, 35, 35),
	citizen   = Color3.fromRGB(170, 170, 175),

	gold      = Color3.fromRGB(255, 210, 50),
	neonBlue  = Color3.fromRGB(0, 200, 255),
	neonPink  = Color3.fromRGB(255, 0, 180),
	neonGreen = Color3.fromRGB(0, 235, 130),

	success   = Color3.fromRGB(0, 200, 110),
	warn      = Color3.fromRGB(255, 170, 0),
	danger    = Color3.fromRGB(255, 70, 70),

	white     = Color3.fromRGB(255, 255, 255),
	dimWhite  = Color3.fromRGB(175, 172, 190),
	faint     = Color3.fromRGB(110, 105, 130),
}

UIModule.FactionColors = {
	[1] = UIModule.Colors.police,
	[2] = UIModule.Colors.mafia,
	[3] = UIModule.Colors.citizen,
}

UIModule.RiskColors = {
	["高"] = UIModule.Colors.danger,
	["中"] = UIModule.Colors.warn,
	["低"] = UIModule.Colors.success,
}

-- ============================================
-- 基本コンポーネント
-- ============================================
function UIModule.corner(inst, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 10)
	c.Parent = inst
	return c
end

function UIModule.stroke(inst, color, thickness, transparency)
	local s = Instance.new("UIStroke")
	s.Color            = color or UIModule.Colors.faint
	s.Thickness        = thickness or 1
	s.Transparency     = transparency or 0.5
	s.ApplyStrokeMode  = Enum.ApplyStrokeMode.Border
	s.Parent           = inst
	return s
end

function UIModule.padding(inst, px)
	local pd = Instance.new("UIPadding")
	pd.PaddingTop    = UDim.new(0, px)
	pd.PaddingBottom = UDim.new(0, px)
	pd.PaddingLeft   = UDim.new(0, px)
	pd.PaddingRight  = UDim.new(0, px)
	pd.Parent = inst
	return pd
end

function UIModule.frame(props)
	local f = Instance.new("Frame")
	f.Size                   = props.size or UDim2.fromScale(1, 1)
	f.Position               = props.pos or UDim2.fromScale(0, 0)
	f.AnchorPoint            = props.anchor or Vector2.new(0, 0)
	f.BackgroundColor3       = props.color or UIModule.Colors.bgPanel
	f.BackgroundTransparency = props.transparency or 0
	f.BorderSizePixel        = 0
	f.ZIndex                 = props.zIndex or 1
	f.Visible                = props.visible ~= false
	f.Parent                 = props.parent
	if props.radius ~= 0 then UIModule.corner(f, props.radius or 10) end
	return f
end

function UIModule.label(props)
	local l = Instance.new("TextLabel")
	l.Size                   = props.size or UDim2.fromScale(1, 1)
	l.Position               = props.pos or UDim2.fromScale(0, 0)
	l.AnchorPoint            = props.anchor or Vector2.new(0, 0)
	l.BackgroundTransparency = 1
	l.Text                   = props.text or ""
	l.TextColor3             = props.color or UIModule.Colors.white
	l.Font                   = props.bold and Enum.Font.GothamBold or Enum.Font.Gotham
	l.TextWrapped            = props.wrap or false
	l.RichText               = props.rich or false
	l.ZIndex                 = props.zIndex or 1
	l.TextXAlignment         = props.align or Enum.TextXAlignment.Center
	l.TextYAlignment         = props.valign or Enum.TextYAlignment.Center

	-- TextScaled と TextSize は排他。両方指定されていた旧実装のバグを避ける
	if props.textSize then
		l.TextSize   = props.textSize
		l.TextScaled = false
	else
		l.TextScaled = true
		-- TextScaled でも下限を設けて潰れを防ぐ
		local c = Instance.new("UITextSizeConstraint")
		c.MinTextSize = props.minText or 8
		c.MaxTextSize = props.maxText or 32
		c.Parent = l
	end

	l.Parent = props.parent
	return l
end

-- ============================================
-- ボタン（ホバー・押下のフィードバック付き）
-- 人気ゲームの手触りは「押した感」で決まるので、
-- 全ボタンに共通のホバー拡大＋押下縮小を仕込む
-- ============================================
function UIModule.button(props)
	local b = Instance.new("TextButton")
	b.Size                   = props.size or UDim2.fromScale(1, 1)
	b.Position               = props.pos or UDim2.fromScale(0, 0)
	b.AnchorPoint            = props.anchor or Vector2.new(0, 0)
	b.BackgroundColor3       = props.color or UIModule.Colors.neonBlue
	b.BackgroundTransparency = props.transparency or 0
	b.BorderSizePixel        = 0
	b.Text                   = props.text or ""
	b.TextColor3             = props.textColor or UIModule.Colors.white
	b.Font                   = Enum.Font.GothamBold
	b.AutoButtonColor        = false
	b.ZIndex                 = props.zIndex or 1
	b.Parent                 = props.parent

	if props.textSize then
		b.TextSize = props.textSize; b.TextScaled = false
	else
		b.TextScaled = true
		local c = Instance.new("UITextSizeConstraint")
		c.MinTextSize = 8; c.MaxTextSize = props.maxText or 22
		c.Parent = b
	end

	UIModule.corner(b, props.radius or 8)

	local baseSize  = b.Size
	local baseColor = b.BackgroundColor3
	local hoverSize = UDim2.new(
		baseSize.X.Scale * 1.04, baseSize.X.Offset,
		baseSize.Y.Scale * 1.04, baseSize.Y.Offset)

	local T = TweenInfo.new(Constants.UI.TWEEN_FAST, Enum.EasingStyle.Quad)

	b.MouseEnter:Connect(function()
		TweenService:Create(b, T, {
			Size = hoverSize,
			BackgroundColor3 = baseColor:Lerp(UIModule.Colors.white, 0.18),
		}):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(b, T, { Size = baseSize, BackgroundColor3 = baseColor }):Play()
	end)
	b.MouseButton1Down:Connect(function()
		TweenService:Create(b, TweenInfo.new(0.06), {
			Size = UDim2.new(baseSize.X.Scale * 0.96, baseSize.X.Offset,
			                 baseSize.Y.Scale * 0.96, baseSize.Y.Offset),
		}):Play()
	end)
	b.MouseButton1Up:Connect(function()
		TweenService:Create(b, T, { Size = hoverSize }):Play()
	end)

	return b
end

-- ============================================
-- 進捗バー
-- ============================================
function UIModule.progressBar(props)
	local track = UIModule.frame({
		parent = props.parent,
		size   = props.size,
		pos    = props.pos,
		color  = UIModule.Colors.bg,
		radius = props.radius or 6,
		zIndex = props.zIndex or 1,
	})
	local fill = UIModule.frame({
		parent = track,
		size   = UDim2.fromScale(0, 1),
		color  = props.color or UIModule.Colors.neonBlue,
		radius = props.radius or 6,
		zIndex = (props.zIndex or 1) + 1,
	})

	local api = {}
	function api.set(ratio, animate)
		local r = math.clamp(ratio or 0, 0, 1)
		if animate == false then
			fill.Size = UDim2.fromScale(r, 1)
		else
			TweenService:Create(fill,
				TweenInfo.new(Constants.UI.TWEEN_NORMAL, Enum.EasingStyle.Quad),
				{ Size = UDim2.fromScale(r, 1) }):Play()
		end
	end
	api.track = track
	api.fill  = fill
	return api
end

-- ============================================
-- 演出：ポップイン
-- ============================================
function UIModule.popIn(inst, targetSize)
	-- 弾んでいる途中でもう一度呼ばれると、縮んだ大きさを「元の大きさ」と思いこんで
	-- 連打するたびに小さくなっていた。最初の大きさを覚えておく
	targetSize = inst:GetAttribute("PopSize") or targetSize or inst.Size
	inst:SetAttribute("PopSize", targetSize)
	inst.Size = UDim2.new(
		targetSize.X.Scale * 0.85, targetSize.X.Offset,
		targetSize.Y.Scale * 0.85, targetSize.Y.Offset)
	inst.Visible = true
	TweenService:Create(inst,
		TweenInfo.new(Constants.UI.TWEEN_SLOW, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Size = targetSize }):Play()
end

-- ============================================
-- 演出：数値のカウントアップ
-- 所持金がパッと切り替わるより、転がる方が達成感が出る
-- ============================================
function UIModule.countUp(label, from, to, formatter, duration)
	duration = duration or 0.5
	formatter = formatter or tostring

	-- 同じラベルへの多重カウントを防ぐ（旧実装のタイマー多重起動と同じ罠）
	local token = (label:GetAttribute("CountToken") or 0) + 1
	label:SetAttribute("CountToken", token)

	task.spawn(function()
		local start = os.clock()
		while true do
			if label:GetAttribute("CountToken") ~= token then return end
			local t = (os.clock() - start) / duration
			if t >= 1 then break end
			-- ease-out
			local eased = 1 - (1 - t) ^ 3
			label.Text = formatter(from + (to - from) * eased)
			task.wait()
		end
		if label:GetAttribute("CountToken") == token then
			label.Text = formatter(to)
		end
	end)
end

-- ============================================
-- 演出：色フラッシュ
-- 【修正】旧実装は moneyEvent ハンドラ内で task.wait(0.3) しており、
--   Remoteハンドラをyieldさせていた（毎秒発火するので詰まる）。
--   task.delay に逃がしてハンドラは即座に返す。
-- ============================================
function UIModule.flash(inst, flashColor, restoreColor, property)
	property = property or "TextColor3"
	TweenService:Create(inst, TweenInfo.new(Constants.UI.TWEEN_FAST),
		{ [property] = flashColor }):Play()
	task.delay(Constants.UI.TWEEN_FAST + 0.1, function()
		if inst and inst.Parent then
			TweenService:Create(inst, TweenInfo.new(Constants.UI.TWEEN_NORMAL),
				{ [property] = restoreColor }):Play()
		end
	end)
end

-- ============================================
-- 通知システム
--
-- 旧実装は固定位置に生成していたため、通知が重なって読めなかった。
-- キューで管理し、上から順に積む。上限を超えたら古いものから消す。
-- ============================================
function UIModule.createNotifier(screenGui, isMobile)
	local container = Instance.new("Frame")
	container.Name                   = "Notifications"
	-- 右上に出すと、同じ右上にあるミッションパネルのカードに通知が重なって
	-- 数秒間読めなくなるため、画面左（ミッションパネルと反対側）に出す。
	-- スマホ：左上は 📋/🐾 ボタン、上中央はチュートリアルの吹き出しが使うので、
	--   ボタン列の右・吹き出しの下に出す（右側のミッションパネルには重ねない）
	container.AnchorPoint            = Vector2.new(0, 0)
	container.Position               = isMobile
		and UDim2.new(0, 84, 0, 144)
		or  UDim2.new(0, 12, 0, 72)
	container.Size                   = isMobile
		and UDim2.new(0.56, -100, 0, 200)
		or  UDim2.new(0.3, 0, 0, 300)
	container.BackgroundTransparency = 1
	container.Active                 = false
	container.ZIndex                 = 50
	container.Parent                 = screenGui

	local layout = Instance.new("UIListLayout")
	layout.Padding              = UDim.new(0, 6)
	layout.HorizontalAlignment  = Enum.HorizontalAlignment.Left
	layout.VerticalAlignment    = Enum.VerticalAlignment.Top
	layout.SortOrder            = Enum.SortOrder.LayoutOrder
	layout.Parent               = container

	local active = {}
	local counter = 0

	local function dismiss(popup)
		if not popup or not popup.Parent then return end
		local idx = table.find(active, popup)
		if idx then table.remove(active, idx) end
		TweenService:Create(popup, TweenInfo.new(Constants.UI.TWEEN_NORMAL), {
			BackgroundTransparency = 1,
			Position = UDim2.new(-1, -40, 0, 0),
		}):Play()
		for _, d in ipairs(popup:GetDescendants()) do
			if d:IsA("TextLabel") then
				TweenService:Create(d, TweenInfo.new(Constants.UI.TWEEN_NORMAL),
					{ TextTransparency = 1 }):Play()
			end
		end
		task.delay(Constants.UI.TWEEN_NORMAL + 0.05, function()
			if popup and popup.Parent then popup:Destroy() end
		end)
	end

	local function show(text, kind)
		local accent =
			kind == "success" and UIModule.Colors.success
			or kind == "warn"   and UIModule.Colors.warn
			or kind == "danger" and UIModule.Colors.danger
			or UIModule.Colors.neonBlue

		counter += 1
		local popup = Instance.new("Frame")
		popup.Size                   = UDim2.new(1, 0, 0, isMobile and 52 or 46)
		popup.BackgroundColor3       = UIModule.Colors.bgCard
		popup.BackgroundTransparency = 0.05
		popup.BorderSizePixel        = 0
		popup.LayoutOrder            = counter
		popup.ZIndex                 = 51
		popup.Parent                 = container
		UIModule.corner(popup, 8)
		UIModule.stroke(popup, accent, 1.5, 0.3)

		-- 左のアクセントバーで種類を一目でわかるようにする
		local bar = Instance.new("Frame")
		bar.Size             = UDim2.new(0, 4, 0.7, 0)
		bar.Position         = UDim2.new(0, 6, 0.15, 0)
		bar.BackgroundColor3 = accent
		bar.BorderSizePixel  = 0
		bar.ZIndex           = 52
		bar.Parent           = popup
		UIModule.corner(bar, 2)

		UIModule.label({
			parent = popup,
			text   = text,
			size   = UDim2.new(1, -22, 1, -8),
			pos    = UDim2.new(0, 16, 0, 4),
			color  = UIModule.Colors.white,
			align  = Enum.TextXAlignment.Left,
			wrap   = true,
			bold   = true,
			textSize = isMobile and 13 or 14,
			zIndex = 52,
		})

		-- スライドイン
		popup.Position = UDim2.new(-1, -40, 0, 0)
		TweenService:Create(popup,
			TweenInfo.new(Constants.UI.TWEEN_NORMAL, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
			{ Position = UDim2.new(0, 0, 0, 0) }):Play()

		table.insert(active, popup)

		-- 上限を超えたら古いものから消す
		while #active > Constants.UI.NOTIFY_MAX do
			dismiss(active[1])
		end

		task.delay(Constants.UI.NOTIFY_DURATION, function()
			dismiss(popup)
		end)

		return popup
	end

	return { show = show, container = container }
end

return UIModule
