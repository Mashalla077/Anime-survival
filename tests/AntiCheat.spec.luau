--!strict
-- Pruebas de src/server/AntiCheatValidator.luau (valida ClientMotion contra GameConstants)
local AntiCheatValidator = require("../src/server/AntiCheatValidator")
local GameConstants = require("../src/shared/GameConstants")
local PacketCodec = require("../src/shared/PacketCodec")

local MF = PacketCodec.MotionFlags

-- Muestra de movimiento con posición (x, 0, 0) salvo que se indique lo contrario.
local function sample(seq: number, x: number, flags: number?, y: number?, z: number?): PacketCodec.Motion
	return { seq = seq, x = x, y = y or 0, z = z or 0, t = 0, flags = flags or 0 }
end

-- NaN sin constante plegada en compilación.
local zero = 0
local NAN = zero / zero

return function(T: any)
	T.suite("AntiCheatValidator")

	T.test("caminar a velocidad base se acepta (20 Hz, 22.05 studs/s)", function()
		local v = AntiCheatValidator.new(GameConstants)
		v:reset(1, 0, 0, 0, 0)
		local step = GameConstants.PLAYER_BASE_SPEED_STUDS * 0.05
		for i = 1, 40 do
			local ok, corr, reason = v:onMotion(1, sample(i, i * step), i * 0.05)
			if not ok then
				error(string.format("muestra %d rechazada (%s)", i, tostring(reason)), 0)
			end
			T.assertTrue(corr == nil)
		end
		T.assertEq(v:strikes(1), 0)
	end)

	T.test("speed hack (150 studs/s) se rechaza con 'speed' y corrige a la última posición", function()
		local v = AntiCheatValidator.new(GameConstants)
		v:reset(1, 0, 0, 0, 0)
		local ok, corr, reason = v:onMotion(1, sample(1, 15), 0.1)
		-- (dt 0.1 + 0.15) * 1.25 * 35.28 = 11.0 studs permitidos; 15 > 11 pero < 33 (teleport)
		T.assertEq(ok, false)
		T.assertEq(reason, "speed")
		T.assertTrue(corr ~= nil)
		T.assertNear((corr :: any).x, 0, 1e-9, "corrección x")
		T.assertEq(v:strikes(1), 1)
	end)

	T.test("speedMultMax configurable: con 1.0 el mismo movimiento se rechaza", function()
		local v = AntiCheatValidator.new(GameConstants, { speedMultMax = 1.0 })
		v:reset(1, 0, 0, 0, 0)
		-- Con 1.0: permitido = 22.05 * 0.3125 = 6.9 studs en 0.1 s
		local ok, _, reason = v:onMotion(1, sample(1, 8), 0.1)
		T.assertEq(ok, false)
		T.assertEq(reason, "speed")
		local v16 = AntiCheatValidator.new(GameConstants)
		v16:reset(1, 0, 0, 0, 0)
		local ok16 = v16:onMotion(1, sample(1, 8), 0.1)
		T.assertEq(ok16, true)
	end)

	T.test("dt se acota a 0.5 s: una pausa larga no permite desplazamiento ilimitado", function()
		local v = AntiCheatValidator.new(GameConstants)
		v:reset(1, 0, 0, 0, 0)
		-- dt 10 s -> 0.5 s; permitido = 35.28 * 0.65 * 1.25 = 28.7 studs; 40 > 28.7 pero < 86 (teleport)
		local ok, _, reason = v:onMotion(1, sample(1, 40), 10)
		T.assertEq(ok, false)
		T.assertEq(reason, "speed")
	end)

	T.test("dt mínimo 0.02 s: 10 studs en 1 ms se rechaza, 5 studs se acepta", function()
		local v = AntiCheatValidator.new(GameConstants)
		v:reset(1, 0, 0, 0, 0)
		local ok, _, reason = v:onMotion(1, sample(1, 10), 0.001)
		T.assertEq(ok, false)
		T.assertEq(reason, "speed")
		local v2 = AntiCheatValidator.new(GameConstants)
		v2:reset(1, 0, 0, 0, 0)
		T.assertEq(v2:onMotion(1, sample(1, 5), 0.001), true)
	end)

	T.test("dash (150 studs/s) se acepta solo con el flag Dashing", function()
		local withFlag = AntiCheatValidator.new(GameConstants)
		withFlag:reset(1, 0, 0, 0, 0)
		-- Con dash: 35.28 * 2.3 * 0.3125 = 25.4 studs permitidos en 0.1 s
		T.assertEq(withFlag:onMotion(1, sample(1, 15, MF.Dashing), 0.1), true)

		local noFlag = AntiCheatValidator.new(GameConstants)
		noFlag:reset(1, 0, 0, 0, 0)
		local ok, _, reason = noFlag:onMotion(1, sample(1, 15, 0), 0.1)
		T.assertEq(ok, false)
		T.assertEq(reason, "speed")
	end)

	T.test("dash: el flag de la muestra anterior también amplía el límite", function()
		local v = AntiCheatValidator.new(GameConstants)
		v:reset(1, 0, 0, 0, 0)
		T.assertEq(v:onMotion(1, sample(1, 0.5, MF.Dashing), 0.05), true)
		-- La muestra actual ya no tiene flag, pero la anterior sí: 15 studs en 0.1 s permitido
		T.assertEq(v:onMotion(1, sample(2, 15.5, 0), 0.15), true)
	end)

	T.test("cooldown de dash: un nuevo inicio antes de DASH_COOLDOWN se rechaza", function()
		local v = AntiCheatValidator.new(GameConstants)
		v:reset(1, 0, 0, 0, 0)
		T.assertEq(v:onMotion(1, sample(1, 0.5, MF.Dashing), 0.1), true) -- inicio en 0.1
		T.assertEq(v:onMotion(1, sample(2, 1.0, MF.Dashing), 0.2), true) -- sigue en dash, no es inicio
		T.assertEq(v:onMotion(1, sample(3, 1.5, 0), 0.3), true) -- fin del dash
		local ok, corr, reason = v:onMotion(1, sample(4, 2.0, MF.Dashing), 0.4)
		T.assertEq(ok, false)
		T.assertEq(reason, "dash_cooldown")
		T.assertNear((corr :: any).x, 1.5, 1e-9, "corrección tras cooldown")
		-- Tras 0.9 s desde el inicio sí se permite
		T.assertEq(v:onMotion(1, sample(5, 2.5, MF.Dashing), 1.0), true)
	end)

	T.test("seq: el envoltorio 65535 -> 0 -> 1 se acepta", function()
		local v = AntiCheatValidator.new(GameConstants)
		v:reset(1, 0, 0, 0, 0)
		T.assertEq(v:onMotion(1, sample(65534, 0.5), 0.05), true)
		T.assertEq(v:onMotion(1, sample(65535, 1.0), 0.10), true)
		T.assertEq(v:onMotion(1, sample(0, 1.5), 0.15), true)
		T.assertEq(v:onMotion(1, sample(1, 2.0), 0.20), true)
		T.assertEq(v:strikes(1), 0)
	end)

	T.test("seq: duplicado se rechaza sin corrección ni strike", function()
		local v = AntiCheatValidator.new(GameConstants)
		v:reset(1, 0, 0, 0, 0)
		T.assertEq(v:onMotion(1, sample(5, 0.5), 0.05), true)
		local ok, corr, reason = v:onMotion(1, sample(5, 0.5), 0.10)
		T.assertEq(ok, false)
		T.assertEq(reason, "duplicate")
		T.assertTrue(corr == nil)
		T.assertEq(v:strikes(1), 0)
	end)

	T.test("seq: tras el envoltorio, un seq anterior (65535 tras 0) se descarta como fuera de orden", function()
		local v = AntiCheatValidator.new(GameConstants)
		v:reset(1, 0, 0, 0, 0)
		T.assertEq(v:onMotion(1, sample(65535, 0.5), 0.05), true)
		T.assertEq(v:onMotion(1, sample(0, 1.0), 0.10), true)
		local ok, _, reason = v:onMotion(1, sample(65535, 1.0), 0.15)
		T.assertEq(ok, false)
		T.assertEq(reason, "out_of_order")
	end)

	T.test("seq: muestra antigua (fuera de orden) se descarta sin strike", function()
		local v = AntiCheatValidator.new(GameConstants)
		v:reset(1, 0, 0, 0, 0)
		T.assertEq(v:onMotion(1, sample(10, 0.5), 0.05), true)
		local ok, corr, reason = v:onMotion(1, sample(9, 0.5), 0.10)
		T.assertEq(ok, false)
		T.assertEq(reason, "out_of_order")
		T.assertTrue(corr == nil)
		T.assertEq(v:strikes(1), 0)
	end)

	T.test("NaN e inf en la posición se rechazan con strike y corrección", function()
		local v = AntiCheatValidator.new(GameConstants)
		v:reset(1, 3, 0, 4, 0)
		local ok, corr, reason = v:onMotion(1, { seq = 1, x = NAN, y = 0, z = 4, t = 0, flags = 0 }, 0.05)
		T.assertEq(ok, false)
		T.assertEq(reason, "non_finite")
		T.assertNear((corr :: any).x, 3, 1e-9, "corrección x tras NaN")
		T.assertNear((corr :: any).z, 4, 1e-9, "corrección z tras NaN")
		local ok2, _, reason2 = v:onMotion(1, { seq = 2, x = 3, y = math.huge, z = 4, t = 0, flags = 0 }, 0.10)
		T.assertEq(ok2, false)
		T.assertEq(reason2, "non_finite")
		T.assertEq(v:strikes(1), 2)
	end)

	T.test("teletransporte (> 3x lo permitido) se rechaza y corrige a la última posición aceptada", function()
		local v = AntiCheatValidator.new(GameConstants)
		v:reset(1, 0, 0, 0, 0)
		local ok, corr, reason = v:onMotion(1, sample(1, 100), 0.1)
		T.assertEq(ok, false)
		T.assertEq(reason, "teleport")
		T.assertNear((corr :: any).x, 0, 1e-9, "corrección teleport")
		-- La referencia no cambió: una muestra legítima posterior se acepta desde (0,0,0)
		T.assertEq(v:onMotion(1, sample(2, 0.5), 0.2), true)
	end)

	T.test("subida vertical: salto normal se acepta, subida instantánea se rechaza", function()
		local v = AntiCheatValidator.new(GameConstants)
		v:reset(1, 0, 0, 0, 0)
		T.assertEq(v:onMotion(1, sample(1, 0, 0, 5), 0.1), true)
		local v2 = AntiCheatValidator.new(GameConstants)
		v2:reset(1, 0, 0, 0, 0)
		local ok, _, reason = v2:onMotion(1, sample(1, 0, 0, 30), 0.1)
		T.assertEq(ok, false)
		T.assertEq(reason, "vertical_rise")
	end)

	T.test("caída vertical: caída normal se acepta, caída excesiva se rechaza", function()
		local v = AntiCheatValidator.new(GameConstants)
		v:reset(1, 0, 20, 0, 0)
		T.assertEq(v:onMotion(1, sample(1, 0, 0, 10), 0.1), true)
		local v2 = AntiCheatValidator.new(GameConstants)
		v2:reset(1, 0, 60, 0, 0)
		local ok, _, reason = v2:onMotion(1, sample(1, 0, 0, 10), 0.1)
		T.assertEq(ok, false)
		T.assertEq(reason, "vertical_fall")
	end)

	T.test("strikes cuenta rechazos físicos y remove los borra", function()
		local v = AntiCheatValidator.new(GameConstants)
		v:reset(1, 0, 0, 0, 0)
		T.assertEq(v:strikes(1), 0)
		v:onMotion(1, sample(1, 100), 0.1)
		v:onMotion(1, sample(2, 100), 0.2)
		T.assertEq(v:strikes(1), 2)
		T.assertEq(v:strikes(999), 0, "usuario desconocido")
		v:remove(1)
		T.assertEq(v:strikes(1), 0)
	end)

	T.test("usuarios independientes: strikes y posiciones no se mezclan", function()
		local v = AntiCheatValidator.new(GameConstants)
		v:reset(1, 0, 0, 0, 0)
		v:reset(2, 500, 0, 500, 0)
		v:onMotion(1, sample(1, 100), 0.1)
		T.assertEq(v:strikes(1), 1)
		T.assertEq(v:strikes(2), 0)
		T.assertEq(v:onMotion(2, { seq = 1, x = 500.5, y = 0, z = 500, t = 0, flags = 0 }, 0.1), true)
	end)

	T.test("sin reset previo, la primera muestra fija la posición y se acepta", function()
		local v = AntiCheatValidator.new(GameConstants)
		T.assertEq(v:onMotion(7, sample(1, 40), 1.0), true)
		T.assertEq(v:onMotion(7, sample(2, 40.5), 1.1), true)
	end)
end
