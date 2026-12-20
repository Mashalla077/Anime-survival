--!strict
--[[
	DamageNumbers (Client): pool de números de daño flotantes decodificados de `CombatFeedback`.
	Sin Instance.new en combate: preasigna POOL_SIZE anclas invisibles con BillboardGui + TextLabel
	y actualiza sus posiciones en lote con Workspace:BulkMoveTo.
]]

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PacketCodec = require(Shared:WaitForChild("PacketCodec"))

local HitFlags = PacketCodec.HitFlags

local POOL_SIZE = 64
local LIFETIME = 0.65
local RISE_SPEED = 7.5 -- studs/s
local PARK_CF = CFrame.new(0, -1000, 0)

local AFFINITY_COLORS: { [number]: Color3 } = {
	[0] = Color3.fromRGB(255, 255, 255),
	[1] = Color3.fromRGB(255, 134, 78), -- Fuego
	[2] = Color3.fromRGB(255, 234, 96), -- Rayo
	[3] = Color3.fromRGB(108, 224, 255), -- AguaHielo
	[4] = Color3.fromRGB(132, 252, 206), -- Viento
	[5] = Color3.fromRGB(255, 218, 120), -- Energia
	[6] = Color3.fromRGB(230, 240, 255), -- Espada
	[7] = Color3.fromRGB(204, 136, 255), -- Sombra
	[8] = Color3.fromRGB(255, 122, 140), -- Marcial
}

type NumberSlot = {
	part: BasePart,
	gui: BillboardGui,
	label: TextLabel,
	active: boolean,
	age: number,
	duration: number,
	x: number,
	y: number,
	z: number,
	vx: number,
	vz: number,
	baseSize: UDim2,
}

export type DamageNumbersObj = {
	spawnHit: (self: DamageNumbersObj, hit: PacketCodec.HitEvent) -> (),
	onHitsBuffer: (self: DamageNumbersObj, buf: buffer) -> (),
	update: (self: DamageNumbersObj, dt: number) -> (),
	destroy: (self: DamageNumbersObj) -> (),
}

local DamageNumbers = {}

local function formatDamage(dmg: number): string
	if dmg >= 10000 then
		return string.format("%.1fk", dmg / 1000)
	end
	return tostring(dmg)
end

local function createSlot(index: number, parent: Instance): NumberSlot
	local part = Instance.new("Part")
	part.Name = "DmgNum_" .. tostring(index)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.CFrame = PARK_CF
	part.Parent = parent

	local gui = Instance.new("BillboardGui")
	gui.Name = "DmgGui"
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 160
	gui.Size = UDim2.fromOffset(96, 36)
	gui.Enabled = false
	gui.Adornee = part
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Name = "Value"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeColor3 = Color3.fromRGB(16, 16, 24)
	label.TextStrokeTransparency = 0.15
	label.Text = ""
	label.Parent = gui

	return {
		part = part,
		gui = gui,
		label = label,
		active = false,
		age = 0,
		duration = LIFETIME,
		x = 0,
		y = -1000,
		z = 0,
		vx = 0,
		vz = 0,
		baseSize = UDim2.fromOffset(96, 36),
	}
end

