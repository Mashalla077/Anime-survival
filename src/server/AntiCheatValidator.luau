--!strict
--[[
	AntiCheatValidator (servidor): valida las muestras ClientMotion (20 Hz) contra los límites de GameConstants.
	Módulo puro (sin servicios de Roblox) para poder testearlo en Lune.

	Uso:
	  local v = AntiCheatValidator.new(GameConstants, { speedMultMax = 1.6 })
	  v:reset(userId, x, y, z, serverNow)          -- al spawnear o tras un teletransporte del servidor
	  local ok, corrected, reason = v:onMotion(userId, m, serverNow)
	  v:strikes(userId); v:remove(userId)           -- al salir el jugador

	Reglas (en orden de evaluación):
	  1. seq (u16 con envoltorio 65535 -> 0): duplicados y fuera de orden se descartan
	     SIN corrección ni strike, porque UnreliableRemoteEvent reordena con normalidad.
	  2. Posición no finita (NaN/inf) o seq fuera de rango: rechazo (NaN da strike).
	  3. dt = tiempo de SERVIDOR entre la última muestra aceptada y ésta, acotado a [0.02, 0.5] s.
	     Ventana = (dt + LATENCY_SLACK) * TOLERANCE, con LATENCY_SLACK = 0.15 s y TOLERANCE = 1.25.
	  4. Horizontal: distancia <= velocidad * ventana.
	     velocidad = PLAYER_BASE_SPEED_STUDS * speedMultMax (por defecto 1.6, el peor caso de buffs),
	     y * DASH_SPEED_MULT_ICE si el flag Dashing está activo en la muestra o en la anterior.
	  5. Vertical hacia arriba: subida <= maxRise * ventana + 1 stud.
	     maxRise = max(WALL_CLIMB_SPEED_STUDS, sqrt(2 * GRAVITY_STUDS * H)),
	     H = 2 * BOSS_JUMP_CLEAR_HEIGHT_STUDS (salto + salto extra; GameConstants no tiene constante de salto).
	     Si el resultado es mayor que el real, la regla es más laxa: es intencionado.
	  6. Vertical hacia abajo: caída <= |DIVE_FALL_SPEED_STUDS| * ventana + 1 stud.
	  7. Teletransporte: distancia horizontal o vertical > 3 veces lo permitido -> rechazo con reason "teleport".
	  8. Dash: un inicio del flag (0 -> 1) solo vale si han pasado DASH_COOLDOWN desde el inicio
	     anterior, menos LATENCY_SLACK de margen.

	Un rechazo físico (3-8, o 1 NaN) devuelve la última posición aceptada como corrección y suma un strike.
	Solo cuenta strikes; el kick se decide fuera de este módulo.
]]

-- En Roblox, Shared vive en ReplicatedStorage (no es carpeta hermana de Server), así que la ruta
-- relativa solo sirve en Lune, donde `game` no existe.
local PacketCodec = if game ~= nil
	then require((game:GetService("ReplicatedStorage") :: any).Shared.PacketCodec)
	else require("../shared/PacketCodec")

export type Constants = {
	PLAYER_BASE_SPEED_STUDS: number,
	GRAVITY_STUDS: number,
	WALL_CLIMB_SPEED_STUDS: number,
	BOSS_JUMP_CLEAR_HEIGHT_STUDS: number,
	DIVE_FALL_SPEED_STUDS: number,
	DASH_COOLDOWN: number,
	DASH_SPEED_MULT_ICE: number,
}

export type Options = {
	speedMultMax: number?,
}

type Vec3 = { x: number, y: number, z: number }

export type Validator = {
	reset: (self: Validator, userId: number, x: number, y: number, z: number, serverNow: number?) -> (),
	onMotion: (self: Validator, userId: number, m: PacketCodec.Motion, serverNow: number) -> (boolean, Vec3?, string?),
	strikes: (self: Validator, userId: number) -> number,
	remove: (self: Validator, userId: number) -> (),
}

type UserState = {
	seq: number?, -- último seq aceptado o procesado en orden; nil tras reset
	t: number?, -- tiempo de servidor de la última muestra aceptada; nil tras reset sin serverNow
	x: number,
	y: number,
	z: number,
	dashing: boolean,
	dashStart: number, -- tiempo de servidor del último inicio de Dash aceptado
	strikes: number,
}

local AntiCheatValidator = {}

local TOLERANCE = 1.25
local LATENCY_SLACK = 0.15
local DT_MIN = 0.02
local DT_MAX = 0.5
local TELEPORT_FACTOR = 3
local VERT_SLACK = 1.0 -- studs: escalones, snaps al suelo y redondeos
local SEQ_MODULUS = 65536
local SEQ_HALF = 32768
local DEFAULT_SPEED_MULT_MAX = 1.6
local JUMP_COUNT_FACTOR = 2 -- salto + salto extra

local MotionFlags = PacketCodec.MotionFlags

local function isFinite(v: number): boolean
	return v == v and v ~= math.huge and v ~= -math.huge
