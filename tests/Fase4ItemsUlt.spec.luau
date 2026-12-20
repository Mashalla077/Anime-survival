--!strict
-- Pruebas en Lune de Fase 4 · Bloque 3 (ItemCatalog 18 objetos + sinergias + Ultimate por especie + carga/rate-limit/no-recarga)

return function(T)
	local GameConstants = require("../src/shared/GameConstants")
	local SpeciesCatalog = require("../src/shared/Catalogs/SpeciesCatalog")
	local EnemyCatalog = require("../src/shared/Catalogs/EnemyCatalog")
	local ItemCatalog = require("../src/shared/Catalogs/ItemCatalog")
	local EnemyPool = require("../src/server/EnemyPool")
	local CombatServer = require("../src/server/CombatServer")
	local LevelService = require("../src/server/LevelService")

	local function findEnemyTypeByRole(roleName: string): number
		for _, def in EnemyCatalog.list do
			if def.role == roleName then
				return def.id
			end
		end
		return EnemyCatalog.list[1].id
	end

	T.suite("Fase4 Bloque 3 · ItemCatalog y sinergias (StatEngine)")

	T.test("ItemCatalog define entre 15 y 20 objetos originales con ids únicos y modificadores", function()
		local count = #ItemCatalog.ALL
		T.assertTrue(count >= 15 and count <= 20, "cantidad de objetos en 15..20 (got " .. count .. ")")
		local seen: { [string]: boolean } = {}
		for _, item in ItemCatalog.ALL do
			T.assertTrue(not seen[item.id], "id duplicado: " .. item.id)
			seen[item.id] = true
			T.assertTrue(#item.modifiers >= 1, "objeto sin modificadores: " .. item.id)
			T.assertTrue(item.maxStacks >= 1, "maxStacks >= 1: " .. item.id)
			T.assertEq(ItemCatalog.get(item.id), item, "lookup by id: " .. item.id)
		end
	end)

	T.test("aplicar carta Item modifica stats vía StatEngine y respeta maxStacks y ranuras únicas", function()
		local pool = EnemyPool.new(16)
		local combat = CombatServer.new(pool, 301, 64)
		local ps = combat:registerPlayer(1, "kaze")

		local baseDmg = ps.stats.damage
		local baseSpd = ps.stats.attackSpeed
		local baseHp = ps.maxHp

		local ok1 = combat:applyUpgradeCard(1, {
			cardId = "it_1",
			kind = "Item",
			targetId = "pesas_entrenamiento",
			level = 1,
			rarity = "Common",
			title = "Pesas de Entrenamiento",
			desc = "+14% daño",
		})
		T.assertEq(ok1, true, "carta Item válida debe aplicarse")
		T.assertTrue(ps.stats.damage > baseDmg, "pesas debe subir damage")

		local ok2 = combat:applyUpgradeCard(1, {
			cardId = "it_2",
			kind = "Item",
			targetId = "cinta_voluntad",
			level = 1,
			rarity = "Common",
			title = "Cinta de Voluntad",
			desc = "+10% vel ataque",
		})
		T.assertEq(ok2, true)
		T.assertTrue(ps.stats.attackSpeed > baseSpd, "cinta debe subir attackSpeed")

		local ok3 = combat:addItem(1, "bento_caliente")
		T.assertEq(ok3, true)
		T.assertTrue(ps.maxHp > baseHp, "bento debe subir maxHp")

		-- Semilla Fénix tiene maxStacks = 1
		T.assertEq(combat:addItem(1, "semilla_fenix"), true)
		T.assertEq(combat:addItem(1, "semilla_fenix"), false, "no debe superar maxStacks=1")

		-- LevelService recibe candidatos de objetos desde combat:getItemCandidates
		local ls = LevelService.new(302, false)
		ls:registerPlayer(1, 1)
		ls:addXp(1, 100, 1.0)
		local offer = ls:openNextOffer(1, {
			ownedMoves = combat:getOwnedMoveMap(1),
			itemCandidates = combat:getItemCandidates(1),
		})
		T.assertTrue(offer ~= nil and #offer.cards >= 3, "oferta debe generarse con itemCandidates")
		-- Verificar que semilla_fenix (ya en maxStacks) no aparece como candidato
		for _, cand in combat:getItemCandidates(1) do
			T.assertTrue(cand.id ~= "semilla_fenix", "item en maxStacks no debe volver a ofrecerse")
		end
	end)

	T.test("sinergias de objetos: Semilla Fénix revive 1 vez, Capa Espejismo regenera escudo, Katana sube daño con HP bajo", function()
		local pool = EnemyPool.new(16)
		local combat = CombatServer.new(pool, 303, 64)
		local ps = combat:registerPlayer(1, "kaze")
		local normalId = findEnemyTypeByRole("Normal")
		local eid = pool:spawn(normalId, 4, 0, 0, 1000, 5, 1, 1, 50) :: number

		-- 1) Semilla Fénix: revive una sola vez al 50% PS con i-frames
		T.assertEq(combat:addItem(1, "semilla_fenix"), true)
		local r1 = combat:applyPlayerContactDamage(1, eid, normalId, 99999)
		T.assertEq(r1.dead, false, "Semilla Fénix debe evitar la primera muerte")
		T.assertEq(ps.alive, true)
		T.assertEq(ps.revivesUsed, 1)
		T.assertTrue(ps.hp >= math.floor(ps.maxHp * 0.45), "debe revivir con ~50% PS")
		T.assertTrue(ps.iframes >= 2.0, "debe dar i-frames al revivir")

		-- Segunda muerte letal (tras acabar i-frames) SÍ mata
		ps.iframes = 0
		local r2 = combat:applyPlayerContactDamage(1, eid, normalId, 99999)
		T.assertEq(r2.dead, true, "sin revives restantes debe morir")
		T.assertEq(ps.alive, false)

		-- 2) Capa Espejismo + Katana Maldita en jugador 2
		local ps2 = combat:registerPlayer(2, "kaze")
		T.assertEq(combat:addItem(2, "capa_espejismo"), true)
		T.assertTrue(ps2.stats.shieldMax >= 24)
		ps2.shield = 0
		local weakId = pool:spawn(normalId, 5, 0, 0, 1, 5, 1, 1, 5) :: number
		local _, _, killed = combat:dealDamageToEnemy(2, weakId, nil, 1, {
			fixedDamage = true,
			basePowerOverride = 50,
			skipStatusRoll = true,
		})
		T.assertEq(killed, true)
		T.assertTrue(ps2.shield >= 3, "Capa Espejismo debe restaurar escudo al eliminar")

		-- Katana Maldita: más daño con HP < 50% que con HP lleno
		T.assertEq(combat:addItem(2, "katana_maldita"), true)
		ps2.stats.critChance = 0 -- determinista sin crítico
		local eFull = pool:spawn(normalId, 6, 0, 0, 5000, 5, 1) :: number
		local eLow = pool:spawn(normalId, 7, 0, 0, 5000, 5, 1) :: number
		ps2.hp = ps2.maxHp
		local _, dmgFull = combat:dealDamageToEnemy(2, eFull, nil, 1, { basePowerOverride = 40, skipStatusRoll = true })
		ps2.hp = math.floor(ps2.maxHp * 0.30)
		local _, dmgLow = combat:dealDamageToEnemy(2, eLow, nil, 1, { basePowerOverride = 40, skipStatusRoll = true })
		T.assertTrue(dmgLow > dmgFull * 1.15, "Katana Maldita debe dar +20% daño con HP < 50%")
	end)

	T.suite("Fase4 Bloque 3 · Ultimate por especie, carga (GDD §5.5) y rate limit")

	T.test("todas las 12 especies tienen definición de Ultimate completa en SpeciesCatalog", function()
		T.assertEq(#SpeciesCatalog.ALL, 12)
		for _, spec in SpeciesCatalog.ALL do
			local ult = SpeciesCatalog.getUltimate(spec.id)
			T.assertTrue(ult ~= nil, "falta ultimate en " .. spec.id)
			if ult ~= nil then
				T.assertEq(ult.id, spec.ultimateId, "ultimate.id coincide con ultimateId en " .. spec.id)
				T.assertTrue(ult.basePower >= 100 and ult.radiusStuds >= 30, "potencia y radio válidos en " .. spec.id)
			end
		end
	end)

	T.test("carga de Ultimate sigue GDD §5.5 (Jefe +20%, Alfa +8%, Élite +3%, Normal acotada, daño recibido, Núcleo Espiritual)", function()
		local pool = EnemyPool.new(32)
		local combat = CombatServer.new(pool, 304, 64)
		local ps = combat:registerPlayer(1, "kaze")

		local normalType = findEnemyTypeByRole("Normal")
		local eliteType = findEnemyTypeByRole("Elite")
		local alphaType = findEnemyTypeByRole("Alpha")
		local bossType = findEnemyTypeByRole("Boss")

		local function killOne(typeId: number)
			local eid = pool:spawn(typeId, 4, 0, 0, 1, 5, 1) :: number
			local _, _, k = combat:dealDamageToEnemy(1, eid, nil, 1, {
				fixedDamage = true,
				basePowerOverride = 999,
				skipStatusRoll = true,
			})
			T.assertEq(k, true)
		end

		T.assertNear(ps.ultCharge, 0, 1e-6)
		killOne(normalType)
		T.assertNear(ps.ultCharge, GameConstants.ULT_CHARGE_NORMAL, 1e-6, "Normal carga ULT_CHARGE_NORMAL")

		ps.ultCharge = 0
		killOne(eliteType)
		T.assertNear(ps.ultCharge, GameConstants.ULT_CHARGE_ELITE, 1e-6, "Élite carga +3%")

		ps.ultCharge = 0
		killOne(alphaType)
		T.assertNear(ps.ultCharge, GameConstants.ULT_CHARGE_ALPHA, 1e-6, "Alfa carga +8%")

		ps.ultCharge = 0
		killOne(bossType)
		T.assertNear(ps.ultCharge, GameConstants.ULT_CHARGE_BOSS, 1e-6, "Jefe carga +20%")

		-- Sinergia Núcleo Espiritual (+25% velocidad de carga)
		ps.ultCharge = 0
		combat:addItem(1, "nucleo_espiritual")
		killOne(bossType)
		T.assertNear(ps.ultCharge, GameConstants.ULT_CHARGE_BOSS * 1.25, 1e-6, "Núcleo Espiritual suma +25% carga")

		-- Daño recibido también carga Ultimate
		ps.ultCharge = 0
		ps.stats.evasion = 0
		local attacker = pool:spawn(normalType, 4, 0, 0, 100, 5, 1, 1, 30) :: number
		local res = combat:applyPlayerContactDamage(1, attacker, normalType, 30)
		T.assertEq(res.applied, true)
		T.assertTrue(ps.ultCharge > 0, "daño recibido debe cargar Ultimate")
	end)

	T.test("triggerUltimate exige ultCharge>=1, aplica rate limit, elimina enemigos y sus bajas NO recargan Ultimate", function()
		local pool = EnemyPool.new(32)
		local combat = CombatServer.new(pool, 305, 64)
		local ps = combat:registerPlayer(1, "kaze")
		local normalType = findEnemyTypeByRole("Normal")
		local pos = { x = 0, y = 0, z = 0 }

		-- 1) Sin carga suficiente -> rechaza
		ps.ultCharge = 0.85
		local rFail = combat:triggerUltimate(1, pos, 10.0)
		T.assertEq(rFail.ok, false)
		T.assertEq(rFail.reason, "not_charged")

		-- 2) Con carga 100% y 10 enemigos alrededor -> mata en área y NO recarga Ultimate
		for i = 1, 10 do
			local ang = (i / 10) * math.pi * 2
			pool:spawn(normalType, math.cos(ang) * 12, 0, math.sin(ang) * 12, 10, 5, 1)
		end
		ps.ultCharge = 1.0
		local castCbCalled = false
		combat.onUltimateCast = function(_uid, _ult, _x, _y, _z, _r, hits, kills)
			castCbCalled = hits == 10 and kills == 10
		end

		local rOk = combat:triggerUltimate(1, pos, 10.0)
		T.assertEq(rOk.ok, true, "Ultimate con carga 1.0 debe ejecutarse")
		T.assertEq(rOk.hits, 10, "debe impactar los 10 enemigos en radio")
		T.assertEq(rOk.kills, 10, "debe eliminar los 10 enemigos débiles")
		T.assertEq(castCbCalled, true, "callback onUltimateCast debe dispararse")
		T.assertNear(ps.ultCharge, 0, 1e-6, "las bajas de la propia Ultimate NO deben recargar ultCharge")
		T.assertTrue(ps.iframes >= 1.0, "Ultimate debe dar i-frames al lanzarse")

		-- 3) Rate limit: volver a llenar carga e intentar lanzar antes de 1.0 s -> bloqueado
		ps.ultCharge = 1.0
		local rSpam = combat:triggerUltimate(1, pos, 10.2)
		T.assertEq(rSpam.ok, false)
		T.assertEq(rSpam.reason, "rate_limited")
		T.assertNear(ps.ultCharge, 1.0, 1e-6, "rechazo por rate limit no debe consumir carga")

		-- 4) Tras pasar 1.0 s -> permitido de nuevo
		local rAfter = combat:triggerUltimate(1, pos, 11.2)
		T.assertEq(rAfter.ok, true, "tras cooldown de rate limit debe permitir lanzar")
	end)
end
