--!strict
--[[
Benchmark de sprites 2.5D: Quad (Texture con offset) frente a Billboard (BillboardGui + ImageRectOffset).

COMO EJECUTARLO
- Es codigo de cliente (RunService.RenderStepped y la camara). La barra de comandos de Studio en modo
  Play ejecuta en el servidor, asi que no sirve directamente. Crea un LocalScript temporal en
  StarterPlayer > StarterPlayerScripts con (ajusta la ruta si cambia la estructura):
      local SpriteBenchmark = require(script.Parent.Client.Bench.SpriteBenchmark)
      SpriteBenchmark.runBoth({})
  Pulsa Play, deja el personaje quieto (el campo de sprites se genera alrededor de la posicion inicial)
  y espera unos 50 s. Borra el LocalScript al terminar.
- Para un solo backend: SpriteBenchmark.run({backend = "Quad"}) o "Billboard".
- MicroProfiler: Ctrl+F6 durante la prueba. Busca BulkMoveTo, BillboardGui y el render del frame.

EN MOVIL (lo que cuenta de verdad)
- El emulador de dispositivos de Studio no es hardware real: los FPS que da no son fiables.
- Mide en un Android de gama baja real: publica un place privado (solo tu cuenta puede entrar),
  abrelo en la app de Roblox del movil y ejecuta runBoth con showOnScreen = true.
  En movil no hay Output visible, por eso el resultado se pinta en pantalla.
- Antes de medir, sustituye DEFAULT_ATLAS por tu hoja real (ver el comentario de abajo).
]]

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Stats = game:GetService("Stats")

local ISpriteAdapter = require(script.Parent.Parent.Render.ISpriteAdapter)

type Atlas = ISpriteAdapter.Atlas
type Handle = ISpriteAdapter.Handle

export type Backend = "Quad" | "Billboard"

export type Options = {
	backend: Backend,
	count: number?,
	seconds: number?,
	atlas: Atlas?,
	showOnScreen: boolean?,
}

export type CommonOptions = {
	count: number?,
	seconds: number?,
	atlas: Atlas?,
	showOnScreen: boolean?,
}

export type Result = {
	backend: string,
	count: number,
	avgFps: number,
	low1Fps: number,
	memBeforeMb: number,
	memAfterMb: number,
	frames: number,
}

-- PLACEHOLDER: no es una hoja de sprites. Sustituir por una hoja real (cols x rows celdas
-- cuadradas, p. ej. 4x1 para caminar), subida una sola vez a Roblox.
-- pixelSize debe ser el tamano real en px de la imagen subida.
local DEFAULT_ATLAS: Atlas = {
	assetId = "rbxasset://textures/ui/GuiImagePlaceholder.png",
	cols = 4,
	rows = 1,
	frameStuds = 3,
	pixelSize = Vector2.new(256, 256),
}

local DEFAULT_COUNT = 250
local DEFAULT_SECONDS = 20
local WARMUP_SECONDS = 1
local RUN_GAP_SECONDS = 2
local WALK_FPS = 8
local WALK_FRAMES = 4
local RING_MIN = 15
local RING_MAX = 80
local GROUND_OFFSET_Y = -6 -- respecto a la camara, aproximado al suelo
local TURN_INTERVAL = 2

local SpriteBenchmark = {}

-- Muestra el resultado en pantalla (para movil) durante 60 s.
local function showOnScreen(text: string)
	local player = Players.LocalPlayer
	if player == nil then
		return
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if playerGui == nil then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "SpriteBenchResult"
	gui.ResetOnSpawn = false
	gui.Parent = playerGui

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(0.9, 0.4)
	label.Position = UDim2.fromScale(0.05, 0.05)
	label.BackgroundTransparency = 0.3
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = text
	label.Parent = gui

	task.delay(60, function()
		gui:Destroy()
	end)
end

