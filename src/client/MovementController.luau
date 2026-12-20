--!strict
-- MovementController (Client): 3D camera-relative movement, Jump/Double-Jump, Glide, Wall-Climb,
-- Ground Dash + Feet Cooldown Arc, Air Dive-Slam, Ice/Water physics, Stuck Rescue,
-- 20 Hz ClientMotion binary transmission, and authoritative server correction handling.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConstants = require(Shared:WaitForChild("GameConstants"))
local PacketCodec = require(Shared:WaitForChild("PacketCodec"))
local HeightGrid = require(Shared:WaitForChild("HeightGrid"))
local InputManager = require(script.Parent:WaitForChild("Input"):WaitForChild("InputManager"))
local CameraController = require(script.Parent:WaitForChild("CameraController"))

type Grid = HeightGrid.Grid
type InputCtrl = InputManager.InputController
type CameraCtrl = CameraController.CameraCtrl

export type MovementOptions = {
	grid: Grid,
	input: InputCtrl,
	camera: CameraCtrl,
	motionRemote: UnreliableRemoteEvent,
	playerActionRemote: RemoteEvent?,
	moveSpeedStat: number?,
	extraJumps: number?,
	canGlide: boolean?,
	canWallClimb: boolean?,
	onSlam: ((x: number, y: number, z: number, dropStuds: number) -> ())?,
}

export type MovementCtrl = {
	pos: Vector3,
	vel: Vector3,
	grounded: boolean,
	hp: number,
	maxHp: number,
	dead: boolean,
	invuln: boolean,
	applyCorrection: (self: MovementCtrl, x: number, y: number, z: number) -> (),
	rescue: (self: MovementCtrl) -> boolean,
	setHp: (self: MovementCtrl, hp: number, maxHp: number) -> (),
	setDead: (self: MovementCtrl, dead: boolean) -> (),
	setInvulnerable: (self: MovementCtrl, active: boolean) -> (),
	setGrid: (self: MovementCtrl, newGrid: Grid) -> (),
	update: (self: MovementCtrl, dt: number) -> (),
	destroy: (self: MovementCtrl) -> (),
}

local MovementController = {}

local MF = PacketCodec.MotionFlags
local SEND_INTERVAL = 1 / 20 -- 20 Hz ClientMotion per TAREAS_FASE1.md
local JUMP_VEL = 43.0 -- clears > 8.8 studs (above BOSS_JUMP_CLEAR_HEIGHT_STUDS = 7.7)
local STEP_UP_STUDS = 2.2 -- ~0.63 m
local SWEPT_STEP_THRESHOLD = 4.2 -- ~1.2 m

