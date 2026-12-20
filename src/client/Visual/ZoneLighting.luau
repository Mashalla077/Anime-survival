--!strict
--[[
	ZoneLighting (Client): aplica los presets de luz, niebla (Atmosphere), cielo (Sky),
	clima (1 ParticleEmitter anclado a la cámara, <= 100/s) y post-procesado por zona
	con interpolación suave vía TweenService (3 s por defecto).

	Reglas de 05_GUIA_DE_ESTILO_VISUAL.md §5.2 y TAREAS_VISUAL_LUZ.md:
	- LightingStyle = Realistic y PrioritizeLightingQuality = false (NO usar Lighting.Technology).
	- Niebla exclusivamente con Atmosphere (sin FogStart/FogEnd).
	- 1 único ParticleEmitter en cliente siguiendo a la cámara, Rate <= 100, WindAffectsDrag = true.
	- Sin BlurEffect ni DepthOfFieldEffect en combate.
	- Máx. localLight.maxActive luces locales cercanas; Shadows = false salvo 1 luz clave.
]]

local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Visual = Shared:WaitForChild("Visual")
local ZonePresets = require(Visual:WaitForChild("ZonePresets"))

type ZonePreset = ZonePresets.ZonePreset
type WeatherKind = ZonePresets.WeatherKind

local ZoneLighting = {}

local DEFAULT_TWEEN_SEC = 3.0
local WEATHER_PART_NAME = "ZoneWeatherAnchor"
local LIGHTS_FOLDER_NAME = "ZoneLocalLights"
local WEATHER_HEIGHT_OFFSET = 20
local MAX_MOBILE_RATE = 100

local currentZone = "Z1"
local activeTweens: { Tween } = {}
local atmosphereInst: Atmosphere? = nil
local colorCorrInst: ColorCorrectionEffect? = nil
local bloomInst: BloomEffect? = nil
local sunRaysInst: SunRaysEffect? = nil
local skyInst: Sky? = nil
local weatherPart: Part? = nil
local weatherEmitter: ParticleEmitter? = nil
local localLights: { PointLight } = {}
local sanctuaryZenithLight: PointLight? = nil

local function cancelTweens()
	for i = 1, #activeTweens do
		activeTweens[i]:Cancel()
	end
	table.clear(activeTweens)
end

local function tweenProp(inst: Instance, props: { [string]: any }, duration: number)
	if duration <= 0 then
		local anyInst = inst :: any
		for k, v in props do
			anyInst[k] = v
		end
		return
	end
	local tw = TweenService:Create(
		inst,
		TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
		props
	)
	table.insert(activeTweens, tw)
	tw:Play()
end

local function ensureGlobalLightingRules()
	-- Lighting.Technology está deprecado: usamos LightingStyle + PrioritizeLightingQuality (pcall por si es solo lectura en runtime).
	pcall(function()
		(Lighting :: any).LightingStyle = Enum.LightingStyle.Realistic
	end)
	pcall(function()
		(Lighting :: any).PrioritizeLightingQuality = false
	end)
	-- Neutraliza niebla legacy para que gobierne Atmosphere y controla exposición HDR en Realistic
	Lighting.FogStart = 0
	Lighting.FogEnd = 100000
	Lighting.GlobalShadows = true
	Lighting.EnvironmentDiffuseScale = 0.50
	Lighting.EnvironmentSpecularScale = 0.25
	Lighting.ExposureCompensation = -0.20

	-- Sin BlurEffect ni DepthOfFieldEffect activos en combate
	for _, ch in Lighting:GetChildren() do
		if ch:IsA("BlurEffect") or ch:IsA("DepthOfFieldEffect") then
			ch.Enabled = false
		end
	end
end

