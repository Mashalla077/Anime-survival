--!strict
-- CameraController (Client): 3D orbital camera (FOV 70), trauma shake, and cinematic orbit mode.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConstants = require(Shared:WaitForChild("GameConstants"))

export type CinematicSpec = {
	targetPos: Vector3,
	dist: number,
	pitch: number,
	orbitSpeed: number,
}

export type CameraCtrl = {
	yaw: number,
	pitch: number,
	dist: number,
	addTrauma: (self: CameraCtrl, amount: number) -> (),
	setCinematic: (self: CameraCtrl, spec: CinematicSpec?) -> (),
	getYaw: (self: CameraCtrl) -> number,
	getAimDirection: (self: CameraCtrl) -> (number, number),
	update: (self: CameraCtrl, dt: number, targetPos: Vector3, lookDX: number, lookDY: number, zoomDelta: number) -> (),
}

local CameraController = {}

local MIN_PITCH = 0.14
local MAX_PITCH = 1.18
local MIN_DIST = 18
local MAX_DIST = 52
local TARGET_HEIGHT_OFFSET = 3.2
local FOLLOW_SHARPNESS = 14
local TRAUMA_DECAY = 2.4

function CameraController.new(): CameraCtrl
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = GameConstants.CAMERA_FOV
	end

	local self = {
		yaw = 0,
		pitch = GameConstants.CAMERA_PITCH_RAD,
		dist = GameConstants.CAMERA_DIST_STUDS,
	} :: any

	local smoothTarget = Vector3.new(0, 4, 0)
	local hasInitTarget = false
	local trauma = 0
	local shakeTime = 0
	local cinematic: CinematicSpec? = nil
	local cineBlend = 0

	function self:addTrauma(amount: number)
		trauma = math.clamp(trauma + amount, 0, 1)
	end

	function self:setCinematic(spec: CinematicSpec?)
		cinematic = spec
	end

	function self:getYaw(): number
		return self.yaw
	end

	-- Horizontal unit forward vector aligned with camera yaw (matches GDD: (-sin(yaw), -cos(yaw)))
	function self:getAimDirection(): (number, number)
		return -math.sin(self.yaw), -math.cos(self.yaw)
	end

	function self:update(dt: number, targetPos: Vector3, lookDX: number, lookDY: number, zoomDelta: number)
		local cam = Workspace.CurrentCamera
		if not cam then
			return
		end
		if cam.CameraType ~= Enum.CameraType.Scriptable then
			cam.CameraType = Enum.CameraType.Scriptable
		end
		if cam.FieldOfView ~= GameConstants.CAMERA_FOV then
			cam.FieldOfView = GameConstants.CAMERA_FOV
		end

		if cinematic then
			cineBlend = math.min(1, cineBlend + dt * 4)
			self.yaw += cinematic.orbitSpeed * dt
		else
			cineBlend = math.max(0, cineBlend - dt * 5)
			self.yaw -= lookDX
			self.pitch = math.clamp(self.pitch + lookDY, MIN_PITCH, MAX_PITCH)
			self.dist = math.clamp(self.dist + zoomDelta, MIN_DIST, MAX_DIST)
		end

		local desiredTarget = targetPos + Vector3.new(0, TARGET_HEIGHT_OFFSET, 0)
		if not hasInitTarget then
			smoothTarget = desiredTarget
			hasInitTarget = true
		else
			local alpha = 1 - math.exp(-FOLLOW_SHARPNESS * dt)
			smoothTarget = smoothTarget:Lerp(desiredTarget, alpha)
		end

		local focus = smoothTarget
		local activeDist = self.dist
		local activePitch = self.pitch
		if cinematic and cineBlend > 0 then
			focus = smoothTarget:Lerp(cinematic.targetPos, cineBlend)
			activeDist = self.dist + (cinematic.dist - self.dist) * cineBlend
			activePitch = self.pitch + (cinematic.pitch - self.pitch) * cineBlend
		end

		-- Orbital offset behind camera yaw
		local cosP = math.cos(activePitch)
		local sinP = math.sin(activePitch)
		local offset = Vector3.new(
			math.sin(self.yaw) * cosP * activeDist,
			sinP * activeDist,
			math.cos(self.yaw) * cosP * activeDist
		)

		-- Quadratic trauma camera shake
		local shakeOffset = Vector3.zero
		if trauma > 0 then
			shakeTime += dt * 42
			local s = trauma * trauma * 1.4
			shakeOffset = Vector3.new(
				math.sin(shakeTime * 1.3) * s,
				math.cos(shakeTime * 1.9) * s,
				math.sin(shakeTime * 2.3) * s * 0.5
			)
			trauma = math.max(0, trauma - TRAUMA_DECAY * dt)
		end

		local camPos = focus + offset + shakeOffset
		cam.CFrame = CFrame.lookAt(camPos, focus)
	end

	return self :: CameraCtrl
end

return CameraController
