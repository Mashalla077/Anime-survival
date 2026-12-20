--!strict
--[[
	TelegraphRenderer (Client): dibuja en el suelo los avisos de ataque de los jefes (BossEvent Telegraph).
	- Circle: disco plano que se rellena desde el centro hasta su radio durante `windup`.
	- Line: bloque plano que parte del origen (x, z) y avanza `length` en la dirección dirYaw
	  (dirección = (sin yaw, 0, cos yaw), convención del servidor); el relleno crece a lo largo.
	- Ring: disco tenue del área completa con un disco expansivo que crece desde el centro.
	Usa un pool de piezas Neon ancladas y sin colisión; no crea instancias tras el calentamiento.
	Cada aviso se retira en startTime + windup + 0.15 s (tiempo de servidor).

	Incluye un núcleo puro (`TelegraphRenderer.Core`) testeable en Lune sin servicios de Roblox.
]]

local TelegraphRenderer = {}

-- ============================================================================
-- Núcleo puro (sin Roblox)
-- ============================================================================

local Core = {}
TelegraphRenderer.Core = Core

local EXPIRE_PAD = 0.15
local DEFAULT_LINE_WIDTH = 1.5

export type Shape = "Circle" | "Line" | "Ring"

export type Telegraph = {
	shape: Shape,
	x: number,
	z: number,
	radius: number,
	length: number,
	width: number,
	dirYaw: number,
	windup: number,
	startTime: number,
}

-- Progreso del aviso en [0, 1]: (now - startTime) / windup. Sin windup, ya está completo.
function Core.progress(now: number, startTime: number, windup: number): number
	if windup <= 0 then
		return 1
	end
	return math.clamp((now - startTime) / windup, 0, 1)
end

-- Instante (tiempo de servidor) en el que el aviso se retira de pantalla.
function Core.expireAt(startTime: number, windup: number): number
	return startTime + windup + EXPIRE_PAD
end

function Core.isExpired(now: number, startTime: number, windup: number): boolean
	return now >= Core.expireAt(startTime, windup)
end

-- Vector de dirección (x, z) según la convención del servidor: (sin yaw, cos yaw).
function Core.dirVector(yaw: number): (number, number)
	return math.sin(yaw), math.cos(yaw)
end

-- Extremo de una línea que parte de (x, z) en la dirección dirYaw.
function Core.lineEnd(x: number, z: number, dirYaw: number, length: number): (number, number)
	local dx, dz = Core.dirVector(dirYaw)
	return x + dx * length, z + dz * length
end

-- Valida y normaliza un payload de BossEvent Telegraph. Devuelve nil si no es válido.
function Core.parse(raw: unknown): Telegraph?
	if type(raw) ~= "table" then
		return nil
	end
	local t = raw :: { [string]: any }
	local shape = t.shape
	if shape ~= "Circle" and shape ~= "Line" and shape ~= "Ring" then
		return nil
	end
	if type(t.x) ~= "number" or type(t.z) ~= "number" or type(t.windup) ~= "number" or type(t.startTime) ~= "number" then
		return nil
	end
	local radius: number = if type(t.radius) == "number" then t.radius else 0
	local length: number = if type(t.length) == "number" then t.length else 0
	local width: number = if type(t.width) == "number" then t.width else DEFAULT_LINE_WIDTH
	local dirYaw: number = if type(t.dirYaw) == "number" then t.dirYaw else 0
	if shape ~= "Line" and radius <= 0 then
		return nil
	end
	if shape == "Line" and length <= 0 then
		return nil
	end
	return {
		shape = shape :: Shape,
		x = t.x,
		z = t.z,
		radius = radius,
		length = length,
		width = width,
		dirYaw = dirYaw,
		windup = t.windup,
		startTime = t.startTime,
	}
end

-- ============================================================================
-- Parte Roblox (solo se ejecuta dentro de TelegraphRenderer.new; en Lune no se llama)
-- ============================================================================

export type RendererObj = {
	add: (self: RendererObj, raw: unknown) -> (),
	update: (self: RendererObj, dt: number) -> (),
	clear: (self: RendererObj) -> (),
	count: (self: RendererObj) -> number,
	destroy: (self: RendererObj) -> (),
}

type PoolKind = "cyl" | "block"

type Active = {
	tg: Telegraph,
	kind: PoolKind,
	base: BasePart,
	fill: BasePart,
	y: number,
	baseT: number,
	fillT: number,
}

-- Guardados: en Lune no existen CFrame, Color3 ni Enum (solo se carga Core para los tests).
local PARK_CF = if game ~= nil then CFrame.new(0, -1000, 0) else (nil :: any)
-- Cilindro: su eje es X; esta rotación lo deja plano sobre el suelo (diámetro en X y Z).
local CYL_ROT = if game ~= nil then CFrame.Angles(0, 0, math.pi * 0.5) else (nil :: any)
local RED: any = if game ~= nil then Color3.fromHex("#FF4A3D") else nil

local THICKNESS = 0.25
local LIFT = 0.12
local MIN_SIZE = 0.05
local MAX_ACTIVE = 24
local WARM_CYL = 16
local WARM_BLOCK = 8

