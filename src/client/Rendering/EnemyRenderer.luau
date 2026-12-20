--!strict
--[[
	EnemyRenderer: dibuja los enemigos del servidor con sprites (ISpriteAdapter, por defecto Quad).

	Flujo:
	  onSnapshot(buf) -> PacketCodec.decodeChunk -> Core.ingest (guarda las 2 últimas muestras por id).
	  render(dt)      -> Core.stale (suelta ids no refrescados en 0.5 s)
	                  -> Core.sample (interpola con retardo de 100 ms, extrapola máx. 100 ms)
	                  -> setFrame (caminar 4 cuadros a 8 fps) + flip según cámara
	                  -> adapter:commit (un solo BulkMoveTo por frame).

	Núcleo puro: EnemyRenderer.Core no toca servicios de Roblox y se prueba en Lune
	(tests/EnemyRendererCore.spec.luau). La parte Roblox solo se carga si `game` existe.

	Feedback (hit-flash / squash): Core calcula `flash` y `squash` (0..1) al bajar hpPct.
	El adaptador Quad no expone tinte ni escala por pieza, así que el renderer NO los aplica
	por sí mismo: los entrega por `renderer.onFeedback(id, flash, squash)` si se asigna.
	Ver la nota de la documentación de Texture (Color3 no documentado en Texture).

	El typeId viaja en el byte `state` del PacketCodec (lo rellena EnemyReplicator); 0 = atlas por defecto. Si la entrada trae `typeId`, se usa catalog.byId[typeId].atlas.
]]

local EnemyRenderer = {}

-- ============================================================================
-- Núcleo puro (sin Roblox)
-- ============================================================================

local Core = {}
EnemyRenderer.Core = Core

-- Retardo de render entre las dos últimas muestras (segundos).
local RENDER_DELAY = 0.1
-- Extrapolación máxima más allá de la última muestra (segundos).
local MAX_EXTRAP = 0.1
-- Un enemigo no refrescado en este tiempo se suelta.
local STALE_AFTER = 0.5
-- Animación de caminar: 4 cuadros a 8 fps.
local WALK_FPS = 8
local WALK_FRAMES = 4
-- Velocidad horizontal (studs/s) por encima de la cual se considera que camina.
local MOVE_SPEED_EPS = 0.3
-- Duración del destello y del aplastamiento tras recibir daño (segundos).
local FLASH_TIME = 0.12
local SQUASH_TIME = 0.2
local SQUASH_AMOUNT = 0.25

-- Muestra de entrada: forma de PacketCodec.Entry. typeId es opcional (aún no transmitido).
export type Sample = {
	id: number,
	x: number,
	y: number,
	z: number,
	hpPct: number,
	state: number,
	facing: number,
	flags: number,
	typeId: number?,
}

-- Posición recibida en un instante (tiempo de recepción local).
type Snap = {
	t: number,
	x: number,
	y: number,
	z: number,
	facing: number,
}

type Record = {
	prev: Snap,
	cur: Snap,
	lastSeen: number,
	hpPct: number,
	hitAt: number,
	typeId: number?,
}

export type CoreState = {
	recs: { [number]: Record },
}

-- Salida de Core.sample. Se reutiliza entre frames (ver el parámetro `out`).
export type SampleOut = {
	x: number,
	y: number,
	z: number,
	facing: number,
	moving: boolean,
	frame: number,
	flash: number,
	squash: number,
}

-- Estado vacío.
function Core.new(): CoreState
	return { recs = {} }
end

-- Incorpora una lista de entradas decodificadas recibidas en `now`.
-- Devuelve los ids que aparecen por primera vez (para adquirir un sprite).
function Core.ingest(state: CoreState, entries: { Sample }, now: number): { number }
	local fresh: { number } = {}
	local recs = state.recs
	for _, e in entries do
		local rec = recs[e.id]
		if rec == nil then
			local snap: Snap = { t = now, x = e.x, y = e.y, z = e.z, facing = e.facing }
			recs[e.id] = {
				prev = snap,
				cur = snap,
				lastSeen = now,
				hpPct = e.hpPct,
				hitAt = -math.huge,
				typeId = e.typeId or (if e.state ~= 0 then e.state else nil),
			}
			table.insert(fresh, e.id)
		else
			if e.hpPct < rec.hpPct then
				rec.hitAt = now
			end
			rec.prev = rec.cur
			rec.cur = { t = now, x = e.x, y = e.y, z = e.z, facing = e.facing }
			rec.lastSeen = now
			rec.hpPct = e.hpPct
			local tid = e.typeId or (if e.state ~= 0 then e.state else nil)
			if tid ~= nil then
				rec.typeId = tid
			end
		end
	end
	return fresh