local function ensureLightingInstances()
	local atm = Lighting:FindFirstChild("ZoneAtmosphere")
	if not (atm and atm:IsA("Atmosphere")) then
		local existing = Lighting:FindFirstChildOfClass("Atmosphere")
		if existing then
			existing.Name = "ZoneAtmosphere"
			atm = existing
		else
			local created = Instance.new("Atmosphere")
			created.Name = "ZoneAtmosphere"
			created.Parent = Lighting
			atm = created
		end
	end
	atmosphereInst = atm :: Atmosphere

	local cc = Lighting:FindFirstChild("ZoneColorCorrection")
	if not (cc and cc:IsA("ColorCorrectionEffect")) then
		local created = Instance.new("ColorCorrectionEffect")
		created.Name = "ZoneColorCorrection"
		created.Enabled = true
		created.Parent = Lighting
		cc = created
	end
	colorCorrInst = cc :: ColorCorrectionEffect

	local bl = Lighting:FindFirstChild("ZoneBloom")
	if not (bl and bl:IsA("BloomEffect")) then
		local created = Instance.new("BloomEffect")
		created.Name = "ZoneBloom"
		created.Enabled = true
		created.Size = 14
		created.Parent = Lighting
		bl = created
	end
	bloomInst = bl :: BloomEffect

	local sr = Lighting:FindFirstChild("ZoneSunRays")
	if not (sr and sr:IsA("SunRaysEffect")) then
		local created = Instance.new("SunRaysEffect")
		created.Name = "ZoneSunRays"
		created.Spread = 0.45
		created.Parent = Lighting
		sr = created
	end
	sunRaysInst = sr :: SunRaysEffect

	local sky = Lighting:FindFirstChild("ZoneSky")
	if not (sky and sky:IsA("Sky")) then
		local existing = Lighting:FindFirstChildOfClass("Sky")
		if existing then
			existing.Name = "ZoneSky"
			sky = existing
		else
			local created = Instance.new("Sky")
			created.Name = "ZoneSky"
			created.Parent = Lighting
			sky = created
		end
	end
	skyInst = sky :: Sky
end

local function ensureWeatherEmitter()
	if weatherPart ~= nil and weatherPart.Parent ~= nil and weatherEmitter ~= nil and weatherEmitter.Parent ~= nil then
		return
	end

	local old = Workspace:FindFirstChild(WEATHER_PART_NAME)
	if old then
		old:Destroy()
	end

	local part = Instance.new("Part")
	part.Name = WEATHER_PART_NAME
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(64, 2, 64)
	part.CFrame = CFrame.new(0, WEATHER_HEIGHT_OFFSET, 0)
	part.Parent = Workspace
	weatherPart = part

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "ZoneWeatherEmitter"
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.LockedToPart = false
	emitter.WindAffectsDrag = true
	emitter.Drag = 1.2
	emitter.SpreadAngle = Vector2.new(12, 12)
	emitter.Parent = part
	weatherEmitter = emitter
end

