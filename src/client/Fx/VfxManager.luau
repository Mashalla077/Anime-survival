--!strict
--[[
	VfxManager (Client): pool ligero de efectos de combate (anillos expansivos, destellos e hitstop).
	Preasigna piezas reutilizables y actualiza sus CFrames en un único Workspace:BulkMoveTo por frame
	para sostener 60 FPS incluso con 300 enemigos en pantalla.
]]

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConstants = require(Shared:WaitForChild("GameConstants"))
local PacketCodec = require(Shared:WaitForChild("PacketCodec"))

local HitFlags = PacketCodec.HitFlags

local RING_POOL_SIZE = 32
local FLASH_POOL_SIZE = 48
local PARK_CF = CFrame.new(0, -1000, 0)
local RING_ROT = CFrame.Angles(0, 0, math.pi * 0.5)
local HITSTOP_COOLDOWN = 0.22 -- evita encadenar hitstops seguidos en AoE masivo

local AFFINITY_COLORS: { [number]: Color3 } = {
	[0] = Color3.fromRGB(240, 248, 255),
	[1] = Color3.fromRGB(255, 110, 56), -- Fuego
	[2] = Color3.fromRGB(255, 226, 74), -- Rayo
	[3] = Color3.fromRGB(76, 212, 255), -- AguaHielo
	[4] = Color3.fromRGB(110, 245, 198), -- Viento
	[5] = Color3.fromRGB(255, 206, 92), -- Energia
	[6] = Color3.fromRGB(218, 232, 255), -- Espada
	[7] = Color3.fromRGB(186, 108, 255), -- Sombra
	[8] = Color3.fromRGB(255, 92, 118), -- Marcial
}

type RingSlot = {
	part: BasePart,
	active: boolean,
	age: number,
	duration: number,
	x: number,
	y: number,
	z: number,
	startDiam: number,
	endDiam: number,
}

type FlashSlot = {
	part: BasePart,
	active: boolean,
	age: number,
	duration: number,
	x: number,
	y: number,
	z: number,
	startScale: number,
	endScale: number,
}

export type VfxManagerObj = {
	spawnRing: (
		self: VfxManagerObj,
		x: number,
		y: number,
		z: number,
		maxDiameter: number,
		color: Color3?,
		duration: number?
	) -> (),
	spawnFlash: (
		self: VfxManagerObj,
		x: number,
		y: number,
		z: number,
		scale: number?,
		color: Color3?,
		duration: number?
	) -> (),
	triggerHitstop: (self: VfxManagerObj, duration: number?, shakeAmount: number?) -> (),
	getTimeScale: (self: VfxManagerObj) -> number,
	onHitEvent: (self: VfxManagerObj, hit: PacketCodec.HitEvent) -> (),
	update: (self: VfxManagerObj, dt: number) -> (),
	destroy: (self: VfxManagerObj) -> (),
}

local VfxManager = {}

