--!strict
--[[
	ProjectileRenderer (Client): decodifica `ProjectileSync` (PacketCodec.decodeProjectiles),
	interpola suavemente las posiciones de proyectiles activos y los dibuja con un pool de piezas
	Neon en un único Workspace:BulkMoveTo por frame.

	Incluye un núcleo puro (`ProjectileRenderer.Core`) testeable en Lune sin servicios de Roblox.
]]

local ProjectileRenderer = {}

-- ============================================================================
-- Núcleo puro (sin Roblox)
-- ============================================================================

local Core = {}
ProjectileRenderer.Core = Core

local RENDER_DELAY = 0.05 -- 50 ms (1 tick a 20 Hz)
local MAX_EXTRAP = 0.08
local STALE_AFTER = 0.6
-- Vida visual mínima. A quemarropa el servidor crea y destruye el proyectil dentro del mismo lote
-- de ProjectileSync (50 ms), así que sin esto el cliente nunca lo dibujaba. Un proyectil que muere
-- con menos de MIN_VISIBLE de vida se queda como "fantasma": viaja de su origen al punto de impacto
-- y se suelta por `Core.stale` al cumplir el tiempo. Solo es visual; el daño sigue siendo del servidor.
local MIN_VISIBLE = 0.1
local FLAG_SPAWN = 1

local FLAG_EXPLODE = 2
local FLAG_DESPAWN = 4

export type ProjSample = {
	id: number,
	kind: number,
	x: number,
	y: number,
	z: number,
	dirYaw: number,
	flags: number,
}

type Snap = {
	t: number,
	x: number,
	y: number,
	z: number,
	dirYaw: number,
}

type Record = {
	kind: number,
	prev: Snap,
	cur: Snap,
	lastSeen: number,
	bornAt: number,
	dieAt: number?,
}

export type CoreState = {
	recs: { [number]: Record },
}

export type SampleOut = {
	kind: number,
	x: number,
	y: number,
	z: number,
	dirYaw: number,
}

export type IngestResult = {
	spawned: { number },
	exploded: { ProjSample },
	despawned: { number },
}

function Core.new(): CoreState
	return { recs = {} }
end

function Core.ingest(state: CoreState, events: { ProjSample }, now: number): IngestResult
	local spawned: { number } = {}
	local exploded: { ProjSample } = {}
	local despawned: { number } = {}
	local recs = state.recs

	for i = 1, #events do
		local e = events[i]
		local isExplode = bit32.band(e.flags, FLAG_EXPLODE) ~= 0
		local isDespawn = bit32.band(e.flags, FLAG_DESPAWN) ~= 0

		if isExplode then
			table.insert(exploded, e)
		end

		if isDespawn then
			local rec = recs[e.id]
			if rec ~= nil and rec.dieAt == nil and now - rec.bornAt < MIN_VISIBLE then
				-- Fantasma: del origen al impacto, visible hasta MIN_VISIBLE + RENDER_DELAY.
				rec.prev = { t = now, x = rec.cur.x, y = rec.cur.y, z = rec.cur.z, dirYaw = rec.cur.dirYaw }
				rec.cur = { t = now + MIN_VISIBLE, x = e.x, y = e.y, z = e.z, dirYaw = e.dirYaw }
				rec.dieAt = now + MIN_VISIBLE + RENDER_DELAY
			elseif rec ~= nil and rec.dieAt == nil then
				recs[e.id] = nil
				table.insert(despawned, e.id)
			end
		else
			local rec = recs[e.id]
			if rec ~= nil and rec.dieAt ~= nil then
				-- El fantasma ya terminó en el servidor: solo un Spawn (id reutilizado) lo reemplaza.
				if bit32.band(e.flags, FLAG_SPAWN) ~= 0 then
					rec = nil
				else
					continue
				end
			end
			if rec == nil then
				local snap: Snap = { t = now, x = e.x, y = e.y, z = e.z, dirYaw = e.dirYaw }
				recs[e.id] = {
					kind = e.kind,
					prev = snap,
					cur = snap,
					lastSeen = now,
					bornAt = now,
				}
				table.insert(spawned, e.id)
			else
				rec.kind = e.kind
				rec.prev = rec.cur
				rec.cur = { t = now, x = e.x, y = e.y, z = e.z, dirYaw = e.dirYaw }
				rec.lastSeen = now
			end
		end
	end

	return {
		spawned = spawned,
		exploded = exploded,
		despawned = despawned,
	}
end

