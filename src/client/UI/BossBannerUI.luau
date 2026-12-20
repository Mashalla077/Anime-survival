--!strict
--[[
	BossBannerUI (Client): banner superior del Jefe de Zona (Fase 5 · Bloque 2).
	Se sitúa en el tercio superior de la pantalla, bajo la barra de HUD existente
	(ClockCard, CountersCard y BossBar del HudController) para no solapar sus elementos.
	Muestra nombre, "Fase N/3", barra de vida con marcas al 66 % y 33 %, la barrera
	(tramo de la barra que el jugador aún no puede vaciar) y los números de HP.

	Eventos: onSpawn (BossEvent Spawn), onPhase (BossEvent Phase), onSync (BossSync),
	onDefeat (BossEvent Defeat). Un cambio de fase dispara un destello y un temblor breve;
	la derrota oculta el banner y muestra el toast "¡JEFE DERROTADO!".

	Incluye un núcleo puro (`BossBannerUI.Core`) testeable en Lune sin servicios de Roblox.
]]

local BossBannerUI = {}

-- ============================================================================
-- Núcleo puro (sin Roblox)
-- ============================================================================

local Core = {}
BossBannerUI.Core = Core

local PHASE_COUNT = 3
local FLASH_TIME = 0.45
local SHAKE_PX = 10
local TOAST_TIME = 2.2

-- Limita un valor a [0, 1]; NaN se trata como 0.
function Core.clamp01(v: number): number
	if v ~= v then
		return 0
	end
	return math.clamp(v, 0, 1)
end

-- Fracción de la barra llena: hp / maxHp en [0, 1].
function Core.fillFraction(hp: number, maxHp: number): number
	if maxHp <= 0 then
		return 0
	end
	return Core.clamp01(hp / maxHp)
end

-- Fracción de la barra cubierta por la barrera (suelo de HP que aún no puede perforarse).
function Core.barrierFraction(barrierFloor: number, maxHp: number): number
	if maxHp <= 0 then
		return 0
	end
	return Core.clamp01(barrierFloor / maxHp)
end

-- Fracciones de las marcas de fase sobre la barra (de izquierda a derecha): 33 % y 66 %.
function Core.tickPositions(): { number }
	return { 0.33, 0.66 }
end

-- Fase acotada a 1..3 y entera.
function Core.clampPhase(phase: number): number
	return math.clamp(math.floor(phase), 1, PHASE_COUNT)
end

function Core.phaseLabel(phase: number): string
	return string.format("Fase %d/%d", Core.clampPhase(phase), PHASE_COUNT)
end

function Core.phaseChanged(prevPhase: number, nextPhase: number): boolean
	return Core.clampPhase(prevPhase) ~= Core.clampPhase(nextPhase)
end

-- Texto de HP "actual / máximo" con enteros no negativos.
function Core.hpText(hp: number, maxHp: number): string
	local cur = math.max(0, math.round(hp))
	local max = math.max(0, math.round(maxHp))
	return string.format("HP %d / %d", cur, max)
end

-- Desplazamiento horizontal del panel durante el destello de cambio de fase (decae a 0).
function Core.shakeOffset(flashRemaining: number): number
	if flashRemaining <= 0 then
		return 0
	end
	local k = math.clamp(flashRemaining / FLASH_TIME, 0, 1)
	return math.sin(flashRemaining * 70) * SHAKE_PX * k
end

-- ============================================================================
-- Parte Roblox (solo se ejecuta dentro de BossBannerUI.new; en Lune no se llama)
-- ============================================================================

export type BannerObj = {
	onSpawn: (self: BannerObj, bossId: number, name: string, phase: number) -> (),
	onSync: (self: BannerObj, bossId: number, hp: number, maxHp: number, phase: number, barrierFloor: number) -> (),
	onPhase: (self: BannerObj, bossId: number, phase: number) -> (),
	onDefeat: (self: BannerObj, bossId: number) -> (),
	update: (self: BannerObj, dt: number) -> (),
	destroy: (self: BannerObj) -> (),
}

local function addCorner(inst: GuiObject, radiusPx: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radiusPx)
	c.Parent = inst
end