end

-- true si la velocidad horizontal entre las dos últimas muestras supera MOVE_SPEED_EPS.
local function isMoving(p: Snap, c: Snap): boolean
	local span = c.t - p.t
	if span <= 0 then
		return false
	end
	local dx = c.x - p.x
	local dz = c.z - p.z
	return math.sqrt(dx * dx + dz * dz) / span > MOVE_SPEED_EPS
end

-- Escribe en `o` la posición interpolada para el instante de render.
-- rt = now - RENDER_DELAY; se limita a [prev.t, cur.t + MAX_EXTRAP].
local function writePosition(rec: Record, now: number, o: SampleOut)
	local p, c = rec.prev, rec.cur
	local span = c.t - p.t
	local alpha = 0
	if span > 0 then
		local teff = math.clamp(now - RENDER_DELAY, p.t, c.t + MAX_EXTRAP)
		alpha = (teff - p.t) / span
	end
	o.x = p.x + (c.x - p.x) * alpha
	o.y = p.y + (c.y - p.y) * alpha
	o.z = p.z + (c.z - p.z) * alpha
	o.facing = c.facing
end

-- Calcula la salida para todos los ids vivos en `now`.
-- Reutiliza las tablas de `out` si se pasa (sin asignar basura por frame).
function Core.sample(state: CoreState, now: number, out: { [number]: SampleOut }?): { [number]: SampleOut }
	local result: { [number]: SampleOut } = out or {}
	for id in result do
		if state.recs[id] == nil then
			result[id] = nil
		end
	end

	for id, rec in state.recs do
		local o = result[id]
		if o == nil then
			o = { x = 0, y = 0, z = 0, facing = 0, moving = false, frame = 0, flash = 0, squash = 0 }
			result[id] = o
		end

		writePosition(rec, now, o)
		local moving = isMoving(rec.prev, rec.cur)
		o.moving = moving
		o.frame = if moving then (math.floor(now * WALK_FPS) + id) % WALK_FRAMES else 0

		local hitAge = now - rec.hitAt
		o.flash = if hitAge >= 0 and hitAge < FLASH_TIME then 1 - hitAge / FLASH_TIME else 0
		o.squash = if hitAge >= 0 and hitAge < SQUASH_TIME then SQUASH_AMOUNT * (1 - hitAge / SQUASH_TIME) else 0
	end
	return result
end

-- Ids sin muestras desde hace más de STALE_AFTER segundos (no modifica el estado).
function Core.stale(state: CoreState, now: number): { number }
	local list: { number } = {}
	for id, rec in state.recs do
		if now - rec.lastSeen > STALE_AFTER then
			table.insert(list, id)
		end
	end
	return list
end

-- Elimina un id del estado.
function Core.remove(state: CoreState, id: number)
	state.recs[id] = nil
end

-- true si el sprite debe voltearse: su heading (sin, cos) apunta a la izquierda de la cámara.
-- camRightX/camRightZ: componentes XZ del RightVector de la cámara.
-- Convención: heading = (sin facing, cos facing) en XZ.
function Core.flipFor(facing: number, camRightX: number, camRightZ: number): boolean
	local hx = math.sin(facing)
	local hz = math.cos(facing)
	return hx * camRightX + hz * camRightZ < -1e-3
end

-- ============================================================================
-- Parte Roblox (solo si existe `game`; en Lune no se carga)
-- ============================================================================

local PacketCodec: any = nil
local ISpriteAdapter: any = nil
local DEFAULT_ATLAS: any = nil
local PREWARM = 180 -- LIVE_CAP del contrato: evita crear piezas durante la partida.

if game ~= nil then
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	PacketCodec = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PacketCodec"))
	ISpriteAdapter = require(script.Parent.Parent:WaitForChild("Render"):WaitForChild("ISpriteAdapter"))
	DEFAULT_ATLAS = {
		assetId = "rbxasset://textures/ui/GuiImagePlaceholder.png",
		cols = 4,
		rows = 1,
		frameStuds = 4,
		pixelSize = Vector2.new(512, 512),
	}
