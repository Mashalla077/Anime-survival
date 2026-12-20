--!strict
-- Fase 4 · Bloque 2: OfferUpgrade / SubmitUpgrade (offerId, slot inválido, rate limit,
-- Reroll/Skip/Banish con contadores, cola multinivel, auto-pick a los 20 s, pausa del modal y aplicación de cartas).

return function(T)
	local GameConstants = require("../src/shared/GameConstants")
	local UpgradeCatalog = require("../src/shared/Catalogs/UpgradeCatalog")
	local LevelService = require("../src/server/LevelService")
	local EnemyPool = require("../src/server/EnemyPool")
	local CombatServer = require("../src/server/CombatServer")
	local EnemyCatalog = require("../src/shared/Catalogs/EnemyCatalog")

	local DT = 1 / 60
	local function flat(_x: number, _z: number): number
		return 0
	end

	local function baseCtx(owned: { [string]: number }?): any
		return {
			ownedMoves = owned or { esfera_espiral = 1 },
			maxMoveSlots = 3,
			luckMult = 1.0,
		}
	end

	-- ========================================================================
	-- Validación de offerId, slot inválido y rate limit
	-- ========================================================================
	T.suite("Fase4 Bloque 2 · Validación de SubmitUpgrade")

	T.test("rechaza offerId erróneo o caducado sin modificar el estado", function()
		local ls = LevelService.new(101, false)
		ls:registerPlayer(1)
		ls:addXp(1, 15, 1.0) -- sube a Nv.2 -> 1 oferta pendiente
		local offer = ls:openNextOffer(1, baseCtx())
		assert(offer ~= nil, "debe abrir oferta")
		T.assertEq(#offer.cards, 3, "3 cartas base")
		T.assertEq(offer.rerolls, GameConstants.UPGRADE_BASE_REROLLS)
		T.assertEq(offer.skips, GameConstants.UPGRADE_BASE_SKIPS)
		T.assertEq(offer.banishes, GameConstants.UPGRADE_BASE_BANISHES)

		local bad = ls:submitOffer(1, { offerId = offer.offerId + 99, action = "Pick", slot = 1 }, baseCtx(), 10.0)
		T.assertEq(bad.ok, false, "offerId erróneo rechazado")
		T.assertEq(bad.reason, "stale_offer_id")
		T.assertTrue(ls:isModalOpen(1), "el modal debe seguir abierto")
	end)

	T.test("ignora slot inválido en Pick y Banish sin efectos secundarios", function()
		local ls = LevelService.new(102, false)
		ls:registerPlayer(1)
		ls:addXp(1, 15, 1.0)
		local offer = ls:openNextOffer(1, baseCtx())
		assert(offer ~= nil)

		for _, badSlot in { 0, -1, 4, 99, 1.5 } do
			local r1 = ls:submitOffer(1, { offerId = offer.offerId, action = "Pick", slot = badSlot }, baseCtx(), 10.0)
			T.assertEq(r1.ok, false, "Pick slot inválido " .. tostring(badSlot))
			T.assertEq(r1.reason, "invalid_slot")
			local r2 = ls:submitOffer(1, { offerId = offer.offerId, action = "Banish", slot = badSlot }, baseCtx(), 10.0)
			T.assertEq(r2.ok, false, "Banish slot inválido " .. tostring(badSlot))
			T.assertEq(r2.reason, "invalid_slot")
		end
		local st = ls:getState(1)
		assert(st ~= nil)
		T.assertEq(st.banishes, 1, "contador de banishes intacto")
		T.assertTrue(ls:isModalOpen(1), "oferta sigue abierta")
	end)

	T.test("rate limit bloquea envíos seguidos en menos de UPGRADE_SUBMIT_COOLDOWN", function()
		local ls = LevelService.new(103, false)
		ls:registerPlayer(1)
		ls:addXp(1, 15, 1.0)
		local offer = ls:openNextOffer(1, baseCtx())
		assert(offer ~= nil)

		local r1 = ls:submitOffer(1, { offerId = offer.offerId, action = "Reroll" }, baseCtx(), 10.0)
		T.assertEq(r1.ok, true, "primer reroll pasa")
		assert(r1.nextOffer ~= nil)

		local r2 = ls:submitOffer(1, { offerId = r1.nextOffer.offerId, action = "Reroll" }, baseCtx(), 10.05)
		T.assertEq(r2.ok, false, "segundo envío a 0.05 s bloqueado por rate limit")
		T.assertEq(r2.reason, "rate_limited")

		local r3 = ls:submitOffer(1, { offerId = r1.nextOffer.offerId, action = "Reroll" }, baseCtx(), 10.30)
		T.assertEq(r3.ok, true, "después del cooldown vuelve a aceptar")
	end)

	-- ========================================================================
	-- Contadores: Reroll (2), Skip (1), Banish (1) y exclusión permanente
	-- ========================================================================
	T.suite("Fase4 Bloque 2 · Reroll, Skip y Banish")

	T.test("Reroll descuenta 2 -> 1 -> 0, emite nuevo offerId y rechaza al quedar en 0", function()
		local ls = LevelService.new(201, false)
		ls:registerPlayer(1)
		ls:addXp(1, 15, 1.0)
		local o1 = ls:openNextOffer(1, baseCtx())
		assert(o1 ~= nil)

		local r1 = ls:submitOffer(1, { offerId = o1.offerId, action = "Reroll" }, baseCtx(), 1.0)
		T.assertEq(r1.ok, true)
		assert(r1.nextOffer ~= nil)
		T.assertTrue(r1.nextOffer.offerId > o1.offerId, "offerId nuevo tras reroll")
		T.assertEq(r1.nextOffer.rerolls, 1, "queda 1 reroll")

		-- El offerId anterior ya no sirve
		local stale = ls:submitOffer(1, { offerId = o1.offerId, action = "Pick", slot = 1 }, baseCtx(), 2.0)
		T.assertEq(stale.ok, false)
		T.assertEq(stale.reason, "stale_offer_id")

		local r2 = ls:submitOffer(1, { offerId = r1.nextOffer.offerId, action = "Reroll" }, baseCtx(), 3.0)
		T.assertEq(r2.ok, true)
		assert(r2.nextOffer ~= nil)
		T.assertEq(r2.nextOffer.rerolls, 0, "quedan 0 rerolls")

		local r3 = ls:submitOffer(1, { offerId = r2.nextOffer.offerId, action = "Reroll" }, baseCtx(), 4.0)
		T.assertEq(r3.ok, false, "sin rerolls debe rechazar")
		T.assertEq(r3.reason, "no_rerolls")
	end)

	T.test("Skip cierra la oferta, descuenta 1 -> 0 y rechaza si se intenta otra vez", function()
		local ls = LevelService.new(202, false)
		ls:registerPlayer(1)
		ls:addXp(1, 40, 1.0) -- sube 2 niveles (15 + 22) -> 2 ofertas en cola
		local o1 = ls:openNextOffer(1, baseCtx())
		assert(o1 ~= nil)

		local r1 = ls:submitOffer(1, { offerId = o1.offerId, action = "Skip" }, baseCtx(), 1.0)
		T.assertEq(r1.ok, true)
		assert(r1.nextOffer ~= nil, "debe abrir la segunda oferta encolada")
		T.assertEq(r1.nextOffer.skips, 0, "quedan 0 skips")

		local r2 = ls:submitOffer(1, { offerId = r1.nextOffer.offerId, action = "Skip" }, baseCtx(), 2.0)
		T.assertEq(r2.ok, false, "sin skips debe rechazar")
		T.assertEq(r2.reason, "no_skips")
	end)

	T.test("Banish descuenta 1 -> 0 y excluye permanentemente ese targetId de futuras ofertas", function()
		local ls = LevelService.new(203, false)
		ls:registerPlayer(1)
		ls:addXp(1, 15, 1.0)
		local o1 = ls:openNextOffer(1, baseCtx())
		assert(o1 ~= nil)
		local targetToBanish = o1.cards[2].targetId

		local rb = ls:submitOffer(1, { offerId = o1.offerId, action = "Banish", slot = 2 }, baseCtx(), 1.0)
		T.assertEq(rb.ok, true)
		T.assertEq(rb.banishedTargetId, targetToBanish)
		T.assertEq(rb.closed, true)

		local st = ls:getState(1)
		assert(st ~= nil)
		T.assertEq(st.banishes, 0)
		T.assertEq(st.banished[targetToBanish], true)

		-- Generar 20 ofertas siguientes y verificar que el target desterrado nunca vuelve a salir
		for i = 1, 20 do
			st.pendingOffers += 1
			local nxt = ls:openNextOffer(1, baseCtx())
			assert(nxt ~= nil)
			for _, card in nxt.cards do
				T.assertTrue(card.targetId ~= targetToBanish, "el target desterrado reapareció en oferta " .. i)
			end
			-- Confirmar que un segundo Banish es rechazado
			if i == 1 then
				local badBanish = ls:submitOffer(1, { offerId = nxt.offerId, action = "Banish", slot = 1 }, baseCtx(), 5.0)
				T.assertEq(badBanish.ok, false)
				T.assertEq(badBanish.reason, "no_banishes")
			end
			ls:submitOffer(1, { offerId = nxt.offerId, action = "Pick", slot = 1 }, baseCtx(), 10.0 + i)
		end
	end)

	-- ========================================================================
	-- Cola multinivel + Auto-pick a los 20 s
	-- ========================================================================
	T.suite("Fase4 Bloque 2 · Cola de ofertas y Auto-pick 20 s")

	T.test("subir 3 niveles seguidos encola 3 ofertas y se resuelven una tras otra", function()
		local ls = LevelService.new(301, false)
		ls:registerPlayer(1)
		-- Nv.1->2 (15) + Nv.2->3 (22) + Nv.3->4 (32) = 69 XP
		local gained = ls:addXp(1, 70, 1.0)
		T.assertEq(gained, 3, "3 niveles de golpe")

		local o1 = ls:openNextOffer(1, baseCtx())
		assert(o1 ~= nil)
		local r1 = ls:submitOffer(1, { offerId = o1.offerId, action = "Pick", slot = 1 }, baseCtx(), 1.0)
		T.assertEq(r1.ok, true)
		T.assertEq(r1.closed, false)
		assert(r1.nextOffer ~= nil, "debe entregar la 2.ª oferta")

		local r2 = ls:submitOffer(1, { offerId = r1.nextOffer.offerId, action = "Pick", slot = 1 }, baseCtx(), 2.0)
		T.assertEq(r2.ok, true)
		T.assertEq(r2.closed, false)
		assert(r2.nextOffer ~= nil, "debe entregar la 3.ª oferta")

		local r3 = ls:submitOffer(1, { offerId = r2.nextOffer.offerId, action = "Pick", slot = 1 }, baseCtx(), 3.0)
		T.assertEq(r3.ok, true)
		T.assertEq(r3.closed, true, "tras la 3.ª oferta el modal se cierra")
		T.assertEq(ls:isModalOpen(1), false)
	end)

	T.test("auto-pick elige automáticamente la carta 1 al cumplir 20 s", function()
		local ls = LevelService.new(302, false)
		ls:registerPlayer(1)
		ls:addXp(1, 15, 1.0)
		local o1 = ls:openNextOffer(1, baseCtx())
		assert(o1 ~= nil)
		local firstCardId = o1.cards[1].cardId

		-- A los 19 s todavía sigue abierto
		local evEarly = ls:step(19.0, 19.0, function()
			return baseCtx()
		end)
		T.assertEq(#evEarly, 0, "antes de 20 s no hace autopick")
		T.assertTrue(ls:isModalOpen(1))

		-- Al superar 20 s elige automáticamente la carta 1 y cierra
		local evAuto = ls:step(1.5, 20.5, function()
			return baseCtx()
		end)
		T.assertEq(#evAuto, 1, "debe emitir 1 evento de autopick")
		assert(evAuto[1].pickedCard ~= nil)
		T.assertEq(evAuto[1].pickedCard.cardId, firstCardId, "debe elegir carta 1")
		T.assertEq(evAuto[1].closed, true)
		T.assertEq(ls:isModalOpen(1), false)
	end)

	-- ========================================================================
	-- Pausa segura en servidor compartido + Aplicación de cartas en CombatServer
	-- ========================================================================
	T.suite("Fase4 Bloque 2 · Pausa de modal y aplicación de cartas")

	T.test("durante modalPaused: invulnerable, no dispara y enemigos <= 25 studs van al 30%", function()
		local pool = EnemyPool.new(16)
		local combat = CombatServer.new(pool, 401, 64)
		local ps = combat:registerPlayer(1)
		local tid = EnemyCatalog.list[1].id

		local nearId = pool:spawn(tid, 20, 0, 0, 500, 10, 1, 1, 20) :: number
		local farId = pool:spawn(tid, 40, 0, 0, 500, 10, 1, 1, 20) :: number

		combat:setModalPaused(1, true)
		-- Invulnerable al contacto
		local cRes = combat:applyPlayerContactDamage(1, nearId, tid, 50)
		T.assertEq(cRes.applied, false, "invulnerable durante el modal")
		T.assertEq(ps.hp, ps.maxHp, "HP intacto")

		-- No dispara proyectiles mientras el modal está abierto
		local posMap = { [1] = { x = 0, y = 0, z = 0 } }
		local slowZones = { { x = 0, z = 0, radius = GameConstants.UPGRADE_SLOW_RADIUS_STUDS, scale = GameConstants.UPGRADE_SLOW_SCALE } }
		for _ = 1, 60 do -- 1 s
			pool:step(DT, { { x = 0, z = 0 } }, flat, nil, slowZones)
			combat:step(DT, posMap, flat)
		end
		T.assertEq(combat.projectiles:count(), 0, "no debe disparar en modal")
		T.assertEq(ps.totalDamage, 0, "0 daño infligido durante el modal")

		-- Enemigo cercano (<= 25 studs) avanzó ~3 studs (30% de 10 studs/s); el lejano (> 25) avanzó ~10 studs
		local nearMoved = 20 - pool.posX[nearId]
		local farMoved = 40 - pool.posX[farId]
		T.assertNear(nearMoved, 3.0, 0.35, "enemigo cercano al 30% de velocidad")
		T.assertNear(farMoved, 10.0, 0.5, "enemigo lejano a velocidad normal")
	end)

	T.test("applyUpgradeCard aplica NewMove, MoveLevel y Stat correctamente", function()
		local pool = EnemyPool.new(8)
		local combat = CombatServer.new(pool, 402, 32)
		local ps = combat:registerPlayer(1)
		local baseDmg = ps.stats.damage
		local baseMaxHp = ps.maxHp

		T.assertTrue(combat:applyUpgradeCard(1, {
			cardId = "c1", kind = "NewMove", targetId = "llama_dragon", level = 1, rarity = "Rare", title = "Llama", desc = "",
		}))
		T.assertEq(combat:getOwnedMoveMap(1).llama_dragon, 1, "nueva técnica equipada")

		T.assertTrue(combat:applyUpgradeCard(1, {
			cardId = "c2", kind = "MoveLevel", targetId = "esfera_espiral", level = 2, rarity = "Common", title = "Esfera", desc = "",
		}))
		T.assertEq(combat:getOwnedMoveMap(1).esfera_espiral, 2, "técnica subida a Nv.2")

		T.assertTrue(combat:applyUpgradeCard(1, {
			cardId = "c3", kind = "Stat", targetId = "stat_damage", level = 1, rarity = "Epic", title = "Fuerza", desc = "",
		}))
		T.assertTrue(ps.stats.damage > baseDmg * 1.25, "stat_damage Epic incrementa daño >= 25%")

		T.assertTrue(combat:applyUpgradeCard(1, {
			cardId = "c4", kind = "Stat", targetId = "stat_max_hp", level = 1, rarity = "Rare", title = "Vitalidad", desc = "",
		}))
		T.assertTrue(ps.maxHp > baseMaxHp, "stat_max_hp incrementa maxHp")
	end)
end
