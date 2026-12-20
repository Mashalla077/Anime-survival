--!strict
--[[
	LevelUpModal (Client): Selector de cartas responsive (UIScale dinámico sobre 1280×720).
	- Fondo atenuado limpio (el HUD se oculta mientras el modal está abierto para 0 solapes).
	- Cinta coral-naranja "¡Nivel N!", barra regresiva fina, 3–4 cartas verticales con esquinas
	  superiores perfectamente redondeadas, tags arriba despejados del ícono central y glifos 100 % visibles.
	- Botones píldora inferiores (Reroll [F], Skip [X], Banish [Z]) y tira de técnicas equipadas.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

export type CardData = {
	cardId: string,
	kind: string,
	targetId: string,
	level: number,
	rarity: string,
	title: string,
	desc: string,
}

export type OfferPayload = {
	offerId: number,
	kind: string?,
	cards: { CardData },
	rerolls: number,
	skips: number,
	banishes: number,
	timeoutSeconds: number?,
}

export type SubmitPayload = {
	offerId: number,
	action: "Pick" | "Reroll" | "Skip" | "Banish",
	slot: number?,
}

export type ModalObj = {
	showOffer: (self: ModalObj, offer: OfferPayload, levelNum: number?) -> (),
	setActiveMoves: (self: ModalObj, moves: { { name: string, level: number } }) -> (),
	hide: (self: ModalObj) -> (),
	isOpen: (self: ModalObj) -> boolean,
	update: (self: ModalObj, dt: number) -> (),
	destroy: (self: ModalObj) -> (),
}

local LevelUpModal = {}

local DESIGN_W = 1280
local DESIGN_H = 720

local CARD_BG = Color3.fromHex("#22293C")
local CHIP_DARK = Color3.fromHex("#161B29")
local STROKE_DARK = Color3.fromHex("#10141F")
local TEXT_WHITE = Color3.fromRGB(248, 250, 255)
local TEXT_SUB = Color3.fromRGB(178, 188, 214)

local COLOR_CORAL_A = Color3.fromHex("#FFA43A")
local COLOR_CORAL_B = Color3.fromHex("#FF5E5E")
local COLOR_REROLL = Color3.fromHex("#3686F7")
local COLOR_SKIP = Color3.fromHex("#2E354C")
local COLOR_BANISH = Color3.fromHex("#E64856")
local COLOR_EMERALD = Color3.fromHex("#46C966")

local RARITY_STYLE: { [string]: { topA: Color3, topB: Color3, accent: Color3, label: string, badge: string } } = {
	Common = {
		topA = Color3.fromHex("#D2D8E6"),
		topB = Color3.fromHex("#B7C0D4"),
		accent = Color3.fromHex("#9AA6BF"),
		label = "Común",
		badge = "I",
	},
	Rare = {
		topA = Color3.fromHex("#57A8FF"),
		topB = Color3.fromHex("#3984E8"),
		accent = Color3.fromHex("#4C9AFF"),
		label = "Rara",
		badge = "II",
	},
	Epic = {
		topA = Color3.fromHex("#B66BFF"),
		topB = Color3.fromHex("#8D42E6"),
		accent = Color3.fromHex("#B05CFF"),
		label = "Épica",
		badge = "III",
	},
	Legendary = {
		topA = Color3.fromHex("#FFD54A"),
		topB = Color3.fromHex("#F59E28"),
		accent = Color3.fromHex("#FFC93C"),
		label = "Legendaria",
		badge = "MAX",
	},
}

local MOVE_TOP_A = Color3.fromHex("#7AE87A")
local MOVE_TOP_B = Color3.fromHex("#48C75A")

local KIND_SUBTITLES: { [string]: string } = {
	NewMove = "Nueva técnica",
	MoveLevel = "Mejora de técnica",
	Item = "Objeto pasivo",
	Stat = "Mejora de atributo",
}

-- Íconos 100 % visibles en BuilderSansBold / Roblox sin glifos vacíos
local TARGET_ICONS: { [string]: string } = {
	stat_damage = "⚔",
	stat_attack_speed = "⚡",
	stat_max_hp = "♥",
	stat_armor = "🛡",
	stat_move_speed = "»",
	stat_area = "◎",
	stat_crit = "★",
	stat_projectiles = "+1",
	stat_pickup = "🧲",
	stat_xp = "XP",
}

local KIND_DEFAULT_ICONS: { [string]: string } = {
	NewMove = "⚡",
	MoveLevel = "⚔",
	Item = "★",
	Stat = "+",
}

local KEY_TO_SLOT: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.KeypadOne] = 1,
	[Enum.KeyCode.KeypadTwo] = 2,
	[Enum.KeyCode.KeypadThree] = 3,
	[Enum.KeyCode.KeypadFour] = 4,
}