end

export type Renderer = {
	parent: Instance,
	catalog: any,
	adapter: any,
	state: CoreState,
	handles: { [number]: number },
	clock: number,
	out: { [number]: SampleOut },
	positions: { [number]: Vector3 },
	defaultAtlas: any,
	onFeedback: ((id: number, flash: number, squash: number) -> ())?,
}

local Renderer = {}
Renderer.__index = Renderer

-- parentFolder: dentro de Workspace (BulkMoveTo). catalog: {byId = {[typeId] = {atlas, ...}}} o nil.
-- kind: "Quad" por defecto; "Billboard" solo para comparar.
function EnemyRenderer.new(parentFolder: Instance, catalog: any, kind: string?): Renderer
	assert(game ~= nil, "EnemyRenderer.new solo se puede usar dentro de Roblox")
	local adapter = ISpriteAdapter.create(kind or "Quad", parentFolder, PREWARM)
	local self = setmetatable({
		parent = parentFolder,
		catalog = catalog,
		adapter = adapter,
		state = Core.new(),
		handles = {},
		clock = 0,
		out = {},
		positions = {},
		defaultAtlas = DEFAULT_ATLAS,
		onFeedback = nil,
	}, Renderer)
	return self :: any
end

-- Atlas del tipo, o el de por defecto si el catálogo no existe o no tiene ese tipo.
function Renderer._atlasFor(self: Renderer, typeId: number?): any
	local catalog = self.catalog
	if typeId ~= nil and type(catalog) == "table" and type(catalog.byId) == "table" then
		local def = catalog.byId[typeId]
		if type(def) == "table" and def.atlas ~= nil then
			return def.atlas
		end
	end
	return self.defaultAtlas
end

function Renderer._acquire(self: Renderer, id: number)
	if self.handles[id] ~= nil then
		return
	end
	local rec = self.state.recs[id]
	local typeId = if rec then rec.typeId else nil
	local atlas = self:_atlasFor(typeId)
	self.handles[id] = self.adapter:acquire("enemy", atlas)
end

function Renderer._release(self: Renderer, id: number)
	local handle = self.handles[id]
	if handle ~= nil then
		self.adapter:release(handle)
		self.handles[id] = nil
	end
end

-- Recibe un chunk de EnemySnapshot (buffer). Un chunk malformado se ignora.
function Renderer.onSnapshot(self: Renderer, buf: buffer)
	local ok, _tick, _idx, entries = pcall(PacketCodec.decodeChunk, buf)
	if not ok then
		return
	end
	local fresh = Core.ingest(self.state, entries, self.clock)
	for _, id in fresh do
		self:_acquire(id)
	end
end

-- Dibuja un frame. dt viene de RenderStepped (ya acotado por el cliente).
function Renderer.render(self: Renderer, dt: number)
	self.clock += dt
	local now = self.clock

	for _, id in Core.stale(self.state, now) do
		self:_release(id)
		Core.remove(self.state, id)
	end

	local out = Core.sample(self.state, now, self.out)
	self.out = out

	local rightX, rightZ = 1, 0
	local cam = workspace.CurrentCamera
	if cam then
		local r = cam.CFrame.RightVector
		rightX, rightZ = r.X, r.Z
	end

	local positions = self.positions
	table.clear(positions)
	local onFeedback = self.onFeedback

	for id, s in out do
		self:_acquire(id)
		local handle = self.handles[id]
		if handle ~= nil then
			local flip = Core.flipFor(s.facing, rightX, rightZ)
			-- Los cuadros se ajustan al número de columnas del atlas del tipo.
			local atlas = self:_atlasFor(self.state.recs[id].typeId)
			self.adapter:setFrame(handle, s.frame % atlas.cols, 0, flip)
			positions[handle] = Vector3.new(s.x, s.y, s.z)
			if onFeedback then
				onFeedback(id, s.flash, s.squash)
			end
		end
	end

	self.adapter:commit(positions)
end

function Renderer.destroy(self: Renderer)
	self.adapter:destroy()
	table.clear(self.handles)
	table.clear(self.positions)
	table.clear(self.out)
	self.state = Core.new()
end

EnemyRenderer.Renderer = Renderer

return EnemyRenderer