function Core.stale(state: CoreState, now: number): { number }
	local out: { number } = {}
	for id, rec in state.recs do
		local dieAt = rec.dieAt
		if (dieAt ~= nil and now >= dieAt) or now - rec.lastSeen > STALE_AFTER then
			table.insert(out, id)
		end
	end
	return out
end

function Core.remove(state: CoreState, id: number)
	state.recs[id] = nil
end

function Core.sample(state: CoreState, now: number, out: { [number]: SampleOut }?): { [number]: SampleOut }
	local res: { [number]: SampleOut } = out or {}
	for id in res do
		if state.recs[id] == nil then
			res[id] = nil
		end
	end

	for id, rec in state.recs do
		local o = res[id]
		if o == nil then
			o = { kind = rec.kind, x = 0, y = 0, z = 0, dirYaw = 0 }
			res[id] = o
		end
		local p, c = rec.prev, rec.cur
		local span = c.t - p.t
		local alpha = 0
		if span > 0 then
			local teff = math.clamp(now - RENDER_DELAY, p.t, c.t + MAX_EXTRAP)
			alpha = (teff - p.t) / span
		end
		o.kind = rec.kind
		o.x = p.x + (c.x - p.x) * alpha
		o.y = p.y + (c.y - p.y) * alpha
		o.z = p.z + (c.z - p.z) * alpha
		o.dirYaw = c.dirYaw
	end

	return res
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

local POOL_SIZE = 160
-- Guardado: en Lune CFrame no existe (solo se carga Core para los tests).
local PARK_CF = if game ~= nil then CFrame.new(0, -1000, 0) else (nil :: any)
local RING_ROT = if game ~= nil then CFrame.Angles(0, 0, math.pi * 0.5) else (nil :: any)
local BEAM_LEN = 46

type KindStyle = {
	shape: Enum.PartType,
	size: Vector3,
	color: Color3,
	explodeDiam: number,
	isBeam: boolean?,
	isRing: boolean?,
}

local KIND_STYLES: { [number]: KindStyle } = if game ~= nil
	then {
		[1] = { -- orb
			shape = Enum.PartType.Ball,
			size = Vector3.new(2.6, 2.6, 2.6),
			color = Color3.fromRGB(92, 240, 220),
			explodeDiam = 10,
		},
		[2] = { -- homing / chain
			shape = Enum.PartType.Block,
			size = Vector3.new(1.1, 1.1, 4.2),
			color = Color3.fromRGB(255, 232, 74),
			explodeDiam = 9,
		},
		[3] = { -- nova / strike / vortex
			shape = Enum.PartType.Cylinder,
			size = Vector3.new(0.45, 14, 14),
			color = Color3.fromRGB(178, 108, 255),
			explodeDiam = 20,
			isRing = true,
		},
		[4] = { -- orbit
			shape = Enum.PartType.Ball,
			size = Vector3.new(2.4, 2.4, 2.4),
			color = Color3.fromRGB(255, 198, 72),
			explodeDiam = 8,
		},
		[5] = { -- meteor
			shape = Enum.PartType.Ball,
			size = Vector3.new(4.8, 4.8, 4.8),
			color = Color3.fromRGB(255, 92, 42),
			explodeDiam = 26,
		},
		[6] = { -- beam
			shape = Enum.PartType.Block,
			size = Vector3.new(2.2, 2.2, BEAM_LEN),
			color = Color3.fromRGB(96, 212, 255),
			explodeDiam = 12,
			isBeam = true,
		},
		[7] = { -- enemy_orb (proyectil de jefe)
			shape = Enum.PartType.Ball,
			size = Vector3.new(2.2, 2.2, 2.2),
			color = Color3.fromHex("#FF4A3D"),
			explodeDiam = 6,
		},
	}
	else {}

export type RendererObj = {
	onSyncBuffer: (self: RendererObj, buf: buffer) -> (),
	render: (self: RendererObj, dt: number) -> (),
	destroy: (self: RendererObj) -> (),
}

