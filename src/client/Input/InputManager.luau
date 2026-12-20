--!strict
-- InputManager (Client): Unified PC (keyboard + mouse/pointer-lock) & Mobile (virtual joystick + touch buttons).

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

export type ActionName = "Jump" | "Dash" | "Ultimate" | "Interact" | "Rescue" | "MapToggle"

export type InputController = {
	getMoveAxes: (self: InputController) -> (number, number),
	isDown: (self: InputController, action: ActionName) -> boolean,
	consumeHit: (self: InputController, action: ActionName) -> boolean,
	consumeLookDelta: (self: InputController) -> (number, number),
	consumeZoomDelta: (self: InputController) -> number,
	isTouch: (self: InputController) -> boolean,
	isPointerLocked: (self: InputController) -> boolean,
	setPointerLock: (self: InputController, locked: boolean) -> (),
	endFrame: (self: InputController) -> (),
	destroy: (self: InputController) -> (),
}

local InputManager = {}

local MOUSE_SENSITIVITY = 0.0045
local TOUCH_LOOK_SENSITIVITY = 0.0065
local STICK_RADIUS = 56
local STICK_DEADZONE = 0.12

local KEY_TO_ACTION: { [Enum.KeyCode]: ActionName } = {
	[Enum.KeyCode.Space] = "Jump",
	[Enum.KeyCode.LeftShift] = "Dash",
	[Enum.KeyCode.RightShift] = "Dash",
	[Enum.KeyCode.LeftControl] = "Dash",
	[Enum.KeyCode.R] = "Ultimate",
	[Enum.KeyCode.E] = "Interact",
	[Enum.KeyCode.F8] = "Rescue",
	[Enum.KeyCode.M] = "MapToggle",
}

local function makeRoundButton(
	parent: Instance,
	name: string,
	label: string,
	sizePx: number,
	pos: UDim2,
	bgColor: Color3
): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = UDim2.fromOffset(sizePx, sizePx)
	btn.Position = pos
	btn.AnchorPoint = Vector2.new(0.5, 0.5)
	btn.BackgroundColor3 = bgColor
	btn.BackgroundTransparency = 0.25
	btn.Text = label
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 15
	btn.AutoButtonColor = false
	btn.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = btn

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(20, 24, 34)
	stroke.Thickness = 2
	stroke.Parent = btn

	return btn
end

