--!strict
-- Adaptador "Quad": pool de Parts finas, ancladas y sin colision, con una Texture en la cara Front.
--
-- Animacion: cada frame cambia solo OffsetStudsU/V. StudsPerTileU/V = frameStuds * cols / rows se fija
-- al configurar el atlas (no por frame), asi que el asset nunca cambia por frame.
-- Cada cuadro visible mide frameStuds x frameStuds; el atlas completo ocupa cols*frameStuds studs
-- de tile, y el offset elige la celda.
--
-- Billboard (solo yaw): la cara Front tiene normal -Z, que es el LookVector de la pieza. Con
-- CFrame.lookAt(pos, target) apuntando a la camara en el plano XZ, la cara frontal mira a la camara
-- y el sprite queda vertical. No se inclina con la camara.
--
-- flipX: la pieza gira 180 grados en Y y se muestra la cara Back, que lleva la hoja espejada
-- (atlas.mirrorAssetId). Una textura de doble cara con la misma imagen no se ve espejada al girar,
-- porque cada cara se lee bien desde su lado. Por eso el espejo necesita la hoja espejada. Sin
-- mirrorAssetId, flipX gira la pieza y la imagen se ve igual.
-- Las dos Textures reciben siempre el mismo atlas y el mismo offset; solo cambia la rotacion.
--
-- Rendimiento: un solo workspace:BulkMoveTo por commit (FireCFrameChanged); pool preasignado;
-- release aparca la pieza y la marca libre, nunca hace Destroy.

local ISpriteAdapter = require(script.Parent.ISpriteAdapter)

type Atlas = ISpriteAdapter.Atlas
type Handle = ISpriteAdapter.Handle
type Adapter = ISpriteAdapter.Adapter

-- Grosor del quad en studs. Solo la cara frontal/trasera importa.
local THICKNESS = 0.05

-- Lugar donde se aparcan las piezas libres: fuera de la vista y del mundo jugable.
local PARKED_CFRAME = CFrame.new(0, -10000, 0)

local FLIP_ROTATION = CFrame.Angles(0, math.pi, 0)

-- Signo del desplazamiento de textura por celda. PENDIENTE DE VALIDAR EN STUDIO con SpriteBenchmark:
-- la doc offline no fija si un OffsetStudsU positivo desplaza la imagen a +U o a -U. Si la celda
-- que se ve no es la esperada (la hoja aparece desplazada), cambiar a +1.
local OFFSET_SIGN = -1

type Slot = {
	part: BasePart,
	front: Texture,
	back: Texture,
	inUse: boolean,
	flip: boolean,
	atlas: Atlas?,
	col: number,
	row: number,
	spriteId: string,
}

type State = {
	parent: Instance,
	slots: { Slot },
	freeStack: { number },
	partsBuf: { BasePart },
	cframeBuf: { CFrame },
}

local QuadTextureAdapter = {}
QuadTextureAdapter.__index = QuadTextureAdapter

local function sameAtlas(a: Atlas?, b: Atlas): boolean
	if a == nil then
		return false
	end
	return a.assetId == b.assetId
		and a.cols == b.cols
		and a.rows == b.rows
		and a.frameStuds == b.frameStuds
		and a.mirrorAssetId == b.mirrorAssetId
end

-- Crea una pieza nueva y la registra en el pool. Devuelve su handle (indice en slots).
local function createSlot(state: State): number
	local part = Instance.new("Part")
	part.Name = "SpriteQuad"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Color = Color3.new(1, 1, 1)
	part.Material = Enum.Material.SmoothPlastic
	part.Size = Vector3.new(1, 1, THICKNESS)
	part.Transparency = 1
	part.CFrame = PARKED_CFRAME

	local front = Instance.new("Texture")
	front.Face = Enum.NormalId.Front
	front.Parent = part

	local back = Instance.new("Texture")
	back.Face = Enum.NormalId.Back
	back.Parent = part

	part.Parent = state.parent

	local slot: Slot = {
		part = part,
		front = front,
		back = back,
		inUse = false,
		flip = false,
		atlas = nil,
		col = -1,
		row = -1,
		spriteId = "",
	}
	table.insert(state.slots, slot)
	return #state.slots