local function addStroke(inst: GuiObject, color: Color3, thickness: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

local function addTextLimit(inst: GuiObject, minPx: number, maxPx: number)
	local l = Instance.new("UITextSizeConstraint")
	l.MinTextSize = minPx
	l.MaxTextSize = maxPx
	l.Parent = inst
end

function BossBannerUI.new(): BannerObj
	assert(game ~= nil, "BossBannerUI.new requiere entorno Roblox")
	local Players = game:GetService("Players")
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

	local C_PANEL = Color3.fromHex("#141018")
	local C_RED = Color3.fromHex("#FF4A3D")
	local C_CRIMSON = Color3.fromHex("#E04656")
	local C_GOLD = Color3.fromHex("#FFC93C")
	local C_TEXT = Color3.fromHex("#F6F8FF")
	local C_TRACK = Color3.fromHex("#0A0810")
	local C_BARRIER = Color3.fromHex("#3D4866")
	local C_WHITE = Color3.new(1, 1, 1)
	local BASE_POS = UDim2.new(0.5, 0, 0.25, 0)

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "BossBanner"
	screenGui.ResetOnSpawn = false
	screenGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screenGui.DisplayOrder = 11
	screenGui.Parent = playerGui

	-- Panel: centrado, bajo la barra de HUD (25 % de la altura de pantalla, por debajo de sus 162 px virtuales)
	local panel = Instance.new("Frame")
	panel.Name = "BossPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0)
	panel.Position = BASE_POS
	panel.Size = UDim2.new(0.44, 0, 0, 78)
	panel.BackgroundColor3 = C_PANEL
	panel.BackgroundTransparency = 0.3
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.ZIndex = 5
	panel.Parent = screenGui
	local panelSize = Instance.new("UISizeConstraint")
	panelSize.MinSize = Vector2.new(300, 74)
	panelSize.MaxSize = Vector2.new(560, 92)
	panelSize.Parent = panel
	addCorner(panel, 12)
	local panelStroke = addStroke(panel, C_RED, 2)

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "BossName"
	nameLabel.Position = UDim2.new(0, 14, 0, 6)
	nameLabel.Size = UDim2.new(0.66, -14, 0, 22)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.FredokaOne
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.TextColor3 = C_TEXT
	nameLabel.TextScaled = true
	nameLabel.Text = "Jefe"
	nameLabel.ZIndex = 6
	nameLabel.Parent = panel
	addTextLimit(nameLabel, 14, 22)

	local phaseLabel = Instance.new("TextLabel")
	phaseLabel.Name = "PhaseLabel"
	phaseLabel.AnchorPoint = Vector2.new(1, 0)
	phaseLabel.Position = UDim2.new(1, -14, 0, 6)
	phaseLabel.Size = UDim2.new(0.3, 0, 0, 22)
	phaseLabel.BackgroundTransparency = 1
	phaseLabel.Font = Enum.Font.FredokaOne
	phaseLabel.TextXAlignment = Enum.TextXAlignment.Right
	phaseLabel.TextColor3 = C_GOLD
	phaseLabel.TextScaled = true
	phaseLabel.Text = Core.phaseLabel(1)
	phaseLabel.ZIndex = 6
	phaseLabel.Parent = panel
	addTextLimit(phaseLabel, 14, 20)

	local track = Instance.new("Frame")
	track.Name = "HpTrack"
	track.Position = UDim2.new(0, 14, 0, 34)
	track.Size = UDim2.new(1, -28, 0, 16)
	track.BackgroundColor3 = C_TRACK
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.ZIndex = 6
	track.Parent = panel
	addCorner(track, 6)

	local hpFill = Instance.new("Frame")
	hpFill.Name = "HpFill"
	hpFill.Size = UDim2.new(1, 0, 1, 0)
	hpFill.BackgroundColor3 = C_CRIMSON
	hpFill.BorderSizePixel = 0
	hpFill.ZIndex = 7
	hpFill.Parent = track

	-- Tramo protegido por la barrera: el jugador no puede bajar la barra por debajo de este suelo aún.
	local barrierZone = Instance.new("Frame")
	barrierZone.Name = "BarrierZone"
	barrierZone.Size = UDim2.new(0, 0, 1, 0)
	barrierZone.BackgroundColor3 = C_BARRIER
	barrierZone.BackgroundTransparency = 0.25
	barrierZone.BorderSizePixel = 0
	barrierZone.ZIndex = 8
	barrierZone.Parent = track

	local barrierMarker = Instance.new("Frame")
	barrierMarker.Name = "BarrierMarker"
	barrierMarker.AnchorPoint = Vector2.new(0.5, 0)
	barrierMarker.Position = UDim2.new(0, 0, 0, 0)
	barrierMarker.Size = UDim2.new(0, 3, 1, 0)
	barrierMarker.BackgroundColor3 = C_WHITE
	barrierMarker.BorderSizePixel = 0
	barrierMarker.Visible = false
	barrierMarker.ZIndex = 9
	barrierMarker.Parent = track

	for i, frac in Core.tickPositions() do
		local tick = Instance.new("Frame")
		tick.Name = "Tick_" .. tostring(i)
		tick.AnchorPoint = Vector2.new(0.5, 0)
		tick.Position = UDim2.new(frac, 0, 0, 0)
		tick.Size = UDim2.new(0, 2, 1, 0)
		tick.BackgroundColor3 = C_WHITE
		tick.BackgroundTransparency = 0.35
		tick.BorderSizePixel = 0
		tick.ZIndex = 9
		tick.Parent = track
	end

	local hpLabel = Instance.new("TextLabel")
	hpLabel.Name = "HpText"
	hpLabel.Position = UDim2.new(0, 14, 0, 54)
	hpLabel.Size = UDim2.new(1, -28, 0, 18)
	hpLabel.BackgroundTransparency = 1
	hpLabel.Font = Enum.Font.BuilderSansBold
	hpLabel.TextXAlignment = Enum.TextXAlignment.Right
	hpLabel.TextColor3 = C_TEXT
	hpLabel.TextScaled = true
	hpLabel.Text = ""
	hpLabel.ZIndex = 6
	hpLabel.Parent = panel
	addTextLimit(hpLabel, 14, 16)

	-- Toast de derrota (centrado, fuera del panel)
	local toast = Instance.new("TextLabel")
	toast.Name = "BossDefeatedToast"
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Position = UDim2.new(0.5, 0, 0.36, 0)
	toast.Size = UDim2.new(0.6, 0, 0, 52)
	toast.BackgroundTransparency = 1
	toast.Font = Enum.Font.LuckiestGuy
	toast.Text = "¡JEFE DERROTADO!"
	toast.TextColor3 = C_GOLD
	toast.TextScaled = true
	toast.Visible = false
	toast.ZIndex = 6
	toast.Parent = screenGui
	addTextLimit(toast, 22, 40)
	local toastStroke = Instance.new("UIStroke")
	toastStroke.Color = C_PANEL
	toastStroke.Thickness = 2.5
	toastStroke.Parent = toast

	-- Estado
	local activeId: number? = nil
	local bossName = "Jefe"
	local phase = 1
	local hp = 0
	local maxHp = 0
	local barrierFloor = 0
	local synced = false
	local flashT = 0
	local toastT = 0

	local function redraw()
		local f = Core.fillFraction(hp, maxHp)
		local b = Core.barrierFraction(barrierFloor, maxHp)
		hpFill.Size = UDim2.new(f, 0, 1, 0)
		barrierZone.Size = UDim2.new(b, 0, 1, 0)
		barrierMarker.Position = UDim2.new(b, 0, 0, 0)
		barrierMarker.Visible = b > 0
		nameLabel.Text = bossName
		phaseLabel.Text = Core.phaseLabel(phase)
		hpLabel.Text = if synced then Core.hpText(hp, maxHp) else "Sincronizando..."
	end

	local function flash()
		flashT = FLASH_TIME
		phaseLabel.TextColor3 = C_WHITE
	end

	local function show()
		panel.Visible = true
	end

	local self = {} :: BannerObj

	function self:onSpawn(bossId: number, name: string, phaseIn: number)
		activeId = bossId
		bossName = if #name > 0 then name else "Jefe"
		phase = Core.clampPhase(phaseIn)
		synced = false
		hp = 0
		maxHp = 0
		barrierFloor = 0
		show()
		redraw()
	end

	function self:onSync(bossId: number, hpIn: number, maxHpIn: number, phaseIn: number, barrierIn: number)
		if activeId == nil then
			-- Llegada tardía: el jugador entra con el jefe ya vivo y no recibió Spawn.
			activeId = bossId
			show()
		end
		if bossId ~= activeId then
			return
		end
		local newPhase = Core.clampPhase(phaseIn)
		if synced and Core.phaseChanged(phase, newPhase) then
			flash()
		end
		phase = newPhase
		hp = hpIn
		maxHp = maxHpIn
		barrierFloor = barrierIn
		synced = true
		redraw()
	end

	function self:onPhase(bossId: number, phaseIn: number)
		if activeId == nil then
			activeId = bossId
			show()
		end
		if bossId ~= activeId then
			return
		end
		local newPhase = Core.clampPhase(phaseIn)
		if Core.phaseChanged(phase, newPhase) then
			flash()
		end
		phase = newPhase
		redraw()
	end

	function self:onDefeat(bossId: number)
		if activeId ~= nil and bossId ~= activeId then
			return
		end
		activeId = nil
		flashT = 0
		panelStroke.Thickness = 2
		panel.Position = BASE_POS
		panel.Visible = false
		toast.Visible = true
		toastT = TOAST_TIME
	end

	function self:update(dt: number)
		if flashT > 0 then
			flashT = math.max(0, flashT - dt)
			if flashT > 0 then
				panel.Position = UDim2.new(0.5, Core.shakeOffset(flashT), 0.25, 0)
				panelStroke.Thickness = 2 + 3 * (flashT / FLASH_TIME)
			else
				panel.Position = BASE_POS
				panelStroke.Thickness = 2
				phaseLabel.TextColor3 = C_GOLD
			end
		end
		if toastT > 0 then
			toastT = math.max(0, toastT - dt)
			if toastT <= 0 then
				toast.Visible = false
			end
		end
	end

	function self:destroy()
		screenGui:Destroy()
	end

	return self
end

return BossBannerUI
