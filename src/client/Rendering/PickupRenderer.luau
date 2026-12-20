--!strict
--[[
	PickupRenderer (Client): decodifica `PickupSync` (PacketCodec.decodePickups),
	anima localmente el rebote físico del GDD §5.6 al recibir Spawn, escala orbes fusionados
	(ValueUpdated) y vuela suavemente hacia el jugador al recibir Collected.
	Usa un pool de piezas Neon y un único Workspace:BulkMoveTo por frame.

	Incluye un núcleo puro (`PickupRenderer.Core`) testeable en Lune sin servicios de Roblox.
]]

local PickupRenderer = {}

-- ============================================================================
-- Núcleo puro (sin Roblox)
-- ============================================================================

local Core = {}
PickupRenderer.Core = Core

local S = 3.5
local GRAVITY = 20.0 * S -- 70 studs/s^2
local RESTITUTION = 0.30
local REST_VY = 3.0
local COLLECT_FLIGHT_TIME = 0.16 -- s de vuelo visual hacia el jugador al ser recogido
local GOLDEN_ANGLE = 2.399963

local FLAG_SPAWN = 1
local FLAG_VALUE_UPDATED = 2
local FLAG_COLLECTED = 4
local FLAG_GLOBAL_MAGNET = 8

export type PickupSample = {
	id: number,
	kind: number,
	x: number,
	y: number,
	z: number,
	value: number,
	flags: number,
}

export type Record = {
	id: number,
	kind: number,
	value: number,
	x: number,
	y: number,
	z: number,
	groundY: number,
	vx: number,
	vy: number,
	vz: number,
	resting: boolean,
	magnetized: boolean,
	collecting: boolean,
	collectAge: number,
	startX: number,
	startY: number,
	startZ: number,
	targetX: number,
	targetY: number,
	targetZ: number,
	age: number,
}

export type CoreState = {
	recs: { [number]: Record },
}

export type IngestResult = {
	spawned: { number },
	updated: { number },
	collecting: { number },
}

function Core.new(): CoreState
	return { recs = {} }
end

function Core.ingest(state: CoreState, events: { PickupSample }): IngestResult
	local spawned: { number } = {}
	local updated: { number } = {}
	local collecting: { number } = {}
	local recs = state.recs

	for i = 1, #events do
		local e = events[i]
		local isSpawn = bit32.band(e.flags, FLAG_SPAWN) ~= 0
		local isUpdated = bit32.band(e.flags, FLAG_VALUE_UPDATED) ~= 0
		local isCollected = bit32.band(e.flags, FLAG_COLLECTED) ~= 0
		local isMagnet = bit32.band(e.flags, FLAG_GLOBAL_MAGNET) ~= 0

		if isCollected then
			local rec = recs[e.id]
			if rec ~= nil then
				rec.collecting = true
				rec.collectAge = 0
				rec.startX = rec.x
				rec.startY = rec.y
				rec.startZ = rec.z
				rec.targetX = e.x
				rec.targetY = e.y
				rec.targetZ = e.z
				table.insert(collecting, e.id)
			end
		elseif isSpawn then
			-- Rebote local determinista por id (física GDD §5.6)
			local ang = e.id * GOLDEN_ANGLE
			local hSpeed = (1.2 + (e.id % 5) * 0.45) * S
			local vSpeed = (4.2 + (e.id % 4) * 0.7) * S
			recs[e.id] = {
				id = e.id,
				kind = e.kind,
				value = e.value,
				x = e.x,
				y = e.y,
				z = e.z,
				groundY = e.y,
				vx = math.cos(ang) * hSpeed,
				vy = vSpeed,
				vz = math.sin(ang) * hSpeed,
				resting = false,
				magnetized = isMagnet,
				collecting = false,
				collectAge = 0,
				startX = e.x,
				startY = e.y,
				startZ = e.z,
				targetX = e.x,
				targetY = e.y,
				targetZ = e.z,
				age = 0,
			}
			table.insert(spawned, e.id)
		else
			local rec = recs[e.id]
			if rec ~= nil then
				if isUpdated then
					rec.value = e.value
					table.insert(updated, e.id)
				end
				if isMagnet then
					rec.magnetized = true
				end
			end
		end
	end

	return {
		spawned = spawned,
		updated = updated,
		collecting = collecting,
	}
