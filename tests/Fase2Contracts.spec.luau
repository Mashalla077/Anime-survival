--!strict
-- Contratos de TAREAS_FASE2.md sobre EnemyCatalog y CreditDirector (antigravity) + integración
-- Director -> EnemyPool -> EnemyReplicator sin Roblox.
return function(T)
	local EnemyCatalog = require("../src/shared/Catalogs/EnemyCatalog")
	local CreditDirector = require("../src/server/CreditDirector")
	local EnemyPool = require("../src/server/EnemyPool")
	local EnemyReplicator = require("../src/server/EnemyReplicator")
	local GameConstants = require("../src/shared/GameConstants")

	T.test("EnemyCatalog: ids únicos en 1..255 y byId coherente con list", function()
		local seen = {}
		for _, def in EnemyCatalog.list do
			T.assertTrue(def.id >= 1 and def.id <= 255, "id fuera de rango: " .. tostring(def.id))
			T.assertTrue(seen[def.id] == nil, "id duplicado: " .. tostring(def.id))
			seen[def.id] = true
			T.assertTrue(EnemyCatalog.byId[def.id] == def, "byId no coincide para " .. def.name)
			T.assertTrue(def.hp > 0 and def.speed >= 0 and def.radius > 0, "stats inválidos en " .. def.name)
			T.assertTrue(type(def.atlas.assetId) == "string" and def.atlas.cols >= 1 and def.atlas.rows >= 1, "atlas inválido en " .. def.name)
			local okRole = def.role == "Normal" or def.role == "Elite" or def.role == "Alpha" or def.role == "Boss"
			T.assertTrue(okRole, "rol inválido en " .. def.name)
		end
		T.assertTrue(#EnemyCatalog.list > 0, "catálogo vacío")
	end)

	local function simulate(seed: number, seconds: number): { number }
		local dir = CreditDirector.new(seed, "Quick")
		dir:setStage(1)
		local live, t, trace = 0, 0, {}
		local dt = 1 / 30
		while t < seconds do
			t += dt
			for _, req in dir:step(dt, { liveCount = live, playerCount = 1, stageSeconds = t }) do
				T.assertTrue(EnemyCatalog.byId[req.typeId] ~= nil, "typeId inexistente: " .. tostring(req.typeId))
				T.assertTrue(req.count >= 1 and req.hpMult > 0, "SpawnRequest inválido")
				live += req.count
				table.insert(trace, req.typeId)
			end
		end
		return trace
	end

	T.test("CreditDirector: genera enemigos en los primeros 30 s y es determinista con la misma semilla", function()
		local a = simulate(7, 30)
		local b = simulate(7, 30)
		T.assertTrue(#a > 0, "no generó ningún enemigo en 30 s")
		T.assertEq(#a, #b, "misma semilla, distinto número de spawns")
		for i = 1, #a do
			T.assertEq(a[i], b[i], "misma semilla, distinto typeId en el spawn " .. i)
		end
	end)

	T.test("Integración: Director + Pool + Replicator 120 s, sin pasar LIVE_CAP y la horda persigue", function()
		local dir = CreditDirector.new(11, "Quick")
		dir:setStage(1)
		local pool = EnemyPool.new(512)
		local sent = 0
		local rep = EnemyReplicator.new(pool, function(_p, buf)
			sent += 1
			T.assertTrue(buffer.len(buf) <= 840, "chunk > 840 B")
		end)
		local targets = { { x = 0, z = 0 } }
		local surface = function(_x: number, _z: number): number
			return 0
		end
		local dt, t, maxLive, angle = 1 / 30, 0, 0, 0
		while t < 120 do
			t += dt
			for _, req in dir:step(dt, { liveCount = pool:count(), playerCount = 1, stageSeconds = t }) do
				local def = EnemyCatalog.byId[req.typeId]
				for _ = 1, req.count do
					angle += 2.4
					pool:spawn(def.id, math.cos(angle) * 75, 0, math.sin(angle) * 75, def.hp * req.hpMult, def.speed, def.radius, req.virtualWeight)
				end
			end
			pool:step(dt, targets, surface)
			rep:step(t, { { player = "p1", x = 0, z = 0 } })
			maxLive = math.max(maxLive, pool:count())
		end
		T.assertTrue(maxLive > 0, "no hubo enemigos vivos")
		T.assertTrue(maxLive <= GameConstants.LIVE_CAP + 12, "se pasó del LIVE_CAP: " .. maxLive)
		T.assertTrue(sent > 0, "el replicador no envió nada")
		-- Tras 120 s persiguiendo a un objetivo quieto, la mayoría debería estar a menos de 40 studs.
		local near, total = 0, 0
		for id = 1, 512 do
			if pool.alive[id] then
				total += 1
				if math.sqrt(pool.posX[id] ^ 2 + pool.posZ[id] ^ 2) < 40 then
					near += 1
				end
			end
		end
		T.assertTrue(near >= total * 0.6, string.format("solo %d de %d enemigos llegaron cerca", near, total))
	end)
end
