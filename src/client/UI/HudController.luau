--!strict
--[[
	HudController (Client): HUD responsive con UIScale dinámico sobre lienzo virtual 1280×720.
	- Cero solapamientos en cualquier resolución (Studio estrecho, 1080p, móvil, tablet).
	- Paleta arcade pizarra-marino (#22293C), esquinas limpias, padding generoso (UI/UX),
	  contraste AA+ en píldoras de técnicas y minimapa circular con radar en vivo.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

export type MoveBadgeData = {
	id: string,
	name: string,
	level: number,
	affinity: string?,
}

export type ItemBadgeData = {
	id: string,
	name: string,
	icon: string?,
	stacks: number,
	rarity: string?,
}

export type RadarBlip = {
	dx: number,
	dz: number,
	kind: "enemy" | "elite" | "boss" | "portal",
}

export type BossHudData = {
	name: string,
	hp: number,
	maxHp: number,
}

export type StatsPayload = {
	hp: number?,
	maxHp: number?,
	level: number?,
	xp: number?,
	xpToNext: number?,
	ultCharge: number?,
	ultName: string?,
	kills: number?,
	gold: number?,
	alive: boolean?,
	moves: { MoveBadgeData }?,
	items: { ItemBadgeData }?,
	boss: BossHudData?,
}

export type HudOpts = {
	onUltimate: (() -> ())?,
}

export type HudObj = {
	setVisible: (self: HudObj, visible: boolean) -> (),
	updateStats: (self: HudObj, data: StatsPayload) -> (),
	updateClock: (self: HudObj, elapsedSeconds: number, zoneDurationSeconds: number?, totalRunSeconds: number?) -> (),
	setZone: (self: HudObj, stage: number, zoneKey: string?, finalSwarm: boolean?, zoneName: string?) -> (),
	setZoneObjective: (self: HudObj, text: string, color: Color3?) -> (),
	setBoss: (self: HudObj, boss: BossHudData?) -> (),
	showLevelUpToast: (self: HudObj, newLevel: number) -> (),
	showBanner: (self: HudObj, text: string, color: Color3?, subtitle: string?) -> (),
	updateRadar: (self: HudObj, camYawRad: number, blips: { RadarBlip }) -> (),
	resetRun: (self: HudObj) -> (),
	update: (self: HudObj, dt: number) -> (),
	destroy: (self: HudObj) -> (),
}

local HudController = {}

local DESIGN_W = 1280
local DESIGN_H = 720

local NAVY_BG = Color3.fromHex("#22293C")
local NAVY_DEEP = Color3.fromHex("#161B29")
local NAVY_PILL = Color3.fromHex("#342F54")
local BORDER_DARK = Color3.fromHex("#10141F")
local BORDER_SOFT = Color3.fromHex("#3D4866")
local TEXT_WHITE = Color3.fromRGB(248, 250, 255)
local TEXT_MUTED = Color3.fromRGB(174, 184, 210)
local TEXT_DIM = Color3.fromRGB(118, 128, 156)

local COLOR_EMERALD = Color3.fromHex("#46C966")
local COLOR_EMERALD_DARK = Color3.fromHex("#2C9448")
local COLOR_GOLD = Color3.fromHex("#FFC93C")
local COLOR_CRIMSON = Color3.fromHex("#E04656")
local COLOR_CYAN = Color3.fromHex("#4CD8FF")
local COLOR_ORANGE = Color3.fromHex("#FF9638")
local COLOR_PURPLE = Color3.fromHex("#9E5CFF")

local AFFINITY_COLORS: { [string]: Color3 } = {
	Fuego = Color3.fromHex("#FF5447"),
	Rayo = Color3.fromHex("#FFD43B"),
	AguaHielo = Color3.fromHex("#3FA9F5"),
	Viento = Color3.fromHex("#46C966"),
	Energia = Color3.fromHex("#FF9638"),
	Espada = Color3.fromHex("#A5B6D0"),
	Sombra = Color3.fromHex("#9B5CFF"),
	Marcial = Color3.fromHex("#D48A4B"),
}

local RARITY_COLORS: { [string]: Color3 } = {
	Common = Color3.fromHex("#A5B0C4"),
	Rare = Color3.fromHex("#3F8CFF"),
	Epic = Color3.fromHex("#A855F7"),
	Legendary = Color3.fromHex("#FFC93C"),
}

local ZONE_NAMES: { [number]: string } = {
	[1] = "Bosque Místico",
	[2] = "Valle y Río",
	[3] = "Montaña y Templo",
	[4] = "Cumbre Ancestral",
}

local ZONE_TRIM_COLORS: { [number]: { Color3 } } = {
	[1] = { Color3.fromHex("#5AD96E"), Color3.fromHex("#34A853") },
	[2] = { Color3.fromHex("#FF9E44"), Color3.fromHex("#E65C4F") },
	[3] = { Color3.fromHex("#64C8FF"), Color3.fromHex("#3B7CE6") },
	[4] = { Color3.fromHex("#B76BFF"), Color3.fromHex("#6E3CE6") },
}

local BANNER_DURATION = 1.85
local RADAR_MAX_STUDS = 120
local MAX_RADAR_DOTS = 28

local function addCorner(inst: GuiObject, radiusPx: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radiusPx)
	c.Parent = inst
end

local function addPillCorner(inst: GuiObject)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = inst
end

local function addBorder(inst: GuiObject, color: Color3, thickness: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

local function addTextStroke(label: GuiObject, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = BORDER_DARK
	s.Thickness = thickness or 2
	s.Transparency = 0.08
	s.Parent = label
end

local function applyDiagonalSheen(parent: GuiObject, colA: Color3, colB: Color3): UIGradient
	local g = Instance.new("UIGradient")
	g.Rotation = 38
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0.0, colA),
		ColorSequenceKeypoint.new(0.24, colB),
		ColorSequenceKeypoint.new(0.48, colA),
		ColorSequenceKeypoint.new(0.74, colB),
		ColorSequenceKeypoint.new(1.0, colA),
	})
	g.Parent = parent
	return g
end

local function bindResponsiveScale(root: Frame, uiScale: UIScale): () -> ()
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
		-- Compensa el encogimiento del propio Frame raíz para que siga cubriendo el 100 % × 100 % real del viewport
		root.Size = UDim2.fromScale(1 / s, 1 / s)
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

function HudController.new(opts: HudOpts?): HudObj
	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local onUltimate = if opts ~= nil then opts.onUltimate else nil
	local isTouchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "CombatHud"
	screenGui.ResetOnSpawn = false
	screenGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.DisplayOrder = 10
	screenGui.Parent = playerGui

	-- Contenedor raíz escalado proporcionalmente (1280×720 virtual -> 0 solapes en cualquier pantalla)
	local root = Instance.new("Frame")
	root.Name = "HudRoot"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Parent = screenGui

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 1
	uiScale.Parent = root
	local disconnectScale = bindResponsiveScale(root, uiScale)

	-- =========================================================================
	-- 1. ARRIBA-IZQUIERDA: Tarjeta de Héroe (276×88 px virtuales, margen seguro 20 px)
	-- =========================================================================
	local heroWrap = Instance.new("Frame")
	heroWrap.Name = "HeroLevelCard"
	heroWrap.AnchorPoint = Vector2.new(0, 0)
	heroWrap.Position = UDim2.new(0, 20, 0, 12)
	heroWrap.Size = UDim2.new(0, 276, 0, 92)
	heroWrap.BackgroundTransparency = 1
	heroWrap.Parent = root

	local heroAccent = Instance.new("Frame")
	heroAccent.Name = "AccentRim"
	heroAccent.Position = UDim2.new(0, 44, 0, 10)
	heroAccent.Size = UDim2.new(0, 232, 0, 78)
	heroAccent.BackgroundColor3 = COLOR_EMERALD_DARK
	heroAccent.BorderSizePixel = 0
	heroAccent.ZIndex = 1
	heroAccent.Parent = heroWrap
	addCorner(heroAccent, 16)

	local heroBody = Instance.new("Frame")
	heroBody.Name = "HeroBody"
	heroBody.Position = UDim2.new(0, 40, 0, 6)
	heroBody.Size = UDim2.new(0, 232, 0, 78)
	heroBody.BackgroundColor3 = NAVY_BG
	heroBody.BackgroundTransparency = 0.05
	heroBody.BorderSizePixel = 0
	heroBody.ZIndex = 2
	heroBody.Parent = heroWrap
	addCorner(heroBody, 16)
	addBorder(heroBody, BORDER_DARK, 2.2)

	-- Retrato circular limpio (sin recortarse en el borde izquierdo)
	local ringOuter = Instance.new("Frame")
	ringOuter.Name = "XpRingTrack"
	ringOuter.Position = UDim2.new(0, 0, 0, 4)
	ringOuter.Size = UDim2.new(0, 80, 0, 80)
	ringOuter.BackgroundColor3 = Color3.fromHex("#2F3852")
	ringOuter.BorderSizePixel = 0
	ringOuter.ZIndex = 4
	ringOuter.Parent = heroWrap
	addPillCorner(ringOuter)
	addBorder(ringOuter, BORDER_DARK, 2.8)

	local xpRingFill = Instance.new("Frame")
	xpRingFill.Name = "XpRingFill"
	xpRingFill.Size = UDim2.fromScale(1, 1)
	xpRingFill.BackgroundColor3 = COLOR_EMERALD
	xpRingFill.BorderSizePixel = 0
	xpRingFill.ZIndex = 5
	xpRingFill.Parent = ringOuter
	addPillCorner(xpRingFill)

	local xpRingGrad = Instance.new("UIGradient")
	xpRingGrad.Rotation = -90
	xpRingGrad.Transparency = NumberSequence.new(1)
	xpRingGrad.Parent = xpRingFill

	local portraitInner = Instance.new("Frame")
	portraitInner.Name = "HeroPortrait"
	portraitInner.AnchorPoint = Vector2.new(0.5, 0.5)
	portraitInner.Position = UDim2.fromScale(0.5, 0.5)
	portraitInner.Size = UDim2.new(0, 64, 0, 64)
	portraitInner.BackgroundColor3 = Color3.fromHex("#36455E")
	portraitInner.BorderSizePixel = 0
	portraitInner.ZIndex = 6
	portraitInner.Parent = ringOuter
	addPillCorner(portraitInner)
	addBorder(portraitInner, COLOR_EMERALD, 1.8)

	local heroMark = Instance.new("TextLabel")
	heroMark.Name = "HeroInitial"
	heroMark.Size = UDim2.fromScale(1, 1)
	heroMark.BackgroundTransparency = 1
	heroMark.Font = Enum.Font.FredokaOne
	heroMark.Text = "K"
	heroMark.TextColor3 = TEXT_WHITE
	heroMark.TextSize = 32
	heroMark.ZIndex = 7
	heroMark.Parent = portraitInner
	addTextStroke(heroMark, 2)

	-- Píldora Lv N en el borde inferior del retrato
	local lvBadge = Instance.new("Frame")
	lvBadge.Name = "LevelBadge"
	lvBadge.AnchorPoint = Vector2.new(0.5, 0.5)
	lvBadge.Position = UDim2.new(0.5, 0, 0.96, 0)
	lvBadge.Size = UDim2.new(0, 56, 0, 22)
	lvBadge.BackgroundColor3 = NAVY_DEEP
	lvBadge.BorderSizePixel = 0
	lvBadge.ZIndex = 8
	lvBadge.Parent = ringOuter
	addCorner(lvBadge, 8)
	addBorder(lvBadge, BORDER_SOFT, 1.5)

	local levelLabel = Instance.new("TextLabel")
	levelLabel.Name = "LevelLabel"
	levelLabel.Size = UDim2.fromScale(1, 1)
	levelLabel.BackgroundTransparency = 1
	levelLabel.Font = Enum.Font.FredokaOne
	levelLabel.Text = "Lv 1"
	levelLabel.TextColor3 = TEXT_WHITE
	levelLabel.TextSize = 15
	levelLabel.ZIndex = 9
	levelLabel.Parent = lvBadge

	-- Columna derecha del HeroBody (con 48 px desde el borde izquierdo del HeroBody -> despejada del retrato)
	local heroInfo = Instance.new("Frame")
	heroInfo.Name = "HeroInfo"
	heroInfo.Position = UDim2.new(0, 50, 0, 8)
	heroInfo.Size = UDim2.new(0, 172, 0, 62)
	heroInfo.BackgroundTransparency = 1
	heroInfo.ZIndex = 5
	heroInfo.Parent = heroBody

	local heroInfoLayout = Instance.new("UIListLayout")
	heroInfoLayout.FillDirection = Enum.FillDirection.Vertical
	heroInfoLayout.SortOrder = Enum.SortOrder.LayoutOrder
	heroInfoLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	heroInfoLayout.Padding = UDim.new(0, 3)
	heroInfoLayout.Parent = heroInfo

	local nameRow = Instance.new("Frame")
	nameRow.Name = "NameRow"
	nameRow.LayoutOrder = 1
	nameRow.Size = UDim2.new(1, 0, 0, 22)
	nameRow.BackgroundTransparency = 1
	nameRow.ZIndex = 6
	nameRow.Parent = heroInfo

	local nameLayout = Instance.new("UIListLayout")
	nameLayout.FillDirection = Enum.FillDirection.Horizontal
	nameLayout.SortOrder = Enum.SortOrder.LayoutOrder
	nameLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	nameLayout.Padding = UDim.new(0, 8)
	nameLayout.Parent = nameRow

	local heroName = Instance.new("TextLabel")
	heroName.Name = "HeroName"
	heroName.LayoutOrder = 1
	heroName.Size = UDim2.new(0, 72, 1, 0)
	heroName.BackgroundTransparency = 1
	heroName.Font = Enum.Font.FredokaOne
	heroName.TextXAlignment = Enum.TextXAlignment.Left
	heroName.Text = "Kaze"
	heroName.TextColor3 = TEXT_WHITE
	heroName.TextSize = 20
	heroName.ZIndex = 7
	heroName.Parent = nameRow

	local affPill = Instance.new("TextLabel")
	affPill.Name = "AffinityPill"
	affPill.LayoutOrder = 2
	affPill.Size = UDim2.new(0, 64, 0, 19)
	affPill.BackgroundColor3 = COLOR_EMERALD
	affPill.Font = Enum.Font.BuilderSansBold
	affPill.Text = "Viento"
	affPill.TextColor3 = TEXT_WHITE
	affPill.TextSize = 13
	affPill.ZIndex = 7
	affPill.Parent = nameRow
	addPillCorner(affPill)

	local xpLabel = Instance.new("TextLabel")
	xpLabel.Name = "XpLabel"
	xpLabel.LayoutOrder = 2
	xpLabel.Size = UDim2.new(1, 0, 0, 16)
	xpLabel.BackgroundTransparency = 1
	xpLabel.Font = Enum.Font.BuilderSansBold
	xpLabel.TextXAlignment = Enum.TextXAlignment.Left
	xpLabel.Text = "XP 0 / 15"
	xpLabel.TextColor3 = TEXT_MUTED
	xpLabel.TextSize = 13
	xpLabel.ZIndex = 7
	xpLabel.Parent = heroInfo

	local moveDotsRow = Instance.new("Frame")
	moveDotsRow.Name = "MoveDotsRow"
	moveDotsRow.LayoutOrder = 3
	moveDotsRow.Size = UDim2.new(1, 0, 0, 22)
	moveDotsRow.BackgroundTransparency = 1
	moveDotsRow.ZIndex = 6
	moveDotsRow.Parent = heroInfo

	local moveDotsLayout = Instance.new("UIListLayout")
	moveDotsLayout.FillDirection = Enum.FillDirection.Horizontal
	moveDotsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	moveDotsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	moveDotsLayout.Padding = UDim.new(0, 6)
	moveDotsLayout.Parent = moveDotsRow

	type MoveDotView = { frame: Frame, stroke: UIStroke, text: TextLabel }
	local moveDotViews: { MoveDotView } = {}
	for i = 1, 3 do
		local dot = Instance.new("Frame")
		dot.Name = "MoveDot_" .. tostring(i)
		dot.LayoutOrder = i
		dot.Size = UDim2.new(0, 21, 0, 21)
		dot.BackgroundColor3 = Color3.fromHex("#3D455C")
		dot.BorderSizePixel = 0
		dot.ZIndex = 7
		dot.Parent = moveDotsRow
		addPillCorner(dot)
		local dStroke = addBorder(dot, BORDER_DARK, 1.5)

		local dTxt = Instance.new("TextLabel")
		dTxt.Size = UDim2.fromScale(1, 1)
		dTxt.BackgroundTransparency = 1
		dTxt.Font = Enum.Font.FredokaOne
		dTxt.Text = ""
		dTxt.TextColor3 = TEXT_WHITE
		dTxt.TextSize = 13
		dTxt.ZIndex = 8
		dTxt.Parent = dot

		moveDotViews[i] = { frame = dot, stroke = dStroke, text = dTxt }
	end

	-- =========================================================================
	-- 2. ARRIBA-CENTRO: Barra ancha de Zona (560×98 px virtuales -> >100 px de aire a cada lado!)
	-- =========================================================================
	local topCenterWrap = Instance.new("Frame")
	topCenterWrap.Name = "ClockCard"
	topCenterWrap.AnchorPoint = Vector2.new(0.5, 0)
	topCenterWrap.Position = UDim2.new(0.5, 0, 0, 12)
	topCenterWrap.Size = UDim2.new(0, 560, 0, 96)
	topCenterWrap.BackgroundTransparency = 1
	topCenterWrap.Parent = root

	local topBar = Instance.new("Frame")
	topBar.Name = "ZoneTopBar"
	topBar.Position = UDim2.new(0, 0, 0, 0)
	topBar.Size = UDim2.new(1, 0, 0, 64)
	topBar.BackgroundColor3 = NAVY_BG
	topBar.BackgroundTransparency = 0.05
	topBar.BorderSizePixel = 0
	topBar.ZIndex = 2
	topBar.Parent = topCenterWrap
	addCorner(topBar, 14)
	addBorder(topBar, BORDER_DARK, 2.2)

	-- Franja superior con esquinas redondeadas e inset de 10 px para no sobresalir jamás de los bordes curvos
	local topTrim = Instance.new("Frame")
	topTrim.Name = "TopTrim"
	topTrim.AnchorPoint = Vector2.new(0.5, 0)
	topTrim.Position = UDim2.new(0.5, 0, 0, 2)
	topTrim.Size = UDim2.new(1, -20, 0, 4)
	topTrim.BackgroundColor3 = COLOR_EMERALD
	topTrim.BorderSizePixel = 0
	topTrim.ZIndex = 3
	topTrim.Parent = topBar
	addPillCorner(topTrim)
	local topTrimGrad = applyDiagonalSheen(topTrim, ZONE_TRIM_COLORS[1][1], ZONE_TRIM_COLORS[1][2])

	-- Bloque izquierdo (186 px de ancho -> termina en X=202, dejando 20 px de aire antes del reloj en X=216)
	local leftZoneCol = Instance.new("Frame")
	leftZoneCol.Name = "ZoneLeftInfo"
	leftZoneCol.Position = UDim2.new(0, 16, 0, 10)
	leftZoneCol.Size = UDim2.new(0, 186, 0, 46)
	leftZoneCol.BackgroundTransparency = 1
	leftZoneCol.ZIndex = 3
	leftZoneCol.Parent = topBar

	local zoneNameLabel = Instance.new("TextLabel")
	zoneNameLabel.Name = "ZoneNameLabel"
	zoneNameLabel.Position = UDim2.new(0, 0, 0, 0)
	zoneNameLabel.Size = UDim2.new(1, 0, 0, 22)
	zoneNameLabel.BackgroundTransparency = 1
	zoneNameLabel.Font = Enum.Font.FredokaOne
	zoneNameLabel.TextXAlignment = Enum.TextXAlignment.Left
	zoneNameLabel.Text = "Bosque Místico"
	zoneNameLabel.TextColor3 = TEXT_WHITE
	zoneNameLabel.TextSize = 18
	zoneNameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	zoneNameLabel.ZIndex = 4
	zoneNameLabel.Parent = leftZoneCol

	local zoneRow = Instance.new("Frame")
	zoneRow.Name = "ZoneProgressRow"
	zoneRow.Position = UDim2.new(0, 0, 0, 25)
	zoneRow.Size = UDim2.new(1, 0, 0, 20)
	zoneRow.BackgroundTransparency = 1
	zoneRow.ZIndex = 4
	zoneRow.Parent = leftZoneCol

	local zoneRowLayout = Instance.new("UIListLayout")
	zoneRowLayout.FillDirection = Enum.FillDirection.Horizontal
	zoneRowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	zoneRowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	zoneRowLayout.Padding = UDim.new(0, 5)
	zoneRowLayout.Parent = zoneRow

	local ZONE_TAGS = { "1", "2", "3", "★" }
	local zonePills: { TextLabel } = {}
	for i = 1, 4 do
		local dot = Instance.new("TextLabel")
		dot.Name = "ZoneTag_" .. tostring(i)
		dot.LayoutOrder = i
		dot.Size = UDim2.new(0, 19, 0, 19)
		dot.BackgroundColor3 = Color3.fromHex("#3B425B")
		dot.Font = Enum.Font.FredokaOne
		dot.Text = ZONE_TAGS[i]
		dot.TextColor3 = TEXT_MUTED
		dot.TextSize = 12
		dot.ZIndex = 5
		dot.Parent = zoneRow
		addPillCorner(dot)
		zonePills[i] = dot
	end

	local diffPill = Instance.new("TextLabel")
	diffPill.Name = "DiffPill"
	diffPill.LayoutOrder = 5
	diffPill.Size = UDim2.new(0, 62, 0, 18)
	diffPill.BackgroundColor3 = COLOR_EMERALD
	diffPill.Font = Enum.Font.BuilderSansBold
	diffPill.Text = "NORMAL"
	diffPill.TextColor3 = TEXT_WHITE
	diffPill.TextSize = 11
	diffPill.ZIndex = 5
	diffPill.Parent = zoneRow
	addPillCorner(diffPill)

	-- Bloque derecho (186 px de ancho -> empieza en X=358, dejando 20 px de aire tras el reloj en X=344)
	local rightZoneCol = Instance.new("Frame")
	rightZoneCol.Name = "ZoneRightInfo"
	rightZoneCol.AnchorPoint = Vector2.new(1, 0)
	rightZoneCol.Position = UDim2.new(1, -16, 0, 10)
	rightZoneCol.Size = UDim2.new(0, 186, 0, 46)
	rightZoneCol.BackgroundTransparency = 1
	rightZoneCol.ZIndex = 3
	rightZoneCol.Parent = topBar

	local totalClockLabel = Instance.new("TextLabel")
	totalClockLabel.Name = "TotalClockLabel"
	totalClockLabel.Position = UDim2.new(0, 0, 0, 0)
	totalClockLabel.Size = UDim2.new(1, 0, 0, 22)
	totalClockLabel.BackgroundTransparency = 1
	totalClockLabel.Font = Enum.Font.FredokaOne
	totalClockLabel.TextXAlignment = Enum.TextXAlignment.Right
	totalClockLabel.Text = "0:00.0"
	totalClockLabel.TextColor3 = TEXT_WHITE
	totalClockLabel.TextSize = 18
	totalClockLabel.ZIndex = 4
	totalClockLabel.Parent = rightZoneCol

	local objectiveLabel = Instance.new("TextLabel")
	objectiveLabel.Name = "ObjectiveLabel"
	objectiveLabel.Position = UDim2.new(0, 0, 0, 25)
	objectiveLabel.Size = UDim2.new(1, 0, 0, 18)
	objectiveLabel.BackgroundTransparency = 1
	objectiveLabel.Font = Enum.Font.BuilderSansBold
	objectiveLabel.TextXAlignment = Enum.TextXAlignment.Right
	objectiveLabel.Text = "Jefe en curso"
	objectiveLabel.TextColor3 = TEXT_MUTED
	objectiveLabel.TextSize = 14
	objectiveLabel.ZIndex = 4
	objectiveLabel.Parent = rightZoneCol

	-- Píldora central sobresaliente del Reloj Regresivo (128×40 px centrada en X=280 -> 216..344)
	local clockPill = Instance.new("Frame")
	clockPill.Name = "ClockPill"
	clockPill.AnchorPoint = Vector2.new(0.5, 0.5)
	clockPill.Position = UDim2.new(0.5, 0, 0, 42)
	clockPill.Size = UDim2.new(0, 128, 0, 40)
	clockPill.BackgroundColor3 = NAVY_PILL
	clockPill.BorderSizePixel = 0
	clockPill.ZIndex = 6
	clockPill.Parent = topCenterWrap
	addPillCorner(clockPill)
	local clockPillStroke = addBorder(clockPill, BORDER_DARK, 2.4)

	local cpLayout = Instance.new("UIListLayout")
	cpLayout.FillDirection = Enum.FillDirection.Horizontal
	cpLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cpLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	cpLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	cpLayout.Padding = UDim.new(0, 8)
	cpLayout.Parent = clockPill

	local clockOrb = Instance.new("Frame")
	clockOrb.Name = "ClockEmblem"
	clockOrb.LayoutOrder = 1
	clockOrb.Size = UDim2.new(0, 20, 0, 20)
	clockOrb.BackgroundColor3 = COLOR_EMERALD
	clockOrb.BorderSizePixel = 0
	clockOrb.ZIndex = 7
	clockOrb.Parent = clockPill
	addPillCorner(clockOrb)
	addBorder(clockOrb, TEXT_WHITE, 2)

	local clockLabel = Instance.new("TextLabel")
	clockLabel.Name = "ClockLabel"
	clockLabel.LayoutOrder = 2
	clockLabel.Size = UDim2.new(0, 74, 0, 32)
	clockLabel.BackgroundTransparency = 1
	clockLabel.Font = Enum.Font.FredokaOne
	clockLabel.Text = "3:00"
	clockLabel.TextColor3 = TEXT_WHITE
	clockLabel.TextSize = 24
	clockLabel.ZIndex = 7
	clockLabel.Parent = clockPill
	addTextStroke(clockLabel, 2)

	-- Sub-píldora flotante debajo del reloj (Oro · KOs)
	local subPill = Instance.new("Frame")
	subPill.Name = "CountersCard"
	subPill.AnchorPoint = Vector2.new(0.5, 0)
	subPill.Position = UDim2.new(0.5, 0, 0, 64)
	subPill.Size = UDim2.new(0, 196, 0, 30)
	subPill.BackgroundColor3 = NAVY_DEEP
	subPill.BackgroundTransparency = 0.06
	subPill.BorderSizePixel = 0
	subPill.ZIndex = 5
	subPill.Parent = topCenterWrap
	addPillCorner(subPill)
	addBorder(subPill, BORDER_DARK, 2)

	local spLayout = Instance.new("UIListLayout")
	spLayout.FillDirection = Enum.FillDirection.Horizontal
	spLayout.SortOrder = Enum.SortOrder.LayoutOrder
	spLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	spLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	spLayout.Padding = UDim.new(0, 16)
	spLayout.Parent = subPill

	local goldLabel = Instance.new("TextLabel")
	goldLabel.Name = "GoldLabel"
	goldLabel.LayoutOrder = 1
	goldLabel.Size = UDim2.new(0, 72, 0, 24)
	goldLabel.BackgroundTransparency = 1
	goldLabel.Font = Enum.Font.FredokaOne
	goldLabel.Text = "◆ 0"
	goldLabel.TextColor3 = COLOR_GOLD
	goldLabel.TextSize = 16
	goldLabel.ZIndex = 6
	goldLabel.Parent = subPill

	local koLabel = Instance.new("TextLabel")
	koLabel.Name = "KoLabel"
	koLabel.LayoutOrder = 2
	koLabel.Size = UDim2.new(0, 72, 0, 24)
	koLabel.BackgroundTransparency = 1
	koLabel.Font = Enum.Font.FredokaOne
	koLabel.Text = "⚔ 0"
	koLabel.TextColor3 = Color3.fromRGB(255, 118, 130)
	koLabel.TextSize = 16
	koLabel.ZIndex = 6
	koLabel.Parent = subPill

	-- =========================================================================
	-- 2b. BARRA DE VIDA DEL JEFE DE ZONA (440×48 px centrada bajo CountersCard, visible solo con Jefe vivo)
	-- =========================================================================
	local bossBarWrap = Instance.new("Frame")
	bossBarWrap.Name = "BossBar"
	bossBarWrap.AnchorPoint = Vector2.new(0.5, 0)
	bossBarWrap.Position = UDim2.new(0.5, 0, 0, 114)
	bossBarWrap.Size = UDim2.new(0, 440, 0, 48)
	bossBarWrap.BackgroundColor3 = NAVY_BG
	bossBarWrap.BackgroundTransparency = 0.05
	bossBarWrap.BorderSizePixel = 0
	bossBarWrap.Visible = false
	bossBarWrap.ZIndex = 6
	bossBarWrap.Parent = root
	addCorner(bossBarWrap, 12)
	addBorder(bossBarWrap, COLOR_CRIMSON, 2.2)

	local bossNameLabel = Instance.new("TextLabel")
	bossNameLabel.Name = "BossName"
	bossNameLabel.Position = UDim2.new(0, 14, 0, 5)
	bossNameLabel.Size = UDim2.new(0.62, -14, 0, 18)
	bossNameLabel.BackgroundTransparency = 1
	bossNameLabel.Font = Enum.Font.FredokaOne
	bossNameLabel.TextXAlignment = Enum.TextXAlignment.Left
	bossNameLabel.Text = "⚔ Guardián del Bosque"
	bossNameLabel.TextColor3 = COLOR_GOLD
	bossNameLabel.TextSize = 15
	bossNameLabel.ZIndex = 7
	bossNameLabel.Parent = bossBarWrap

	local bossHpValueLabel = Instance.new("TextLabel")
	bossHpValueLabel.Name = "BossHpValue"
	bossHpValueLabel.AnchorPoint = Vector2.new(1, 0)
	bossHpValueLabel.Position = UDim2.new(1, -14, 0, 5)
	bossHpValueLabel.Size = UDim2.new(0.38, -14, 0, 18)
	bossHpValueLabel.BackgroundTransparency = 1
	bossHpValueLabel.Font = Enum.Font.BuilderSansBold
	bossHpValueLabel.TextXAlignment = Enum.TextXAlignment.Right
	bossHpValueLabel.Text = "11500 / 11500 HP"
	bossHpValueLabel.TextColor3 = TEXT_WHITE
	bossHpValueLabel.TextSize = 13
	bossHpValueLabel.ZIndex = 7
	bossHpValueLabel.Parent = bossBarWrap

	local bossTrack = Instance.new("Frame")
	bossTrack.Name = "BossHpTrack"
	bossTrack.Position = UDim2.new(0, 14, 0, 27)
	bossTrack.Size = UDim2.new(1, -28, 0, 13)
	bossTrack.BackgroundColor3 = NAVY_DEEP
	bossTrack.BorderSizePixel = 0
	bossTrack.ZIndex = 7
	bossTrack.Parent = bossBarWrap
	addPillCorner(bossTrack)
	addBorder(bossTrack, BORDER_DARK, 1.4)

	local bossFill = Instance.new("Frame")
	bossFill.Name = "BossHpFill"
	bossFill.Size = UDim2.fromScale(1, 1)
	bossFill.BackgroundColor3 = COLOR_CRIMSON
	bossFill.BorderSizePixel = 0
	bossFill.ZIndex = 8
	bossFill.Parent = bossTrack
	addPillCorner(bossFill)

	local bossFillGrad = Instance.new("UIGradient")
	bossFillGrad.Color = ColorSequence.new(Color3.fromHex("#E04656"), Color3.fromHex("#FF7B3B"))
	bossFillGrad.Parent = bossFill

	-- Muescas de fase al 66% y 33%
	for _, frac in { 0.33, 0.66 } do
		local notch = Instance.new("Frame")
		notch.AnchorPoint = Vector2.new(0.5, 0)
		notch.Position = UDim2.fromScale(frac, 0)
		notch.Size = UDim2.new(0, 2, 1, 0)
		notch.BackgroundColor3 = NAVY_DEEP
		notch.BackgroundTransparency = 0.25
		notch.BorderSizePixel = 0
		notch.ZIndex = 9
		notch.Parent = bossTrack
	end

	-- =========================================================================
	-- 3. ARRIBA-DERECHA: Minimapa circular (124×124 px virtuales, margen seguro 20 px)
	-- =========================================================================
	local radarWrap = Instance.new("Frame")
	radarWrap.Name = "MinimapWrap"
	radarWrap.AnchorPoint = Vector2.new(1, 0)
	radarWrap.Position = UDim2.new(1, -20, 0, 12)
	radarWrap.Size = UDim2.new(0, 140, 0, 176)
	radarWrap.BackgroundTransparency = 1
	radarWrap.Parent = root

	local radarFrame = Instance.new("Frame")
	radarFrame.Name = "Minimap"
	radarFrame.AnchorPoint = Vector2.new(1, 0)
	radarFrame.Position = UDim2.new(1, 0, 0, 0)
	radarFrame.Size = UDim2.new(0, 124, 0, 124)
	radarFrame.BackgroundColor3 = Color3.fromHex("#222840")
	radarFrame.BackgroundTransparency = 0.06
	radarFrame.BorderSizePixel = 0
	radarFrame.ClipsDescendants = true
	radarFrame.ZIndex = 2
	radarFrame.Parent = radarWrap
	addPillCorner(radarFrame)
	addBorder(radarFrame, COLOR_CRIMSON, 3.0)

	local radarRing = Instance.new("Frame")
	radarRing.AnchorPoint = Vector2.new(0.5, 0.5)
	radarRing.Position = UDim2.fromScale(0.5, 0.5)
	radarRing.Size = UDim2.new(0, 64, 0, 64)
	radarRing.BackgroundTransparency = 1
	radarRing.ZIndex = 3
	radarRing.Parent = radarFrame
	addPillCorner(radarRing)
	addBorder(radarRing, Color3.fromHex("#364162"), 1.2)

	local compassLabels: { { label: TextLabel, angle: number } } = {}
	for _, cDef in {
		{ text = "N", ang = 0 },
		{ text = "E", ang = math.pi * 0.5 },
		{ text = "S", ang = math.pi },
		{ text = "W", ang = -math.pi * 0.5 },
	} do
		local cl = Instance.new("TextLabel")
		cl.Name = "Compass_" .. cDef.text
		cl.AnchorPoint = Vector2.new(0.5, 0.5)
		cl.Size = UDim2.new(0, 18, 0, 18)
		cl.BackgroundColor3 = if cDef.text == "N" then COLOR_CRIMSON else NAVY_DEEP
		cl.BackgroundTransparency = if cDef.text == "N" then 0.08 else 0.30
		cl.Font = Enum.Font.BuilderSansBold
		cl.Text = cDef.text
		cl.TextColor3 = TEXT_WHITE
		cl.TextSize = 11
		cl.ZIndex = 5
		cl.Parent = radarFrame
		addPillCorner(cl)
		table.insert(compassLabels, { label = cl, angle = cDef.ang })
	end

	local playerDot = Instance.new("Frame")
	playerDot.Name = "PlayerBlip"
	playerDot.AnchorPoint = Vector2.new(0.5, 0.5)
	playerDot.Position = UDim2.fromScale(0.5, 0.5)
	playerDot.Size = UDim2.new(0, 10, 0, 10)
	playerDot.BackgroundColor3 = COLOR_EMERALD
	playerDot.BorderSizePixel = 0
	playerDot.ZIndex = 7
	playerDot.Parent = radarFrame
	addPillCorner(playerDot)
	addBorder(playerDot, TEXT_WHITE, 1.8)

	local radarDots: { Frame } = {}
	for i = 1, MAX_RADAR_DOTS do
		local d = Instance.new("Frame")
		d.Name = "Blip_" .. tostring(i)
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Size = UDim2.new(0, 6, 0, 6)
		d.BackgroundColor3 = COLOR_CRIMSON
		d.BorderSizePixel = 0
		d.Visible = false
		d.ZIndex = 6
		d.Parent = radarFrame
		addPillCorner(d)
		radarDots[i] = d
	end

	-- Píldora compacta de ítems debajo del minimapa (margen 10 px)
	local itemsRow = Instance.new("Frame")
	itemsRow.Name = "ItemsBar"
	itemsRow.AnchorPoint = Vector2.new(1, 0)
	itemsRow.Position = UDim2.new(1, 0, 0, 134)
	itemsRow.Size = UDim2.new(0, 260, 0, 34)
	itemsRow.BackgroundTransparency = 1
	itemsRow.Visible = false
	itemsRow.Parent = radarWrap

	local itemsLayout = Instance.new("UIListLayout")
	itemsLayout.FillDirection = Enum.FillDirection.Horizontal
	itemsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	itemsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	itemsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	itemsLayout.Padding = UDim.new(0, 6)
	itemsLayout.Parent = itemsRow

	type ItemSlotView = { frame: Frame, stroke: UIStroke, label: TextLabel }
	local itemSlotViews: { ItemSlotView } = {}
	for i = 1, 6 do
		local slot = Instance.new("Frame")
		slot.Name = "ItemSlot_" .. tostring(i)
		slot.LayoutOrder = i
		slot.Size = UDim2.new(0, 44, 0, 30)
		slot.BackgroundColor3 = NAVY_BG
		slot.BackgroundTransparency = 0.08
		slot.BorderSizePixel = 0
		slot.Visible = false
		slot.Parent = itemsRow
		addCorner(slot, 10)
		local iStroke = addBorder(slot, BORDER_SOFT, 1.8)

		local iLbl = Instance.new("TextLabel")
		iLbl.Size = UDim2.fromScale(1, 1)
		iLbl.BackgroundTransparency = 1
		iLbl.Font = Enum.Font.BuilderSansBold
		iLbl.Text = ""
		iLbl.TextColor3 = TEXT_WHITE
		iLbl.TextSize = 14
		iLbl.Parent = slot

		itemSlotViews[i] = { frame = slot, stroke = iStroke, label = iLbl }
	end

	-- =========================================================================
	-- 4. ABAJO-CENTRO: Píldoras espaciosas de técnicas (padding y contraste AA+)
	-- =========================================================================
	local loadoutBar = Instance.new("Frame")
	loadoutBar.Name = "LoadoutBar"
	loadoutBar.AnchorPoint = Vector2.new(0.5, 1)
	loadoutBar.Position = UDim2.new(0.5, 0, 1, -18)
	loadoutBar.Size = UDim2.new(0, 560, 0, 46)
	loadoutBar.BackgroundTransparency = 1
	loadoutBar.Parent = root

	local loadoutLayout = Instance.new("UIListLayout")
	loadoutLayout.FillDirection = Enum.FillDirection.Horizontal
	loadoutLayout.SortOrder = Enum.SortOrder.LayoutOrder
	loadoutLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	loadoutLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	loadoutLayout.Padding = UDim.new(0, 12)
	loadoutLayout.Parent = loadoutBar

	type MoveSlotView = { frame: Frame, stroke: UIStroke, nameLabel: TextLabel, lvlBadge: TextLabel }
	local moveSlotViews: { MoveSlotView } = {}
	for i = 1, 3 do
		local slot = Instance.new("Frame")
		slot.Name = "MoveSlot_" .. tostring(i)
		slot.LayoutOrder = i
		slot.Size = UDim2.new(0, 174, 0, 44)
		slot.BackgroundColor3 = NAVY_BG
		slot.BackgroundTransparency = 0.06
		slot.BorderSizePixel = 0
		slot.Parent = loadoutBar
		addCorner(slot, 13)
		local sStroke = addBorder(slot, BORDER_SOFT, 2.0)

		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 12)
		pad.PaddingRight = UDim.new(0, 10)
		pad.Parent = slot

		local mName = Instance.new("TextLabel")
		mName.Name = "MoveName"
		mName.AnchorPoint = Vector2.new(0, 0.5)
		mName.Position = UDim2.new(0, 0, 0.5, 0)
		mName.Size = UDim2.new(1, -50, 0, 24)
		mName.BackgroundTransparency = 1
		mName.Font = Enum.Font.BuilderSansBold
		mName.TextXAlignment = Enum.TextXAlignment.Left
		mName.Text = "Ranura libre"
		mName.TextColor3 = TEXT_DIM
		mName.TextSize = 14
		mName.TextTruncate = Enum.TextTruncate.AtEnd
		mName.Parent = slot

		local mLvl = Instance.new("TextLabel")
		mLvl.Name = "MoveLevel"
		mLvl.AnchorPoint = Vector2.new(1, 0.5)
		mLvl.Position = UDim2.new(1, 0, 0.5, 0)
		mLvl.Size = UDim2.new(0, 44, 0, 24)
		mLvl.BackgroundColor3 = COLOR_EMERALD
		mLvl.Font = Enum.Font.FredokaOne
		mLvl.Text = "Nv.1"
		mLvl.TextColor3 = TEXT_WHITE
		mLvl.TextSize = 14
		mLvl.Visible = false
		mLvl.Parent = slot
		addCorner(mLvl, 8)

		moveSlotViews[i] = { frame = slot, stroke = sStroke, nameLabel = mName, lvlBadge = mLvl }
	end

	-- =========================================================================
	-- 5. ABAJO-DERECHA: Botón circular Ultimate [R] (84×84 px virtuales, margen 20 px)
	-- =========================================================================
	local ultBtn = Instance.new("TextButton")
	ultBtn.Name = "UltimateButton"
	ultBtn.AnchorPoint = Vector2.new(1, 1)
	ultBtn.Position = UDim2.new(1, -22, 1, -18)
	ultBtn.Size = UDim2.new(0, 84, 0, 84)
	ultBtn.BackgroundColor3 = NAVY_BG
	ultBtn.BackgroundTransparency = 0.05
	ultBtn.BorderSizePixel = 0
	ultBtn.Text = ""
	ultBtn.AutoButtonColor = false
	ultBtn.ZIndex = 5
	ultBtn.Parent = root
	addPillCorner(ultBtn)
	local ultStroke = addBorder(ultBtn, BORDER_SOFT, 3.0)

	local ultFill = Instance.new("Frame")
	ultFill.Name = "UltChargeFill"
	ultFill.Size = UDim2.fromScale(1, 1)
	ultFill.BackgroundColor3 = COLOR_ORANGE
	ultFill.BackgroundTransparency = 0.12
	ultFill.BorderSizePixel = 0
	ultFill.ZIndex = 6
	ultFill.Parent = ultBtn
	addPillCorner(ultFill)

	local ultFillGrad = Instance.new("UIGradient")
	ultFillGrad.Rotation = -90
	ultFillGrad.Transparency = NumberSequence.new(1)
	ultFillGrad.Parent = ultFill

	local ultInner = Instance.new("Frame")
	ultInner.AnchorPoint = Vector2.new(0.5, 0.5)
	ultInner.Position = UDim2.fromScale(0.5, 0.5)
	ultInner.Size = UDim2.new(0, 66, 0, 66)
	ultInner.BackgroundColor3 = NAVY_DEEP
	ultInner.BorderSizePixel = 0
	ultInner.ZIndex = 7
	ultInner.Parent = ultBtn
	addPillCorner(ultInner)

	local ultText = Instance.new("TextLabel")
	ultText.Name = "UltLabel"
	ultText.Size = UDim2.fromScale(0.92, 0.86)
	ultText.Position = UDim2.fromScale(0.5, 0.5)
	ultText.AnchorPoint = Vector2.new(0.5, 0.5)
	ultText.BackgroundTransparency = 1
	ultText.Font = Enum.Font.FredokaOne
	ultText.Text = if isTouchOnly then "0%" else "0%\n[R]"
	ultText.TextColor3 = TEXT_WHITE
	ultText.TextSize = 18
	ultText.ZIndex = 8
	ultText.Parent = ultInner
	addTextStroke(ultText, 1.8)

	ultBtn.Activated:Connect(function()
		if onUltimate ~= nil then
			onUltimate()
		end
	end)

	-- =========================================================================
	-- 6. BANNER CENTRAL ESTILO CINTA DIAGONAL + SUBTÍTULO (540×92 px virtuales)
	-- =========================================================================
	local bannerWrap = Instance.new("Frame")
	bannerWrap.Name = "EventBannerWrap"
	bannerWrap.AnchorPoint = Vector2.new(0.5, 0)
	bannerWrap.Position = UDim2.new(0.5, 0, 0, 128)
	bannerWrap.Size = UDim2.new(0, 540, 0, 92)
	bannerWrap.BackgroundTransparency = 1
	bannerWrap.Visible = false
	bannerWrap.ZIndex = 20
	bannerWrap.Parent = root

	local bannerRibbon = Instance.new("Frame")
	bannerRibbon.Name = "Ribbon"
	bannerRibbon.AnchorPoint = Vector2.new(0.5, 0)
	bannerRibbon.Position = UDim2.fromScale(0.5, 0)
	bannerRibbon.Size = UDim2.new(1, 0, 0, 58)
	bannerRibbon.BackgroundColor3 = COLOR_EMERALD
	bannerRibbon.BackgroundTransparency = 0.06
	bannerRibbon.BorderSizePixel = 0
	bannerRibbon.ZIndex = 20
	bannerRibbon.Parent = bannerWrap
	addCorner(bannerRibbon, 14)
	local bannerGrad = applyDiagonalSheen(bannerRibbon, COLOR_EMERALD, COLOR_EMERALD_DARK)

	local bannerText = Instance.new("TextLabel")
	bannerText.Name = "BannerTitle"
	bannerText.Size = UDim2.new(1, -24, 1, 0)
	bannerText.Position = UDim2.fromScale(0.5, 0.5)
	bannerText.AnchorPoint = Vector2.new(0.5, 0.5)
	bannerText.BackgroundTransparency = 1
	bannerText.Font = Enum.Font.FredokaOne
	bannerText.Text = "¡NIVEL 2!"
	bannerText.TextColor3 = TEXT_WHITE
	bannerText.TextSize = 30
	bannerText.ZIndex = 21
	bannerText.Parent = bannerRibbon
	addTextStroke(bannerText, 2.6)

	local bannerSubPill = Instance.new("Frame")
	bannerSubPill.Name = "BannerSubtitlePill"
	bannerSubPill.AnchorPoint = Vector2.new(0.5, 1)
	bannerSubPill.Position = UDim2.new(0.5, 0, 1, 0)
	bannerSubPill.Size = UDim2.new(0, 380, 0, 28)
	bannerSubPill.BackgroundColor3 = NAVY_DEEP
	bannerSubPill.BackgroundTransparency = 0.14
	bannerSubPill.BorderSizePixel = 0
	bannerSubPill.Visible = false
	bannerSubPill.ZIndex = 21
	bannerSubPill.Parent = bannerWrap
	addPillCorner(bannerSubPill)

	local bannerSubText = Instance.new("TextLabel")
	bannerSubText.Size = UDim2.new(1, -20, 1, 0)
	bannerSubText.Position = UDim2.fromScale(0.5, 0.5)
	bannerSubText.AnchorPoint = Vector2.new(0.5, 0.5)
	bannerSubText.BackgroundTransparency = 1
	bannerSubText.Font = Enum.Font.BuilderSansBold
	bannerSubText.Text = ""
	bannerSubText.TextColor3 = TEXT_WHITE
	bannerSubText.TextSize = 14
	bannerSubText.ZIndex = 22
	bannerSubText.Parent = bannerSubPill

	-- =========================================================================
	-- Estado interno y helpers
	-- =========================================================================
	local curLevel = 1
	local curXp = 0
	local curXpToNext = 15
	local curKills = 0
	local curGold = 0
	local curUlt = 0
	local smoothXpFrac = 0
	local smoothUltFrac = 0
	local pulseClock = 0
	local curClockStr = "3:00"
	local curTotalClockStr = "0:00.0"
	local curStage = 1
	local curFinalSwarm = false
	local toastAge = 0
	local toastActive = false

	local function applyGradFill(grad: UIGradient, frac: number)
		local f = math.clamp(frac, 0, 1)
		if f <= 0.005 then
			grad.Transparency = NumberSequence.new(1)
		elseif f >= 0.995 then
			grad.Transparency = NumberSequence.new(0)
		else
			local edge = math.min(0.995, f + 0.004)
			grad.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(f, 0),
				NumberSequenceKeypoint.new(edge, 1),
				NumberSequenceKeypoint.new(1, 1),
			})
		end
	end

	local function refreshUltText()
		local pct = math.floor(math.clamp(curUlt, 0, 1) * 100 + 0.5)
		if curUlt >= 1.0 - 1e-4 then
			ultText.Text = if isTouchOnly then "ULT\nLISTA" else "ULT\n[R]"
			ultText.TextColor3 = COLOR_GOLD
			ultFill.BackgroundColor3 = COLOR_GOLD
			ultStroke.Color = COLOR_GOLD
		else
			ultText.Text = if isTouchOnly then string.format("%d%%", pct) else string.format("%d%%\n[R]", pct)
			ultText.TextColor3 = TEXT_WHITE
			ultFill.BackgroundColor3 = COLOR_ORANGE
			ultStroke.Color = BORDER_SOFT
		end
	end

	local function refreshMoves(moves: { MoveBadgeData }?)
		for i = 1, 3 do
			local sv = moveSlotViews[i]
			local dv = moveDotViews[i]
			local m = if moves ~= nil then moves[i] else nil
			if m ~= nil then
				local col = AFFINITY_COLORS[m.affinity or ""] or COLOR_CYAN
				sv.stroke.Color = col
				sv.frame.BackgroundTransparency = 0.05
				sv.nameLabel.Text = m.name
				sv.nameLabel.TextColor3 = TEXT_WHITE
				sv.nameLabel.TextXAlignment = Enum.TextXAlignment.Left
				sv.nameLabel.Size = UDim2.new(1, -50, 0, 24)
				sv.lvlBadge.Visible = true
				sv.lvlBadge.BackgroundColor3 = col
				sv.lvlBadge.Text = "Nv." .. tostring(m.level)
				dv.frame.BackgroundColor3 = col
				dv.text.Text = tostring(m.level)
			else
				sv.stroke.Color = BORDER_SOFT
				sv.frame.BackgroundTransparency = 0.28
				sv.nameLabel.Text = "Ranura libre"
				sv.nameLabel.TextColor3 = TEXT_DIM
				sv.nameLabel.TextXAlignment = Enum.TextXAlignment.Center
				sv.nameLabel.Size = UDim2.new(1, 0, 0, 24)
				sv.lvlBadge.Visible = false
				dv.frame.BackgroundColor3 = Color3.fromHex("#3D455C")
				dv.text.Text = ""
			end
		end
	end

	local function refreshItems(items: { ItemBadgeData }?)
		local count = if items ~= nil then #items else 0
		itemsRow.Visible = count > 0
		for i = 1, 6 do
			local iv = itemSlotViews[i]
			local it = if items ~= nil then items[i] else nil
			if it ~= nil then
				iv.frame.Visible = true
				iv.stroke.Color = RARITY_COLORS[it.rarity or "Common"] or BORDER_SOFT
				local ico = it.icon or "★"
				iv.label.Text = if it.stacks > 1 then (ico .. "×" .. tostring(it.stacks)) else ico
			else
				iv.frame.Visible = false
			end
		end
	end

	local function refreshZoneVisuals(customZoneName: string?)
		zoneNameLabel.Text = customZoneName or ZONE_NAMES[curStage] or "Bosque Místico"
		local trimCols = ZONE_TRIM_COLORS[curStage] or ZONE_TRIM_COLORS[1]
		topTrimGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0.0, trimCols[1]),
			ColorSequenceKeypoint.new(0.25, trimCols[2]),
			ColorSequenceKeypoint.new(0.5, trimCols[1]),
			ColorSequenceKeypoint.new(0.75, trimCols[2]),
			ColorSequenceKeypoint.new(1.0, trimCols[1]),
		})

		for i = 1, 4 do
			local pill = zonePills[i]
			if i < curStage then
				pill.BackgroundColor3 = COLOR_EMERALD
				pill.TextColor3 = TEXT_WHITE
			elseif i == curStage then
				pill.BackgroundColor3 = if curFinalSwarm
					then COLOR_CRIMSON
					elseif i == 4 then COLOR_PURPLE
					else COLOR_GOLD
				pill.TextColor3 = if curFinalSwarm or i == 4 then TEXT_WHITE else BORDER_DARK
			else
				pill.BackgroundColor3 = Color3.fromHex("#3B425B")
				pill.TextColor3 = TEXT_MUTED
			end
		end

		if curFinalSwarm then
			clockLabel.TextColor3 = Color3.fromRGB(255, 115, 125)
			clockPillStroke.Color = COLOR_CRIMSON
			clockOrb.BackgroundColor3 = COLOR_CRIMSON
		else
			clockLabel.TextColor3 = TEXT_WHITE
			clockPillStroke.Color = BORDER_DARK
			clockOrb.BackgroundColor3 = trimCols[1]
		end
	end

	local self = {} :: any

	function self:setVisible(visible: boolean)
		screenGui.Enabled = visible
	end

	function self:showBanner(text: string, color: Color3?, subtitle: string?)
		local c = color or COLOR_EMERALD
		local dark = Color3.new(c.R * 0.72, c.G * 0.72, c.B * 0.72)
		bannerRibbon.BackgroundColor3 = c
		bannerGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0.0, c),
			ColorSequenceKeypoint.new(0.24, dark),
			ColorSequenceKeypoint.new(0.48, c),
			ColorSequenceKeypoint.new(0.74, dark),
			ColorSequenceKeypoint.new(1.0, c),
		})
		bannerText.Text = text
		bannerText.TextTransparency = 0
		bannerRibbon.BackgroundTransparency = 0.06
		if subtitle ~= nil and #subtitle > 0 then
			bannerSubText.Text = subtitle
			bannerSubText.TextTransparency = 0
			bannerSubPill.BackgroundTransparency = 0.14
			bannerSubPill.Visible = true
		else
			bannerSubPill.Visible = false
		end
		bannerWrap.Visible = true
		toastAge = 0
		toastActive = true
	end

	function self:showLevelUpToast(newLevel: number)
		self:showBanner(string.format("¡NIVEL %d!", newLevel), COLOR_ORANGE, "Elige una mejora para tu personaje")
	end

	function self:setZone(stage: number, _zoneKey: string?, finalSwarm: boolean?, zoneName: string?)
		curStage = math.clamp(math.floor(stage), 1, 4)
		curFinalSwarm = finalSwarm == true
		refreshZoneVisuals(zoneName)
	end

	function self:setZoneObjective(text: string, color: Color3?)
		objectiveLabel.Text = text
		objectiveLabel.TextColor3 = color or TEXT_MUTED
	end

	function self:setBoss(boss: BossHudData?)
		if boss == nil or boss.maxHp <= 0 or boss.hp <= 0 then
			bossBarWrap.Visible = false
			return
		end
		bossBarWrap.Visible = true
		bossNameLabel.Text = "⚔ " .. boss.name
		bossHpValueLabel.Text = string.format("%d / %d HP", math.max(0, math.round(boss.hp)), math.max(1, math.round(boss.maxHp)))
		local frac = math.clamp(boss.hp / math.max(1, boss.maxHp), 0, 1)
		bossFill.Size = UDim2.fromScale(frac, 1)
	end

	function self:updateRadar(camYawRad: number, blips: { RadarBlip })
		local cosY = math.cos(camYawRad)
		local sinY = math.sin(camYawRad)

		for i = 1, #compassLabels do
			local c = compassLabels[i]
			local a = c.angle - camYawRad
			c.label.Position = UDim2.fromScale(0.5 + math.sin(a) * 0.41, 0.5 - math.cos(a) * 0.41)
		end

		local n = math.min(#blips, MAX_RADAR_DOTS)
		for i = 1, MAX_RADAR_DOTS do
			local dot = radarDots[i]
			if i <= n then
				local b = blips[i]
				local localRight = b.dx * cosY - b.dz * sinY
				local localFwd = -b.dx * sinY - b.dz * cosY
				local nx = localRight / RADAR_MAX_STUDS
				local ny = -localFwd / RADAR_MAX_STUDS
				local dist = math.sqrt(nx * nx + ny * ny)
				if dist > 0.82 then
					local scale = 0.82 / dist
					nx *= scale
					ny *= scale
				end
				dot.Position = UDim2.fromScale(0.5 + nx * 0.46, 0.5 + ny * 0.46)
				if b.kind == "portal" then
					dot.Size = UDim2.new(0, 11, 0, 11)
					dot.BackgroundColor3 = COLOR_CYAN
				elseif b.kind == "boss" then
					dot.Size = UDim2.new(0, 11, 0, 11)
					dot.BackgroundColor3 = COLOR_GOLD
				elseif b.kind == "elite" then
					dot.Size = UDim2.new(0, 8, 0, 8)
					dot.BackgroundColor3 = COLOR_ORANGE
				else
					dot.Size = UDim2.new(0, 5, 0, 5)
					dot.BackgroundColor3 = COLOR_CRIMSON
				end
				dot.Visible = true
			else
				dot.Visible = false
			end
		end
	end

	function self:resetRun()
		curLevel, curXp, curXpToNext, curKills, curGold, curUlt = 1, 0, 15, 0, 0, 0
		curStage, curFinalSwarm, smoothUltFrac, smoothXpFrac = 1, false, 0, 0
		curClockStr, curTotalClockStr, toastActive = "3:00", "0:00.0", false
		bannerWrap.Visible = false
		bossBarWrap.Visible = false
		levelLabel.Text = "Lv 1"
		xpLabel.Text = "XP 0 / 15"
		clockLabel.Text = "3:00"
		totalClockLabel.Text = "0:00.0"
		objectiveLabel.Text = "Jefe en curso"
		objectiveLabel.TextColor3 = TEXT_MUTED
		koLabel.Text = "⚔ 0"
		goldLabel.Text = "◆ 0"
		refreshZoneVisuals(ZONE_NAMES[1])
		refreshUltText()
		refreshMoves(nil)
		refreshItems(nil)
		applyGradFill(xpRingGrad, 0)
		applyGradFill(ultFillGrad, 0)
	end

	function self:updateStats(data: StatsPayload)
		local lvlChanged = false
		if type(data.level) == "number" then
			local newLvl = math.max(1, math.floor(data.level))
			if newLvl > curLevel then
				lvlChanged = true
			end
			curLevel = newLvl
			levelLabel.Text = "Lv " .. tostring(curLevel)
		end
		if type(data.xp) == "number" then
			curXp = math.max(0, data.xp)
		end
		if type(data.xpToNext) == "number" then
			curXpToNext = math.max(1, data.xpToNext)
		end
		xpLabel.Text = string.format("XP %d / %d", math.floor(curXp), math.round(curXpToNext))
		if lvlChanged then
			smoothXpFrac = 0
		end
		if type(data.kills) == "number" then
			curKills = math.max(0, math.floor(data.kills))
			koLabel.Text = "⚔ " .. tostring(curKills)
		end
		if type(data.gold) == "number" then
			curGold = math.max(0, math.floor(data.gold))
			goldLabel.Text = "◆ " .. tostring(curGold)
		end
		if type(data.ultCharge) == "number" then
			curUlt = math.clamp(data.ultCharge, 0, 1)
			refreshUltText()
		end
		if type(data.moves) == "table" then
			refreshMoves(data.moves)
		end
		if type(data.items) == "table" then
			refreshItems(data.items)
		end
	end

	function self:updateClock(elapsedSeconds: number, zoneDurationSeconds: number?, totalRunSeconds: number?)
		local str: string
		if curStage >= 4 then
			local total = math.max(0, math.floor(elapsedSeconds))
			str = string.format("%d:%02d", math.floor(total / 60), total % 60)
		elseif zoneDurationSeconds ~= nil and zoneDurationSeconds > 0 then
			local rem = zoneDurationSeconds - elapsedSeconds
			if rem > 0 then
				local cr = math.ceil(rem)
				str = string.format("%d:%02d", math.floor(cr / 60), cr % 60)
			else
				local ov = math.max(0, math.floor(-rem))
				str = string.format("+%d:%02d", math.floor(ov / 60), ov % 60)
			end
		else
			local total = math.max(0, math.floor(elapsedSeconds))
			str = string.format("%d:%02d", math.floor(total / 60), total % 60)
		end
		if str ~= curClockStr then
			curClockStr = str
			clockLabel.Text = str
		end
		local runT = math.max(0, totalRunSeconds or elapsedSeconds)
		local mins = math.floor(runT / 60)
		local secs = runT - mins * 60
		local tStr = string.format("%d:%04.1f", mins, secs)
		if tStr ~= curTotalClockStr then
			curTotalClockStr = tStr
			totalClockLabel.Text = tStr
		end
	end

	function self:update(dt: number)
		local targetFrac = math.clamp(curXp / math.max(1, curXpToNext), 0, 1)
		local alpha = 1 - math.exp(-dt * 12)
		smoothXpFrac += (targetFrac - smoothXpFrac) * alpha
		applyGradFill(xpRingGrad, smoothXpFrac)
		smoothUltFrac += (curUlt - smoothUltFrac) * alpha
		applyGradFill(ultFillGrad, smoothUltFrac)
		if curUlt >= 1.0 - 1e-4 then
			pulseClock += dt
			ultStroke.Thickness = 3.2 + 1.2 * math.sin(pulseClock * 7.0)
		else
			pulseClock = 0
			ultStroke.Thickness = 2.8
		end
		if toastActive then
			toastAge += dt
			local t = toastAge / BANNER_DURATION
			if t >= 1 then
				toastActive = false
				bannerWrap.Visible = false
			elseif t > 0.72 then
				local f = (t - 0.72) / 0.28
				bannerRibbon.BackgroundTransparency = 0.06 + 0.94 * f
				bannerText.TextTransparency = f
				bannerSubPill.BackgroundTransparency = 0.14 + 0.86 * f
				bannerSubText.TextTransparency = f
			end
		end
	end

	function self:destroy()
		disconnectScale()
		screenGui:Destroy()
	end

	applyGradFill(xpRingGrad, 0)
	applyGradFill(ultFillGrad, 0)
	refreshZoneVisuals(ZONE_NAMES[1])
	refreshUltText()
	refreshMoves(nil)
	self:updateRadar(0, {})
	return self :: HudObj
end

return HudController