function ProjectileRenderer.new(parentFolder: Instance?, vfxManager: any?): RendererObj
	assert(game ~= nil, "ProjectileRenderer.new requiere entorno Roblox")

	local folder = parentFolder
	if folder == nil then
		local existing = Workspace:FindFirstChild("Projectiles")
		if existing then
			folder = existing
		else
			local f = Instance.new("Folder")
			f.Name = "Projectiles"
			f.Parent = Workspace
			folder = f
		end
	end

	local pool: { BasePart } = table.create(POOL_SIZE)
	local freeParts: { BasePart } = table.create(POOL_SIZE)
	local freeTop = POOL_SIZE

	for i = 1, POOL_SIZE do
		local p = Instance.new("Part")
		p.Name = "Proj_" .. tostring(i)
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Transparency = 1
		p.Size = Vector3.new(2, 2, 2)
		p.CFrame = PARK_CF
		p.Parent = folder
		pool[i] = p
		freeParts[i] = p
	end

	local state = Core.new()
	local clock = 0
	local activeParts: { [number]: BasePart } = {}
	local partKind: { [number]: number } = {}
	local sampleOut: { [number]: SampleOut } = {}
	local moveParts: { BasePart } = {}
	local moveCFrames: { CFrame } = {}

	local function acquirePart(id: number, kind: number): BasePart?
		if activeParts[id] ~= nil then
			return activeParts[id]
		end
		if freeTop <= 0 then
			return nil
		end
		local p = freeParts[freeTop]
		freeParts[freeTop] = nil :: any
		freeTop -= 1
		activeParts[id] = p

		local style = KIND_STYLES[kind] or KIND_STYLES[1]
		if p:IsA("Part") then
			p.Shape = style.shape
		end
		p.Size = style.size
		p.Color = style.color
		p.Transparency = 0.12
		partKind[id] = kind
		return p
	end

	local function releasePart(id: number, parkedList: { BasePart }, parkedCFs: { CFrame }, countRef: number): number
		local p = activeParts[id]
		if p == nil then
			return countRef
		end
		activeParts[id] = nil
		partKind[id] = nil
		p.Transparency = 1
		freeTop += 1
		freeParts[freeTop] = p

		countRef += 1
		parkedList[countRef] = p
		parkedCFs[countRef] = PARK_CF
		return countRef
	end

	local self = {} :: any

	function self:onSyncBuffer(buf: buffer)
		local ok, _tickId, _chunkIdx, events = pcall(PacketCodec.decodeProjectiles, buf)
		if not ok or events == nil then
			return
		end
		local res = Core.ingest(state, events, clock)

		if vfxManager ~= nil then
			for i = 1, #res.exploded do
				local ex = res.exploded[i]
				local style = KIND_STYLES[ex.kind] or KIND_STYLES[1]
				vfxManager:spawnRing(ex.x, ex.y - 1.5, ex.z, style.explodeDiam, style.color, 0.28)
				vfxManager:spawnFlash(ex.x, ex.y, ex.z, 2.8, style.color, 0.14)
			end
		end

		if #res.despawned > 0 then
			local n = 0
			for i = 1, #res.despawned do
				n = releasePart(res.despawned[i], moveParts, moveCFrames, n)
			end
			if n > 0 then
				for j = #moveParts, n + 1, -1 do
					moveParts[j] = nil
					moveCFrames[j] = nil
				end
				Workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
			end
		end
	end

	function self:render(dt: number)
		clock += dt
		local n = 0

		local staleIds = Core.stale(state, clock)
		for i = 1, #staleIds do
			local sid = staleIds[i]
			Core.remove(state, sid)
			n = releasePart(sid, moveParts, moveCFrames, n)
		end

		local samples = Core.sample(state, clock, sampleOut)
		for id, s in samples do
			local p = acquirePart(id, s.kind)
			if p ~= nil then
				if partKind[id] ~= s.kind then
					local st = KIND_STYLES[s.kind] or KIND_STYLES[1]
					if p:IsA("Part") then
						p.Shape = st.shape
					end
					p.Size = st.size
					p.Color = st.color
					partKind[id] = s.kind
				end

				local style = KIND_STYLES[s.kind] or KIND_STYLES[1]
				local cf: CFrame
				if style.isBeam then
					-- Convención compartida: dirección = (sin dirYaw, 0, cos dirYaw)
					local dx = math.sin(s.dirYaw)
					local dz = math.cos(s.dirYaw)
					local origin = Vector3.new(s.x, s.y, s.z)
					local mid = origin + Vector3.new(dx * (BEAM_LEN * 0.5), 0, dz * (BEAM_LEN * 0.5))
					cf = CFrame.lookAt(mid, mid + Vector3.new(dx, 0, dz))
				elseif style.isRing then
					cf = CFrame.new(s.x, s.y, s.z) * RING_ROT
				else
					local dx = math.sin(s.dirYaw)
					local dz = math.cos(s.dirYaw)
					local pos = Vector3.new(s.x, s.y, s.z)
					cf = CFrame.lookAt(pos, pos + Vector3.new(dx, 0, dz))
				end

				n += 1
				moveParts[n] = p
				moveCFrames[n] = cf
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

return ProjectileRenderer