-- Builds visual proxy for local player: 2.5D character billboard + ground shadow + zero-eye-travel feet HP & Dash arc
local function buildPlayerProxy(startPos: Vector3): (Part, Part, Frame, Frame, Frame, TextLabel)
	local root = Instance.new("Part")
	root.Name = "LocalHeroProxy"
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.Transparency = 1
	root.Size = Vector3.new(3.5, 5.5, 3.5)
	root.CFrame = CFrame.new(startPos)
	root.Parent = Workspace

	-- Placeholder 2.5D hero billboard (replaced with spritesheet frames in Phase 2)
	local spriteGui = Instance.new("BillboardGui")
	spriteGui.Name = "HeroSprite"
	spriteGui.Adornee = root
	spriteGui.Size = UDim2.fromScale(5.2, 5.8)
	spriteGui.StudsOffsetWorldSpace = Vector3.new(0, 2.9, 0)
	spriteGui.LightInfluence = 0.25
	spriteGui.Parent = root

	local spriteFrame = Instance.new("Frame")
	spriteFrame.Size = UDim2.fromScale(0.75, 0.85)
	spriteFrame.Position = UDim2.fromScale(0.5, 0.5)
	spriteFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	spriteFrame.BackgroundColor3 = Color3.fromRGB(255, 138, 56)
	spriteFrame.Parent = spriteGui

	local spCorner = Instance.new("UICorner")
	spCorner.CornerRadius = UDim.new(0.22, 0)
	spCorner.Parent = spriteFrame

	local spStroke = Instance.new("UIStroke")
	spStroke.Color = Color3.fromRGB(16, 18, 26)
	spStroke.Thickness = 3
	spStroke.Parent = spriteFrame

	-- Zero-Eye-Travel Feet HUD (HP bar + celeste Dash cooldown indicator, faithful to live observation)
	local feetGui = Instance.new("BillboardGui")
	feetGui.Name = "FeetHud"
	feetGui.Adornee = root
	feetGui.Size = UDim2.fromOffset(104, 34)
	feetGui.StudsOffsetWorldSpace = Vector3.new(0, -0.4, 0)
	feetGui.AlwaysOnTop = true
	feetGui.Parent = root

	local hpBg = Instance.new("Frame")
	hpBg.Size = UDim2.new(1, 0, 0, 14)
	hpBg.Position = UDim2.new(0, 0, 0, 0)
	hpBg.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
	hpBg.Parent = feetGui
	local hpBgCorner = Instance.new("UICorner")
	hpBgCorner.CornerRadius = UDim.new(0, 6)
	hpBgCorner.Parent = hpBg
	local hpStroke = Instance.new("UIStroke")
	hpStroke.Color = Color3.fromRGB(12, 16, 22)
	hpStroke.Thickness = 1.5
	hpStroke.Parent = hpBg

	local hpFill = Instance.new("Frame")
	hpFill.Size = UDim2.fromScale(1, 1)
	hpFill.BackgroundColor3 = Color3.fromRGB(82, 230, 126)
	hpFill.BorderSizePixel = 0
	hpFill.Parent = hpBg
	local hpFillCorner = Instance.new("UICorner")
	hpFillCorner.CornerRadius = UDim.new(0, 6)
	hpFillCorner.Parent = hpFill

	local hpLabel = Instance.new("TextLabel")
	hpLabel.Size = UDim2.fromScale(1, 1)
	hpLabel.BackgroundTransparency = 1
	hpLabel.Text = "111"
	hpLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	hpLabel.TextStrokeTransparency = 0.2
	hpLabel.Font = Enum.Font.GothamBold
	hpLabel.TextSize = 11
	hpLabel.Parent = hpBg

	-- Celeste Dash cooldown gauge right below HP bar
	local dashBg = Instance.new("Frame")
	dashBg.Size = UDim2.new(0.68, 0, 0, 6)
	dashBg.Position = UDim2.new(0.16, 0, 0, 19)
	dashBg.BackgroundColor3 = Color3.fromRGB(20, 32, 46)
	dashBg.BackgroundTransparency = 0.25
	dashBg.Parent = feetGui
	local dBgCorner = Instance.new("UICorner")
	dBgCorner.CornerRadius = UDim.new(1, 0)
	dBgCorner.Parent = dashBg

	local dashFill = Instance.new("Frame")
	dashFill.Size = UDim2.fromScale(1, 1)
	dashFill.BackgroundColor3 = Color3.fromRGB(102, 226, 255)
	dashFill.BorderSizePixel = 0
	dashFill.Parent = dashBg
	local dFillCorner = Instance.new("UICorner")
	dFillCorner.CornerRadius = UDim.new(1, 0)
	dFillCorner.Parent = dashFill

	-- Ground height shadow disc (glued to ground surface directly under player)
	local shadow = Instance.new("Part")
	shadow.Name = "HeroGroundShadow"
	shadow.Anchored = true
	shadow.CanCollide = false
	shadow.CanTouch = false
	shadow.CanQuery = false
	shadow.Shape = Enum.PartType.Cylinder
	shadow.Size = Vector3.new(0.12, 4.2, 4.2)
	shadow.Color = Color3.fromRGB(16, 20, 28)
	shadow.Material = Enum.Material.SmoothPlastic
	shadow.Transparency = 0.55
	shadow.CFrame = CFrame.new(startPos) * CFrame.Angles(0, 0, math.pi * 0.5)
	shadow.Parent = Workspace

	return root, shadow, spriteFrame, hpFill, dashFill, hpLabel