end

-- Configura tamano, asset y tiling. Solo se llama cuando cambia el atlas (acquire).
local function configure(slot: Slot, atlas: Atlas)
	local frameStuds = atlas.frameStuds
	slot.part.Size = Vector3.new(frameStuds, frameStuds, THICKNESS)

	local tileU = frameStuds * atlas.cols
	local tileV = frameStuds * atlas.rows
	local mainContent = Content.fromUri(atlas.assetId)
	local backContent = Content.fromUri(atlas.mirrorAssetId or atlas.assetId)

	slot.front.ColorMapContent = mainContent
	slot.front.StudsPerTileU = tileU
	slot.front.StudsPerTileV = tileV

	slot.back.ColorMapContent = backContent
	slot.back.StudsPerTileU = tileU
	slot.back.StudsPerTileV = tileV

	slot.atlas = atlas
	slot.col = -1
	slot.row = -1
end

-- CFrame de una pieza en `pos`, orientada a la camara en yaw (sin inclinacion).
local function facingCFrame(pos: Vector3, camPos: Vector3, flip: boolean): CFrame
	local target = Vector3.new(camPos.X, pos.Y, camPos.Z)
	local cf: CFrame
	if (target - pos).Magnitude < 1e-3 then
		cf = CFrame.new(pos)
	else
		cf = CFrame.lookAt(pos, target)
	end
	if flip then
		cf = cf * FLIP_ROTATION
	end
	return cf
end

function QuadTextureAdapter.new(parent: Instance, prewarm: number?): Adapter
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

	return setmetatable(state, QuadTextureAdapter) :: any
end

function QuadTextureAdapter.acquire(self: State, spriteId: string, atlas: Atlas): Handle
	local handle = table.remove(self.freeStack)
	if handle == nil then
		handle = createSlot(self)
	end

	local slot = self.slots[handle]
	if not sameAtlas(slot.atlas, atlas) then
		configure(slot, atlas)
	end

	slot.inUse = true
	slot.flip = false
	slot.spriteId = spriteId
	slot.part.Transparency = 0
	slot.front.Transparency = 0
	slot.back.Transparency = 0
	return handle
end

function QuadTextureAdapter.setFrame(self: State, handle: Handle, col: number, row: number, flipX: boolean)
	local slot = self.slots[handle]
	if slot == nil or not slot.inUse then
		return
	end
	local atlas = slot.atlas
	if atlas == nil then
		return
	end

	-- Solo se escriben propiedades si la celda cambia; el flip es una rotacion en commit.
	slot.flip = flipX
	local c = math.floor(col) % atlas.cols
	local r = math.floor(row) % atlas.rows
	if c == slot.col and r == slot.row then
		return
	end
	slot.col = c
	slot.row = r

	local offsetU = c * atlas.frameStuds * OFFSET_SIGN
	local offsetV = r * atlas.frameStuds * OFFSET_SIGN
	slot.front.OffsetStudsU = offsetU
	slot.front.OffsetStudsV = offsetV
	slot.back.OffsetStudsU = offsetU
	slot.back.OffsetStudsV = offsetV
end

function QuadTextureAdapter.release(self: State, handle: Handle)
	local slot = self.slots[handle]
	if slot == nil or not slot.inUse then
		return
	end
	slot.inUse = false
	slot.flip = false
	slot.part.Transparency = 1
	slot.front.Transparency = 1
	slot.back.Transparency = 1
	slot.part.CFrame = PARKED_CFRAME
	table.insert(self.freeStack, handle)
end

function QuadTextureAdapter.commit(self: State, positions: { [Handle]: Vector3 })
	local cam = workspace.CurrentCamera
	local camPos = if cam then cam.CFrame.Position else Vector3.zero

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
		parts[n] = slot.part
		cframes[n] = facingCFrame(pos, camPos, slot.flip)
	end

	if n > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function QuadTextureAdapter.destroy(self: State)
	for _, slot in self.slots do
		slot.part:Destroy()
	end
	table.clear(self.slots)
	table.clear(self.freeStack)
	table.clear(self.partsBuf)
	table.clear(self.cframeBuf)
end

return QuadTextureAdapter
