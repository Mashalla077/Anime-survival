--!strict
-- Fase 4 · Bloque 1: PacketCodec PickupSync, PickupPool (rebote, imán, recolección, fusión > 260),
-- LevelService (XpCurve + cola de ofertas) y PickupRenderer.Core. Sin servicios de Roblox.

return function(T)
	local PacketCodec = require("../src/shared/PacketCodec")
	local XpCurve = require("../src/shared/XpCurve")
	local PickupPool = require("../src/server/PickupPool")
	local LevelService = require("../src/server/LevelService")

	local DT = 1 / 60
	local POS_EPS = 1 / 16 + 1e-9
	local PKind = PacketCodec.PickupKind
	local PFlags = PacketCodec.PickupFlags

	local function flat(_x: number, _z: number): number
		return 0
	end

	-- ========================================================================
	-- PacketCodec · PickupSync (12 B por entrada, 69 por chunk <= 840 B)
	-- ========================================================================
	T.suite("Fase4 PacketCodec PickupSync")

	T.test("constantes de tamaño, tipos y flags coherentes", function()
		T.assertEq(PacketCodec.PICKUP_ENTRY_BYTES, 12, "12 bytes por entrada")
		T.assertEq(PacketCodec.PICKUP_MAX_PER_CHUNK, 69, "69 pickups por chunk")
		T.assertTrue(4 + PacketCodec.PICKUP_MAX_PER_CHUNK * PacketCodec.PICKUP_ENTRY_BYTES <= 840, "<= 840 B")
		T.assertEq(PKind.Xp, 1)
		T.assertEq(PKind.Gold, 2)
		T.assertEq(PKind.Consumable, 3)
		T.assertEq(PFlags.Spawn, 1)
		T.assertEq(PFlags.ValueUpdated, 2)
		T.assertEq(PFlags.Collected, 4)
		T.assertEq(PFlags.GlobalMagnet, 8)
	end)

	T.test("roundtrip y saturación de PickupSync", function()
		local src = {
			{ id = 42, kind = PKind.Xp, x = 14.25, y = 2.5, z = -33.125, value = 1234, flags = PFlags.Spawn },
			{ id = 70000, kind = PKind.Gold, x = 1e6, y = -1e6, z = 0, value = 999999, flags = PFlags.ValueUpdated },
		}
		local chunks = PacketCodec.encodePickups(55, src)
		T.assertEq(#chunks, 1)
		T.assertEq(buffer.len(chunks[1]), 4 + 2 * 12)
		local tick, idx, out = PacketCodec.decodePickups(chunks[1])
		T.assertEq(tick, 55)
		T.assertEq(idx, 0)
		T.assertEq(#out, 2)
		T.assertEq(out[1].id, 42)
		T.assertEq(out[1].kind, PKind.Xp)
		T.assertNear(out[1].x, 14.25, POS_EPS, "x")
		T.assertNear(out[1].y, 2.5, POS_EPS, "y")
		T.assertNear(out[1].z, -33.125, POS_EPS, "z")
		T.assertEq(out[1].value, 1234)
		T.assertEq(out[1].flags, PFlags.Spawn)
		T.assertEq(out[2].id, 65535, "id saturado")
		T.assertEq(out[2].value, 65535, "value saturado")
	end)

	T.test("troceado de 150 pickups en 3 chunks (69 + 69 + 12), todos <= 840 B", function()
		local list = {}
		for i = 1, 150 do
			list[i] = { id = i, kind = PKind.Xp, x = i, y = 0, z = -i, value = i * 3, flags = PFlags.Spawn }
		end
		local chunks = PacketCodec.encodePickups(10, list)
		T.assertEq(#chunks, 3, "150 = 69 + 69 + 12")
		local total = 0
		for i, buf in chunks do
			T.assertTrue(buffer.len(buf) <= 840, "chunk > 840 B")
			local _, idx, evs = PacketCodec.decodePickups(buf)
			T.assertEq(idx, i - 1, "chunkIdx")
			total += #evs
		end
		T.assertEq(total, 150, "total decodificado")
	end)

	T.test("decodePickups rechaza longitud inconsistente", function()
		local good = PacketCodec.encodePickups(1, {
			{ id = 1, kind = PKind.Xp, x = 0, y = 0, z = 0, value = 5, flags = PFlags.Spawn },
		})[1]
		local bad = buffer.create(buffer.len(good) + 1)
		buffer.copy(bad, 0, good)
		T.assertTrue(not pcall(PacketCodec.decodePickups, bad), "debe fallar con longitud inválida")
	end)

	-- ========================================================================
	-- PickupPool: rebote, edad mínima 0.35 s, imán, recolección y fusión > 260
	-- ========================================================================
	T.suite("Fase4 PickupPool")

	T.test("rebota y entra en reposo sobre surface sin objetivos", function()
		local pool = PickupPool.new(32, 7)
		local id = pool:spawn(PKind.Xp, 0, 1, 0, 10) :: number
		T.assertTrue(id ~= nil, "spawn nil")
		T.assertEq(pool.resting[id], false, "nace en movimiento")
		for _ = 1, 180 do -- 3 s
			pool:step(DT, {}, flat, nil)
		end
		T.assertEq(pool.resting[id], true, "debe entrar en reposo")
		T.assertNear(pool.posY[id], 0, 1e-6, "posY en suelo")
	end)

	T.test("no se recoge antes de 0.35 s y luego el imán lo atrae y recoge", function()
		local pool = PickupPool.new(32, 9)
		local id = pool:spawn(PKind.Xp, 10, 0, 0, 25) :: number
		local collected = {}
		local collectors = { { id = 1, x = 0, y = 0, z = 0, pickupRange = 25 } }
		local onCollect = function(ev)
			table.insert(collected, { playerId = ev.playerId, kind = ev.kind, value = ev.value })
		end

		-- Primeros 0.25 s (< 0.35 s): no puede recogerse todavía
		for _ = 1, 15 do
			pool:step(DT, collectors, flat, onCollect)
		end
		T.assertEq(#collected, 0, "no debe recogerse antes de 0.35 s")
		T.assertTrue(pool:isAlive(id), "sigue vivo antes de 0.35 s")

		-- Siguiente 1.5 s: imán atrae y recoge
		for _ = 1, 90 do
			pool:step(DT, collectors, flat, onCollect)
		end
		T.assertEq(#collected, 1, "debe recogerse tras pasar 0.35 s")
		T.assertEq(collected[1].playerId, 1)
		T.assertEq(collected[1].kind, PKind.Xp)
		T.assertEq(collected[1].value, 25)
		T.assertEq(pool:count(), 0, "pool vacío tras recoger")
	end)

	T.test("fusión anti-lag sobre 260 pickups reduce conteo y conserva XP total", function()
		local pool = PickupPool.new(600, 13)
		local expectedXp = 0
		-- 300 pickups agrupados en un área compacta de 24x24 studs (caben en MERGE_RADIUS=18)
		for i = 1, 300 do
			local x = ((i * 7) % 24) - 12
			local z = ((i * 11) % 24) - 12
			pool:spawn(PKind.Xp, x, 0, z, 5)
			expectedXp += 5
		end
		-- Avanzar 2 s para que pasen el rebote y el ciclo de fusión de 1.2 s
		for _ = 1, 120 do
			pool:step(DT, {}, flat, nil)
		end
		T.assertTrue(pool:count() <= PickupPool.MERGE_THRESHOLD, "conteo tras fusión <= 260 (actual: " .. pool:count() .. ")")
		T.assertTrue(pool.totalMergedCount > 0, "debe haber fusionado pickups")

		local sumXp = 0
		for k = 1, pool.activeCount do
			sumXp += pool.value[pool.activeIds[k]]
		end
		T.assertEq(sumXp, expectedXp, "la fusión debe conservar la XP total exacta")
	end)

	T.test("flushBuffers respeta 10 Hz y no envía nada cuando no hay eventos", function()
		local pool = PickupPool.new(16, 17)
		T.assertEq(#pool:flushBuffers(1, false), 0, "sin eventos no envía")
		pool:spawn(PKind.Gold, 2, 0, 3, 7)
		-- Antes de 0.1 s no envía sin force
		pool:step(0.04, {}, flat, nil)
		T.assertEq(#pool:flushBuffers(2, false), 0, "antes de 0.1 s retiene lote")
		-- Al cumplir 0.1 s envía 1 chunk válido
		pool:step(0.08, {}, flat, nil)
		local bufs = pool:flushBuffers(3, false)
		T.assertEq(#bufs, 1, "envía chunk a los 10 Hz")
		local _, _, evs = PacketCodec.decodePickups(bufs[1])
		T.assertEq(#evs, 1)
		T.assertEq(evs[1].kind, PKind.Gold)
		T.assertEq(evs[1].value, 7)
		T.assertEq(#pool:flushBuffers(4, true), 0, "cola vacía tras flush")
	end)

	-- ========================================================================
	-- LevelService: curva XpCurve.xpToNext, multinivel y cola de ofertas
	-- ========================================================================
	T.suite("Fase4 LevelService")

	T.test("sube de nivel según XpCurve.xpToNext y encola ofertas en subidas múltiples", function()
		-- Modo estándar (sin multiplicador 1.65) para comprobar umbrales exactos 15 y 22
		local ls = LevelService.new(1, false)
		local st = ls:registerPlayer(10)
		T.assertEq(st.level, 1)
		T.assertEq(st.xpToNext, XpCurve.xpToNext(1)) -- 15

		local gained1 = ls:addXp(10, 10, 1.0)
		T.assertEq(gained1, 0, "10 < 15 no sube")
		T.assertEq(st.level, 1)
		T.assertNear(st.xp, 10, 1e-6)

		-- +30 XP -> total 40: consume 15 (Nv.2) y 22 (Nv.3), sobran 3 XP
		local levelEvents = {}
		ls.onLevelUp = function(_pid, lvl)
			table.insert(levelEvents, lvl)
		end
		local gained2 = ls:addXp(10, 30, 1.0)
		T.assertEq(gained2, 2, "debe subir 2 niveles de golpe")
		T.assertEq(st.level, 3)
		T.assertNear(st.xp, 3, 1e-6, "XP restante")
		T.assertEq(st.xpToNext, XpCurve.xpToNext(3))
		T.assertEq(st.pendingOffers, 2, "2 ofertas encoladas")
		T.assertEq(#levelEvents, 2)
		T.assertEq(levelEvents[1], 2)
		T.assertEq(levelEvents[2], 3)

		T.assertTrue(ls:consumePendingOffer(10))
		T.assertEq(st.pendingOffers, 1)
		T.assertTrue(ls:consumePendingOffer(10))
		T.assertEq(st.pendingOffers, 0)
		T.assertEq(ls:consumePendingOffer(10), false)
	end)

	-- ========================================================================
	-- PickupRenderer.Core (núcleo puro)
	-- ========================================================================
	T.suite("Fase4 PickupRenderer.Core")

	T.test("Spawn rebota hasta reposo, ValueUpdated actualiza valor y Collected vuela y se elimina", function()
		local PickupRenderer = require("../src/client/Rendering/PickupRenderer")
		local Core = PickupRenderer.Core
		local st = Core.new()

		local r1 = Core.ingest(st, {
			{ id = 5, kind = PKind.Xp, x = 0, y = 0, z = 0, value = 10, flags = PFlags.Spawn },
		})
		T.assertEq(#r1.spawned, 1)
		T.assertEq(Core.count(st), 1)

		for _ = 1, 120 do
			Core.step(st, DT, flat)
		end
		T.assertTrue(st.recs[5].resting == true, "debe reposar tras el rebote")

		local r2 = Core.ingest(st, {
			{ id = 5, kind = PKind.Xp, x = 0, y = 0, z = 0, value = 45, flags = PFlags.ValueUpdated },
		})
		T.assertEq(#r2.updated, 1)
		T.assertEq(st.recs[5].value, 45)

		local r3 = Core.ingest(st, {
			{ id = 5, kind = PKind.Xp, x = 10, y = 2, z = 0, value = 45, flags = PFlags.Collected },
		})
		T.assertEq(#r3.collecting, 1)

		local finishedTotal = 0
		for _ = 1, 30 do
			finishedTotal += #Core.step(st, DT, flat)
		end
		T.assertEq(finishedTotal, 1, "debe terminar el vuelo y liberarse")
		T.assertEq(Core.count(st), 0, "estado vacío tras recogida")
	end)
end