type CardView = {
	button: TextButton,
	stroke: UIStroke,
	headerGrad: UIGradient,
	headerBand: Frame,
	headerSeam: Frame,
	leftTag: TextLabel,
	rightTag: TextLabel,
	iconLabel: TextLabel,
	titleLabel: TextLabel,
	subLabel: TextLabel,
	descLabel: TextLabel,
	keyChip: TextLabel,
	baseAccent: Color3,
}

local function addCorner(obj: GuiObject, px: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px)
	c.Parent = obj
end

local function addPillCorner(obj: GuiObject)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = obj
end

local function addTextStroke(label: GuiObject, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = STROKE_DARK
	s.Thickness = thickness or 2.2
	s.Transparency = 0.08
	s.Parent = label
end

local function bindResponsiveScale(host: Frame, uiScale: UIScale): () -> ()
	local camConn: RBXScriptConnection? = nil
	local function updateScale()
		local cam = Workspace.CurrentCamera
		if cam == nil then
			return
		end
		local vp = cam.ViewportSize
		if vp.X <= 0 or vp.Y <= 0 then
			return
		end
		local s = math.clamp(math.min(vp.X / DESIGN_W, vp.Y / DESIGN_H), 0.50, 1.15)
		uiScale.Scale = s
		host.Size = UDim2.fromScale(1 / s, 1 / s)
	end
	local function hookCam()
		if camConn ~= nil then
			camConn:Disconnect()
			camConn = nil
		end
		local cam = Workspace.CurrentCamera
		if cam ~= nil then
			camConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
			updateScale()
		end
	end
	local wsConn = Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hookCam)
	hookCam()
	return function()
		wsConn:Disconnect()
		if camConn ~= nil then
			camConn:Disconnect()
		end
	end
end

local function makePillButton(parent: Instance, name: string, color: Color3): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = UDim2.new(0, 176, 0, 48)
	btn.BackgroundColor3 = color
	btn.Font = Enum.Font.FredokaOne
	btn.TextColor3 = TEXT_WHITE
	btn.TextSize = 18
	btn.AutoButtonColor = true
	btn.Parent = parent
	addPillCorner(btn)

	local str = Instance.new("UIStroke")
	str.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	str.Color = STROKE_DARK
	str.Thickness = 2.4
	str.Parent = btn

	return btn
end