function TelegraphRenderer.new(parentFolder: Instance?, surfaceFn: ((number, number) -> number)?): RendererObj
	assert(game ~= nil, "TelegraphRenderer.new requiere entorno Roblox")
	local Workspace = game:GetService("Workspace")
	local Players = game:GetService("Players")

	local folder: Instance
	local ownsFolder = false
	if parentFolder ~= nil then
		folder = parentFolder
	else
		local f = Instance.new("Folder")
		f.Name = "Telegraphs"
		f.Parent = Workspace
		folder = f
		ownsFolder = true
	end

	local free: { [PoolKind]: { BasePart } } = { cyl = {}, block = {} }
	local active: { Active } = {}

	local function makePart(kind: PoolKind): BasePart
		local p = Instance.new("Part")
		p.Shape = if kind == "cyl" then Enum.PartType.Cylinder else Enum.PartType.Block
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Transparency = 1
		p.Size = Vector3.new(MIN_SIZE, MIN_SIZE, MIN_SIZE)
		p.CFrame = PARK_CF
		p.Parent = folder
		return p
	end

	for _ = 1, WARM_CYL do
		table.insert(free.cyl, makePart("cyl"))
	end
	for _ = 1, WARM_BLOCK do
		table.insert(free.block, makePart("block"))
	end

	local function acquire(kind: PoolKind): BasePart
		local list = free[kind]
		local n = #list
		if n > 0 then
			local p = list[n]
			list[n] = nil
			return p
		end
		return makePart(kind)
	end

	local function park(kind: PoolKind, p: BasePart)
		p.Transparency = 1
		p.CFrame = PARK_CF
		table.insert(free[kind], p)
	end

	local function release(a: Active)
		park(a.kind, a.base)
		park(a.kind, a.fill)
	end

	-- Altura del suelo bajo (x, z): la del HeightGrid si se pasa; si no, un rayo descendente desde y=200.
	local function groundAt(x: number, z: number): number
		if surfaceFn ~= nil then
			return surfaceFn(x, z)
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local ignore: { Instance } = { folder }
		for _, plr in Players:GetPlayers() do
			if plr.Character ~= nil then
				table.insert(ignore, plr.Character)
			end
		end
		params.FilterDescendantsInstances = ignore
		local hit = Workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), params)
		return if hit ~= nil then hit.Position.Y else 0
	end

	local function layout(a: Active, p: number)
		local tg = a.tg
		if tg.shape == "Line" then
			local dx, dz = Core.dirVector(tg.dirYaw)
			local rot = CFrame.Angles(0, tg.dirYaw, 0)
			local len = tg.length
			a.base.Size = Vector3.new(tg.width, THICKNESS, len)
			a.base.CFrame = CFrame.new(tg.x + dx * len * 0.5, a.y, tg.z + dz * len * 0.5) * rot
			local fl = math.max(MIN_SIZE, len * p)
			a.fill.Size = Vector3.new(tg.width * 0.9, THICKNESS, fl)
			a.fill.CFrame = CFrame.new(tg.x + dx * fl * 0.5, a.y, tg.z + dz * fl * 0.5) * rot
		else
			local full = math.max(MIN_SIZE, tg.radius * 2)
			local grown = math.max(MIN_SIZE, tg.radius * 2 * p)
			local center = CFrame.new(tg.x, a.y, tg.z) * CYL_ROT
			a.base.Size = Vector3.new(THICKNESS, full, full)
			a.base.CFrame = center
			a.fill.Size = Vector3.new(THICKNESS, grown, grown)
			a.fill.CFrame = center
		end
	end

	local function nowServer(): number
		return Workspace:GetServerTimeNow()
	end

	local self = {} :: RendererObj

	function self:add(raw: unknown)
		local tg = Core.parse(raw)
		if tg == nil then
			return
		end
		if #active >= MAX_ACTIVE then
			local old = table.remove(active, 1)
			if old ~= nil then
				release(old)
			end
		end
		local kind: PoolKind = if tg.shape == "Line" then "block" else "cyl"
		local isRing = tg.shape == "Ring"
		local base = acquire(kind)
		local fill = acquire(kind)
		base.Color = RED
		base.Transparency = if isRing then 0.8 else 0.55
		fill.Color = RED
		fill.Transparency = if isRing then 0.4 else 0.25
		local a: Active = {
			tg = tg,
			kind = kind,
			base = base,
			fill = fill,
			y = groundAt(tg.x, tg.z) + LIFT,
			baseT = if isRing then 0.8 else 0.55,
			fillT = if isRing then 0.4 else 0.25,
		}
		layout(a, Core.progress(nowServer(), tg.startTime, tg.windup))
		table.insert(active, a)
	end

	function self:update(_dt: number)
		local now = nowServer()
		local i = 1
		while i <= #active do
			local a = active[i]
			local tg = a.tg
			if Core.isExpired(now, tg.startTime, tg.windup) then
				release(a)
				active[i] = active[#active]
				active[#active] = nil
			else
				a.base.Transparency = a.baseT
				a.fill.Transparency = a.fillT
				layout(a, Core.progress(now, tg.startTime, tg.windup))
				i += 1
			end
		end
	end

	function self:clear()
		for i = #active, 1, -1 do
			release(active[i])
			active[i] = nil
		end
	end

	function self:count(): number
		return #active
	end

	function self:destroy()
		self:clear()
		if ownsFolder then
			folder:Destroy()
		end
	end

	return self
end

return TelegraphRenderer