local function makeBasePart(name: string, shape: Enum.PartType, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Transparency = 1
	p.Size = Vector3.new(0.25, 1, 1)
	p.CFrame = PARK_CF
	p.Parent = parent
	return p
end

function VfxManager.new(parentFolder: Instance?, cameraCtrl: any?): VfxManagerObj
	local folder = parentFolder
	if folder == nil then
		local existing = Workspace:FindFirstChild("CombatVfx")
		if existing then
			folder = existing
		else
			local f = Instance.new("Folder")
			f.Name = "CombatVfx"
			f.Parent = Workspace
			folder = f
		end
	end

	local rings: { RingSlot } = table.create(RING_POOL_SIZE)
	for i = 1, RING_POOL_SIZE do
		rings[i] = {
			part = makeBasePart("VfxRing_" .. tostring(i), Enum.PartType.Cylinder, folder :: Instance),
			active = false,
			age = 0,
			duration = 0.35,
			x = 0,
			y = -1000,
			z = 0,
			startDiam = 2,
			endDiam = 12,
		}
	end

	local flashes: { FlashSlot } = table.create(FLASH_POOL_SIZE)
	for i = 1, FLASH_POOL_SIZE do
		flashes[i] = {
			part = makeBasePart("VfxFlash_" .. tostring(i), Enum.PartType.Ball, folder :: Instance),
			active = false,
			age = 0,
			duration = 0.14,
			x = 0,
			y = -1000,
			z = 0,
			startScale = 1.4,
			endScale = 3.2,
		}
	end

	local ringCursor = 1
	local flashCursor = 1
	local hitstopLeft = 0
	local hitstopCd = 0
	local moveParts: { BasePart } = {}
	local moveCFrames: { CFrame } = {}

	local self = {} :: any

	function self:spawnRing(
		x: number,
		y: number,
		z: number,
		maxDiameter: number,
		color: Color3?,
		duration: number?
	)
		local slot = rings[ringCursor]
		ringCursor = ringCursor % RING_POOL_SIZE + 1

		slot.active = true
		slot.age = 0
		slot.duration = math.max(0.08, duration or 0.32)
		slot.x = x
		slot.y = y + 0.2
		slot.z = z
		slot.startDiam = math.max(2, maxDiameter * 0.2)
		slot.endDiam = math.max(4, maxDiameter)

		slot.part.Color = color or AFFINITY_COLORS[4]
		slot.part.Transparency = 0.2
		slot.part.Size = Vector3.new(0.24, slot.startDiam, slot.startDiam)
		slot.part.CFrame = CFrame.new(slot.x, slot.y, slot.z) * RING_ROT
	end

	function self:spawnFlash(
		x: number,
		y: number,
		z: number,
		scale: number?,
		color: Color3?,
		duration: number?
	)
		local slot = flashes[flashCursor]
		flashCursor = flashCursor % FLASH_POOL_SIZE + 1

		local s = math.max(0.8, scale or 2.2)
		slot.active = true
		slot.age = 0
		slot.duration = math.max(0.06, duration or 0.14)
		slot.x = x
		slot.y = y
		slot.z = z
		slot.startScale = s * 0.55
		slot.endScale = s * 1.45

		slot.part.Color = color or Color3.fromRGB(255, 250, 220)
		slot.part.Transparency = 0.15
		slot.part.Size = Vector3.new(slot.startScale, slot.startScale, slot.startScale)
		slot.part.CFrame = CFrame.new(x, y, z)
	end

	function self:triggerHitstop(duration: number?, shakeAmount: number?)
		if hitstopCd <= 0 then
			hitstopLeft = math.max(hitstopLeft, math.clamp(duration or 0.038, 0.015, 0.065))
			hitstopCd = HITSTOP_COOLDOWN
		end
		if cameraCtrl ~= nil and shakeAmount ~= nil and shakeAmount > 0 then
			cameraCtrl:addTrauma(shakeAmount)
		end
	end

	function self:getTimeScale(): number
		return if hitstopLeft > 0 then GameConstants.HITSTOP_TIME_SCALE else 1.0
	end

	function self:onHitEvent(hit: PacketCodec.HitEvent)
		local col = AFFINITY_COLORS[hit.affinity] or AFFINITY_COLORS[0]
		local isOvercrit = bit32.band(hit.flags, HitFlags.Overcrit) ~= 0
		local isCrit = bit32.band(hit.flags, HitFlags.Crit) ~= 0

		if isOvercrit then
			self:spawnFlash(hit.x, hit.y, hit.z, 3.6, Color3.fromRGB(255, 96, 220), 0.18)
			self:spawnRing(hit.x, hit.y - 1.5, hit.z, 12, Color3.fromRGB(255, 214, 72), 0.28)
			self:triggerHitstop(0.045, 0.24)
		elseif isCrit then
			self:spawnFlash(hit.x, hit.y, hit.z, 2.8, Color3.fromRGB(255, 232, 92), 0.15)
			self:triggerHitstop(0.030, 0.12)
		else
			self:spawnFlash(hit.x, hit.y, hit.z, 1.8, col, 0.11)
		end
	end

	function self:update(dt: number)
		if hitstopLeft > 0 then
			hitstopLeft = math.max(0, hitstopLeft - dt)
		end
		if hitstopCd > 0 then
			hitstopCd = math.max(0, hitstopCd - dt)
		end

		local n = 0
		for i = 1, RING_POOL_SIZE do
			local slot = rings[i]
			if slot.active then
				slot.age += dt
				local t = math.clamp(slot.age / slot.duration, 0, 1)
				if t >= 1 then
					slot.active = false
					slot.part.Transparency = 1
					n += 1
					moveParts[n] = slot.part
					moveCFrames[n] = PARK_CF
				else
					local ease = 1 - (1 - t) * (1 - t)
					local d = slot.startDiam + (slot.endDiam - slot.startDiam) * ease
					slot.part.Size = Vector3.new(0.24, d, d)
					slot.part.Transparency = 0.2 + 0.8 * t
				end
			end
		end

		for i = 1, FLASH_POOL_SIZE do
			local slot = flashes[i]
			if slot.active then
				slot.age += dt
				local t = math.clamp(slot.age / slot.duration, 0, 1)
				if t >= 1 then
					slot.active = false
					slot.part.Transparency = 1
					n += 1
					moveParts[n] = slot.part
					moveCFrames[n] = PARK_CF
				else
					local s = slot.startScale + (slot.endScale - slot.startScale) * t
					slot.part.Size = Vector3.new(s, s, s)
					slot.part.Transparency = 0.15 + 0.85 * t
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
		for i = 1, RING_POOL_SIZE do
			rings[i].part:Destroy()
		end
		for i = 1, FLASH_POOL_SIZE do
			flashes[i].part:Destroy()
		end
	end

	return self :: VfxManagerObj
end

return VfxManager
