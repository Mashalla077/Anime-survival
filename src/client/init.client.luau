--!strict
-- Client Bootstrap (Phase 1 + Phase 2 + Phase 3):
-- Connects HeightGrid (matching server seed), InputManager (PC + Mobile), CameraController (orbital 3D),
-- MovementController (Dash + Dive-Slam + 20 Hz ClientMotion), EnemyRenderer (QuadTextureAdapter),
-- ProjectileRenderer (ProjectileSync), DamageNumbers (CombatFeedback), and VfxManager (rings/flashes/hitstop).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalogs = Shared:WaitForChild("Catalogs")

local GameConstants = require(Shared:WaitForChild("GameConstants"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local PacketCodec = require(Shared:WaitForChild("PacketCodec"))
local HeightGrid = require(Shared:WaitForChild("HeightGrid"))
local EnemyCatalog = require(Catalogs:WaitForChild("EnemyCatalog"))

local InputManager = require(script:WaitForChild("Input"):WaitForChild("InputManager"))
local CameraController = require(script:WaitForChild("CameraController"))
local MovementController = require(script:WaitForChild("MovementController"))

local Rendering = script:WaitForChild("Rendering")
local Fx = script:WaitForChild("Fx")
local UI = script:WaitForChild("UI")
local Visual = script:WaitForChild("Visual")

local EnemyRenderer = require(Rendering:WaitForChild("EnemyRenderer"))
local ProjectileRenderer = require(Rendering:WaitForChild("ProjectileRenderer"))
local PickupRenderer = require(Rendering:WaitForChild("PickupRenderer"))
local VfxManager = require(Fx:WaitForChild("VfxManager"))
local DamageNumbers = require(Fx:WaitForChild("DamageNumbers"))
local HudController = require(UI:WaitForChild("HudController"))
local LevelUpModal = require(UI:WaitForChild("LevelUpModal"))
local BossBannerUI = require(UI:WaitForChild("BossBannerUI"))
local TelegraphRenderer = require(Rendering:WaitForChild("TelegraphRenderer"))
local ZoneLighting = require(Visual:WaitForChild("ZoneLighting"))

local MAP_SEED = 20261219

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
end)

local clientMotionRemote = Remotes.get("ClientMotion") :: UnreliableRemoteEvent
local enemySnapshotRemote = Remotes.get("EnemySnapshot") :: UnreliableRemoteEvent
local projectileSyncRemote = Remotes.get("ProjectileSync") :: UnreliableRemoteEvent
local combatFeedbackRemote = Remotes.get("CombatFeedback") :: UnreliableRemoteEvent
local pickupSyncRemote = Remotes.get("PickupSync") :: RemoteEvent
local playerStatsSyncRemote = Remotes.get("PlayerStatsSync") :: RemoteEvent
local runStateChangedRemote = Remotes.get("RunStateChanged") :: RemoteEvent
local offerUpgradeRemote = Remotes.get("OfferUpgrade") :: RemoteEvent
local submitUpgradeRemote = Remotes.get("SubmitUpgrade") :: RemoteEvent
local playerActionRemote = Remotes.get("PlayerAction") :: RemoteEvent
local bossEventRemote = Remotes.get("BossEvent") :: RemoteEvent
local bossSyncRemote = Remotes.get("BossSync") :: RemoteEvent

-- Deterministic heightgrid matching server 1:1
local grid = HeightGrid.buildBosqueMistico(MAP_SEED)
local input = InputManager.new()
local camera = CameraController.new()

-- Iluminación, Atmosphere, Sky, clima y post-procesado inicial de Zona 1 (05 §5.2)
ZoneLighting.apply("Z1", 0)
Workspace:GetAttributeChangedSignal("PreviewZone"):Connect(function()
	local z = Workspace:GetAttribute("PreviewZone")
	if type(z) == "string" and #z > 0 then
		local dur = Workspace:GetAttribute("PreviewZoneTween")
		ZoneLighting.apply(z, if type(dur) == "number" then dur else 0)
	end
end)

-- Pooled combat VFX, floating damage numbers, and projectile renderer
local vfx = VfxManager.new(nil, camera)
local damageNumbers = DamageNumbers.new(nil, vfx)
local projectileRenderer = ProjectileRenderer.new(nil, vfx)
local pickupRenderer = PickupRenderer.new(nil, function(x: number, z: number): number
	return grid:surface(x, z)
end)
local bossBanner = BossBannerUI.new()
local telegraphRenderer = TelegraphRenderer.new(nil, function(x: number, z: number): number
	return grid:surface(x, z)
end)
local function triggerUltimate()
	playerActionRemote:FireServer({ action = "Ultimate" })
end

local curLevelClient = 1

local hud = HudController.new({ onUltimate = triggerUltimate })
local levelUpModal = LevelUpModal.new(function(submitPayload: LevelUpModal.SubmitPayload)
	submitUpgradeRemote:FireServer(submitPayload)
end)

offerUpgradeRemote.OnClientEvent:Connect(function(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local data = payload :: { [string]: any }
	if data.closed == true then
		levelUpModal:hide()
		hud:setVisible(true)
	elseif type(data.offerId) == "number" and type(data.cards) == "table" then
		input:setPointerLock(false)
		hud:setVisible(false)
		levelUpModal:showOffer(data :: any, curLevelClient)
	end
end)

-- Pooled expanding ground ring VFX for Dive-Slam
local function spawnSlamRing(x: number, y: number, z: number, dropStuds: number)
	local s = math.clamp(dropStuds / GameConstants.DIVE_MAX_DROP_STUDS, 0, 1)
	local targetDiameter = (3.2 + 3.3 * s) * GameConstants.STUDS_PER_METER * 2
	vfx:spawnRing(x, y, z, targetDiameter, Color3.fromRGB(115, 228, 255), 0.35)
end

local movement = MovementController.new({
	grid = grid,
	input = input,
	camera = camera,
	motionRemote = clientMotionRemote,
	playerActionRemote = playerActionRemote,
	moveSpeedStat = 1.0,
	extraJumps = 1,
	canGlide = true,
	canWallClimb = true,
	onSlam = spawnSlamRing,
})

-- Phase 2 Horde Renderer (QuadTextureAdapter via ISpriteAdapter)
local enemiesFolder = Workspace:FindFirstChild("EnemySprites")
if not enemiesFolder then
	local folder = Instance.new("Folder")
	folder.Name = "EnemySprites"
	folder.Parent = Workspace
	enemiesFolder = folder
end
local enemyRenderer = EnemyRenderer.new(enemiesFolder, EnemyCatalog)

enemySnapshotRemote.OnClientEvent:Connect(function(payload: unknown)
	if typeof(payload) == "buffer" then
		enemyRenderer:onSnapshot(payload)
	end
end)

-- Phase 3 ProjectileSync & CombatFeedback receivers
projectileSyncRemote.OnClientEvent:Connect(function(payload: unknown)
	if typeof(payload) == "buffer" then
		projectileRenderer:onSyncBuffer(payload)
	end
end)

combatFeedbackRemote.OnClientEvent:Connect(function(payload: unknown)
	if typeof(payload) == "buffer" then
		damageNumbers:onHitsBuffer(payload)
	end
end)

pickupSyncRemote.OnClientEvent:Connect(function(payload: unknown)
	if typeof(payload) == "buffer" then
		pickupRenderer:onSyncBuffer(payload)
	end
end)

-- Fase 5 · Bloque 2: eventos de jefe (banner, avisos de suelo en telegraphRenderer)
bossEventRemote.OnClientEvent:Connect(function(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local data = payload :: { [string]: any }
	local bossId = if type(data.bossId) == "number" then data.bossId else -1
	local phase = if type(data.phase) == "number" then data.phase else 1
	if data.kind == "Spawn" then
		local bossName = if type(data.name) == "string" then data.name else "Guardián"
		bossBanner:onSpawn(bossId, bossName, phase)
	elseif data.kind == "Phase" then
		bossBanner:onPhase(bossId, phase)
	elseif data.kind == "Defeat" then
		bossBanner:onDefeat(bossId)
		telegraphRenderer:clear()
	end
	if data.kind ~= "Defeat" and type(data.telegraph) == "table" then
		telegraphRenderer:add(data.telegraph)
	end
end)

bossSyncRemote.OnClientEvent:Connect(function(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local data = payload :: { [string]: any }
	if
		type(data.bossId) == "number"
		and type(data.hp) == "number"
		and type(data.maxHp) == "number"
		and type(data.phase) == "number"
		and type(data.barrierFloor) == "number"
	then
		bossBanner:onSync(data.bossId, data.hp, data.maxHp, data.phase, data.barrierFloor)
	end
end)

-- Overlay unificado de fin de partida (Derrota o Victoria) con Score GDD §5.8 + botón "Jugar de nuevo"
local function buildGameOverOverlay(onPlayAgain: () -> ()): (Frame, UIStroke, TextLabel, TextLabel, TextLabel, TextButton)
	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "CombatStateOverlay"
	screenGui.ResetOnSpawn = false
	screenGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screenGui.DisplayOrder = 25
	screenGui.Parent = playerGui

	local backdrop = Instance.new("Frame")
	backdrop.Name = "DeathBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(20, 8, 16)
	backdrop.BackgroundTransparency = 0.45
	backdrop.BorderSizePixel = 0
	backdrop.Visible = false
	backdrop.Parent = screenGui

	local card = Instance.new("Frame")
	card.Name = "Card"
	card.Size = UDim2.new(0.74, 0, 0.66, 0)
	card.Position = UDim2.fromScale(0.5, 0.54)
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.BackgroundColor3 = Color3.fromHex("#141018")
	card.BackgroundTransparency = 0.22
	card.Parent = backdrop

	local cSize = Instance.new("UISizeConstraint")
	cSize.MinSize = Vector2.new(300, 230)
	cSize.MaxSize = Vector2.new(440, 285)
	cSize.Parent = card

	local cPad = Instance.new("UIPadding")
	cPad.PaddingTop = UDim.new(0, 14)
	cPad.PaddingBottom = UDim.new(0, 14)
	cPad.PaddingLeft = UDim.new(0, 16)
	cPad.PaddingRight = UDim.new(0, 16)
	cPad.Parent = card

	local cLayout = Instance.new("UIListLayout")
	cLayout.FillDirection = Enum.FillDirection.Vertical
	cLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	cLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	cLayout.Padding = UDim.new(0, 10)
	cLayout.Parent = card

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = card

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromHex("#FF4A3D")
	stroke.Thickness = 2.4
	stroke.Parent = card

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, 0, 0.22, 0)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.FredokaOne
	title.Text = "FIN DE LA PARTIDA"
	title.TextColor3 = Color3.fromHex("#FF4A3D")
	title.TextScaled = true
	title.LayoutOrder = 1
	title.Parent = card
	local tLim = Instance.new("UITextSizeConstraint")
	tLim.MinTextSize = 20
	tLim.MaxTextSize = 34
	tLim.Parent = title
	local tStr = Instance.new("UIStroke")
	tStr.Color = Color3.fromHex("#0A0810")
	tStr.Thickness = 2
	tStr.Parent = title

	local summaryLabel = Instance.new("TextLabel")
	summaryLabel.Name = "SummaryLabel"
	summaryLabel.Size = UDim2.new(1, 0, 0.34, 0)
	summaryLabel.BackgroundTransparency = 1
	summaryLabel.Font = Enum.Font.BuilderSansBold
	summaryLabel.TextWrapped = true
	summaryLabel.Text = "Tiempo: 00:00  ·  Nivel: 1\nKOs: 0  ·  Oro: 0"
	summaryLabel.TextColor3 = Color3.fromRGB(246, 248, 255)
	summaryLabel.TextScaled = true
	summaryLabel.LayoutOrder = 2
	summaryLabel.Parent = card
	local sLim = Instance.new("UITextSizeConstraint")
	sLim.MinTextSize = 15
	sLim.MaxTextSize = 20
	sLim.Parent = summaryLabel

	local playAgainBtn = Instance.new("TextButton")
	playAgainBtn.Name = "PlayAgainBtn"
	playAgainBtn.Size = UDim2.new(0.75, 0, 0.22, 0)
	playAgainBtn.BackgroundColor3 = Color3.fromHex("#4C8DFF")
	playAgainBtn.Font = Enum.Font.FredokaOne
	playAgainBtn.Text = "JUGAR DE NUEVO"
	playAgainBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	playAgainBtn.TextScaled = true
	playAgainBtn.LayoutOrder = 3
	playAgainBtn.Parent = card
	local bSize = Instance.new("UISizeConstraint")
	bSize.MinSize = Vector2.new(180, 48)
	bSize.MaxSize = Vector2.new(280, 56)
	bSize.Parent = playAgainBtn
	local bLim = Instance.new("UITextSizeConstraint")
	bLim.MinTextSize = 16
	bLim.MaxTextSize = 22
	bLim.Parent = playAgainBtn
	local bCor = Instance.new("UICorner")
	bCor.CornerRadius = UDim.new(0, 10)
	bCor.Parent = playAgainBtn
	local bStr = Instance.new("UIStroke")
	bStr.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	bStr.Color = Color3.fromHex("#0A0810")
	bStr.Thickness = 2
	bStr.Parent = playAgainBtn

	playAgainBtn.Activated:Connect(function()
		onPlayAgain()
	end)

	local subtitle = Instance.new("TextLabel")
	subtitle.Name = "RespawnCountdown"
	subtitle.Size = UDim2.new(1, 0, 0.14, 0)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.BuilderSansMedium
	subtitle.Text = "Reinicio automático en 10 s..."
	subtitle.TextColor3 = Color3.fromRGB(205, 212, 230)
	subtitle.TextScaled = true
	subtitle.LayoutOrder = 4
	subtitle.Parent = card
	local subLim = Instance.new("UITextSizeConstraint")
	subLim.MinTextSize = 14
	subLim.MaxTextSize = 16
	subLim.Parent = subtitle

	return backdrop, stroke, title, summaryLabel, subtitle, playAgainBtn
end

local runClock = 0
local totalRunClock = 0
local radarAcc = 0
local zoneDurationSec = GameConstants.DEBUG_ZONE_SECONDS or GameConstants.ZONE_DURATION_CLASSIC_FAST
local curStageClient = 1
local curBossAlive = false
local curPortalOpen = false

local function refreshObjectiveLabel()
	if curStageClient >= 4 then
		hud:setZoneObjective("☆ ¡Jefe Final!", Color3.fromHex("#FFC93C"))
	elseif curPortalOpen then
		hud:setZoneObjective("✦ ¡Entra al Portal!", Color3.fromHex("#4CD8FF"))
	elseif curBossAlive then
		hud:setZoneObjective("⚔ ¡Vence al Jefe!", Color3.fromHex("#E04656"))
	else
		hud:setZoneObjective("Jefe en curso", Color3.fromRGB(168, 178, 204))
	end
end
refreshObjectiveLabel()

local deathBackdrop, deathCardStroke, deathTitleLabel, deathSummaryLabel, deathCountdownLabel, _playAgainBtn = buildGameOverOverlay(function()
	playerActionRemote:FireServer({ action = "PlayAgain" })
end)
local wasAlive = true
local isRunOver = false

runStateChangedRemote.OnClientEvent:Connect(function(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local data = payload :: { [string]: any }
	if data.state == "over" then
		isRunOver = true
		levelUpModal:hide()
		hud:setVisible(true)
		input:setPointerLock(false)
		local sum = if type(data.summary) == "table" then (data.summary :: { [string]: any }) else {}
		local isVictory = sum.victory == true
		local accent = if isVictory then Color3.fromHex("#FFC93C") else Color3.fromHex("#FF4A3D")
		deathCardStroke.Color = accent
		deathTitleLabel.TextColor3 = accent
		deathTitleLabel.Text = if isVictory then "¡VICTORIA!" else "FIN DE LA PARTIDA"

		local secs = if type(sum.time) == "number" then math.max(0, math.floor(sum.time)) else math.floor(runClock)
		local timeStr = string.format("%02d:%02d", math.floor(secs / 60), secs % 60)
		local lvl = if type(sum.level) == "number" then sum.level else 1
		local kos = if type(sum.kills) == "number" then sum.kills else 0
		local gold = if type(sum.gold) == "number" then sum.gold else 0
		local score = if type(sum.score) == "number" then sum.score else 0
		local zoneTag = if type(sum.zone) == "string" then sum.zone else "Z1"
		deathSummaryLabel.Text = string.format(
			"Score: %d  ·  Zona: %s\nTiempo: %s  ·  Nivel: %d  ·  KOs: %d  ·  Oro: %d",
			score,
			zoneTag,
			timeStr,
			lvl,
			kos,
			gold
		)
		local autoIn = if type(sum.autoRestartIn) == "number" then math.max(1, math.round(sum.autoRestartIn)) else 10
		deathCountdownLabel.Text = string.format("Reinicio automático en %d s...", autoIn)
		deathBackdrop.Visible = true
	elseif data.state == "play" and data.reset == true then
		isRunOver = false
		deathBackdrop.Visible = false
		levelUpModal:hide()
		hud:setVisible(true)
		runClock = 0
		totalRunClock = 0
		curLevelClient = 1
		curStageClient = 1
		curBossAlive = false
		curPortalOpen = false
		if type(data.zoneDuration) == "number" and data.zoneDuration > 0 then
			zoneDurationSec = data.zoneDuration
		end
		grid = HeightGrid.buildForZone("Z1", MAP_SEED)
		movement:setGrid(grid)
		hud:resetRun()
		hud:setZone(1, "Z1", false, "Bosque Místico")
		refreshObjectiveLabel()
		pickupRenderer:clear()
		ZoneLighting.apply("Z1", 0)
	elseif data.state == "zone" and type(data.zone) == "string" then
		local dur = if type(data.tweenSeconds) == "number" then data.tweenSeconds else 3.0
		local stageNum = if type(data.stage) == "number" then data.stage else 1
		curStageClient = stageNum
		curBossAlive = stageNum >= 4
		curPortalOpen = false
		if type(data.zoneDuration) == "number" and data.zoneDuration > 0 then
			zoneDurationSec = data.zoneDuration
		end
		grid = HeightGrid.buildForZone(data.zone, MAP_SEED)
		movement:setGrid(grid)
		pickupRenderer:clear()
		runClock = 0
		ZoneLighting.apply(data.zone, dur)
		local zName = if type(data.zoneName) == "string" then data.zoneName else data.zone
		hud:setZone(stageNum, data.zone, false, zName)
		refreshObjectiveLabel()
		hud:showBanner(string.format("%s · %s", data.zone, zName), Color3.fromHex("#46C966"), "Sobrevive 3 minutos hasta el Guardián")
	elseif data.state == "swarm" then
		local stageNum = if type(data.stage) == "number" then data.stage else 1
		curStageClient = stageNum
		hud:setZone(stageNum, if type(data.zone) == "string" then data.zone else "Z1", true)
		hud:showBanner("¡ENJAMBRE FINAL!", Color3.fromHex("#E04656"), "Los enemigos crecen exponencialmente cada minuto")
	elseif data.state == "boss" then
		local stageNum = if type(data.stage) == "number" then data.stage else curStageClient
		curStageClient = stageNum
		curBossAlive = true
		curPortalOpen = false
		refreshObjectiveLabel()
		if stageNum >= 4 then
			hud:showBanner("¡JEFE FINAL!", Color3.fromHex("#FFC93C"), "Derrota al Guardián Ancestral para ganar")
		else
			hud:showBanner("¡GUARDIÁN DE ZONA!", Color3.fromHex("#E04656"), "Derrótalo para abrir el Portal a la siguiente zona")
		end
	elseif data.state == "portal" then
		curBossAlive = false
		curPortalOpen = true
		refreshObjectiveLabel()
		hud:showBanner("¡PORTAL ABIERTO!", Color3.fromHex("#4CD8FF"), "Sigue el punto cian en tu minimapa para avanzar")
		hud:setBoss(nil)
	elseif data.state == "evo" then
		local stg = if type(data.evoStage) == "number" then data.evoStage else 1
		local evoTitle = if stg >= 2 then "¡TRANSFORMACIÓN FINAL!" else "¡DESPERTAR ACTIVADO!"
		hud:showBanner(evoTitle, Color3.fromHex("#FFC93C"), "+12% PS y Daño base desbloqueados")
	elseif data.state == "transition" then
		curPortalOpen = false
		hud:setBoss(nil)
		hud:setZoneObjective("Viajando a la siguiente zona...", Color3.fromHex("#FFC93C"))
		hud:showBanner("SIGUIENTE ZONA...", Color3.fromHex("#FFC93C"), "Conservas nivel, técnicas y objetos")
	elseif type(data.zone) == "string" then
		local dur = if type(data.tweenSeconds) == "number" then data.tweenSeconds else 3.0
		ZoneLighting.apply(data.zone, dur)
	elseif data.state == "ult_fx" then
		local ux = if type(data.x) == "number" then data.x else movement.pos.X
		local uy = if type(data.y) == "number" then data.y else movement.pos.Y
		local uz = if type(data.z) == "number" then data.z else movement.pos.Z
		local rad = if type(data.radius) == "number" then data.radius else 40
		local hex = if type(data.colorHex) == "string" then data.colorHex else "#FFC93C"
		local col = Color3.fromHex(hex)
		vfx:spawnRing(ux, uy, uz, rad * 2, col, 0.55)
		vfx:spawnRing(ux, uy + 0.4, uz, rad * 1.25, Color3.fromHex("#FFC93C"), 0.38)
		camera:addTrauma(0.55)
		local ultName = if type(data.name) == "string" then string.upper(data.name) else "ULTIMATE"
		hud:showBanner("⚡ ¡" .. ultName .. "!", col)
	end
end)

playerStatsSyncRemote.OnClientEvent:Connect(function(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local data = payload :: { [string]: any }
	if type(data.hp) == "number" and type(data.maxHp) == "number" then
		movement:setHp(data.hp, data.maxHp)
	end
	if type(data.zoneDuration) == "number" and data.zoneDuration > 0 then
		zoneDurationSec = data.zoneDuration
	end
	if type(data.zoneElapsed) == "number" then
		runClock = data.zoneElapsed
	end
	if type(data.stage) == "number" then
		curStageClient = data.stage
		hud:setZone(data.stage, if type(data.zone) == "string" then data.zone else nil, data.finalSwarm == true)
	end
	if type(data.bossAlive) == "boolean" then
		curBossAlive = data.bossAlive
	end
	if type(data.portalOpen) == "boolean" then
		curPortalOpen = data.portalOpen
	end
	if type(data.level) == "number" then
		curLevelClient = math.max(1, math.floor(data.level))
	end
	if type(data.moves) == "table" then
		levelUpModal:setActiveMoves(data.moves :: any)
	end
	if type(data.boss) == "table" then
		hud:setBoss(data.boss :: any)
	else
		hud:setBoss(nil)
	end
	refreshObjectiveLabel()
	hud:updateStats(data)

	if type(data.respawnPos) == "table" then
		local rp = data.respawnPos :: { [string]: any }
		if type(rp.x) == "number" and type(rp.y) == "number" and type(rp.z) == "number" then
			movement:applyCorrection(rp.x, rp.y, rp.z)
		end
	end

	local alive = data.alive ~= false
	movement:setDead(not alive)
	movement:setInvulnerable(data.invuln == true)

	if not alive then
		local secs = if type(data.respawnIn) == "number" then math.max(1, math.round(data.respawnIn)) else 10
		deathCountdownLabel.Text = if GameConstants.DEBUG_RESPAWN_IN_PLACE
			then string.format("Reapareciendo en %d s...", secs)
			else string.format("Reinicio automático en %d s...", secs)
		deathBackdrop.Visible = true
		if wasAlive then
			input:setPointerLock(false)
			camera:addTrauma(0.45)
			vfx:spawnRing(movement.pos.X, movement.pos.Y, movement.pos.Z, 18, Color3.fromRGB(242, 74, 86), 0.4)
		end
	else
		if not isRunOver then
			deathBackdrop.Visible = false
		end
		if not wasAlive then
			vfx:spawnRing(movement.pos.X, movement.pos.Y, movement.pos.Z, 20, Color3.fromRGB(110, 232, 255), 0.38)
		end
	end
	wasAlive = alive
end)

-- Solicita el estado inicial (HP/maxHp) al servidor tras conectar el listener para evitar race condition al entrar.
playerActionRemote:FireServer({ action = "RequestStats" })

-- Authoritative position corrections from server AntiCheatValidator
clientMotionRemote.OnClientEvent:Connect(function(payload: unknown)
	if typeof(payload) ~= "buffer" then
		return
	end
	local fix = PacketCodec.decodeMotion(payload)
	if fix then
		movement:applyCorrection(fix.x, fix.y, fix.z)
	end
end)

-- Main client RenderStepped loop (clamped dt matching GDD; hitstop slows visual renders briefly)
RunService.RenderStepped:Connect(function(rawDt: number)
	local dt = math.min(GameConstants.MAX_APP_DT, rawDt)
	if wasAlive and not isRunOver then
		runClock += dt
		totalRunClock += dt
	end
	local lookDX, lookDY = input:consumeLookDelta()
	local zoomDelta = input:consumeZoomDelta()

	vfx:update(dt)
	local visualDt = dt * vfx:getTimeScale()

	movement:update(dt)
	if wasAlive and not levelUpModal:isOpen() and input:consumeHit("Ultimate") then
		triggerUltimate()
	end
	camera:update(dt, movement.pos, lookDX, lookDY, zoomDelta)
	local cam = Workspace.CurrentCamera
	ZoneLighting.update(if cam ~= nil then cam.CFrame.Position else movement.pos)
	enemyRenderer:render(visualDt)
	projectileRenderer:render(visualDt)
	pickupRenderer:render(visualDt)
	damageNumbers:update(dt)
	hud:updateClock(runClock, zoneDurationSec, totalRunClock)
	hud:update(dt)
	levelUpModal:update(dt)
	bossBanner:update(dt)
	telegraphRenderer:update(dt)

	-- Actualizar minimapa radar a ~10 Hz (Portal cian + enemigos/jefes visibles)
	radarAcc += dt
	if radarAcc >= 0.1 then
		radarAcc = 0
		local camYaw = 0
		if cam ~= nil then
			local lv = cam.CFrame.LookVector
			camYaw = math.atan2(lv.X, -lv.Z)
		end
		local blips: { HudController.RadarBlip } = {}
		local bossMarker = Workspace:FindFirstChild("ActiveZoneBossMarker")
		if bossMarker ~= nil and bossMarker:IsA("Model") and bossMarker.PrimaryPart ~= nil then
			table.insert(blips, {
				dx = bossMarker.PrimaryPart.Position.X - movement.pos.X,
				dz = bossMarker.PrimaryPart.Position.Z - movement.pos.Z,
				kind = "boss",
			})
		end
		local portalInst = Workspace:FindFirstChild("ZonePortal")
		if portalInst ~= nil and portalInst:IsA("BasePart") then
			table.insert(blips, {
				dx = portalInst.Position.X - movement.pos.X,
				dz = portalInst.Position.Z - movement.pos.Z,
				kind = "portal",
			})
		end
		if enemiesFolder ~= nil then
			local children = enemiesFolder:GetChildren()
			local added = 0
			for idx = 1, #children do
				local child = children[idx]
				if child:IsA("BasePart") and child.Position.Y > -500 then
					local kind: "enemy" | "elite" | "boss" = if child.Size.Y >= 9.5
						then "boss"
						elseif child.Size.Y >= 6.2 then "elite"
						else "enemy"
					if kind ~= "enemy" or added < 22 then
						table.insert(blips, {
							dx = child.Position.X - movement.pos.X,
							dz = child.Position.Z - movement.pos.Z,
							kind = kind,
						})
						added += 1
						if #blips >= 28 then
							break
						end
					end
				end
			end
		end
		hud:updateRadar(camYaw, blips)
	end
	input:endFrame()
end)

print("[Client] Fase 5 (Bloque 1) iniciada: RunManager + 4 Zonas + Score + HUD Z1·Z2·Z3·☆ activos.")
