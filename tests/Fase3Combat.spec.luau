--!strict
-- Fase 3 · combate automático: EnemyPool con radio de objetivo (contacto), ProjectilePool (6 arquetipos
-- y ProjectileSync), CombatServer (hitDepth, estados alterados, CombatFeedback), núcleo puro de
-- ProjectileRenderer e integración Director + EnemyPool + CombatServer. Sin servicios de Roblox.
return function(T)
	local EnemyPool = require("../src/server/EnemyPool")
	local ProjectilePool = require("../src/server/ProjectilePool")
	local CombatServer = require("../src/server/CombatServer")
	local CreditDirector = require("../src/server/CreditDirector")
	local PacketCodec = require("../src/shared/PacketCodec")
	local EnemyCatalog = require("../src/shared/Catalogs/EnemyCatalog")
	local SpeciesCatalog = require("../src/shared/Catalogs/SpeciesCatalog")
	local GameConstants = require("../src/shared/GameConstants")

	local DT = 1 / 60
	local SPAWN_FLAG = PacketCodec.ProjectileFlags.Spawn
	local EXPLODE_FLAG = PacketCodec.ProjectileFlags.Explode
	local DESPAWN_FLAG = PacketCodec.ProjectileFlags.Despawn
	local CRIT_FLAG = PacketCodec.HitFlags.Crit

	local function flat(_x: number, _z: number): number
		return 0
	end

	-- Tipo de enemigo válido del catálogo para los tests que pasan por CombatServer.
	local TYPE_ID = EnemyCatalog.list[1].id

	local function newCombat(seed: number, enemyCap: number): (any, any)
		local pool = EnemyPool.new(enemyCap)
		local combat = CombatServer.new(pool, seed, 256)
		return pool, combat
	end

	-- ========================================================================
	-- EnemyPool: radio de objetivo, parada a distancia de ataque y contacto
	-- ========================================================================
	T.suite("Fase3 EnemyPool (radio de objetivo)")

	T.test("con radio de objetivo se detiene a radio_enemigo + radio_objetivo + attackRange", function()
		local pool = EnemyPool.new(4)
		local id = pool:spawn(1, 30, 0, 0, 100, 10, 1) :: number
		local target = { x = 0, z = 0, id = 1, radius = 1.5, attackRange = 2 }
		for _ = 1, 360 do
			pool:step(DT, { target }, flat)
		end
		-- Parada esperada: 1 + 1.5 + 2 = 4.5 studs del centro del jugador.
		T.assertNear(pool.posX[id], 4.5, 0.05, "distancia de parada")
		T.assertNear(pool.posZ[id], 0, 1e-6, "sin desvío lateral")
	end)

	T.test("sin attackRange usa el margen por defecto de 0.35 studs", function()
		local pool = EnemyPool.new(4)
		local id = pool:spawn(1, 30, 0, 0, 100, 10, 1) :: number
		local target = { x = 0, z = 0, id = 1, radius = 1 }
		for _ = 1, 360 do
			pool:step(DT, { target }, flat)
		end
		-- 1 + 1 + 0.35 = 2.35 studs.
		T.assertNear(pool.posX[id], 2.35, 0.05, "distancia de parada con margen por defecto")
	end)

	T.test("varios enemigos rodean al objetivo sin apilarse", function()
		local pool = EnemyPool.new(16)
		local ids: { number } = {}
		for k = 0, 5 do
			local a = k * math.pi / 3
			table.insert(ids, pool:spawn(1, math.cos(a) * 30, 0, math.sin(a) * 30, 100, 10, 1) :: number)
		end
		-- stopDist = 1 + 1 + 1 = 3 studs.
		local target = { x = 0, z = 0, id = 99, radius = 1, attackRange = 1 }
		for _ = 1, 600 do
			pool:step(DT, { target }, flat)
		end
		for _, id in ids do
			local d = math.sqrt(pool.posX[id] ^ 2 + pool.posZ[id] ^ 2)
			T.assertTrue(d >= 3 * 0.85 - 0.01 and d <= 3.5, string.format("enemigo %d a %.2f studs, fuera del anillo", id, d))
		end
		for i = 1, #ids do
			for j = i + 1, #ids do
				local a, b = ids[i], ids[j]
				local dx = pool.posX[a] - pool.posX[b]
				local dz = pool.posZ[a] - pool.posZ[b]
				T.assertTrue(math.sqrt(dx * dx + dz * dz) > 1.0, string.format("enemigos %d y %d apilados", a, b))
			end
		end
	end)

	T.test("contacto: onContact entrega el golpe y respeta el cooldown de 0.65 s", function()
		local pool = EnemyPool.new(4)
		local id = pool:spawn(1, 10, 0, 0, 100, 10, 1, 1, 5) :: number
		local target = { x = 0, z = 0, id = 7, radius = 1, attackRange = 2 }
		-- Cada hit se copia dentro del callback: EnemyPool reutiliza las tablas de contacto.
		local hits: { { t: number, enemyId: number, targetId: number?, targetIndex: number, damage: number } } = {}
		local now = 0
		local onContact = function(hit)
			table.insert(hits, {
				t = now,
				enemyId = hit.enemyId,
				targetId = hit.targetId,
				targetIndex = hit.targetIndex,
				damage = hit.damage,
			})
		end
		for _ = 1, 240 do -- 4 s
			now += DT
			pool:step(DT, { target }, flat, onContact)
		end
		T.assertTrue(#hits >= 4 and #hits <= 7, "número de golpes en 4 s: " .. #hits)
		for i, h in hits do
			T.assertEq(h.enemyId, id, "enemyId")
			T.assertEq(h.targetId, 7, "targetId")
			T.assertEq(h.targetIndex, 1, "targetIndex")
			T.assertNear(h.damage, 5, 1e-9, "daño de contacto")
			if i > 1 then
				T.assertTrue(h.t - hits[i - 1].t >= 0.6, string.format("cooldown roto entre golpes %d y %d", i - 1, i))
			end
		end
	end)

	T.test("sin radio de objetivo no hay contacto y el enemigo persigue hasta el centro (Fase 2)", function()
		local pool = EnemyPool.new(4)
		local id = pool:spawn(1, 10, 0, 0, 100, 10, 1, 1, 5) :: number
		local count = 0
		local onContact = function(_hit)
			count += 1
		end
		for _ = 1, 120 do -- 2 s
			pool:step(DT, { { x = 0, z = 0 } }, flat, onContact)
		end
		T.assertEq(count, 0, "sin radio no debe haber contacto")
		T.assertNear(pool.posX[id], 0, 1e-6, "debe llegar al centro del objetivo")
	end)

	T.test("un enemigo congelado (speedScale 0) no hace contacto", function()
		local pool = EnemyPool.new(4)
		local id = pool:spawn(1, 4, 0, 0, 100, 10, 1, 1, 5) :: number
		pool:setSpeedScale(id, 0)
		local count = 0
		local onContact = function(_hit)
			count += 1
		end
		for _ = 1, 120 do
			pool:step(DT, { { x = 0, z = 0, id = 7, radius = 1, attackRange = 2 } }, flat, onContact)
		end
		T.assertEq(count, 0, "congelado no debe golpear")
	end)

	-- ========================================================================
	-- ProjectilePool: los 6 arquetipos, ProjectileSync y chunks
	-- ========================================================================
	T.suite("Fase3 ProjectilePool")

	local KIND_CASES = {
		{ name = "orb", spec = { dirYaw = 0, speed = 40, radius = 2, duration = 2 }, ex = 0, ez = 12, er = 1 },
		{ name = "homing", spec = { dirYaw = 0, speed = 30, radius = 2, reach = 40, duration = 3 }, ex = 0, ez = 15, er = 1 },
		{ name = "nova", spec = { radius = 8, duration = 1 }, ex = 0, ez = 4, er = 1 },
		{ name = "orbit", spec = { orbitRadius = 6, orbitAngle = 0, radius = 2, duration = 3 }, ex = 0, ez = 6, er = 1 },
		{ name = "meteor", spec = { targetX = 10, targetZ = 0, radius = 4, duration = 0.8 }, ex = 10, ez = 0, er = 1 },
		{ name = "beam", spec = { dirYaw = 0, reach = 30, radius = 1.5, duration = 1 }, ex = 0, ez = 10, er = 1 },
	}

	-- Lanza un proyectil de `name` (dueño en el origen) y un enemigo en su camino; devuelve los ids golpeados.
	local function runKind(name: string, base: any, ex: number, ez: number, er: number): ({ number }, number, any)
		local enemies = EnemyPool.new(8)
		local eid = enemies:spawn(1, ex, 0, ez, 1000, 0, er) :: number
		local proj = ProjectilePool.new(16)
		local owners = { [1] = { x = 0, y = 0, z = 0 } }
		local spec = table.clone(base)
		spec.ownerId = 1
		spec.archetype = name
		spec.x = 0
		spec.y = 0
		spec.z = 0
		local pid = proj:spawn(spec)
		T.assertTrue(pid ~= nil, name .. ": spawn devolvió nil")
		T.assertEq(proj.kind[pid :: number], ProjectilePool.Kind[name], name .. ": arquetipo mal resuelto")
		T.assertEq(proj.events[1].flags, SPAWN_FLAG, name .. ": el spawn debe emitir flag Spawn")

		local hits: { number } = {}
		local onHit = function(_p: number, _o: number, enemyId: number)
			table.insert(hits, enemyId)
		end
		for _ = 1, 180 do -- 3 s
			proj:step(DT, enemies, owners, flat, onHit)
			if #hits > 0 then
				break
			end
		end
		return hits, eid, proj
	end

	for _, case in KIND_CASES do
		T.test("arquetipo " .. case.name .. ": spawn, avance y golpe al enemigo en su trayectoria", function()
			local hits, eid = runKind(case.name, case.spec, case.ex, case.ez, case.er)
			T.assertTrue(table.find(hits, eid) ~= nil, case.name .. ": el enemigo " .. eid .. " no recibió golpe")
		end)
	end

	T.test("los 6 arquetipos conviven y ProjectileSync produce chunks válidos con flags Spawn/Explode/Despawn", function()
		local enemies = EnemyPool.new(32)
		local proj = ProjectilePool.new(64)
		local owners = { [1] = { x = 0, y = 0, z = 0 } }
		local spawnedKinds: { [number]: boolean } = {}
		-- Todos los proyectiles salen del dueño en el origen; los enemigos quedan en sus trayectorias.
		for _, case in KIND_CASES do
			enemies:spawn(1, case.ex, 0, case.ez, 1000, 0, case.er)
			local spec = table.clone(case.spec)
			spec.ownerId = 1
			spec.archetype = case.name
			spec.x = 0
			spec.y = 0
			spec.z = 0
			local pid = proj:spawn(spec)
			T.assertTrue(pid ~= nil, case.name .. ": spawn nil en la prueba conjunta")
			spawnedKinds[proj.kind[pid :: number]] = true
		end
		for k = 1, 6 do
			T.assertTrue(spawnedKinds[k] == true, "falta el arquetipo " .. tostring(ProjectilePool.KindName[k]))
		end

		local seenSpawn, seenExplode, seenDespawn = false, false, false
		local decodedKinds: { [number]: boolean } = {}
		for tick = 1, 180 do
			proj:step(DT, enemies, owners, flat, function() end)
			local chunks = proj:encodeEvents(tick)
			for _, buf in chunks do
				T.assertTrue(buffer.len(buf) <= 840, "chunk de proyectiles > 840 B")
				local _, _, events = PacketCodec.decodeProjectiles(buf)
				for _, e in events do
					decodedKinds[e.kind] = true
					if bit32.band(e.flags, SPAWN_FLAG) ~= 0 then
						seenSpawn = true
					end
					if bit32.band(e.flags, EXPLODE_FLAG) ~= 0 then
						seenExplode = true
					end
					if bit32.band(e.flags, DESPAWN_FLAG) ~= 0 then
						seenDespawn = true
					end
				end
			end
		end
		T.assertTrue(seenSpawn, "ningún evento Spawn")
		T.assertTrue(seenExplode, "ningún evento Explode")
		T.assertTrue(seenDespawn, "ningún evento Despawn")
		for k = 1, 6 do
			T.assertTrue(decodedKinds[k] == true, "el arquetipo " .. tostring(ProjectilePool.KindName[k]) .. " no llegó en ProjectileSync")
		end
	end)

	T.test("drainEvents devuelve los eventos con su flag Spawn y vacía la cola", function()
		local proj = ProjectilePool.new(8)
		proj:spawn({ ownerId = 1, archetype = "beam", x = 1, y = 2, z = 3, dirYaw = 0, reach = 10, duration = 1 })
		local events = proj:drainEvents()
		T.assertEq(#events, 1, "un evento por spawn")
		T.assertEq(events[1].flags, SPAWN_FLAG, "flag Spawn")
		T.assertEq(events[1].kind, ProjectilePool.Kind.beam, "kind beam")
		T.assertNear(events[1].x, 1, 1e-9, "x")
		T.assertEq(#proj:drainEvents(), 0, "la cola queda vacía")
	end)

	T.test("encodeEvents trocea 120 spawns en 2 chunks (76 + 44) y cada chunk cabe en 840 B", function()
		local proj = ProjectilePool.new(200)
		for _ = 1, 120 do
			proj:spawn({ ownerId = 1, archetype = "orb", x = 0, y = 0, z = 0, dirYaw = 0, speed = 1, radius = 1, duration = 0.5 })
		end
		local chunks = proj:encodeEvents(7)
		T.assertEq(#chunks, 2, "número de chunks")
		T.assertEq(buffer.len(chunks[1]), 840, "el primer chunk debe ocupar 840 B exactos")
		local total = 0
		for _, buf in chunks do
			T.assertTrue(buffer.len(buf) <= 840, "chunk > 840 B")
			local _, _, events = PacketCodec.decodeProjectiles(buf)
			total += #events
			for _, e in events do
				T.assertTrue(bit32.band(e.flags, SPAWN_FLAG) ~= 0, "evento sin flag Spawn")
			end
		end
		T.assertEq(total, 120, "eventos decodificados")
		T.assertEq(#proj:encodeEvents(8), 0, "la cola debe quedar vacía tras encodeEvents")
	end)

	T.test("encodeEvents emite Despawn al expirar los orbes (sin explosión si no golpean)", function()
		local proj = ProjectilePool.new(200)
		for _ = 1, 120 do
			proj:spawn({ ownerId = 1, archetype = "orb", x = 0, y = 0, z = 0, dirYaw = 0, speed = 1, radius = 1, duration = 0.5 })
		end
		proj:encodeEvents(1)
		local enemies = EnemyPool.new(4)
		local despawns, explodes = 0, 0
		for tick = 1, 60 do -- 1 s
			proj:step(DT, enemies, { [1] = { x = 0, y = 0, z = 0 } }, flat, function() end)
			for _, buf in proj:encodeEvents(tick + 1) do
				local _, _, events = PacketCodec.decodeProjectiles(buf)
				for _, e in events do
					if bit32.band(e.flags, DESPAWN_FLAG) ~= 0 then
						despawns += 1
					end
					if bit32.band(e.flags, EXPLODE_FLAG) ~= 0 then
						explodes += 1
					end
				end
			end
		end
		T.assertEq(despawns, 120, "Despawn por cada orbe expirado")
		T.assertEq(explodes, 0, "expirar no es explotar")
	end)

	-- ========================================================================
	-- CombatServer: registro, auto-ataque, guardia hitDepth, estados, CombatFeedback
	-- ========================================================================
	T.suite("Fase3 CombatServer")

	T.test("registerPlayer con el inicial kaze: golpe de firma, HP llenos y registro consultable", function()
		local _, combat = newCombat(1, 16)
		local ps = combat:registerPlayer(1)
		T.assertEq(ps.speciesId, "kaze", "especie inicial")
		T.assertEq(ps.moves[1].moveId, SpeciesCatalog.get("kaze").signatureMoveId, "golpe de firma")
		T.assertTrue(ps.maxHp > 0 and ps.hp == ps.maxHp, "HP llenos")
		T.assertTrue(combat:getPlayer(1) == ps, "getPlayer devuelve el mismo estado")
	end)

	T.test("step 5 s con enemigos cerca: reciben daño y algunos mueren", function()
		local pool, combat = newCombat(42, 128)
		combat:registerPlayer(1)
		local ids: { number } = {}
		for k = 1, 30 do
			local a = k * 0.7
			local r = 8 + (k % 10) * 1.6
			local hp = if k <= 15 then 20 else 500
			table.insert(ids, pool:spawn(TYPE_ID, math.cos(a) * r, 0, math.sin(a) * r, hp, 0, 1) :: number)
		end
		local positions = { [1] = { x = 0, y = 0, z = 0 } }
		for _ = 1, 150 do
			combat:step(1 / 30, positions, flat)
		end
		local ps = combat:getPlayer(1)
		T.assertTrue(ps.totalDamage > 0, "el jugador no infligió daño")
		local damaged = 0
		for _, id in ids do
			if pool.hp[id] < pool.maxHp[id] then
				damaged += 1
			end
		end
		T.assertTrue(damaged > 0, "ningún enemigo recibió daño")
		T.assertTrue(ps.kills > 0, "ningún enemigo murió")
		T.assertTrue(pool:count() < 30, "no murió ninguno en el pool")
	end)

	T.test("hitDepth: con la guardia al máximo, dealDamageToEnemy no aplica daño", function()
		local pool, combat = newCombat(3, 16)
		combat:registerPlayer(1)
		local id = pool:spawn(TYPE_ID, 5, 0, 0, 100, 0, 1) :: number
		combat.hitDepth = GameConstants.MAX_HIT_DEPTH
		local applied, dmg, killed = combat:dealDamageToEnemy(1, id, nil, 1, { fixedDamage = true, basePowerOverride = 10 })
		combat.hitDepth = 0
		T.assertEq(applied, false, "applied")
		T.assertEq(dmg, 0, "daño")
		T.assertEq(killed, false, "killed")
		T.assertNear(pool.hp[id], 100, 1e-9, "HP intacto")
	end)

	T.test("hitDepth: cadena recursiva de muertes se corta en MAX_HIT_DEPTH y restaura la profundidad", function()
		local pool, combat = newCombat(3, 64)
		combat:registerPlayer(1)
		for k = 1, 40 do
			pool:spawn(TYPE_ID, k * 2, 0, 0, 5, 0, 0.5)
		end
		-- Cada muerte dispara un golpe letal sobre el siguiente id: sin guardia sería una cadena de 40.
		combat.onEnemyKilled = function(enemyId: number, attackerId: number)
			local nxt = enemyId + 1
			if pool:isAlive(nxt) then
				combat:dealDamageToEnemy(attackerId, nxt, nil, 1, {
					fixedDamage = true,
					basePowerOverride = 1000,
					skipStatusRoll = true,
				})
			end
		end
		combat:dealDamageToEnemy(1, 1, nil, 1, { fixedDamage = true, basePowerOverride = 1000, skipStatusRoll = true })
		T.assertEq(combat.hitDepth, 0, "hitDepth debe volver a 0")
		T.assertEq(combat:getPlayer(1).kills, GameConstants.MAX_HIT_DEPTH, "kills limitadas por la guardia")
		T.assertTrue(pool:isAlive(GameConstants.MAX_HIT_DEPTH + 1), "el enemigo tras la guardia debe seguir vivo")
	end)

	T.test("quemadura: DoT del jugador atacante y expira tras su duración", function()
		local pool, combat = newCombat(5, 16)
		combat:registerPlayer(1)
		local id = pool:spawn(TYPE_ID, 5, 0, 0, 1000, 0, 1) :: number
		T.assertTrue(combat:applyStatus(id, "burn", 4, 20, 1), "applyStatus burn")
		T.assertTrue(combat:hasStatus(id, "burn"), "hasStatus burn tras aplicar")
		local hp0 = pool.hp[id]
		-- Sin posiciones de jugador: no hay auto-ataque, solo actúa el DoT.
		for _ = 1, 30 do
			combat:step(1 / 30, {}, flat)
		end
		T.assertTrue(pool.hp[id] < hp0, "la quemadura no hizo daño")
		for _ = 1, 150 do
			combat:step(1 / 30, {}, flat)
		end
		T.assertEq(combat:hasStatus(id, "burn"), false, "la quemadura debe haber expirado")
	end)

	T.test("veneno: los stacks se apilan hasta 5", function()
		local pool, combat = newCombat(6, 16)
		combat:registerPlayer(1)
		local id = pool:spawn(TYPE_ID, 5, 0, 0, 1000, 0, 1) :: number
		for _ = 1, 6 do
			combat:applyStatus(id, "poison", nil, 10, 1)
		end
		local st = combat:getEnemyStatus(id)
		T.assertTrue(st ~= nil, "sin estado de enemigo")
		T.assertEq(st.poisonStacks, 5, "stacks de veneno tope 5")
		T.assertTrue(combat:hasStatus(id, "poison"), "hasStatus poison")
	end)

	T.test("congelado y aturdido detienen el movimiento y, al expirar, el enemigo se reanuda", function()
		for _, status in { "freeze", "stun" } do
			local pool, combat = newCombat(7, 16)
			combat:registerPlayer(1)
			-- Enemigo lejos (200 studs) para que no llegue al centro antes de que expire el estado.
			local id = pool:spawn(TYPE_ID, 200, 0, 0, 1000, 10, 1) :: number
			local target = { { x = 0, z = 0 } }
			T.assertTrue(combat:applyStatus(id, status), status .. ": applyStatus")
			for _ = 1, 60 do -- 1 s, dentro de la duración de ambos
				combat:step(DT, {}, flat)
				pool:step(DT, target, flat)
			end
			T.assertNear(pool.posX[id], 200, 1e-6, status .. ": debe quedarse quieto")
			T.assertEq(pool.speedScale[id], 0, status .. ": speedScale 0 mientras dura")
			for _ = 1, 150 do -- 2.5 s más: expiran freeze (2.2 s) y stun (1.2 s)
				combat:step(DT, {}, flat)
				pool:step(DT, target, flat)
			end
			T.assertEq(combat:hasStatus(id, status), false, status .. ": debe haber expirado")
			local before = pool.posX[id]
			for _ = 1, 30 do
				combat:step(DT, {}, flat)
				pool:step(DT, target, flat)
			end
			T.assertTrue(pool.posX[id] < before, status .. ": el enemigo debe reanudar el movimiento")
		end
	end)

	T.test("paralisis: reduce la velocidad al 55% antes del primer micro-aturdimiento", function()
		local pool, combat = newCombat(8, 16)
		combat:registerPlayer(1)
		local id = pool:spawn(TYPE_ID, 20, 0, 0, 1000, 10, 1) :: number
		combat:applyStatus(id, "paralysis")
		T.assertNear(pool.speedScale[id], 0.55, 1e-9, "escala de velocidad por parálisis")
		for _ = 1, 60 do -- 1 s
			combat:step(DT, {}, flat)
			pool:step(DT, { { x = 0, z = 0 } }, flat)
		end
		-- 10 studs/s * 0.55 * 1 s = 5.5 studs recorridos.
		T.assertNear(pool.posX[id], 14.5, 0.2, "distancia recorrida con parálisis")
	end)

	T.test("flushHitBuffers: chunks CombatFeedback válidos con flag de crítico", function()
		local pool, combat = newCombat(9, 256)
		combat:registerPlayer(1)
		local ids: { number } = {}
		for k = 1, 150 do
			table.insert(ids, pool:spawn(TYPE_ID, 2 + k * 0.1, 0, 0, 1e6, 0, 0.5) :: number)
		end
		-- critBonus 2 fuerza crítico en cada golpe (totalCrit >= 1 siempre).
		for _, id in ids do
			combat:dealDamageToEnemy(1, id, nil, 1, { critBonus = 2.0, basePowerOverride = 10 })
		end
		local chunks = combat:flushHitBuffers(9)
		T.assertEq(#chunks, 2, "150 hits = 83 + 67")
		local total = 0
		for _, buf in chunks do
			T.assertTrue(buffer.len(buf) <= 840, "chunk de hits > 840 B")
			local _, _, hits = PacketCodec.decodeHits(buf)
			total += #hits
			for _, h in hits do
				T.assertTrue(h.dmg >= 1, "dmg < 1")
				T.assertTrue(bit32.band(h.flags, CRIT_FLAG) ~= 0, "golpe sin flag Crit")
			end
		end
		T.assertEq(total, 150, "hits decodificados")
		T.assertEq(#combat:drainHits(), 0, "flush debe vaciar el buffer")
		T.assertEq(#combat:flushHitBuffers(10), 0, "sin hits no hay chunks")
	end)

	-- ========================================================================
	-- ProjectileRenderer.Core (núcleo puro). Se carga dentro de cada test para que un fallo
	-- al cargar el módulo aparezca como FAIL y no como SKIPPED.
	-- ========================================================================
	T.suite("Fase3 ProjectileRenderer.Core")

	local function loadCore(): any
		local ProjectileRenderer = require("../src/client/Rendering/ProjectileRenderer")
		return ProjectileRenderer.Core
	end

	local function ev(id: number, x: number, z: number, flags: number?): any
		return { id = id, kind = 1, x = x, y = 0, z = z, dirYaw = 0, flags = flags or 0 }
	end

	T.test("ingest: un id nuevo se reporta como spawned solo la primera vez", function()
		local Core = loadCore()
		local st = Core.new()
		local r1 = Core.ingest(st, { ev(5, 1, 2) }, 1.0)
		T.assertEq(#r1.spawned, 1, "primera muestra")
		T.assertEq(r1.spawned[1], 5, "id reportado")
		local r2 = Core.ingest(st, { ev(5, 2, 2) }, 1.05)
		T.assertEq(#r2.spawned, 0, "segunda muestra no es nueva")
	end)

	T.test("sample: interpolación lineal con retardo de render de 50 ms", function()
		local Core = loadCore()
		local st = Core.new()
		Core.ingest(st, { ev(1, 0, 0) }, 1.0)
		Core.ingest(st, { ev(1, 10, 0) }, 1.2)
		-- now 1.15 -> instante de render 1.10 = punto medio entre 1.0 y 1.2.
		T.assertNear(Core.sample(st, 1.15)[1].x, 5, 1e-6, "punto medio")
		-- now 1.2 -> instante de render 1.15 -> alpha 0.75.
		T.assertNear(Core.sample(st, 1.2)[1].x, 7.5, 1e-6, "alpha 0.75")
	end)

	T.test("sample: extrapolación como máximo 80 ms tras la última muestra", function()
		local Core = loadCore()
		local st = Core.new()
		Core.ingest(st, { ev(1, 0, 0) }, 1.0)
		Core.ingest(st, { ev(1, 10, 0) }, 1.2)
		-- Con now=5 el instante queda fijado en c.t + 0.08 = 1.28 -> alpha 1.4 -> x 14.
		T.assertNear(Core.sample(st, 5)[1].x, 14, 1e-6, "extrapolación acotada")
	end)

	T.test("despawn quita el registro y se reporta una sola vez", function()
		local Core = loadCore()
		local st = Core.new()
		Core.ingest(st, { ev(1, 0, 0) }, 1.0)
		local r = Core.ingest(st, { ev(1, 0, 0, DESPAWN_FLAG) }, 1.1)
		T.assertEq(#r.despawned, 1, "despawn reportado")
		T.assertEq(r.despawned[1], 1, "id despawneado")
		T.assertEq(Core.sample(st, 1.1)[1], nil, "ya no se muestrea")
		local r2 = Core.ingest(st, { ev(1, 0, 0, DESPAWN_FLAG) }, 1.2)
		T.assertEq(#r2.despawned, 0, "un segundo despawn no repite el aviso")
	end)

	T.test("explode se reporta en exploded, también con Explode|Despawn", function()
		local Core = loadCore()
		local st = Core.new()
		Core.ingest(st, { ev(1, 0, 0) }, 1.0)
		local r = Core.ingest(st, { ev(1, 3, 0, EXPLODE_FLAG) }, 1.1)
		T.assertEq(#r.exploded, 1, "explosión sin despawn")
		T.assertEq(#r.despawned, 0, "sigue vivo")
		local r2 = Core.ingest(st, { ev(1, 3, 0, bit32.bor(EXPLODE_FLAG, DESPAWN_FLAG)) }, 1.2)
		T.assertEq(#r2.exploded, 1, "explosión con despawn")
		T.assertEq(#r2.despawned, 1, "despawn tras explotar")
	end)

	T.test("stale: un proyectil sin muestras durante más de 0.6 s caduca", function()
		local Core = loadCore()
		local st = Core.new()
		Core.ingest(st, { ev(1, 0, 0) }, 1.0)
		T.assertEq(#Core.stale(st, 1.5), 0, "0.5 s no caduca")
		local stale = Core.stale(st, 1.7)
		T.assertEq(#stale, 1, "0.7 s caduca")
		T.assertEq(stale[1], 1, "id caducado")
	end)

	-- ========================================================================
	-- Integración: CreditDirector + EnemyPool + CombatServer, 120 s con jugador quieto
	-- ========================================================================
	T.suite("Fase3 integración")

	T.test("Director + EnemyPool + CombatServer 120 s: hay muertes, la población queda acotada y el jugador recibe contacto", function()
		local dir = CreditDirector.new(11, "Quick")
		dir:setStage(1)
		local pool = EnemyPool.new(512)
		local combat = CombatServer.new(pool, 11, 512)
		combat:registerPlayer(1)
		local ps = combat:getPlayer(1)
		assert(ps ~= nil, "jugador no registrado")

		local targets = { { x = 0, z = 0, id = 1, radius = 1.5, attackRange = 1 } }
		local positions = { [1] = { x = 0, y = 0, z = 0 } }
		local contactHits = 0
		local mitigatedTotal = 0
		local onContact = function(hit)
			local r = combat:onEnemyContact(hit)
			if r.applied then
				contactHits += 1
				mitigatedTotal += r.damage
			end
		end

		local dt, t, maxLive, angle = 1 / 30, 0, 0, 0
		while t < 120 do
			t += dt
			for _, req in dir:step(dt, { liveCount = pool:count(), playerCount = 1, stageSeconds = t }) do
				local def = EnemyCatalog.byId[req.typeId]
				for _ = 1, req.count do
					angle += 2.4
					pool:spawn(
						def.id,
						math.cos(angle) * 75,
						0,
						math.sin(angle) * 75,
						def.hp * req.hpMult,
						def.speed,
						def.radius,
						req.virtualWeight,
						def.dmg * req.dmgMult
					)
				end
			end
			pool:step(dt, targets, flat, onContact)
			combat:step(dt, positions, flat)
			-- Se vacían los buffers para no acumular memoria; el envío real lo hace el replicador.
			combat:drainHits()
			combat.projectiles:drainEvents()
			maxLive = math.max(maxLive, pool:count())
		end

		T.assertTrue(ps.kills > 0, "no hubo muertes")
		T.assertTrue(maxLive <= GameConstants.LIVE_CAP + 12, "se pasó del LIVE_CAP: " .. maxLive)
		T.assertTrue(contactHits > 0, "el jugador quieto nunca recibió contacto")
		T.assertTrue(mitigatedTotal > 0, "el daño de contacto mitigado es 0")
	end)
end