end

-- Avanza física local de rebote y vuelos de recolección. Devuelve lista de ids terminados para liberar.
function Core.step(state: CoreState, dt: number, surfaceFn: ((number, number) -> number)?): { number }
	local finished: { number } = {}
	local recs = state.recs

	for id, rec in recs do
		rec.age += dt
		if rec.collecting then
			rec.collectAge += dt
			local t = math.clamp(rec.collectAge / COLLECT_FLIGHT_TIME, 0, 1)
			local ease = t * t
			rec.x = rec.startX + (rec.targetX - rec.startX) * ease
			rec.y = rec.startY + (rec.targetY - rec.startY) * ease + math.sin(t * math.pi) * 1.4
			rec.z = rec.startZ + (rec.targetZ - rec.startZ) * ease
			if t >= 1 then
				table.insert(finished, id)
			end
		elseif not rec.resting then
			rec.vy -= GRAVITY * dt
			rec.x += rec.vx * dt
			rec.y += rec.vy * dt
			rec.z += rec.vz * dt
			local gy = if surfaceFn ~= nil then surfaceFn(rec.x, rec.z) else rec.groundY
			if rec.y <= gy then
				rec.y = gy
				local bvy = -rec.vy * RESTITUTION
				if bvy < REST_VY then
					rec.vx = 0
					rec.vy = 0
					rec.vz = 0
					rec.resting = true
				else
					rec.vx *= 0.65
					rec.vy = bvy
					rec.vz *= 0.65
				end
			end
		end
	end

	for i = 1, #finished do
		recs[finished[i]] = nil
	end
	return finished
end

function Core.count(state: CoreState): number
	local n = 0
	for _ in state.recs do
		n += 1
	end
	return n
end

-- ============================================================================
-- Parte Roblox (solo se inicializa si `game` existe; en Lune se ignora)
-- ============================================================================

local PacketCodec: any = nil
local Workspace: any = nil

if game ~= nil then
	Workspace = game:GetService("Workspace")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	PacketCodec = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PacketCodec"))
end

local POOL_SIZE = 320
local PARK_CF = if game ~= nil then CFrame.new(0, -1000, 0) else (nil :: any)

local COLOR_XP_SMALL = if game ~= nil then Color3.fromRGB(76, 224, 255) else (nil :: any)
local COLOR_XP_MED = if game ~= nil then Color3.fromRGB(82, 245, 168) else (nil :: any)
local COLOR_XP_BIG = if game ~= nil then Color3.fromRGB(204, 118, 255) else (nil :: any)
local COLOR_GOLD = if game ~= nil then Color3.fromRGB(255, 214, 64) else (nil :: any)
local COLOR_CONS = if game ~= nil then Color3.fromRGB(255, 102, 168) else (nil :: any)

export type RendererObj = {
	onSyncBuffer: (self: RendererObj, buf: buffer) -> (),
	clear: (self: RendererObj) -> (),
	render: (self: RendererObj, dt: number) -> (),
	destroy: (self: RendererObj) -> (),
}

local function styleFor(kind: number, value: number): (Color3, number)
	if kind == 2 then
		local sz = if value >= 50 then 1.8 else 1.35
		return COLOR_GOLD, sz
	elseif kind == 3 then
		return COLOR_CONS, 1.9
	else
		if value >= 60 then
			return COLOR_XP_BIG, 2.2
		elseif value >= 15 then
			return COLOR_XP_MED, 1.65
		else
			return COLOR_XP_SMALL, 1.25
		end
	end
end