local function ensureLocalLights()
	if #localLights > 0 then
		return
	end
	local existing = Workspace:FindFirstChild(LIGHTS_FOLDER_NAME)
	if existing then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = LIGHTS_FOLDER_NAME
	folder.Parent = Workspace

	-- 6 farolillos/braseros alrededor del perímetro del claro (solo 1 con Shadows = true; brillo contenido para no lavar el suelo)
	local ringRadius = 44
	for i = 1, 6 do
		local ang = ((i - 1) / 6) * math.pi * 2 + 0.35
		local lx = math.cos(ang) * ringRadius
		local lz = math.sin(ang) * ringRadius

		local bulb = Instance.new("Part")
		bulb.Name = "Lantern_" .. tostring(i)
		bulb.Shape = Enum.PartType.Ball
		bulb.Anchored = true
		bulb.CanCollide = false
		bulb.CanQuery = false
		bulb.CanTouch = false
		bulb.CastShadow = false
		bulb.Material = Enum.Material.Neon
		bulb.Size = Vector3.new(1.2, 1.2, 1.2)
		bulb.CFrame = CFrame.new(lx, 6.5, lz)
		bulb.Color = Color3.fromHex("#FFB347")
		bulb.Parent = folder

		local light = Instance.new("PointLight")
		light.Name = "LocalGlow"
		light.Brightness = 0.30
		light.Range = 16
		light.Shadows = (i == 1) -- solo 1 luz con sombras por zona (05 §5.2)
		light.Color = Color3.fromHex("#FFB347")
		light.Parent = bulb

		table.insert(localLights, light)
	end

	-- Luz cenital cian ritual reservada para Santuario (#5CE1E6)
	local zenithAnchor = Instance.new("Part")
	zenithAnchor.Name = "SanctuaryZenith"
	zenithAnchor.Anchored = true
	zenithAnchor.CanCollide = false
	zenithAnchor.CanQuery = false
	zenithAnchor.CanTouch = false
	zenithAnchor.CastShadow = false
	zenithAnchor.Transparency = 1
	zenithAnchor.Size = Vector3.new(2, 2, 2)
	zenithAnchor.CFrame = CFrame.new(0, 28, 0)
	zenithAnchor.Parent = folder

	local zLight = Instance.new("PointLight")
	zLight.Name = "ZenithCyan"
	zLight.Color = Color3.fromHex("#5CE1E6")
	zLight.Brightness = 0.45
	zLight.Range = 36
	zLight.Shadows = false
	zLight.Enabled = false
	zLight.Parent = zenithAnchor
	sanctuaryZenithLight = zLight
end

local function configureSky(skyKey: string)
	local sky = skyInst
	if sky == nil then
		return
	end
	if skyKey == "estrellas" then
		sky.CelestialBodiesShown = true
		sky.StarCount = 3000
		sky.SunAngularSize = 11
		sky.MoonAngularSize = 16
	elseif skyKey == "nublado" then
		sky.CelestialBodiesShown = false
		sky.StarCount = 0
		sky.SunAngularSize = 12
		sky.MoonAngularSize = 10
	elseif skyKey == "atardecer" then
		sky.CelestialBodiesShown = true
		sky.StarCount = 250
		sky.SunAngularSize = 24
		sky.MoonAngularSize = 11
	else
		-- "dia"
		sky.CelestialBodiesShown = true
		sky.StarCount = 0
		sky.SunAngularSize = 18
		sky.MoonAngularSize = 11
	end
end

local function configureWeather(kind: WeatherKind, rate: number, windX: number)
	ensureWeatherEmitter()
	local emitter = weatherEmitter
	if emitter == nil then
		return
	end

	-- Tope estricto de móvil: <= 100 partículas/s
	local safeRate = math.clamp(rate, 0, MAX_MOBILE_RATE)
	Workspace.GlobalWind = Vector3.new(windX, 0, windX * 0.25)

	emitter.WindAffectsDrag = true
	emitter.Rate = safeRate

	if kind == "lluvia" then
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.Color = ColorSequence.new(Color3.fromRGB(190, 225, 255))
		emitter.Size = NumberSequence.new(0.14)
		emitter.Squash = NumberSequence.new(2.2)
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(0.85, 0.45),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Lifetime = NumberRange.new(0.55, 0.85)
		emitter.Speed = NumberRange.new(58, 76)
		emitter.Acceleration = Vector3.new(windX * 0.6, -42, 0)
		emitter.LightEmission = 0.25
		emitter.RotSpeed = NumberRange.new(0, 0)
		emitter.Drag = 0.4
	elseif kind == "nieve" then
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.Color = ColorSequence.new(Color3.fromRGB(238, 246, 255))
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.22),
			NumberSequenceKeypoint.new(1, 0.16),
		})
		emitter.Squash = NumberSequence.new(0)
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(0.85, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Lifetime = NumberRange.new(2.4, 3.6)
		emitter.Speed = NumberRange.new(10, 16)
		emitter.Acceleration = Vector3.new(windX * 0.8, -4, 0)
		emitter.LightEmission = 0.2
		emitter.RotSpeed = NumberRange.new(-40, 40)
		emitter.Drag = 1.6
	elseif kind == "brasas" then
		emitter.EmissionDirection = Enum.NormalId.Top
		emitter.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromHex("#FFD84D")),
			ColorSequenceKeypoint.new(0.5, Color3.fromHex("#FF8A3C")),
			ColorSequenceKeypoint.new(1, Color3.fromHex("#5CE1E6")),
		})
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.24),
			NumberSequenceKeypoint.new(1, 0.06),
		})
		emitter.Squash = NumberSequence.new(0)
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.75, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Lifetime = NumberRange.new(2.0, 3.4)
		emitter.Speed = NumberRange.new(4, 9)
		emitter.Acceleration = Vector3.new(windX * 0.3, 6.5, 0)
		emitter.LightEmission = 1.0
		emitter.RotSpeed = NumberRange.new(-30, 30)
		emitter.Drag = 1.0
	else
		-- "hojas" (Z1: hojas verdes + luciérnagas cálidas)
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromHex("#7CE08A")),
			ColorSequenceKeypoint.new(0.65, Color3.fromHex("#C8F08A")),
			ColorSequenceKeypoint.new(1, Color3.fromHex("#FFE07A")),
		})
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.26),
			NumberSequenceKeypoint.new(1, 0.14),
		})
		emitter.Squash = NumberSequence.new(0.25)
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(0.85, 0.3),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Lifetime = NumberRange.new(2.8, 4.4)
		emitter.Speed = NumberRange.new(5, 9)
		emitter.Acceleration = Vector3.new(windX * 0.45, -2.5, 0)
		emitter.LightEmission = 0.45
		emitter.RotSpeed = NumberRange.new(-60, 60)
		emitter.Drag = 1.8
	end