function DamageNumbers.new(parentFolder: Instance?, vfxManager: any?): DamageNumbersObj
	local folder = parentFolder
	if folder == nil then
		local existing = Workspace:FindFirstChild("DamageNumbers")
		if existing then
			folder = existing
		else
			local f = Instance.new("Folder")
			f.Name = "DamageNumbers"
			f.Parent = Workspace
			folder = f
		end
	end

	local slots: { NumberSlot } = table.create(POOL_SIZE)
	for i = 1, POOL_SIZE do
		slots[i] = createSlot(i, folder :: Instance)
	end

	local cursor = 1
	local jitterSeq = 0
	local moveParts: { BasePart } = {}
	local moveCFrames: { CFrame } = {}

	local self = {} :: any

	function self:spawnHit(hit: PacketCodec.HitEvent)
		local slot = slots[cursor]
		cursor = cursor % POOL_SIZE + 1
		jitterSeq += 1

		local isOvercrit = bit32.band(hit.flags, HitFlags.Overcrit) ~= 0
		local isCrit = bit32.band(hit.flags, HitFlags.Crit) ~= 0
		local isStrong = bit32.band(hit.flags, HitFlags.ElemStrong) ~= 0
		local isWeak = bit32.band(hit.flags, HitFlags.ElemWeak) ~= 0

		local ang = jitterSeq * 2.399963
		local spread = 0.7 + (jitterSeq % 3) * 0.35

		slot.active = true
		slot.age = 0
		slot.duration = if isOvercrit then 0.85 elseif isCrit then 0.75 else LIFETIME
		slot.x = hit.x + math.cos(ang) * spread
		slot.y = hit.y + 1.2
		slot.z = hit.z + math.sin(ang) * spread
		slot.vx = math.cos(ang) * 2.0
		slot.vz = math.sin(ang) * 2.0

		local txt = formatDamage(hit.dmg)
		local col = AFFINITY_COLORS[hit.affinity] or AFFINITY_COLORS[0]
		local w = 88
		local h = 32

		if isOvercrit then
			txt = txt .. "!!"
			col = Color3.fromRGB(255, 92, 224)
			w = 136
			h = 50
		elseif isCrit then
			txt = txt .. "!"
			col = Color3.fromRGB(255, 224, 64)
			w = 118
			h = 44
		elseif isStrong then
			txt = "▲" .. txt
			w = 104
			h = 38
		elseif isWeak then
			col = Color3.fromRGB(168, 178, 198)
			w = 76
			h = 28
		end

		slot.baseSize = UDim2.fromOffset(w, h)
		slot.gui.Size = slot.baseSize
		slot.label.Text = txt
		slot.label.TextColor3 = col
		slot.label.TextTransparency = 0
		slot.label.TextStrokeTransparency = 0.1
		slot.gui.Enabled = true
		slot.part.CFrame = CFrame.new(slot.x, slot.y, slot.z)

		if vfxManager ~= nil then
			vfxManager:onHitEvent(hit)
		end
	end

	function self:onHitsBuffer(buf: buffer)
		local ok, _tickId, _chunkIdx, hits = pcall(PacketCodec.decodeHits, buf)
		if not ok or hits == nil then
			return
		end
		for i = 1, #hits do
			self:spawnHit(hits[i])
		end
	end

	function self:update(dt: number)
		local n = 0
		for i = 1, POOL_SIZE do
			local slot = slots[i]
			if slot.active then
				slot.age += dt
				local t = math.clamp(slot.age / slot.duration, 0, 1)
				if t >= 1 then
					slot.active = false
					slot.gui.Enabled = false
					n += 1
					moveParts[n] = slot.part
					moveCFrames[n] = PARK_CF
				else
					-- Subida con desaceleración suave y desvanecimiento en el último 35%
					local decel = 1 - t * 0.65
					slot.x += slot.vx * dt * decel
					slot.y += RISE_SPEED * dt * decel
					slot.z += slot.vz * dt * decel

					-- Pop inicial rápido en el primer 15% de vida
					local popScale = if t < 0.15 then 0.85 + 0.35 * (t / 0.15) else 1.2 - 0.2 * math.min(1, (t - 0.15) / 0.25)
					slot.gui.Size = UDim2.fromOffset(
						math.round(slot.baseSize.X.Offset * popScale),
						math.round(slot.baseSize.Y.Offset * popScale)
					)

					if t > 0.65 then
						local fade = (t - 0.65) / 0.35
						slot.label.TextTransparency = fade
						slot.label.TextStrokeTransparency = 0.1 + 0.9 * fade
					end

					n += 1
					moveParts[n] = slot.part
					moveCFrames[n] = CFrame.new(slot.x, slot.y, slot.z)
				end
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
			slots[i].part:Destroy()
		end
	end

	return self :: DamageNumbersObj
end

return DamageNumbers