function PickupRenderer.new(
	parentFolder: Instance?,
	surfaceFn: ((number, number) -> number)?
): RendererObj
	assert(game ~= nil, "PickupRenderer.new requiere entorno Roblox")

	local folder = parentFolder
	if folder == nil then
		local existing = Workspace:FindFirstChild("Pickups")
		if existing then
			folder = existing
		else
			local f = Instance.new("Folder")
			f.Name = "Pickups"
			f.Parent = Workspace
			folder = f
		end
	end

	local pool: { BasePart } = table.create(POOL_SIZE)
	local freeParts: { BasePart } = table.create(POOL_SIZE)
	local freeTop = POOL_SIZE

	for i = 1, POOL_SIZE do
		local p = Instance.new("Part")
		p.Name = "Pickup_" .. tostring(i)
		p.Shape = Enum.PartType.Ball
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Transparency = 1
		p.Size = Vector3.new(1.3, 1.3, 1.3)
		p.CFrame = PARK_CF
		p.Parent = folder
		pool[i] = p
		freeParts[i] = p
	end

	local state = Core.new()
	local activeParts: { [number]: BasePart } = {}
	local moveParts: { BasePart } = {}
	local moveCFrames: { CFrame } = {}

	local function acquirePart(rec: Record): BasePart?
		local existing = activeParts[rec.id]
		if existing ~= nil then
			return existing
		end
		if freeTop <= 0 then
			return nil
		end
		local p = freeParts[freeTop]
		freeParts[freeTop] = nil :: any
		freeTop -= 1
		activeParts[rec.id] = p

		local col, sz = styleFor(rec.kind, rec.value)
		p.Color = col
		p.Size = Vector3.new(sz, sz, sz)
		p.Transparency = 0.08
		return p
	end

	local function releasePart(id: number, countRef: number): number
		local p = activeParts[id]
		if p == nil then
			return countRef
		end
		activeParts[id] = nil
		p.Transparency = 1
		freeTop += 1
		freeParts[freeTop] = p

		countRef += 1
		moveParts[countRef] = p
		moveCFrames[countRef] = PARK_CF
		return countRef
	end

	local self = {} :: any

	function self:onSyncBuffer(buf: buffer)
		local ok, _tickId, _chunkIdx, events = pcall(PacketCodec.decodePickups, buf)
		if not ok or events == nil then
			return
		end
		local res = Core.ingest(state, events)
		for i = 1, #res.updated do
			local uid = res.updated[i]
			local rec = state.recs[uid]
			local p = activeParts[uid]
			if rec ~= nil and p ~= nil then
				local col, sz = styleFor(rec.kind, rec.value)
				p.Color = col
				p.Size = Vector3.new(sz, sz, sz)
			end
		end
	end

	function self:clear()
		table.clear(state.recs)
		local n = 0
		for id in activeParts do
			n = releasePart(id, n)
		end
		if n > 0 then
			for j = #moveParts, n + 1, -1 do
				moveParts[j] = nil
				moveCFrames[j] = nil
			end
			Workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end

	function self:render(dt: number)
		local n = 0
		local finished = Core.step(state, dt, surfaceFn)
		for i = 1, #finished do
			n = releasePart(finished[i], n)
		end

		for _, rec in state.recs do
			local p = acquirePart(rec)
			if p ~= nil then
				local bob = if rec.resting and not rec.collecting then math.sin(rec.age * 4.5 + rec.id) * 0.35 else 0
				n += 1
				moveParts[n] = p
				moveCFrames[n] = CFrame.new(rec.x, rec.y + 0.9 + bob, rec.z)
			end
		end

		if n > 0 then
			for j = #moveParts, n + 1, -1 do
				moveParts[j] = nil
				moveCFrames[j] = nil
			end
			Workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end

	function self:destroy()
		for i = 1, POOL_SIZE do
			pool[i]:Destroy()
		end
	end

	return self :: RendererObj
end

return PickupRenderer
