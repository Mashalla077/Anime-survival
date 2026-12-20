--!strict
-- Pruebas en Lune de los 3 arreglos de feedback de Cesar:
-- 1) Saltar esquiva el daño de contacto (jugador a +4 studs -> 0 contacto; a +0.5 -> recibe contacto).
-- 2) Muerte termina la partida (DEBUG_RESPAWN_IN_PLACE = false) y reinicia run a Nv.1 / XP 0 / horda limpia.

return function(T)
	local GameConstants = require("../src/shared/GameConstants")
	local EnemyPool = require("../src/server/EnemyPool")
	local PickupPool = require("../src/server/PickupPool")
	local CombatServer = require("../src/server/CombatServer")
	local LevelService = require("../src/server/LevelService")
	local EnemyCatalog = require("../src/shared/Catalogs/EnemyCatalog")
	local PacketCodec = require("../src/shared/PacketCodec")

	local DT = 1 / 60
	local function flat(_x: number, _z: number): number
		return 0
	end

	T.suite("Fase4 Fixes · Salto esquiva contacto (GDD §4.2)")

	T.test("jugador a +4 studs sobre el enemigo NO recibe daño de contacto", function()
		local pool = EnemyPool.new(8)
		pool:spawn(1, 2.5, 0, 0, 100, 10, 1, 1, 15)
		local hits = 0
		local targetAir = { { x = 0, y = 4.0, z = 0, id = 1, radius = 1.925 } }
		for _ = 1, 120 do -- 2 s en el aire a +4 studs (> 2.5 studs clearance)
			pool:step(DT, targetAir, flat, function()
				hits += 1
			end)
		end
		T.assertEq(hits, 0, "saltando a +4 studs no debe recibir contacto")
	end)

	T.test("jugador a +0.5 studs sobre el enemigo SÍ recibe daño de contacto", function()
		local pool = EnemyPool.new(8)
		pool:spawn(1, 2.5, 0, 0, 100, 10, 1, 1, 15)
		local hits = 0
		local targetLow = { { x = 0, y = 0.5, z = 0, id = 1, radius = 1.925 } }
		for _ = 1, 120 do -- 2 s casi en el suelo (+0.5 studs <= 2.5)
			pool:step(DT, targetLow, flat, function()
				hits += 1
			end)
		end
		T.assertTrue(hits >= 2, "a +0.5 studs sí debe recibir contacto (hits=" .. hits .. ")")
	end)

	T.suite("Fase4 Fixes · Muerte termina partida y reinicia run")

	T.test("DEBUG_RESPAWN_IN_PLACE es false y al morir arranca temporizador de fin de partida (10 s)", function()
		T.assertEq(GameConstants.DEBUG_RESPAWN_IN_PLACE, false, "DEBUG_RESPAWN_IN_PLACE debe ser false por defecto")

		local pool = EnemyPool.new(16)
		local combat = CombatServer.new(pool, 77, 64)
		local ps = combat:registerPlayer(1)
		local tid = EnemyCatalog.list[1].id
		local eid = pool:spawn(tid, 3, 0, 0, 100, 10, 1, 1, 50) :: number

		local diedCalled = false
		local diedDelay = 0
		combat.onPlayerDied = function(_uid, delaySec)
			diedCalled = true
			diedDelay = delaySec
		end

		local restartCalled = false
		combat.onPlayerRunRestart = function(_uid)
			restartCalled = true
		end

		-- Golpe letal
		local r = combat:applyPlayerContactDamage(1, eid, tid, 10000)
		T.assertEq(r.dead, true, "jugador debe morir")
		T.assertEq(ps.alive, false)
		T.assertEq(diedCalled, true)
		T.assertNear(diedDelay, GameConstants.RUN_OVER_AUTO_RESTART_SECONDS, 1e-6)

		-- A los 5 s todavía NO reinicia automáticamente (espera Jugar de nuevo o 10 s)
		for _ = 1, 300 do
			combat:step(DT, { [1] = { x = 0, y = 0, z = 0 } }, flat)
		end
		T.assertEq(restartCalled, false, "no debe reiniciar a los 5 s")
		T.assertEq(ps.alive, false)

		-- Al superar los 10 s dispara onPlayerRunRestart
		for _ = 1, 330 do
			combat:step(DT, { [1] = { x = 0, y = 0, z = 0 } }, flat)
		end
		T.assertEq(restartCalled, true, "debe disparar onPlayerRunRestart a los 10 s")
	end)

	T.test("resetPlayerForNewRun + clear() limpian nivel, XP, oro, técnicas, horda y pickups", function()
		local pool = EnemyPool.new(16)
		local pickups = PickupPool.new(32, 5)
		local combat = CombatServer.new(pool, 88, 64)
		local ls = LevelService.new(99, false)

		combat:registerPlayer(1)
		ls:registerPlayer(1)
		ls:addXp(1, 100, 1.0)
		ls:addGold(1, 50, 1.0)
		combat:addMove(1, "llama_dragon", 3)
		pool:spawn(1, 10, 0, 0, 50, 5, 1)
		pickups:spawn(PacketCodec.PickupKind.Xp, 5, 0, 0, 10)

		T.assertTrue(ls:getState(1).level > 1)
		T.assertEq(pool:count(), 1)
		T.assertEq(pickups:count(), 1)

		-- Reinicio de partida
		pool:clear()
		combat:clearWorldCombat()
		pickups:clear()
		local psNew = combat:resetPlayerForNewRun(1, "kaze", 2.0)
		local lsNew = ls:registerPlayer(1, 1)

		assert(psNew ~= nil)
		T.assertEq(psNew.alive, true)
		T.assertNear(psNew.iframes, 2.0, 1e-6, "2 s i-frames tras reiniciar")
		T.assertEq(#psNew.moves, 1, "solo técnica inicial tras reiniciar")
		T.assertEq(lsNew.level, 1, "nivel reiniciado a 1")
		T.assertEq(lsNew.xp, 0, "XP reiniciada a 0")
		T.assertEq(lsNew.gold, 0, "oro reiniciado a 0")
		T.assertEq(pool:count(), 0, "horda limpia")
		T.assertEq(pickups:count(), 0, "pickups limpios")
	end)
end