end

local function hasFlag(flags: number, bit: number): boolean
	return bit32.band(flags, bit) ~= 0
end

-- Crea un validador independiente. Los límites se derivan una vez de `constants`.
function AntiCheatValidator.new(constants: Constants, options: Options?): Validator
	local speedMultMax = math.max(1, (options and options.speedMultMax) or DEFAULT_SPEED_MULT_MAX)
	local baseSpeed = constants.PLAYER_BASE_SPEED_STUDS * speedMultMax
	local dashSpeed = baseSpeed * constants.DASH_SPEED_MULT_ICE
	local jumpSpeed = math.sqrt(2 * constants.GRAVITY_STUDS * constants.BOSS_JUMP_CLEAR_HEIGHT_STUDS * JUMP_COUNT_FACTOR)
	local maxRise = math.max(jumpSpeed, constants.WALL_CLIMB_SPEED_STUDS)
	local maxFall = math.abs(constants.DIVE_FALL_SPEED_STUDS)
	local dashCooldown = constants.DASH_COOLDOWN

	local users: { [number]: UserState } = {}
	local self = {} :: Validator

	-- Registra un rechazo físico: suma strike, avanza seq y devuelve la última posición aceptada.
	local function rejectPhysics(s: UserState, seq: number, reason: string): (boolean, Vec3?, string?)
		s.strikes += 1
		s.seq = seq
		return false, { x = s.x, y = s.y, z = s.z }, reason
	end

	self.reset = function(_self: Validator, userId: number, x: number, y: number, z: number, serverNow: number?)
		local s = users[userId]
		if not s then
			s = { seq = nil, t = nil, x = x, y = y, z = z, dashing = false, dashStart = -math.huge, strikes = 0 }
			users[userId] = s
		end
		s.seq = nil
		s.t = serverNow
		s.x = x
		s.y = y
		s.z = z
		s.dashing = false
		s.dashStart = -math.huge
	end

	self.onMotion = function(_self: Validator, userId: number, m: PacketCodec.Motion, serverNow: number): (boolean, Vec3?, string?)
		local s = users[userId]
		if not s then
			-- Sin reset previo no hay referencia: la primera muestra válida fija la posición.
			if not (isFinite(m.x) and isFinite(m.y) and isFinite(m.z)) then
				return false, nil, "non_finite"
			end
			users[userId] = {
				seq = m.seq, t = serverNow, x = m.x, y = m.y, z = m.z,
				dashing = hasFlag(m.flags, MotionFlags.Dashing), dashStart = -math.huge, strikes = 0,
			}
			return true, nil, nil
		end

		if m.seq % 1 ~= 0 or m.seq < 0 or m.seq >= SEQ_MODULUS then
			return false, nil, "bad_seq"
		end
		if s.seq ~= nil then
			local diff = (m.seq - s.seq) % SEQ_MODULUS
			if diff == 0 then
				return false, nil, "duplicate"
			end
			if diff >= SEQ_HALF then
				return false, nil, "out_of_order"
			end
		end

		if not (isFinite(m.x) and isFinite(m.y) and isFinite(m.z)) then
			return rejectPhysics(s, m.seq, "non_finite")
		end

		local dt = if s.t == nil then DT_MAX else math.clamp(serverNow - s.t, DT_MIN, DT_MAX)
		local window = (dt + LATENCY_SLACK) * TOLERANCE

		local dashing = hasFlag(m.flags, MotionFlags.Dashing)
		local dashStarts = dashing and not s.dashing
		if dashStarts and serverNow - s.dashStart < dashCooldown - LATENCY_SLACK then
			return rejectPhysics(s, m.seq, "dash_cooldown")
		end

		local dx = m.x - s.x
		local dy = m.y - s.y
		local dz = m.z - s.z
		local horiz = math.sqrt(dx * dx + dz * dz)
		local allowedH = (if dashing or s.dashing then dashSpeed else baseSpeed) * window
		local vertLimit = if dy >= 0 then maxRise * window + VERT_SLACK else maxFall * window + VERT_SLACK
		local absDy = math.abs(dy)

		if horiz > allowedH * TELEPORT_FACTOR or absDy > vertLimit * TELEPORT_FACTOR then
			return rejectPhysics(s, m.seq, "teleport")
		end
		if horiz > allowedH then
			return rejectPhysics(s, m.seq, "speed")
		end
		if absDy > vertLimit then
			return rejectPhysics(s, m.seq, if dy >= 0 then "vertical_rise" else "vertical_fall")
		end

		s.seq = m.seq
		s.t = serverNow
		s.x = m.x
		s.y = m.y
		s.z = m.z
		s.dashing = dashing
		if dashStarts then
			s.dashStart = serverNow
		end
		return true, nil, nil
	end

	self.strikes = function(_self: Validator, userId: number): number
		local s = users[userId]
		return if s then s.strikes else 0
	end

	self.remove = function(_self: Validator, userId: number)
		users[userId] = nil
	end

	return self
end

return AntiCheatValidator