function InputManager.new(): InputController
	local keysDown: { [Enum.KeyCode]: boolean } = {}
	local actionDown: { [ActionName]: boolean } = {}
	local actionHits: { [ActionName]: boolean } = {}
	local connections: { RBXScriptConnection } = {}

	local lookDX = 0
	local lookDY = 0
	local zoomDelta = 0
	local rightMouseHeld = false
	local pointerLocked = false
	local autoRun = false

	-- Mobile touch state
	local isTouchDevice = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local stickX = 0
	local stickY = 0
	local stickTouch: InputObject? = nil
	local lookTouch: InputObject? = nil
	local lastLookPos: Vector2? = nil
	local touchGui: ScreenGui? = nil

	local function triggerAction(action: ActionName, down: boolean)
		if down then
			if not actionDown[action] then
				actionHits[action] = true
			end
			actionDown[action] = true
		else
			actionDown[action] = false
		end
	end

	-- Keyboard & Mouse listeners
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed then
				return
			end
			if input.UserInputType == Enum.UserInputType.Keyboard then
				keysDown[input.KeyCode] = true
				local act = KEY_TO_ACTION[input.KeyCode]
				if act then
					triggerAction(act, true)
				end
				if input.KeyCode == Enum.KeyCode.CapsLock then
					autoRun = not autoRun
				end
			elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
				rightMouseHeld = true
				UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
			end
		end)
	)

	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.Keyboard then
				keysDown[input.KeyCode] = false
				local act = KEY_TO_ACTION[input.KeyCode]
				if act then
					triggerAction(act, false)
				end
			elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
				rightMouseHeld = false
				if not pointerLocked then
					UserInputService.MouseBehavior = Enum.MouseBehavior.Default
				end
			end
		end)
	)

	table.insert(
		connections,
		UserInputService.InputChanged:Connect(function(input: InputObject, gameProcessed: boolean)
			if input.UserInputType == Enum.UserInputType.MouseMovement then
				if pointerLocked or rightMouseHeld then
					lookDX += input.Delta.X * MOUSE_SENSITIVITY
					lookDY += input.Delta.Y * MOUSE_SENSITIVITY
				end
			elseif input.UserInputType == Enum.UserInputType.MouseWheel and not gameProcessed then
				zoomDelta -= input.Position.Z * 2.5
			end
		end)
	)

	-- Mobile Virtual Joystick + Tactile Action Buttons
	if UserInputService.TouchEnabled then
		local player = Players.LocalPlayer
		local playerGui = player and player:WaitForChild("PlayerGui")
		if playerGui then
			local gui = Instance.new("ScreenGui")
			gui.Name = "MobileTouchControls"
			gui.ResetOnSpawn = false
			gui.IgnoreGuiInset = true
			gui.Parent = playerGui
			touchGui = gui

			-- Virtual joystick base (bottom-left)
			local stickBase = Instance.new("Frame")
			stickBase.Name = "StickBase"
			stickBase.Size = UDim2.fromOffset(STICK_RADIUS * 2, STICK_RADIUS * 2)
			stickBase.Position = UDim2.new(0, 96, 1, -96)
			stickBase.AnchorPoint = Vector2.new(0.5, 0.5)
			stickBase.BackgroundColor3 = Color3.fromRGB(20, 26, 38)
			stickBase.BackgroundTransparency = 0.55
			stickBase.Parent = gui

			local baseCorner = Instance.new("UICorner")
			baseCorner.CornerRadius = UDim.new(1, 0)
			baseCorner.Parent = stickBase

			local knob = Instance.new("Frame")
			knob.Name = "Knob"
			knob.Size = UDim2.fromOffset(44, 44)
			knob.Position = UDim2.fromScale(0.5, 0.5)
			knob.AnchorPoint = Vector2.new(0.5, 0.5)
			knob.BackgroundColor3 = Color3.fromRGB(115, 220, 255)
			knob.BackgroundTransparency = 0.2
			knob.Parent = stickBase

			local knobCorner = Instance.new("UICorner")
			knobCorner.CornerRadius = UDim.new(1, 0)
			knobCorner.Parent = knob

			local function updateStickFromPos(pos: Vector3)
				local center = stickBase.AbsolutePosition + stickBase.AbsoluteSize * 0.5
				local dx = pos.X - center.X
				local dy = pos.Y - center.Y
				local dist = math.sqrt(dx * dx + dy * dy)
				local clamped = math.min(dist, STICK_RADIUS)
				local nx = if dist > 1e-4 then dx / dist else 0
				local ny = if dist > 1e-4 then dy / dist else 0
				knob.Position = UDim2.new(0.5, nx * clamped, 0.5, ny * clamped)
				local mag = clamped / STICK_RADIUS
				if mag < STICK_DEADZONE then
					stickX = 0
					stickY = 0
				else
					local scaled = (mag - STICK_DEADZONE) / (1 - STICK_DEADZONE)
					stickX = nx * scaled
					stickY = -ny * scaled -- up on screen = +forward
				end
			end

			table.insert(
				connections,
				UserInputService.TouchStarted:Connect(function(touch: InputObject, gameProcessed: boolean)
					if gameProcessed then
						return
					end
					local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
					if touch.Position.X < vp.X * 0.45 and stickTouch == nil then
						stickTouch = touch
						updateStickFromPos(touch.Position)
					elseif touch.Position.X >= vp.X * 0.45 and lookTouch == nil then
						lookTouch = touch
						lastLookPos = Vector2.new(touch.Position.X, touch.Position.Y)
					end
				end)
			)

			table.insert(
				connections,
				UserInputService.TouchMoved:Connect(function(touch: InputObject)
					if touch == stickTouch then
						updateStickFromPos(touch.Position)
					elseif touch == lookTouch and lastLookPos then
						local cur = Vector2.new(touch.Position.X, touch.Position.Y)
						local delta = cur - lastLookPos
						lastLookPos = cur
						lookDX += delta.X * TOUCH_LOOK_SENSITIVITY
						lookDY += delta.Y * TOUCH_LOOK_SENSITIVITY
					end
				end)
			)

			table.insert(
				connections,
				UserInputService.TouchEnded:Connect(function(touch: InputObject)
					if touch == stickTouch then
						stickTouch = nil
						stickX = 0
						stickY = 0
						knob.Position = UDim2.fromScale(0.5, 0.5)
					elseif touch == lookTouch then
						lookTouch = nil
						lastLookPos = nil
					end
				end)
			)

			-- Tactile action buttons (bottom-right; Ultimate button vive en HudController con barra radial y toque >= 72 px)
			local jumpBtn = makeRoundButton(gui, "JumpBtn", "JUMP", 68, UDim2.new(1, -68, 1, -72), Color3.fromRGB(64, 196, 118))
			local dashBtn = makeRoundButton(gui, "DashBtn", "DASH", 60, UDim2.new(1, -148, 1, -62), Color3.fromRGB(56, 182, 255))
			local useBtn = makeRoundButton(gui, "UseBtn", "E", 50, UDim2.new(1, -150, 1, -138), Color3.fromRGB(168, 110, 255))

			local function bindTouchBtn(btn: TextButton, action: ActionName)
				table.insert(connections, btn.InputBegan:Connect(function()
					triggerAction(action, true)
				end))
				table.insert(connections, btn.InputEnded:Connect(function()
					triggerAction(action, false)
				end))
			end

			bindTouchBtn(jumpBtn, "Jump")
			bindTouchBtn(dashBtn, "Dash")
			bindTouchBtn(useBtn, "Interact")
		end
	end

	local self = {} :: InputController

	function self:getMoveAxes(): (number, number)
		local kx = 0
		local ky = 0
		if keysDown[Enum.KeyCode.D] or keysDown[Enum.KeyCode.Right] then
			kx += 1
		end
		if keysDown[Enum.KeyCode.A] or keysDown[Enum.KeyCode.Left] then
			kx -= 1
		end
		if keysDown[Enum.KeyCode.W] or keysDown[Enum.KeyCode.Up] then
			ky += 1
		end
		if keysDown[Enum.KeyCode.S] or keysDown[Enum.KeyCode.Down] then
			ky -= 1
		end

		if ky < 0 then
			autoRun = false
		elseif ky == 0 and autoRun then
			ky = 1
		end

		local mx = if kx ~= 0 then kx else stickX
		local my = if ky ~= 0 then ky else stickY
		local len = math.sqrt(mx * mx + my * my)
		if len > 1 then
			mx /= len
			my /= len
		end
		return mx, my
	end

	function self:isDown(action: ActionName): boolean
		return actionDown[action] == true
	end

	function self:consumeHit(action: ActionName): boolean
		if actionHits[action] then
			actionHits[action] = false
			return true
		end
		return false
	end

	function self:consumeLookDelta(): (number, number)
		local dx, dy = lookDX, lookDY
		lookDX = 0
		lookDY = 0
		return dx, dy
	end

	function self:consumeZoomDelta(): number
		local dz = zoomDelta
		zoomDelta = 0
		return dz
	end

	function self:isTouch(): boolean
		return isTouchDevice
	end

	function self:isPointerLocked(): boolean
		return pointerLocked
	end

	function self:setPointerLock(locked: boolean)
		pointerLocked = locked
		if locked then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		elseif not rightMouseHeld then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
	end

	function self:endFrame()
		table.clear(actionHits)
	end

	function self:destroy()
		for _, conn in connections do
			conn:Disconnect()
		end
		table.clear(connections)
		if touchGui then
			touchGui:Destroy()
			touchGui = nil
		end
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end

	return self
end

return InputManager
