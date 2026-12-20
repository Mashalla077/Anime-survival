--!strict
-- Pruebas de Fase 5 · Bloque 2 (jefes): barrera hpFloor de EnemyPool y src/server/BossController.luau.

local EnemyPool = require("../src/server/EnemyPool")
local BossController = require("../src/server/BossController")
local PacketCodec = require("../src/shared/PacketCodec")

local DT = 0.1
local MAX_HP = 10000
local DMG = 26
local SPEC = { name = "Guardián de prueba", maxHp = MAX_HP, dmg = DMG, stage = 1 }
local PFLAG_SPAWN = PacketCodec.ProjectileFlags.Spawn

return function(T)
	-- Crea un pool con un Jefe en (x, z) y su controlador.
	local function newBoss(x: number, z: number): (any, number, any)
		local pool: any = EnemyPool.new(32)
		local id: number = pool:spawn(1, x, 0, z, MAX_HP, 0, 1)
		local ctrl: any = BossController.new(pool, id, SPEC, 7)
		return pool, id, ctrl
	end

	local function onePlayer(x: number, z: number, y: number, groundY: number): { any }
		return { { id = 1, x = x, y = y, z = z, groundY = groundY } }
	end

	-- Simula `seconds` con dt fijo, pasando el reloj como `now`. Devuelve eventos y golpes con su instante.
	local function simulate(ctrl: any, seconds: number, players: any, isBlocked: any?): ({ any }, { any })
		local evs: { any } = {}
		local hits: { any } = {}
		local steps = math.floor(seconds / DT + 0.5)
		for i = 1, steps do
			local t = i * DT
			local r = ctrl:step(DT, players, isBlocked, t)
			for _, e in r.events do
				table.insert(evs, { t = t, ev = e })
			end
			for _, h in r.playerHits do
				table.insert(hits, { t = t, hit = h })
			end
		end
		return evs, hits
	end

	T.suite("Fase5 Bloque 2 · Jefes (BossController + hpFloor)")

	T.test("hpFloor: el daño no baja la vida de la barrera y la muerte solo llega al bajar de 0", function()
		local pool: any = EnemyPool.new(4)
		local id: number = pool:spawn(1, 0, 0, 0, 10000, 0, 1)
		pool:setHpFloor(id, 5000)
		T.assertTrue(pool:damage(id, 6000) == false, "no debe morir con barrera")
		T.assertEq(pool.hp[id], 5000, "la vida se detiene en la barrera")
		T.assertTrue(pool:damage(id, 1000) == false, "sigue sin morir con barrera")
		T.assertEq(pool.hp[id], 5000)
		pool:setHpFloor(id, 0)
		T.assertTrue(pool:damage(id, 5000) == true, "sin barrera muere al llegar a 0")
		T.assertTrue(not pool:isAlive(id))
	end)

	T.test("hpFloor se reinicia al despawnear y al reutilizar el id", function()
		-- Capacidad 1: el único id se reutiliza de inmediato (la free-list es FIFO con capacidad mayor).
		local pool: any = EnemyPool.new(1)
		local id: number = pool:spawn(1, 0, 0, 0, 100, 0, 1)
		pool:setHpFloor(id, 50)
		pool:despawn(id)
		local again: number = pool:spawn(1, 0, 0, 0, 100, 0, 1)
		T.assertEq(again, id, "el id se reutiliza")
		T.assertEq(pool.hpFloor[again], 0, "la barrera no se hereda")
	end)

	T.test("barrera: con daño enorme por tick la fase 1 no termina antes de 18 s", function()
		local pool, id, ctrl = newBoss(40, 0)
		local players = onePlayer(0, 0, 0, 0)
		local phaseEvents = 0
		local firstPhaseT: number? = nil
		for i = 1, 250 do
			pool:damage(id, 1e9)
			local r = ctrl:step(DT, players, nil, i * DT)
			for _, e in r.events do
				if e.kind == "Phase" then
					phaseEvents += 1
					if firstPhaseT == nil then
						firstPhaseT = i * DT
						T.assertEq(e.phase, 2, "primera transición lleva a fase 2")
					end
				end
			end
		end
		T.assertTrue(firstPhaseT ~= nil, "debe haber transición de fase")
		T.assertTrue((firstPhaseT :: number) >= 17.9, "fase 1 dura al menos 18 s")
		T.assertEq(phaseEvents, 1, "en 25 s solo hay una transición")
	end)

	T.test("inmunidad de 2.6 s tras la transición: la vida no baja durante la inmunidad", function()
		local pool, id, ctrl = newBoss(40, 0)
		local players = onePlayer(0, 0, 0, 0)
		local phaseT: number? = nil
		local hpAtPhase = 0
		for i = 1, 400 do
			local t = i * DT
			pool:damage(id, 1e9)
			if phaseT ~= nil and t - (phaseT :: number) <= 2.4 then
				T.assertNear(pool.hp[id], hpAtPhase, 1e-6, "vida congelada durante la inmunidad")
			end
			local r = ctrl:step(DT, players, nil, t)
			for _, e in r.events do
				if e.kind == "Phase" and phaseT == nil then
					phaseT = t
					hpAtPhase = pool.hp[id]
				end
			end
		end
		T.assertTrue(phaseT ~= nil, "debe haber transición")
	end)

	T.test("transiciones al 66% y al 33% con la barrera moviéndose y cada fase de al menos 18 s", function()
		local pool, id, ctrl = newBoss(40, 0)
		local players = onePlayer(0, 0, 0, 0)
		local phaseTimes: { number } = {}
		local phaseValues: { number } = {}
		local hpAtPhase: { number } = {}
		for i = 1, 600 do
			local t = i * DT
			pool:damage(id, 1e9)
			local r = ctrl:step(DT, players, nil, t)
			for _, e in r.events do
				if e.kind == "Phase" then
					table.insert(phaseTimes, t)
					table.insert(phaseValues, e.phase)
					table.insert(hpAtPhase, pool.hp[id])
				end
			end
		end
		T.assertEq(#phaseTimes, 2, "dos transiciones (fase 2 y fase 3)")
		T.assertEq(phaseValues[1], 2)
		T.assertEq(phaseValues[2], 3)
		-- La fase 2 empieza tras la inmunidad (2.6 s) y dura al menos 18 s.
		T.assertTrue(phaseTimes[2] - phaseTimes[1] >= 20.5, "fase 2 (con inmunidad) al menos 20.5 s")
		T.assertTrue(hpAtPhase[1] <= MAX_HP * 0.66 + 1e-3, "primera transición al 66 %")
		T.assertTrue(hpAtPhase[2] <= MAX_HP * 0.33 + 1e-3, "segunda transición al 33 %")
	end)

	T.test("el Jefe solo muere en la fase 3 y Defeat se emite una sola vez", function()
		local pool, id, ctrl = newBoss(40, 0)
		local players = onePlayer(0, 0, 0, 0)
		local defeatCount = 0
		local defeatPhase = -1
		local defeatT = -1.0
		for i = 1, 700 do
			local t = i * DT
			pool:damage(id, 1e9)
			local r = ctrl:step(DT, players, nil, t)
			for _, e in r.events do
				if e.kind == "Defeat" then
					defeatCount += 1
					defeatPhase = e.phase
					defeatT = t
				end
			end
		end
		T.assertEq(defeatCount, 1, "Defeat una sola vez")
		T.assertEq(defeatPhase, 3, "solo muere en fase 3")
		T.assertTrue(defeatT >= 59.0, "la fase 3 tarda 18 s como mínimo")
		T.assertTrue(ctrl:isDefeated(), "isDefeated tras la muerte")
	end)

	T.test("Defeat se emite una vez aunque el Jefe desaparezca por otra vía", function()
		local pool, id, ctrl = newBoss(40, 0)
		local players = onePlayer(0, 0, 0, 0)
		local _, _ = simulate(ctrl, 0.5, players)
		pool:despawn(id)
		local total = 0
		for _ = 1, 3 do
			local r = ctrl:step(DT, players, nil, nil)
			for _, e in r.events do
				if e.kind == "Defeat" then
					total += 1
				end
			end
		end
		T.assertEq(total, 1, "Defeat una vez")
	end)

	T.test("primer evento Spawn con nombre y fase 1; luego rotación Circle -> Line -> Ring", function()
		local _pool, _id, ctrl = newBoss(40, 0)
		local players = onePlayer(0, 0, 0, 0)
		local evs, _ = simulate(ctrl, 13, players)
		T.assertEq(evs[1].ev.kind, "Spawn", "primer evento Spawn")
		T.assertEq(evs[1].ev.name, SPEC.name)
		T.assertEq(evs[1].ev.phase, 1)
		local shapes: { string } = {}
		for _, e in evs do
			if e.ev.kind == "Telegraph" then
				table.insert(shapes, e.ev.telegraph.shape)
			end
		end
		T.assertEq(#shapes, 3, "tres telegraphs en 13 s")
		T.assertEq(shapes[1], "Circle")
		T.assertEq(shapes[2], "Line")
		T.assertEq(shapes[3], "Ring")
	end)

	T.test("circle: esquiva con playerY - groundY = 8 y golpea con 0.5", function()
		local _pool, _id, ctrlDodge = newBoss(40, 0)
		local _, hitsDodge = simulate(ctrlDodge, 6, onePlayer(0, 0, 8, 0))
		local circleDodge = 0
		for _, h in hitsDodge do
			if h.hit.source == "BossCircle" then
				circleDodge += 1
			end
		end
		T.assertEq(circleDodge, 0, "saltar 8 studs esquiva el círculo")

		local _pool2, _id2, ctrlHit = newBoss(40, 0)
		local _, hitsHit = simulate(ctrlHit, 6, onePlayer(0, 0, 0.5, 0))
		local circleHit = 0
		for _, h in hitsHit do
			if h.hit.source == "BossCircle" then
				circleHit += 1
				T.assertEq(h.hit.damage, DMG, "daño del círculo = dmg del Jefe")
				T.assertEq(h.hit.playerId, 1)
			end
		end
		T.assertTrue(circleHit >= 1, "con altura 0.5 el círculo golpea")
	end)

	T.test("line: golpea con dmg x1.2 y se bloquea cuando isBlocked devuelve true", function()
		local _pool, _id, ctrl = newBoss(40, 0)
		local _, hits = simulate(ctrl, 10, onePlayer(0, 0, 0, 0))
		local lineHits = 0
		for _, h in hits do
			if h.hit.source == "BossLine" then
				lineHits += 1
				T.assertNear(h.hit.damage, DMG * 1.2, 1e-9, "daño de la línea")
			end
		end
		T.assertTrue(lineHits >= 1, "la línea golpea sin bloqueo")

		local _pool2, _id2, ctrlBlocked = newBoss(40, 0)
		local blockedQueries = 0
		local _, hitsBlocked = simulate(ctrlBlocked, 10, onePlayer(0, 0, 0, 0), function(_bx, _bz, _px, _pz)
			blockedQueries += 1
			return true
		end)
		local blockedLine = 0
		for _, h in hitsBlocked do
			if h.hit.source == "BossLine" then
				blockedLine += 1
			end
		end
		T.assertEq(blockedLine, 0, "línea bloqueada no golpea")
		T.assertTrue(blockedQueries >= 1, "isBlocked se consulta")
	end)

	T.test("telegraph de línea: dirYaw con convención (sin yaw, cos yaw) apunta al jugador", function()
		local _pool, _id, ctrl = newBoss(40, 0)
		local evs, _ = simulate(ctrl, 10, onePlayer(0, 0, 0, 0))
		local line: any = nil
		for _, e in evs do
			if e.ev.kind == "Telegraph" and e.ev.telegraph.shape == "Line" then
				line = e.ev.telegraph
			end
		end
		T.assertTrue(line ~= nil, "telegraph de línea")
		-- Del Jefe (40, 0) al jugador (0, 0): dirección (-1, 0).
		T.assertNear(math.sin(line.dirYaw), -1, 1e-9, "sin(yaw) = dx")
		T.assertNear(math.cos(line.dirYaw), 0, 1e-9, "cos(yaw) = dz")
		T.assertEq(line.length, 70)
		T.assertEq(line.width, 8)
		T.assertNear(line.windup, 1.0, 1e-9)
		T.assertNear(line.startTime, 8.0, 0.11, "la línea empieza tras 8 s")
	end)

	T.test("ring: proyectiles de id 60000+ con kind 7 golpean al jugador en su trayectoria y no dañan enemigos", function()
		local pool, id, ctrl = newBoss(40, 0)
		local other: number = pool:spawn(1, 30, 0, 0, 100, 0, 1)
		local players = onePlayer(0, 0, 0, 0)
		local allEvents: { any } = {}
		local orbHits: { any } = {}
		local moved = false
		for i = 1, 150 do
			local t = i * DT
			local r = ctrl:step(DT, players, nil, t)
			for _, h in r.playerHits do
				table.insert(orbHits, h)
			end
			for _, o in ctrl:drainProjectileEvents() do
				table.insert(allEvents, o)
				if not moved and o.flags == PFLAG_SPAWN then
					moved = true
					-- Coloca al jugador 6 studs delante del proyectil, sobre su trayectoria.
					players[1].x = o.x + math.sin(o.dirYaw) * 6
					players[1].z = o.z + math.cos(o.dirYaw) * 6
				end
			end
		end
		T.assertTrue(moved, "el Ring debe lanzar proyectiles")
		local spawns = 0
		for _, o in allEvents do
			T.assertEq(o.kind, 7, "kind 7 (enemy_orb)")
			T.assertTrue(o.id >= 60000 and o.id <= 60999, "ids en 60000..60999")
			if o.flags == PFLAG_SPAWN then
				spawns += 1
			end
		end
		T.assertEq(spawns, 16, "16 proyectiles por Ring")
		local orbDamage = 0
		for _, h in orbHits do
			if h.source == "BossOrb" then
				orbDamage += 1
				T.assertNear(h.damage, DMG * 0.5, 1e-9, "daño de proyectil = dmg x0.5")
			end
		end
		T.assertTrue(orbDamage >= 1, "algún proyectil golpea al jugador")
		T.assertNear(pool.hp[other], 100, 1e-9, "los proyectiles no dañan enemigos")
		T.assertTrue(pool:isAlive(id), "el Jefe sigue vivo")

		-- Codificación ProjectileSync: kind 7 e ids sobreviven el viaje.
		local chunks = PacketCodec.encodeProjectiles(42, allEvents)
		local decodedTotal = 0
		for _, buf in chunks do
			local _tick, _idx, out = PacketCodec.decodeProjectiles(buf)
			for _, o in out do
				decodedTotal += 1
				T.assertEq(o.kind, 7, "kind 7 tras decodificar")
				T.assertTrue(o.id >= 60000 and o.id <= 60999, "id tras decodificar")
			end
		end
		T.assertEq(decodedTotal, #allEvents, "todos los eventos se decodifican")
	end)

	T.test("needsSync: como máximo 5 true por segundo aunque la vida cambie en cada paso", function()
		local pool, id, ctrl = newBoss(40, 0)
		local players = onePlayer(0, 0, 0, 0)
		local trues = 0
		local firstTrue = false
		for i = 1, 60 do
			ctrl:step(1 / 60, players, nil, i / 60)
			pool.hp[id] = pool.hp[id] - 150
			if ctrl:needsSync() then
				trues += 1
				firstTrue = firstTrue or i == 1
			end
		end
		T.assertTrue(trues >= 1, "hay sincronización")
		T.assertTrue(trues <= 5, "<= 5 sincronizaciones por segundo, hubo " .. trues)
		T.assertTrue(firstTrue, "la primera llamada sincroniza")
		local st = ctrl:getSyncState()
		T.assertEq(st.bossId, id)
		T.assertEq(st.maxHp, MAX_HP)
		T.assertTrue(st.phase >= 1 and st.phase <= 3, "fase válida")
		T.assertTrue(st.hp >= 0 and st.hp <= MAX_HP, "vida en rango")
	end)

	T.test("needsSync sin cambios devuelve false", function()
		local _pool, _id, ctrl = newBoss(40, 0)
		local players = onePlayer(0, 0, 0, 0)
		T.assertTrue(ctrl:needsSync(), "estado inicial")
		ctrl:step(0.5, players, nil, 0.5)
		T.assertTrue(not ctrl:needsSync(), "sin cambios no sincroniza")
	end)

	T.test("clear despawnea los proyectiles vivos con evento de despawn", function()
		local _pool, _id, ctrl = newBoss(40, 0)
		local players = onePlayer(100, 100, 0, 0)
		simulate(ctrl, 13.0, players)
		local alive = ctrl:projectileCount()
		ctrl:clear()
		T.assertEq(ctrl:projectileCount(), 0, "sin proyectiles tras clear")
		local evs = ctrl:drainProjectileEvents()
		T.assertTrue(#evs >= alive, "clear emite despawn de los vivos")
	end)
end
