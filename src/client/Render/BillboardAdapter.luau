--!strict
-- Adaptador "Billboard": pool de BillboardGui con un ImageLabel que recorta la hoja con
-- ImageRectOffset / ImageRectSize (en pixeles de la hoja).
--
-- Cada BillboardGui cuelga de una Part anclada e invisible (Adornee = esa Part). commit mueve
-- esas Parts con un solo workspace:BulkMoveTo; el BillboardGui sigue a la Part y siempre mira a
-- la camara, asi que no hace falta calcular orientacion aqui.
--
-- Tamano: Size usa escala = studs (fixed size, recomendado por la doc de MicroProfiler).
-- LightInfluence: 0.5. AlwaysOnTop = false (con true se dibuja por encima del mundo y cuesta mas).
--
-- flipX: ImageRectSize negativo no esta documentado, asi que no se usa. Se cambia Image a
-- atlas.mirrorAssetId solo cuando el flip cambia. Sin mirrorAssetId, flipX no cambia la imagen.
-- ImageLabel.Image es string (no Content), a diferencia de Texture.
--
-- Pixeles: Roblox no expone el tamano en px de una imagen. El atlas debe indicar pixelSize
-- (por defecto 512x512, el maximo recomendado por la doc de rendimiento).

local ISpriteAdapter = require(script.Parent.ISpriteAdapter)

type Atlas = ISpriteAdapter.Atlas
type Handle = ISpriteAdapter.Handle
type Adapter = ISpriteAdapter.Adapter

local PARKED_CFRAME = CFrame.new(0, -10000, 0)
local LIGHT_INFLUENCE = 0.5
local DEFAULT_PIXEL_SIZE = Vector2.new(512, 512)

type Slot = {
	anchor: BasePart,
	gui: BillboardGui,
	label: ImageLabel,
	inUse: boolean,
	atlas: Atlas?,
	frameW: number,
	frameH: number,
	col: number,
	row: number,
	mirrored: boolean,
	spriteId: string,
}

type State = {
	parent: Instance,
	slots: { Slot },
	freeStack: { number },
	partsBuf: { BasePart },
	cframeBuf: { CFrame },
}

local BillboardAdapter = {}
BillboardAdapter.__index = BillboardAdapter

local function sameAtlas(a: Atlas?, b: Atlas): boolean
	if a == nil then
		return false
	end
	return a.assetId == b.assetId
		and a.cols == b.cols
		and a.rows == b.rows
		and a.frameStuds == b.frameStuds
		and a.pixelSize == b.pixelSize
		and a.mirrorAssetId == b.mirrorAssetId
end

local function createSlot(state: State): number
	local anchor = Instance.new("Part")
	anchor.Name = "SpriteAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Transparency = 1
	anchor.CFrame = PARKED_CFRAME

	local gui = Instance.new("BillboardGui")
	gui.Adornee = anchor
	gui.AlwaysOnTop = false
	gui.LightInfluence = LIGHT_INFLUENCE
	gui.SizeOffset = Vector2.new(0.5, 0.5)
	gui.Enabled = false
	gui.Parent = anchor

	local label = Instance.new("ImageLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.ResampleMode = Enum.ResamplerMode.Pixelated
	label.Parent = gui

	anchor.Parent = state.parent

	local slot: Slot = {
		anchor = anchor,
		gui = gui,
		label = label,
		inUse = false,
		atlas = nil,
		frameW = 0,
		frameH = 0,
		col = -1,
		row = -1,
		mirrored = false,
		spriteId = "",
	}
	table.insert(state.slots, slot)
	return #state.slots
end

-- Configura tamano y asset. Solo se llama cuando cambia el atlas (acquire).
local function configure(slot: Slot, atlas: Atlas)
	local px = atlas.pixelSize or DEFAULT_PIXEL_SIZE
	slot.frameW = px.X / atlas.cols
	slot.frameH = px.Y / atlas.rows
	slot.gui.Size = UDim2.fromScale(atlas.frameStuds, atlas.frameStuds)
	slot.label.Image = atlas.assetId
	slot.mirrored = false
	slot.atlas = atlas
	slot.col = -1
	slot.row = -1
end

function BillboardAdapter.new(parent: Instance, prewarm: number?): Adapter
	local state: State = {
		parent = parent,
		slots = {},
		freeStack = {},
		partsBuf = {},
		cframeBuf = {},
	}

	for _ = 1, prewarm or 0 do
		local handle = createSlot(state)
		table.insert(state.freeStack, handle)
	end

	return setmetatable(state, BillboardAdapter) :: any
end

function BillboardAdapter.acquire(self: State, spriteId: string, atlas: Atlas): Handle
	local handle = table.remove(self.freeStack)
	if handle == nil then
		handle = createSlot(self)
	end

	local slot = self.slots[handle]
	if not sameAtlas(slot.atlas, atlas) then
		configure(slot, atlas)
	end

	slot.inUse = true
	slot.spriteId = spriteId
	slot.gui.Enabled = true
	return handle
end

function BillboardAdapter.setFrame(self: State, handle: Handle, col: number, row: number, flipX: boolean)
	local slot = self.slots[handle]
	if slot == nil or not slot.inUse then
		return
	end
	local atlas = slot.atlas
	if atlas == nil then
		return
	end

	local c = math.floor(col) % atlas.cols
	local r = math.floor(row) % atlas.rows
	if c ~= slot.col or r ~= slot.row then
		slot.col = c
		slot.row = r
		slot.label.ImageRectOffset = Vector2.new(c * slot.frameW, r * slot.frameH)
		slot.label.ImageRectSize = Vector2.new(slot.frameW, slot.frameH)
	end

	-- Cambiar Image solo cuando el flip cambia y hay hoja espejada.
	local mirror = atlas.mirrorAssetId
	local wantMirror = flipX and mirror ~= nil
	if wantMirror ~= slot.mirrored then
		slot.mirrored = wantMirror
		if wantMirror and mirror then
			slot.label.Image = mirror
		else
			slot.label.Image = atlas.assetId
		end
	end
end

function BillboardAdapter.release(self: State, handle: Handle)
	local slot = self.slots[handle]
	if slot == nil or not slot.inUse then
		return
	end
	slot.inUse = false
	slot.gui.Enabled = false
	slot.anchor.CFrame = PARKED_CFRAME
	table.insert(self.freeStack, handle)
end

function BillboardAdapter.commit(self: State, positions: { [Handle]: Vector3 })
	local parts = self.partsBuf
	local cframes = self.cframeBuf
	table.clear(parts)
	table.clear(cframes)

	local n = 0
	for handle, pos in positions do
		local slot = self.slots[handle]
		if slot == nil or not slot.inUse then
			continue
		end
		n += 1
		parts[n] = slot.anchor
		cframes[n] = CFrame.new(pos)
	end

	if n > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function BillboardAdapter.destroy(self: State)
	for _, slot in self.slots do
		slot.anchor:Destroy()
	end
	table.clear(self.slots)
	table.clear(self.freeStack)
	table.clear(self.partsBuf)
	table.clear(self.cframeBuf)
end

return BillboardAdapter