function LevelUpModal.new(onSubmit: (payload: SubmitPayload) -> ()): ModalObj
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "LevelUpModalGui"
	screenGui.ResetOnSpawn = false
	screenGui.ScreenInsets = Enum.ScreenInsets.None
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.DisplayOrder = 30
	screenGui.Enabled = false
	screenGui.Parent = playerGui

	-- Viñeta de pantalla completa para enfocar el selector sin distracciones
	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromHex("#0D121F")
	backdrop.BackgroundTransparency = 0.42
	backdrop.BorderSizePixel = 0
	backdrop.Parent = screenGui

	local scaleHost = Instance.new("Frame")
	scaleHost.Name = "ScaleHost"
	scaleHost.Size = UDim2.fromScale(1, 1)
	scaleHost.BackgroundTransparency = 1
	scaleHost.Parent = backdrop

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 1
	uiScale.Parent = scaleHost
	local disconnectScale = bindResponsiveScale(scaleHost, uiScale)

	-- Contenedor centrado de tamaño virtual fijo (880×580 px dentro de 1280×720 -> amplio margen vertical/horizontal)
	local stack = Instance.new("Frame")
	stack.Name = "ModalStack"
	stack.AnchorPoint = Vector2.new(0.5, 0.5)
	stack.Position = UDim2.fromScale(0.5, 0.52)
	stack.Size = UDim2.new(0, 920, 0, 560)
	stack.BackgroundTransparency = 1
	stack.Parent = scaleHost

	local mainLayout = Instance.new("UIListLayout")
	mainLayout.FillDirection = Enum.FillDirection.Vertical
	mainLayout.SortOrder = Enum.SortOrder.LayoutOrder
	mainLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	mainLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	mainLayout.Padding = UDim.new(0, 14)
	mainLayout.Parent = stack

	-- 1. Cinta coral-naranja inclinada ("¡Nivel N!")
	local ribbon = Instance.new("Frame")
	ribbon.Name = "HeaderRibbon"
	ribbon.LayoutOrder = 1
	ribbon.Size = UDim2.new(0, 300, 0, 58)
	ribbon.BackgroundColor3 = COLOR_CORAL_A
	ribbon.BorderSizePixel = 0
	ribbon.Rotation = -1.2
	ribbon.Parent = stack
	addCorner(ribbon, 14)

	local ribStroke = Instance.new("UIStroke")
	ribStroke.Color = STROKE_DARK
	ribStroke.Thickness = 2.6
	ribStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ribStroke.Parent = ribbon

	local ribGrad = Instance.new("UIGradient")
	ribGrad.Rotation = 18
	ribGrad.Color = ColorSequence.new(COLOR_CORAL_A, COLOR_CORAL_B)
	ribGrad.Parent = ribbon

	local header = Instance.new("TextLabel")
	header.Name = "Header"
	header.Size = UDim2.fromScale(0.92, 0.88)
	header.Position = UDim2.fromScale(0.5, 0.5)
	header.AnchorPoint = Vector2.new(0.5, 0.5)
	header.BackgroundTransparency = 1
	header.Font = Enum.Font.FredokaOne
	header.Text = "¡Nivel 2!"
	header.TextColor3 = TEXT_WHITE
	header.TextSize = 34
	header.Parent = ribbon
	addTextStroke(header, 2.6)

	-- 2. Barra regresiva fina de auto-selección (20 s)
	local timerBg = Instance.new("Frame")
	timerBg.Name = "TimerBg"
	timerBg.LayoutOrder = 2
	timerBg.Size = UDim2.new(0, 360, 0, 22)
	timerBg.BackgroundColor3 = CHIP_DARK
	timerBg.BackgroundTransparency = 0.12
	timerBg.BorderSizePixel = 0
	timerBg.Parent = stack
	addPillCorner(timerBg)

	local timerFill = Instance.new("Frame")
	timerFill.Name = "TimerFill"
	timerFill.Size = UDim2.fromScale(1, 1)
	timerFill.BackgroundColor3 = COLOR_REROLL
	timerFill.BorderSizePixel = 0
	timerFill.Parent = timerBg
	addPillCorner(timerFill)

	local timerLabel = Instance.new("TextLabel")
	timerLabel.Name = "TimerLabel"
	timerLabel.Size = UDim2.fromScale(1, 1)
	timerLabel.BackgroundTransparency = 1
	timerLabel.Font = Enum.Font.BuilderSansBold
	timerLabel.Text = "Auto-selección (carta 1) en 20 s"
	timerLabel.TextColor3 = TEXT_WHITE
	timerLabel.TextSize = 13
	timerLabel.ZIndex = 2
	timerLabel.Parent = timerBg

	-- 3. Fila horizontal de 3–4 cartas verticales (258×336 px cada una con 18 px de aire)
	local cardsRow = Instance.new("Frame")
	cardsRow.Name = "CardsRow"
	cardsRow.LayoutOrder = 3
	cardsRow.Size = UDim2.new(1, 0, 0, 336)
	cardsRow.BackgroundTransparency = 1
	cardsRow.Parent = stack

	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rowLayout.Padding = UDim.new(0, 18)
	rowLayout.Parent = cardsRow

	-- 4. Fila de botones píldora: Reroll [F] · Skip [X] · Banish [Z]
	local actionsRow = Instance.new("Frame")
	actionsRow.Name = "ActionsRow"
	actionsRow.LayoutOrder = 4
	actionsRow.Size = UDim2.new(1, 0, 0, 50)
	actionsRow.BackgroundTransparency = 1
	actionsRow.Parent = stack

	local actLayout = Instance.new("UIListLayout")
	actLayout.FillDirection = Enum.FillDirection.Horizontal
	actLayout.SortOrder = Enum.SortOrder.LayoutOrder
	actLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	actLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	actLayout.Padding = UDim.new(0, 16)
	actLayout.Parent = actionsRow

	local rerollBtn = makePillButton(actionsRow, "RerollBtn", COLOR_REROLL)
	rerollBtn.LayoutOrder = 1
	local skipBtn = makePillButton(actionsRow, "SkipBtn", COLOR_SKIP)
	skipBtn.LayoutOrder = 2
	local banishBtn = makePillButton(actionsRow, "BanishBtn", COLOR_BANISH)
	banishBtn.LayoutOrder = 3

	-- 5. Tira inferior limpia de técnicas equipadas
	local activeMovesRow = Instance.new("Frame")
	activeMovesRow.Name = "ActiveMovesStrip"
	activeMovesRow.LayoutOrder = 5
	activeMovesRow.Size = UDim2.new(1, 0, 0, 30)
	activeMovesRow.BackgroundTransparency = 1
	activeMovesRow.Parent = stack

	local amLayout = Instance.new("UIListLayout")
	amLayout.FillDirection = Enum.FillDirection.Horizontal
	amLayout.SortOrder = Enum.SortOrder.LayoutOrder
	amLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	amLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	amLayout.Padding = UDim.new(0, 10)
	amLayout.Parent = activeMovesRow

	local activeMovePills: { TextLabel } = {}
	for i = 1, 3 do
		local p = Instance.new("TextLabel")
		p.Name = "ActiveMove_" .. tostring(i)
		p.LayoutOrder = i
		p.Size = UDim2.new(0, 156, 0, 28)
		p.BackgroundColor3 = COLOR_EMERALD
		p.Font = Enum.Font.FredokaOne
		p.Text = ""
		p.TextColor3 = TEXT_WHITE
		p.TextSize = 14
		p.Visible = false
		p.Parent = activeMovesRow
		addPillCorner(p)
		activeMovePills[i] = p
	end

	local currentOffer: OfferPayload? = nil
	local currentLevelDisplay = 2
	local banishMode = false
	local timeLeft = 20
	local timeTotal = 20
	local cardViews: { CardView } = {}

	local function refreshBanishVisuals()
		local offer = currentOffer
		if offer == nil then
			return
		end
		if banishMode then
			header.Text = "Destierra una carta"
			ribGrad.Color = ColorSequence.new(COLOR_BANISH, Color3.fromHex("#A82436"))
			banishBtn.Text = "Cancelar [Z]"
			banishBtn.BackgroundColor3 = COLOR_BANISH
		else
			header.Text = string.format("¡Nivel %d!", currentLevelDisplay)
			ribGrad.Color = ColorSequence.new(COLOR_CORAL_A, COLOR_CORAL_B)
			banishBtn.Text = string.format("Banish (%d) [Z]", offer.banishes)
			banishBtn.BackgroundColor3 = if offer.banishes > 0 then COLOR_BANISH else Color3.fromHex("#3A3F52")
		end
		for i = 1, #cardViews do
			if cardViews[i].button.Visible then
				cardViews[i].stroke.Color = if banishMode then COLOR_BANISH else STROKE_DARK
				cardViews[i].stroke.Thickness = if banishMode then 3.4 else 2.8
			end
		end
	end

	local function submitSlot(slot: number)
		local offer = currentOffer
		if offer == nil or slot < 1 or slot > #offer.cards then
			return
		end
		if banishMode then
			banishMode = false
			onSubmit({ offerId = offer.offerId, action = "Banish", slot = slot })
		else
			onSubmit({ offerId = offer.offerId, action = "Pick", slot = slot })
		end
	end

	for i = 1, 4 do
		local btn = Instance.new("TextButton")
		btn.Name = "Card_" .. tostring(i)
		btn.LayoutOrder = i
		btn.Size = UDim2.new(0, 260, 0, 332)
		btn.BackgroundColor3 = CARD_BG
		btn.BorderSizePixel = 0
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.Visible = false
		btn.Parent = cardsRow

		addCorner(btn, 18)
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = STROKE_DARK
		stroke.Thickness = 2.8
		stroke.Parent = btn

		-- Cabecera superior coloreada CON esquinas redondeadas de 18 px + puente inferior plano para unión perfecta
		local headerBand = Instance.new("Frame")
		headerBand.Name = "HeaderBand"
		headerBand.Position = UDim2.new(0, 0, 0, 0)
		headerBand.Size = UDim2.new(1, 0, 0, 126)
		headerBand.BackgroundColor3 = Color3.fromHex("#D2D8E6")
		headerBand.BorderSizePixel = 0
		headerBand.ZIndex = 2
		headerBand.Parent = btn
		addCorner(headerBand, 18)

		local headerGrad = Instance.new("UIGradient")
		headerGrad.Rotation = 38
		headerGrad.Color = ColorSequence.new(Color3.fromHex("#D2D8E6"), Color3.fromHex("#B7C0D4"))
		headerGrad.Parent = headerBand

		-- Tira plana de 18 px en la base de la cabecera para que la transición al cuerpo oscuro sea recta
		local headerSeam = Instance.new("Frame")
		headerSeam.Name = "HeaderSeam"
		headerSeam.AnchorPoint = Vector2.new(0, 1)
		headerSeam.Position = UDim2.new(0, 0, 1, 0)
		headerSeam.Size = UDim2.new(1, 0, 0, 18)
		headerSeam.BackgroundColor3 = Color3.fromHex("#B7C0D4")
		headerSeam.BorderSizePixel = 0
		headerSeam.ZIndex = 2
		headerSeam.Parent = headerBand

		-- Fila superior de tags (Y=12..34 px) completamente despejada del círculo central (Y=46..106 px)
		local leftTag = Instance.new("TextLabel")
		leftTag.Name = "LeftTag"
		leftTag.Position = UDim2.new(0, 12, 0, 12)
		leftTag.Size = UDim2.new(0, 96, 0, 24)
		leftTag.BackgroundColor3 = CHIP_DARK
		leftTag.BackgroundTransparency = 0.08
		leftTag.Font = Enum.Font.BuilderSansBold
		leftTag.Text = "Común"
		leftTag.TextColor3 = TEXT_WHITE
		leftTag.TextSize = 13
		leftTag.ZIndex = 4
		leftTag.Parent = headerBand
		addPillCorner(leftTag)

		local rightTag = Instance.new("TextLabel")
		rightTag.Name = "RightTag"
		rightTag.AnchorPoint = Vector2.new(1, 0)
		rightTag.Position = UDim2.new(1, -12, 0, 12)
		rightTag.Size = UDim2.new(0, 74, 0, 24)
		rightTag.BackgroundColor3 = CHIP_DARK
		rightTag.BackgroundTransparency = 0.08
		rightTag.Font = Enum.Font.BuilderSansBold
		rightTag.Text = "NUEVO"
		rightTag.TextColor3 = TEXT_WHITE
		rightTag.TextSize = 13
		rightTag.ZIndex = 4
		rightTag.Parent = headerBand
		addPillCorner(rightTag)

		-- Círculo de emblema central (60×60 px en Y=48..108 -> 14 px de aire respecto a los tags!)
		local iconCircle = Instance.new("Frame")
		iconCircle.Name = "IconCircle"
		iconCircle.AnchorPoint = Vector2.new(0.5, 0)
		iconCircle.Position = UDim2.new(0.5, 0, 0, 48)
		iconCircle.Size = UDim2.new(0, 62, 0, 62)
		iconCircle.BackgroundColor3 = CHIP_DARK
		iconCircle.BackgroundTransparency = 0.14
		iconCircle.BorderSizePixel = 0
		iconCircle.ZIndex = 3
		iconCircle.Parent = headerBand
		addPillCorner(iconCircle)

		local iconLabel = Instance.new("TextLabel")
		iconLabel.Size = UDim2.fromScale(1, 1)
		iconLabel.BackgroundTransparency = 1
		iconLabel.Font = Enum.Font.BuilderSansBold
		iconLabel.Text = "★"
		iconLabel.TextColor3 = TEXT_WHITE
		iconLabel.TextSize = 30
		iconLabel.ZIndex = 4
		iconLabel.Parent = iconCircle

		-- Cuerpo inferior azul marino (Y=126..332 -> 206 px con padding limpio 16 px)
		local body = Instance.new("Frame")
		body.Name = "Body"
		body.Position = UDim2.new(0, 0, 0, 126)
		body.Size = UDim2.new(1, 0, 1, -126)
		body.BackgroundTransparency = 1
		body.ZIndex = 3
		body.Parent = btn

		local bPad = Instance.new("UIPadding")
		bPad.PaddingTop = UDim.new(0, 14)
		bPad.PaddingBottom = UDim.new(0, 14)
		bPad.PaddingLeft = UDim.new(0, 16)
		bPad.PaddingRight = UDim.new(0, 16)
		bPad.Parent = body

		local titleLabel = Instance.new("TextLabel")
		titleLabel.Name = "Title"
		titleLabel.Position = UDim2.new(0, 0, 0, 0)
		titleLabel.Size = UDim2.new(1, 0, 0, 28)
		titleLabel.BackgroundTransparency = 1
		titleLabel.Font = Enum.Font.FredokaOne
		titleLabel.TextXAlignment = Enum.TextXAlignment.Left
		titleLabel.Text = "Mejora"
		titleLabel.TextColor3 = TEXT_WHITE
		titleLabel.TextSize = 23
		titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
		titleLabel.ZIndex = 4
		titleLabel.Parent = body

		local subLabel = Instance.new("TextLabel")
		subLabel.Name = "Subtitle"
		subLabel.Position = UDim2.new(0, 0, 0, 30)
		subLabel.Size = UDim2.new(1, 0, 0, 20)
		subLabel.BackgroundTransparency = 1
		subLabel.Font = Enum.Font.BuilderSansBold
		subLabel.TextXAlignment = Enum.TextXAlignment.Left
		subLabel.Text = "Mejora de atributo"
		subLabel.TextColor3 = TEXT_SUB
		subLabel.TextSize = 14
		subLabel.ZIndex = 4
		subLabel.Parent = body

		local descLabel = Instance.new("TextLabel")
		descLabel.Name = "Desc"
		descLabel.Position = UDim2.new(0, 0, 0, 62)
		descLabel.Size = UDim2.new(1, 0, 0, 82)
		descLabel.BackgroundTransparency = 1
		descLabel.Font = Enum.Font.BuilderSansMedium
		descLabel.TextXAlignment = Enum.TextXAlignment.Left
		descLabel.TextYAlignment = Enum.TextYAlignment.Top
		descLabel.TextWrapped = true
		descLabel.Text = ""
		descLabel.TextColor3 = TEXT_WHITE
		descLabel.TextSize = 16
		descLabel.ZIndex = 4
		descLabel.Parent = body

		local keyChip = Instance.new("TextLabel")
		keyChip.Name = "KeyChip"
		keyChip.AnchorPoint = Vector2.new(1, 1)
		keyChip.Position = UDim2.fromScale(1, 1)
		keyChip.Size = UDim2.new(0, 38, 0, 24)
		keyChip.BackgroundColor3 = CHIP_DARK
		keyChip.Font = Enum.Font.BuilderSansBold
		keyChip.Text = "[" .. tostring(i) .. "]"
		keyChip.TextColor3 = TEXT_SUB
		keyChip.TextSize = 14
		keyChip.ZIndex = 5
		keyChip.Parent = body
		addCorner(keyChip, 7)

		btn.MouseEnter:Connect(function()
			stroke.Color = if banishMode then COLOR_BANISH else TEXT_WHITE
			stroke.Thickness = 3.4
		end)
		btn.MouseLeave:Connect(function()
			stroke.Color = if banishMode then COLOR_BANISH else STROKE_DARK
			stroke.Thickness = if banishMode then 3.4 else 2.8
		end)
		btn.Activated:Connect(function()
			submitSlot(i)
		end)

		cardViews[i] = {
			button = btn,
			stroke = stroke,
			headerGrad = headerGrad,
			headerBand = headerBand,
			headerSeam = headerSeam,
			leftTag = leftTag,
			rightTag = rightTag,
			iconLabel = iconLabel,
			titleLabel = titleLabel,
			subLabel = subLabel,
			descLabel = descLabel,
			keyChip = keyChip,
			baseAccent = Color3.fromHex("#9AA6BF"),
		}
	end

	local function doReroll()
		local offer = currentOffer
		if offer == nil or offer.rerolls <= 0 then
			return
		end
		banishMode = false
		onSubmit({ offerId = offer.offerId, action = "Reroll" })
	end

	local function doSkip()
		local offer = currentOffer
		if offer == nil or offer.skips <= 0 then
			return
		end
		banishMode = false
		onSubmit({ offerId = offer.offerId, action = "Skip" })
	end

	local function toggleBanish()
		local offer = currentOffer
		if offer == nil or offer.banishes <= 0 then
			return
		end
		banishMode = not banishMode
		refreshBanishVisuals()
	end

	rerollBtn.Activated:Connect(doReroll)
	skipBtn.Activated:Connect(doSkip)
	banishBtn.Activated:Connect(toggleBanish)

	local inputConn = UserInputService.InputBegan:Connect(function(inp: InputObject, gameProcessed: boolean)
		if gameProcessed or currentOffer == nil or not screenGui.Enabled then
			return
		end
		local slot = KEY_TO_SLOT[inp.KeyCode]
		if slot ~= nil then
			submitSlot(slot)
		elseif inp.KeyCode == Enum.KeyCode.F then
			doReroll()
		elseif inp.KeyCode == Enum.KeyCode.X then
			doSkip()
		elseif inp.KeyCode == Enum.KeyCode.Z then
			toggleBanish()
		end
	end)

	local self = {} :: any

	function self:setActiveMoves(moves: { { name: string, level: number } })
		for i = 1, 3 do
			local pill = activeMovePills[i]
			local m = moves[i]
			if m ~= nil then
				pill.Text = string.format("%s Nv.%d", m.name, m.level)
				pill.Visible = true
			else
				pill.Visible = false
			end
		end
	end

	function self:showOffer(offer: OfferPayload, levelNum: number?)
		currentOffer = offer
		if type(levelNum) == "number" and levelNum >= 2 then
			currentLevelDisplay = levelNum
		else
			currentLevelDisplay = math.max(2, currentLevelDisplay)
		end
		banishMode = false
		timeTotal = math.max(1, offer.timeoutSeconds or 20)
		timeLeft = timeTotal

		local count = math.clamp(#offer.cards, 1, 4)
		local cardW = if count == 4 then 212 else 264

		for i = 1, 4 do
			local cv = cardViews[i]
			local card = offer.cards[i]
			if card ~= nil then
				local rStyle = RARITY_STYLE[card.rarity] or RARITY_STYLE.Common
				local isNewMove = card.kind == "NewMove"
				local topA = if isNewMove then MOVE_TOP_A else rStyle.topA
				local topB = if isNewMove then MOVE_TOP_B else rStyle.topB
				cv.baseAccent = rStyle.accent
				cv.button.Size = UDim2.new(0, cardW, 0, 332)
				cv.headerBand.BackgroundColor3 = topA
				cv.headerSeam.BackgroundColor3 = topB
				cv.headerGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0.0, topA),
					ColorSequenceKeypoint.new(0.25, topB),
					ColorSequenceKeypoint.new(0.50, topA),
					ColorSequenceKeypoint.new(0.75, topB),
					ColorSequenceKeypoint.new(1.0, topA),
				})
				cv.leftTag.Text = if isNewMove then "Técnica" else rStyle.label
				cv.rightTag.Text = if card.kind == "NewMove" or (card.kind == "Item" and card.level <= 1)
					then "NUEVO"
					elseif card.kind == "MoveLevel" or card.kind == "Item" then "Nv." .. tostring(card.level)
					else rStyle.badge
				cv.iconLabel.Text = TARGET_ICONS[card.targetId] or KIND_DEFAULT_ICONS[card.kind] or "★"
				cv.iconLabel.TextColor3 = topA
				cv.titleLabel.Text = card.title
				cv.subLabel.Text = KIND_SUBTITLES[card.kind] or card.kind
				cv.descLabel.Text = "• " .. card.desc
				cv.keyChip.Text = "[" .. tostring(i) .. "]"
				cv.button.Visible = true
			else
				cv.button.Visible = false
			end
		end

		rerollBtn.Text = string.format("Reroll (%d) [F]", offer.rerolls)
		rerollBtn.BackgroundColor3 = if offer.rerolls > 0 then COLOR_REROLL else Color3.fromHex("#3A3F52")
		skipBtn.Text = string.format("Skip (%d) [X]", offer.skips)
		skipBtn.BackgroundColor3 = if offer.skips > 0 then COLOR_SKIP else Color3.fromHex("#3A3F52")

		refreshBanishVisuals()
		timerFill.Size = UDim2.fromScale(1, 1)
		timerLabel.Text = string.format("Auto-selección (carta 1) en %d s", math.ceil(timeLeft))
		screenGui.Enabled = true
	end

	function self:hide()
		currentOffer = nil
		banishMode = false
		screenGui.Enabled = false
	end

	function self:isOpen(): boolean
		return currentOffer ~= nil and screenGui.Enabled
	end

	function self:update(dt: number)
		if currentOffer == nil or not screenGui.Enabled then
			return
		end
		timeLeft = math.max(0, timeLeft - dt)
		local frac = math.clamp(timeLeft / timeTotal, 0, 1)
		timerFill.Size = UDim2.fromScale(frac, 1)
		timerFill.BackgroundColor3 = if timeLeft <= 5 then COLOR_BANISH else COLOR_REROLL
		timerLabel.Text = string.format("Auto-selección (carta 1) en %d s", math.ceil(timeLeft))
	end

	function self:destroy()
		disconnectScale()
		inputConn:Disconnect()
		screenGui:Destroy()
	end

	return self :: ModalObj
end

return LevelUpModal