-- Ejecuta una prueba con un backend. Siempre usa la misma semilla, asi Quad y Billboard
-- reciben el mismo patron de movimiento.
function SpriteBenchmark.run(opts: Options): Result
	local backend = opts.backend
	local count = opts.count or DEFAULT_COUNT
	local seconds = opts.seconds or DEFAULT_SECONDS
	local atlas = opts.atlas or DEFAULT_ATLAS

	local cam = workspace.CurrentCamera
	if cam == nil then
		error("SpriteBenchmark: no hay CurrentCamera (ejecutar en el cliente)")
	end
	local center = cam.CFrame.Position
	local groundY = center.Y + GROUND_OFFSET_Y + atlas.frameStuds * 0.5

	local folder = Instance.new("Folder")
	folder.Name = "SpriteBench_" .. backend
	folder.Parent = workspace

	local memBefore = Stats:GetTotalMemoryUsageMb()
	local adapter = ISpriteAdapter.create(backend, folder, count)

	local rng = Random.new(42)
	local handles: { Handle } = {}
	local posX: { number } = {}
	local posZ: { number } = {}
	local velX: { number } = {}
	local velZ: { number } = {}
	local speed: { number } = {}
	local phase: { number } = {}
	local nextTurn: { number } = {}
	local lastFrame: { number } = {}
	local lastFlip: { boolean } = {}
	local positions: { [Handle]: Vector3 } = {}

	for i = 1, count do
		local angle = rng:NextNumber() * math.pi * 2
		local radius = RING_MIN + math.sqrt(rng:NextNumber()) * (RING_MAX - RING_MIN)
		posX[i] = center.X + math.cos(angle) * radius
		posZ[i] = center.Z + math.sin(angle) * radius
		speed[i] = 2 + rng:NextNumber() * 4
		local heading = rng:NextNumber() * math.pi * 2
		velX[i] = math.cos(heading) * speed[i]
		velZ[i] = math.sin(heading) * speed[i]
		phase[i] = rng:NextNumber()
		nextTurn[i] = rng:NextNumber() * TURN_INTERVAL
		lastFrame[i] = -1
		lastFlip[i] = false

		local h = adapter:acquire("walker", atlas)
		handles[i] = h
		positions[h] = Vector3.new(posX[i], groundY, posZ[i])
	end

	local frameTimes: { number } = {}
	local elapsed = 0
	local done = false
	local totalSeconds = WARMUP_SECONDS + seconds

	local conn = RunService.RenderStepped:Connect(function(dt: number)
		elapsed += dt

		for i = 1, count do
			local h = handles[i]
			local x = posX[i] + velX[i] * dt
			local z = posZ[i] + velZ[i] * dt
			local dx = x - center.X
			local dz = z - center.Z
			local d2 = dx * dx + dz * dz

			if d2 > RING_MAX * RING_MAX then
				-- Fuera del campo: girar hacia el centro.
				local len = math.sqrt(d2)
				velX[i] = -dx / len * speed[i]
				velZ[i] = -dz / len * speed[i]
				nextTurn[i] = elapsed + TURN_INTERVAL
			elseif elapsed >= nextTurn[i] then
				local heading = rng:NextNumber() * math.pi * 2
				velX[i] = math.cos(heading) * speed[i]
				velZ[i] = math.sin(heading) * speed[i]
				nextTurn[i] = elapsed + TURN_INTERVAL
			end
			posX[i] = x
			posZ[i] = z
			positions[h] = Vector3.new(x, groundY, z)

			-- Caminar: 4 cuadros a 8 fps, con fase por sprite para no sincronizarlos.
			local frame = math.floor((elapsed + phase[i]) * WALK_FPS) % WALK_FRAMES
			local flip = velX[i] < 0
			if frame ~= lastFrame[i] or flip ~= lastFlip[i] then
				lastFrame[i] = frame
				lastFlip[i] = flip
				adapter:setFrame(h, frame, 0, flip)
			end
		end

		adapter:commit(positions)

		if elapsed > WARMUP_SECONDS then
			table.insert(frameTimes, dt)
		end
		if elapsed >= totalSeconds then
			done = true
		end
	end)

	while not done do
		RunService.RenderStepped:Wait()
	end
	conn:Disconnect()

	local memAfter = Stats:GetTotalMemoryUsageMb()

	-- Calculo: FPS medio = frames / tiempo total; 1% low = FPS del frame en el percentil 99 de tiempos.
	local n = #frameTimes
	local avgFps = 0
	local low1Fps = 0
	if n > 0 then
		local sum = 0
		for _, d in frameTimes do
			sum += d
		end
		if sum > 0 then
			avgFps = n / sum
		end
		table.sort(frameTimes)
		local idx = math.clamp(math.ceil(n * 0.99), 1, n)
		local p99 = frameTimes[idx]
		if p99 > 0 then
			low1Fps = 1 / p99
		end
	end

	adapter:destroy()
	folder:Destroy()

	local result: Result = {
		backend = backend,
		count = count,
		avgFps = avgFps,
		low1Fps = low1Fps,
		memBeforeMb = memBefore,
		memAfterMb = memAfter,
		frames = n,
	}

	local line = string.format(
		"[SpriteBench] %s x%d | avg %.1f FPS | 1%% low %.1f FPS | mem %.1f -> %.1f MB | frames %d",
		backend,
		count,
		avgFps,
		low1Fps,
		memBefore,
		memAfter,
		n
	)
	print(line)
	if opts.showOnScreen then
		showOnScreen(line)
	end

	return result
end

-- Ejecuta Quad y luego Billboard con los mismos parametros e imprime una tabla comparativa.
function SpriteBenchmark.runBoth(opts: CommonOptions?): { Result }
	local o: CommonOptions = opts or {}

	local quad = SpriteBenchmark.run({
		backend = "Quad",
		count = o.count,
		seconds = o.seconds,
		atlas = o.atlas,
		showOnScreen = false,
	})

	-- Pausa para que la memoria de la prueba anterior se libere antes de medir la siguiente.
	task.wait(RUN_GAP_SECONDS)

	local billboard = SpriteBenchmark.run({
		backend = "Billboard",
		count = o.count,
		seconds = o.seconds,
		atlas = o.atlas,
		showOnScreen = false,
	})

	local header = string.format(
		"%-10s | %-6s | %-8s | %-9s | %-22s",
		"Backend",
		"Count",
		"Avg FPS",
		"1% low",
		"Mem MB (antes -> pico)"
	)
	local rows = {
		string.format(
			"%-10s | %-6d | %-8.1f | %-9.1f | %.1f -> %.1f",
			quad.backend,
			quad.count,
			quad.avgFps,
			quad.low1Fps,
			quad.memBeforeMb,
			quad.memAfterMb
		),
		string.format(
			"%-10s | %-6d | %-8.1f | %-9.1f | %.1f -> %.1f",
			billboard.backend,
			billboard.count,
			billboard.avgFps,
			billboard.low1Fps,
			billboard.memBeforeMb,
			billboard.memAfterMb
		),
	}
	local summary = header .. "\n" .. table.concat(rows, "\n")
	print("[SpriteBench] Comparacion\n" .. summary)

	if o.showOnScreen then
		showOnScreen(summary)
	end

	return { quad, billboard }
end

return SpriteBenchmark