end

local function configureLocalLights(zone: string, preset: ZonePreset, duration: number)
	ensureLocalLights()
	local targetColor = Color3.fromHex(preset.localLight.color)
	local maxActive = math.clamp(preset.localLight.maxActive, 0, #localLights)
	local isNight = zone == "Santuario"
	local bright = if isNight then 0.85 elseif zone == "Z2" then 0.50 else 0.30

	for i = 1, #localLights do
		local light = localLights[i]
		local active = i <= maxActive
		light.Enabled = active
		local bulb = light.Parent
		if bulb and bulb:IsA("Part") then
			bulb.Transparency = if active then 0 else 1
			tweenProp(bulb, { Color = targetColor }, duration)
		end
		tweenProp(light, { Color = targetColor, Brightness = bright }, duration)
	end

	if sanctuaryZenithLight ~= nil then
		sanctuaryZenithLight.Enabled = isNight
	end
end

function ZoneLighting.apply(zone: string, tweenSeconds: number?)
	local preset = ZonePresets.get(zone)
	local dur = if tweenSeconds ~= nil then math.max(0, tweenSeconds) else DEFAULT_TWEEN_SEC

	ensureGlobalLightingRules()
	ensureLightingInstances()
	cancelTweens()

	currentZone = if ZonePresets.ALL[zone] ~= nil then zone else "Z1"

	-- 1. Lighting base (hora, brillo y ambiente)
	tweenProp(Lighting, {
		ClockTime = preset.clockTime,
		Brightness = preset.brightness,
		Ambient = Color3.fromHex(preset.ambient),
		OutdoorAmbient = Color3.fromHex(preset.outdoorAmbient),
	}, dur)

	-- 2. Niebla con Atmosphere (sin FogStart/FogEnd)
	local atm = atmosphereInst
	if atm ~= nil then
		local decayHex = preset.atmosphere.decay or preset.atmosphere.color
		tweenProp(atm, {
			Density = preset.atmosphere.density,
			Offset = preset.atmosphere.offset,
			Color = Color3.fromHex(preset.atmosphere.color),
			Decay = Color3.fromHex(decayHex),
			Glare = preset.atmosphere.glare,
			Haze = preset.atmosphere.haze,
		}, dur)
	end

	-- 3. Post-procesado (ColorCorrection + Bloom + SunRays condicional)
	local cc = colorCorrInst
	if cc ~= nil then
		cc.Enabled = true
		tweenProp(cc, {
			Saturation = preset.colorCorrection.saturation,
			Contrast = preset.colorCorrection.contrast,
			TintColor = Color3.fromHex(preset.colorCorrection.tint),
		}, dur)
	end

	local bl = bloomInst
	if bl ~= nil then
		bl.Enabled = true
		tweenProp(bl, {
			Intensity = preset.bloom.intensity,
			Threshold = preset.bloom.threshold,
		}, dur)
	end

	local sr = sunRaysInst
	if sr ~= nil then
		if preset.sunRays ~= nil and preset.sunRays > 0 then
			sr.Enabled = true
			tweenProp(sr, { Intensity = preset.sunRays }, dur)
		else
			sr.Enabled = false
			sr.Intensity = 0
		end
	end

	-- 4. Cielo, clima y luces locales
	configureSky(preset.sky)
	configureWeather(preset.weather.kind, preset.weather.rate, preset.weather.windX)
	configureLocalLights(currentZone, preset, dur)
end

-- Mantiene el emisor único de clima centrado sobre la cámara/jugador.
function ZoneLighting.update(anchorPos: Vector3)
	local part = weatherPart
	if part == nil or part.Parent == nil then
		return
	end
	local preset = ZonePresets.get(currentZone)
	local yOff = if preset.weather.kind == "brasas" then 2 else WEATHER_HEIGHT_OFFSET
	part.CFrame = CFrame.new(anchorPos.X, anchorPos.Y + yOff, anchorPos.Z)
end

function ZoneLighting.getCurrentZone(): string
	return currentZone
end

function ZoneLighting.destroy()
	cancelTweens()
	if weatherPart ~= nil then
		weatherPart:Destroy()
		weatherPart = nil
		weatherEmitter = nil
	end
	local lightsFolder = Workspace:FindFirstChild(LIGHTS_FOLDER_NAME)
	if lightsFolder then
		lightsFolder:Destroy()
	end
	table.clear(localLights)
	sanctuaryZenithLight = nil
end

return ZoneLighting