end

function MovementController.new(opts: MovementOptions): MovementCtrl
	local grid = opts.grid
	local input = opts.input
	local camera = opts.camera
	local motionRemote = opts.motionRemote
	local playerActionRemote = opts.playerActionRemote

	local startY = grid:surface(0, 0)
	local startPos = Vector3.new(0, startY, 0)
	local heroProxy, shadowPart, spriteFrame, hpFill, dashFill, hpLabel = buildPlayerProxy(startPos)

	local self = {
		pos = startPos,
		vel = Vector3.zero,
		grounded = true,
		hp = 111,
		maxHp = 111,
		dead = false,
		invuln = false,
	} :: any

	local moveSpeedStat = opts.moveSpeedStat or 1.0
	local maxExtraJumps = opts.extraJumps or 1
	local canGlide = opts.canGlide == true
	local canWallClimb = opts.canWallClimb == true
	local radius = GameConstants.PLAYER_RADIUS_STUDS

	local jumpsLeft = maxExtraJumps
	local slideT = 0
	local slideCd = 0
	local diving = false
	local slamCd = 0
	local apexY = startY
	local gliding = false
	local climbing = false
	local skateT = 0
	local stuckT = 0
	local squash = 0

	local seq = 0
	local sendAcc = 0
	local blinkClock = 0

	local ALIVE_SPRITE_COLOR = Color3.fromRGB(255, 138, 56)
	local DEAD_SPRITE_COLOR = Color3.fromRGB(96, 98, 114)

	local function refreshFeetHud()
		local hpFrac = math.clamp(self.hp / math.max(1, self.maxHp), 0, 1)
		hpFill.Size = UDim2.fromScale(hpFrac, 1)
		if self.dead or hpFrac <= 0 then
			hpFill.BackgroundColor3 = Color3.fromRGB(165, 42, 54)
			hpLabel.Text = "KO"
		else
			if hpFrac > 0.5 then
				hpFill.BackgroundColor3 = Color3.fromRGB(82, 230, 126)
			elseif hpFrac > 0.25 then
				hpFill.BackgroundColor3 = Color3.fromRGB(245, 194, 66)
			else
				hpFill.BackgroundColor3 = Color3.fromRGB(242, 74, 86)
			end
			hpLabel.Text = string.format("%d/%d", math.max(0, math.round(self.hp)), math.max(1, math.round(self.maxHp)))
		end

		local dashReadyFrac = 1 - math.clamp(slideCd / GameConstants.DASH_COOLDOWN, 0, 1)
		dashFill.Size = UDim2.fromScale(dashReadyFrac, 1)
		dashFill.BackgroundColor3 = if dashReadyFrac >= 0.999
			then Color3.fromRGB(110, 232, 255)
			else Color3.fromRGB(64, 152, 210)
	end

	function self:setHp(hp: number, maxHp: number)
		self.hp = math.max(0, hp)
		self.maxHp = math.max(1, maxHp)
		refreshFeetHud()
	end

	function self:setDead(dead: boolean)
		self.dead = dead
		if dead then
			self.vel = Vector3.zero
			slideT = 0
			diving = false
			gliding = false
			climbing = false
			stuckT = 0
			spriteFrame.BackgroundColor3 = DEAD_SPRITE_COLOR
			spriteFrame.BackgroundTransparency = 0.55
		else
			spriteFrame.BackgroundColor3 = ALIVE_SPRITE_COLOR
			spriteFrame.BackgroundTransparency = 0
		end
		refreshFeetHud()
	end

	function self:setInvulnerable(active: boolean)
		self.invuln = active
		if not active and not self.dead then
			spriteFrame.BackgroundTransparency = 0
		end
	end

	function self:applyCorrection(x: number, y: number, z: number)
		self.pos = Vector3.new(x, y, z)
		self.vel = Vector3.zero
		slideT = 0
		diving = false
		stuckT = 0
	end

	function self:rescue(): boolean
		local fx, fz = grid:freeSpot(self.pos.X, self.pos.Z, radius)
		local fy = grid:surface(fx, fz) + 0.35
		self.pos = Vector3.new(fx, fy, fz)
		self.vel = Vector3.zero
		slideT = 0
		diving = false
		stuckT = 0
		if playerActionRemote then
			playerActionRemote:FireServer({ action = "Rescue" })
		end
		return true
	end

	function self:update(rawDt: number)
		local dt = math.min(GameConstants.MAX_SIM_DT, math.max(1 / 240, rawDt))
		blinkClock += dt

		-- Mientras está derrotado, se detiene el movimiento y se muestran proxy atenuado y HUD en KO.
		if self.dead then
			input:consumeHit("Rescue")
			input:consumeHit("Dash")
			input:consumeHit("Jump")
			local px, py, pz = self.pos.X, self.pos.Y, self.pos.Z
			local floorY = grid:surface(px, pz)
			heroProxy.CFrame = CFrame.new(px, math.max(py, floorY) - 0.5, pz)
			shadowPart.CFrame = CFrame.new(px, floorY + 0.08, pz) * CFrame.Angles(0, 0, math.pi * 0.5)
			refreshFeetHud()
			return
		end

		if self.invuln then
			spriteFrame.BackgroundTransparency = if math.sin(blinkClock * 28) >= 0 then 0.1 else 0.65
		elseif spriteFrame.BackgroundTransparency ~= 0 then
			spriteFrame.BackgroundTransparency = 0
		end

		slideCd = math.max(0, slideCd - dt)
		slamCd = math.max(0, slamCd - dt)
		squash *= math.exp(-dt * 12)

		if input:consumeHit("Rescue") then
			self:rescue()
		end

		-- 1. Camera-relative move direction
		local stickX, stickY = input:getMoveAxes()
		local yaw = camera:getYaw()
		local fwdX = -math.sin(yaw)
		local fwdZ = -math.cos(yaw)
		local rightX = math.cos(yaw)
		local rightZ = -math.sin(yaw)

		local dirX = fwdX * stickY + rightX * stickX
		local dirZ = fwdZ * stickY + rightZ * stickX
		local moveMag = math.sqrt(dirX * dirX + dirZ * dirZ)
		if moveMag > 1e-4 then
			dirX /= moveMag
			dirZ /= moveMag
		end

		-- 2. Terrain surface & water/ice modifiers
		local px, py, pz = self.pos.X, self.pos.Y, self.pos.Z
		local vx, vy, vz = self.vel.X, self.vel.Y, self.vel.Z
		local groundH = grid:heightAt(px, pz)
		local waterY = grid:waterAt(px, pz)
		local onIce = grid:isIce(px, pz) and py <= waterY + 1.0
		local swimming = grid.hasWater and not grid.frozen and groundH < waterY - 1.9
		local wading = grid.hasWater and not grid.frozen and not swimming and groundH < waterY - 0.15

		local targetSpeed = GameConstants.PLAYER_BASE_SPEED_STUDS * moveSpeedStat
		if onIce then
			if moveMag > 0.1 and self.grounded then
				skateT = math.min(1.5, skateT + dt)
			else
				skateT = math.max(0, skateT - dt * 0.6)
			end
			targetSpeed *= (1.2 + 0.3 * (skateT / 1.5))
		else
			skateT = math.max(0, skateT - dt * 4)
		end

		if swimming and py <= waterY + 1.2 then
			targetSpeed *= 0.70
		elseif wading and py <= waterY + 1.2 then
			targetSpeed *= 0.85
		end

		-- 3. Dash (ground) OR Dive-Slam (air > DIVE_MIN_HEIGHT_STUDS)
		if input:consumeHit("Dash") then
			local heightAbove = py - groundH
			if not self.grounded and not swimming and not diving and not climbing and heightAbove > GameConstants.DIVE_MIN_HEIGHT_STUDS then
				diving = true
				vy = GameConstants.DIVE_FALL_SPEED_STUDS
				vx *= GameConstants.DIVE_HORIZ_DAMP
				vz *= GameConstants.DIVE_HORIZ_DAMP
				squash = -0.7
				if playerActionRemote then
					playerActionRemote:FireServer({ action = "DiveSlam" })
				end
			elseif self.grounded and slideCd <= 0 and moveMag > 0.05 then
				slideT = if onIce then GameConstants.DASH_DURATION_ICE else GameConstants.DASH_DURATION
				slideCd = GameConstants.DASH_COOLDOWN
				local burst = if onIce then GameConstants.DASH_SPEED_MULT_ICE else GameConstants.DASH_SPEED_MULT
				vx = dirX * targetSpeed * burst
				vz = dirZ * targetSpeed * burst
				if playerActionRemote then
					playerActionRemote:FireServer({ action = "Dash", dir = Vector2.new(dirX, dirZ) })
				end
			end
		end

		-- 4. Horizontal acceleration / Dash drag / Ice skating
		if slideT > 0 then
			slideT = math.max(0, slideT - dt)
			local drag = math.exp(-dt * (if onIce then GameConstants.DASH_DRAG_ICE else GameConstants.DASH_DRAG))
			vx *= drag
			vz *= drag
		elseif self.grounded and onIce then
			if moveMag > 0.05 then
				vx += dirX * 42 * dt
				vz += dirZ * 42 * dt
			else
				local iceDrag = math.exp(-dt * 0.35)
				vx *= iceDrag
				vz *= iceDrag
			end
			local nx, _, nz = grid:normal(px, pz)
			vx += nx * (28 * GameConstants.STUDS_PER_METER) * dt
			vz += nz * (28 * GameConstants.STUDS_PER_METER) * dt
			local sp = math.sqrt(vx * vx + vz * vz)
			local maxIce = targetSpeed * 1.7
			if sp > maxIce then
				vx *= maxIce / sp
				vz *= maxIce / sp
			end
		else
			local accel = if self.grounded then 18 else 7
			local blend = 1 - math.exp(-accel * dt)
			local wantX = dirX * targetSpeed * moveMag
			local wantZ = dirZ * targetSpeed * moveMag
			vx += (wantX - vx) * blend
			vz += (wantZ - vz) * blend
		end

		-- 5. Jump, Double-Jump, Glide & Gravity
		if input:consumeHit("Jump") then
			if self.grounded or (swimming and py <= waterY + 1.2) then
				vy = JUMP_VEL
				self.grounded = false
				jumpsLeft = maxExtraJumps
				squash = -0.45
			elseif jumpsLeft > 0 then
				jumpsLeft -= 1
				vy = JUMP_VEL * GameConstants.EXTRA_JUMP_VEL_RATIO
				diving = false
				squash = -0.45
			end
		end

		gliding = false
		if diving then
			vy = math.min(vy, GameConstants.DIVE_FALL_SPEED_STUDS)
		elseif not self.grounded and canGlide and input:isDown("Jump") and vy < GameConstants.GLIDE_MAX_FALL_STUDS then
			vy = GameConstants.GLIDE_MAX_FALL_STUDS
			gliding = true
		end
		vy -= GameConstants.GRAVITY_STUDS * dt

		-- 6. Step-up cliff check + Swept solid-box collision resolution
		local stepX = vx * dt
		local stepZ = vz * dt
		local nextX = px + stepX
		local nextZ = pz + stepZ
		local blocked = false
		climbing = false

		local maxStepY = py + STEP_UP_STUDS
		if grid:heightAt(nextX, pz) > maxStepY then
			vx = 0
			blocked = true
		else
			px = nextX
		end
		if grid:heightAt(px, nextZ) > maxStepY then
			vz = 0
			blocked = true
		else
			pz = nextZ
		end

		if blocked and moveMag > 0.1 and canWallClimb then
			vy = math.max(vy, GameConstants.WALL_CLIMB_SPEED_STUDS)
			climbing = true
		end

		local moved = math.sqrt((px - self.pos.X) ^ 2 + (pz - self.pos.Z) ^ 2)
		if moved > SWEPT_STEP_THRESHOLD then
			local steps = math.ceil(moved / 2.5)
			local startX, startZ = self.pos.X, self.pos.Z
			for i = 1, steps do
				local frac = i / steps
				local sx = startX + (px - startX) * frac
				local sz = startZ + (pz - startZ) * frac
				local rx, rz, hit = grid:resolve(sx, sz, radius)
				if hit then
					px, pz = rx, rz
					vx, vz = 0, 0
					break
				end
			end
		else
			local rx, rz = grid:resolve(px, pz, radius)
			px, pz = rx, rz
		end

		-- Auto anti-stuck rescue (matches GDD stuckT > 3.0 s)
		if moveMag > 0.2 and self.grounded and slideT <= 0 and moved < targetSpeed * dt * 0.2 then
			stuckT += dt
			if stuckT > GameConstants.STUCK_RESCUE_SECONDS then
				self:rescue()
				px, py, pz = self.pos.X, self.pos.Y, self.pos.Z
				vx, vy, vz = 0, 0, 0
			end
		else
			stuckT = math.max(0, stuckT - dt * 2)
		end

		-- 7. Vertical integration & landing / Dive-Slam trigger
		py += vy * dt
		local floorY = grid:surface(px, pz)
		if swimming then
			floorY = waterY - 1.6
		end

		if self.grounded then
			apexY = py
		else
			apexY = math.max(apexY, py)
		end

		if py <= floorY then
			local wasDiving = diving
			local dropHeight = math.max(0, apexY - floorY)
			py = floorY
			vy = 0
			self.grounded = true
			jumpsLeft = maxExtraJumps
			diving = false
			gliding = false

			if wasDiving and slamCd <= 0 then
				slamCd = GameConstants.DIVE_COOLDOWN
				squash = 0.85
				camera:addTrauma(0.35)
				if opts.onSlam then
					opts.onSlam(px, floorY, pz, dropHeight)
				end
			end
		else
			self.grounded = false
		end

		self.pos = Vector3.new(px, py, pz)
		self.vel = Vector3.new(vx, vy, vz)

		-- 8. Update visual proxy, squash, ground shadow & feet HUD
		local scaleY = math.clamp(1 - squash * 0.28, 0.65, 1.35)
		heroProxy.CFrame = CFrame.new(px, py + (scaleY - 1) * 1.4, pz)
		local heightScale = math.clamp(1 - (py - floorY) / 36, 0.45, 1.0)
		shadowPart.Size = Vector3.new(0.12, 4.2 * heightScale, 4.2 * heightScale)
		shadowPart.CFrame = CFrame.new(px, floorY + 0.08, pz) * CFrame.Angles(0, 0, math.pi * 0.5)
		refreshFeetHud()

		-- 9. Transmit 20 Hz ClientMotion binary packet (20 bytes via PacketCodec)
		sendAcc += dt
		if sendAcc >= SEND_INTERVAL then
			sendAcc -= SEND_INTERVAL
			seq = (seq + 1) % 65536
			local flags = 0
			if slideT > 0 then
				flags += MF.Dashing
			end
			if not self.grounded then
				flags += MF.Airborne
			end
			if diving then
				flags += MF.Diving
			end
			if gliding then
				flags += MF.Gliding
			end
			if climbing then
				flags += MF.WallClimb
			end

			local buf = PacketCodec.encodeMotion({
				seq = seq,
				x = px,
				y = py,
				z = pz,
				t = os.clock(),
				flags = flags,
			})
			motionRemote:FireServer(buf)
		end
	end

	function self:setGrid(newGrid: Grid)
		grid = newGrid
	end

	function self:destroy()
		heroProxy:Destroy()
		shadowPart:Destroy()
	end

	refreshFeetHud()
	return self :: MovementCtrl
end

return MovementController
