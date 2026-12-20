--!strict
-- Pruebas en Lune de Fase 5 · Bloque 1 (RunManager, 4 zonas, Portal, Enjambre Final, Score GDD §5.8 y HeightGrid Santuario)

return function(T)
	local GameConstants = require("../src/shared/GameConstants")
	local XpCurve = require("../src/shared/XpCurve")
	local HeightGrid = require("../src/shared/HeightGrid")
	local RunManager = require("../src/server/RunManager")
	local CreditDirector = require("../src/server/CreditDirector")
	local StatEngine = require("../src/shared/StatEngine")
	local DeterministicRng = require("../src/shared/DeterministicRng")
	local UpgradeCatalog = require("../src/shared/Catalogs/UpgradeCatalog")
	local ItemCatalog = require("../src/shared/Catalogs/ItemCatalog")
	local SpeciesCatalog = require("../src/shared/Catalogs/SpeciesCatalog")

	local function hasKind(events: { RunManager.RunEvent }, kind: string): boolean
		for _, ev in events do
			if ev.kind == kind then
				return true
			end
		end
		return false
	end

	T.suite("Fase5 Bloque 1 · RunManager, zonas y Enjambre Final")

	T.test("en build normal DEBUG_ZONE_SECONDS es nil y RunManager sincroniza 180 s en Quick (600 s en Standard)", function()
		T.assertEq(GameConstants.DEBUG_ZONE_SECONDS, nil, "DEBUG_ZONE_SECONDS debe ser nil en build normal")
		local rm = RunManager.new()
		T.assertEq(rm.state, "play")
		T.assertEq(rm.stage, 1)
		T.assertEq(rm.zone, "Z1")
		T.assertEq(rm.zoneDuration, 180, "modo Quick por defecto dura 180 s (3 min max) sincronizado con CreditDirector")
		local rmStd = RunManager.new({ mode = "Standard" })
		T.assertEq(rmStd.zoneDuration, 600, "modo Standard dura 600 s")
	end)

	T.test("ciclo completo Z1 -> Enjambre -> Jefe -> Portal -> Z2 -> Z3 -> Santuario -> Victoria", function()
		local rm = RunManager.new({ zoneDuration = 60, transitionSeconds = 1.5 })
		local dir = CreditDirector.new(505, "Quick")
		dir:setStage(1)

		-- Z1: antes de 60 s no hay enjambre
		local e0 = rm:step(30)
		T.assertEq(#e0, 0)
		T.assertEq(rm.finalSwarm, false)

		-- Al llegar a 60 s: Enjambre Final + Jefe listo
		local e1 = rm:step(30)
		T.assertTrue(hasKind(e1, "FinalSwarmStarted"), "debe disparar FinalSwarmStarted a los 60 s")
		T.assertTrue(hasKind(e1, "BossReady"), "debe disparar BossReady a los 60 s")
		T.assertEq(rm.finalSwarm, true)

		-- CreditDirector activa finalSwarm con finalSwarmOverride
		dir:step(0.5, { liveCount = 10, playerCount = 1, stageSeconds = 60, finalSwarmOverride = rm.finalSwarm })
		T.assertEq(dir.finalSwarm, true, "CreditDirector debe activar finalSwarm")

		-- Derrotar Jefe Z1 abre Portal
		local e2 = rm:onBossDefeated()
		T.assertTrue(hasKind(e2, "PortalOpened"))
		T.assertEq(rm.portalOpen, true)
		T.assertEq(rm.bossesDefeated, 1)
		T.assertEq(rm:isInsidePortal(rm.portalX, rm.portalZ), true)
		T.assertEq(rm:isInsidePortal(200, 200), false)

		-- Entrar al portal -> transition -> Z2
		local e3 = rm:enterPortal()
		T.assertTrue(hasKind(e3, "TransitionStarted"))
		T.assertEq(rm.state, "transition")
		local e4 = rm:step(1.6)
		T.assertTrue(hasKind(e4, "ZoneEntered"))
		T.assertEq(rm.state, "play")
		T.assertEq(rm.stage, 2)
		T.assertEq(rm.zone, "Z2")
		T.assertEq(rm.finalSwarm, false)
		T.assertEq(rm.portalOpen, false)

		-- Z2 -> Jefe -> Portal -> Z3
		rm:step(60)
		rm:onBossDefeated()
		rm:enterPortal()
		rm:step(1.6)
		T.assertEq(rm.stage, 3)
		T.assertEq(rm.zone, "Z3")

		-- Z3 -> Jefe -> Portal -> Santuario (stage 4, jefe final inmediato)
		rm:step(60)
		rm:onBossDefeated()
		rm:enterPortal()
		local eSanc = rm:step(1.6)
		T.assertTrue(hasKind(eSanc, "ZoneEntered"))
		T.assertTrue(hasKind(eSanc, "BossReady"), "Santuario debe disparar BossReady al entrar")
		T.assertEq(rm.stage, 4)
		T.assertEq(rm.zone, "Santuario")

		-- Derrotar Jefe Final en Santuario -> Victoria -> over
		local eWin = rm:onBossDefeated()
		T.assertTrue(hasKind(eWin, "RunOver"))
		T.assertEq(rm.state, "over")
		T.assertEq(rm.victory, true)
		T.assertEq(rm.bossesDefeated, 4)

		-- Reset vuelve a Z1 limpio
		rm:reset()
		T.assertEq(rm.state, "play")
		T.assertEq(rm.stage, 1)
		T.assertEq(rm.zone, "Z1")
		T.assertEq(rm.bossesDefeated, 0)
	end)

	T.suite("Fase5 Bloque 1 · Score GDD §5.8 y HeightGrid de 4 zonas")

	T.test("finishRun calcula el Score exacto del GDD §5.8 en derrota y victoria (Normal y Pesadilla)", function()
		local rm = RunManager.new({ zoneDuration = 60, transitionSeconds = 1.0, tierIndex = 1 })
		rm:step(100) -- 100 s en Z1
		local sumDefeat = rm:finishRun(false, { kills = 50, totalDamage = 10000, level = 8, gold = 40 })
		-- Normal (tier 1 -> mult 1.0): 2*50 + 3*100 + 10000/200 + 0 + 0 + 0 = 100 + 300 + 50 = 450
		T.assertEq(sumDefeat.victory, false)
		T.assertEq(sumDefeat.score, 450, "Score derrota Z1 Normal debe ser 450")

		-- Victoria en Santuario (stage 4, 4 bosses, Nightmare tier 3 -> mult 2.0)
		rm:reset()
		rm:step(60); rm:onBossDefeated(); rm:enterPortal(); rm:step(1.0) -- Z2 (61 s)
		rm:step(60); rm:onBossDefeated(); rm:enterPortal(); rm:step(1.0) -- Z3 (122 s)
		rm:step(60); rm:onBossDefeated(); rm:enterPortal(); rm:step(1.0) -- Santuario (183 s)
		rm:step(17) -- total 200 s
		rm:onBossDefeated() -- 4 bosses
		local sumWin = rm:finishRun(true, { kills = 500, totalDamage = 200000, level = 30, gold = 300, tierIndex = 3 })
		local expected = XpCurve.runScore(500, 200, 200000, 4, 4, true, 3)
		-- base = 1000 + 600 + 1000 + 4500 + 3200 + 6000 = 16300; x2.0 = 32600
		T.assertEq(expected, 32600)
		T.assertEq(sumWin.victory, true)
		T.assertEq(sumWin.score, 32600, "Score victoria Santuario Pesadilla debe ser 32600")
	end)

	T.test("HeightGrid.buildForZone genera las 4 zonas y Santuario cierra arena circular arenaR", function()
		local g1 = HeightGrid.buildForZone("Z1", 20261219)
		local g2 = HeightGrid.buildForZone("Z2", 20261219)
		local g3 = HeightGrid.buildForZone("Z3", 20261219)
		local g4 = HeightGrid.buildForZone("Santuario", 20261219)

		T.assertEq(g1.hasWater, true)
		T.assertEq(g2.hasWater, true)
		T.assertEq(g3.frozen, true, "Z3 debe tener hielo congelado")
		T.assertTrue(g4.arenaR ~= nil and g4.arenaR >= 100, "Santuario debe definir arenaR")

		local rx, rz, hit = g4:resolve(400, 0, 2)
		T.assertEq(hit, true, "fuera de arenaR debe colisionar")
		local dist = math.sqrt(rx * rx + rz * rz)
		T.assertTrue(dist <= (g4.arenaR :: number) - 1.9, "Santuario debe encerrar al jugador dentro de arenaR")
	end)

	T.suite("Fase5 Balanceo · Escalado exponencial, topes y rareza -50%")

	T.test("HP, DMG y velocidad enemiga escalan exponencialmente sin 1-shot y pausan Enjambre durante Jefe", function()
		local hp0 = XpCurve.stageHpMult(1, 0)
		local hp5 = XpCurve.stageHpMult(1, 5)
		local hp10 = XpCurve.stageHpMult(1, 10)
		T.assertTrue(hp5 > hp0 * 5, "a 5 min eff el HP debe crecer >5x (obtenido " .. tostring(hp5) .. ")")
		T.assertTrue(hp10 > hp5 * 3.5, "de 5 a 10 min eff debe crecer exponencialmente >3.5x (obtenido " .. tostring(hp10) .. ")")
		T.assertTrue(XpCurve.stageHpMult(2, 0) > XpCurve.stageHpMult(1, 0) * 3.0, "Z2 arranca 3.2x sobre Z1")

		-- Daño controlado (sin doble exponencial que provoque 1-shot al min 4)
		local dmgZ1End = XpCurve.stageDmgMult(1, 9)
		T.assertTrue(dmgZ1End > 1.8 and dmgZ1End < 2.5, "stageDmgMult Z1 min 3 debe ser ~2.08x (obtenido " .. tostring(dmgZ1End) .. ")")

		local spd0 = XpCurve.stageSpeedMult(1, 0, 0)
		local spdLate = XpCurve.stageSpeedMult(2, 10, 2)
		T.assertEq(spd0, 1.0)
		T.assertTrue(spdLate > 1.35, "velocidad enemiga debe subir con tiempo, zona y enjambre")

		-- Compresión sublineal de XP para Masa Virtual
		T.assertEq(XpCurve.xpVirtualWeight(1.0), 1.0)
		T.assertTrue(XpCurve.xpVirtualWeight(10.0) < 5.0, "xpVirtualWeight debe amortiguar vw=10")

		-- CreditDirector emite speedMult, escala >= 3.2x tras 1 min de Enjambre Final y congela escalada si bossAlive == true
		local dir = CreditDirector.new(777, "Quick")
		dir:setStage(1)
		local reqA = dir:step(1.0, { liveCount = 10, playerCount = 1, stageSeconds = 180, finalSwarmOverride = true })
		local reqBoss = dir:step(1.0, { liveCount = 10, playerCount = 1, stageSeconds = 240, finalSwarmOverride = true, bossAlive = true })
		local reqB = dir:step(1.0, { liveCount = 10, playerCount = 1, stageSeconds = 240, finalSwarmOverride = true, bossAlive = false })
		T.assertTrue(#reqA > 0 and #reqB > 0 and #reqBoss > 0, "debe generar peticiones en Enjambre Final")
		T.assertTrue(reqA[1].speedMult >= 1.15, "speedMult debe superar 1.15 al minuto 3 (9 min eff)")
		T.assertTrue(reqB[1].hpMult > reqA[1].hpMult * 3.2, "Enjambre Final sin jefe debe multiplicar HP >= 3.2x por minuto")
		T.assertTrue(reqBoss[1].hpMult < reqB[1].hpMult * 0.5, "con bossAlive=true se congela la escalada del Enjambre Final")
	end)

	T.test("balanceo de ritmo: zonas 3 min, Ultimate -30% carga y regeneración/curación -15%", function()
		T.assertEq(GameConstants.ZONE_DURATION_CLASSIC_FAST, 180, "zonas duran 3 minutos (180 s)")
		T.assertNear(GameConstants.ULT_CHARGE_BOSS, 0.14, 1e-6, "Ulti Jefe -30% (0.14)")
		T.assertNear(GameConstants.ULT_CHARGE_NORMAL, 0.0175, 1e-6, "Ulti Normal -30% (0.0175)")
		T.assertNear(GameConstants.BASE_HEALING_MULT, 0.85, 1e-6, "curación base -15% (0.85)")
		local st = StatEngine.computeStats(SpeciesCatalog.STARTERS[1].baseStats, 0, 0, nil, nil)
		T.assertNear(st.healing, 0.85, 1e-6, "StatEngine.healing debe iniciar en 0.85 (-15%)")
	end)

	T.test("StatEngine acota proyectiles (<=5), attackSpeed (<=3.0) y area (<=2.5) contra builds rotas", function()
		local mods = {}
		for _ = 1, 20 do
			table.insert(mods, { stat = "projectiles", add = 1 })
			table.insert(mods, { stat = "attackSpeed", add = 0.4 })
			table.insert(mods, { stat = "area", mul = 1.3 })
		end
		local st = StatEngine.computeStats(SpeciesCatalog.STARTERS[1].baseStats, 0, 0, nil, { mods })
		T.assertEq(st.projectiles, 5, "projectiles debe topar en 5")
		T.assertEq(st.attackSpeed, 3.0, "attackSpeed debe topar en 3.0")
		T.assertEq(st.area, 2.5, "area debe topar en 2.5")
	end)

	T.test("UpgradeCatalog reduce rareza alta ~50% y pondera ítems por rareza real (Común > Raro > Épico > Legendario)", function()
		local rng = DeterministicRng.new(9090)
		local counts = { Common = 0, Rare = 0, Epic = 0, Legendary = 0 }
		local N = 2000
		for _ = 1, N do
			local r = UpgradeCatalog.rollRarity(rng, 1.0)
			counts[r] += 1
		end
		local highRate = (counts.Epic + counts.Legendary) / N
		local legRate = counts.Legendary / N
		T.assertTrue(highRate < 0.13, "Epic+Legendary debe estar cerca del 9% (<13%), obtenido " .. tostring(highRate))
		T.assertTrue(legRate < 0.035, "Legendary debe estar cerca del 2% (<3.5%), obtenido " .. tostring(legRate))

		-- Verificar que objetos Legendarios/Épicos salen mucho menos que Comunes
		local itemCounts = { Common = 0, Rare = 0, Epic = 0, Legendary = 0 }
		local allItems = ItemCatalog.buildCandidates({}, 6)
		for i = 1, 600 do
			local cards = UpgradeCatalog.buildOfferCards(rng, i, {
				ownedMoves = { esfera_espiral = 8, dagas_umbrias = 8, onda_vital = 8 },
				maxMoveSlots = 3,
				luckMult = 1.0,
				itemCandidates = allItems,
			})
			for _, c in cards do
				if c.kind == "Item" then
					itemCounts[c.rarity] += 1
				end
			end
		end
		T.assertTrue(itemCounts.Common > itemCounts.Rare, "ítems Comunes deben superar a Raros")
		T.assertTrue(itemCounts.Rare > itemCounts.Epic, "ítems Raros deben superar a Épicos")
		T.assertTrue(itemCounts.Epic > itemCounts.Legendary, "ítems Épicos deben superar a Legendarios")
	end)
end
