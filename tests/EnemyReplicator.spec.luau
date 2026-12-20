--!strict
-- Pruebas de src/server/EnemyReplicator.luau
local EnemyPool = require("../src/server/EnemyPool")
local EnemyReplicator = require("../src/server/EnemyReplicator")
local PacketCodec = require("../src/shared/PacketCodec")

local MAX_CHUNK_BYTES = 840

-- Fake de sendFn: registra cada envío (jugador y buffer).
type Sent = { player: any, buf: buffer }
local function makeSink(): ({ Sent }, (any, buffer) -> ())
	local log: { Sent } = {}
	local fn = function(player: any, buf: buffer)
		table.insert(log, { player = player, buf = buf })
	end
	return log, fn
end

-- Cuenta en cuántos envíos aparece cada id (decodifica todos los chunks).
local function countAppearances(log: { Sent }): { [number]: number }
	local counts: { [number]: number } = {}
	for _, s in log do
		local _, _, entries = PacketCodec.decodeChunk(s.buf)
		for _, e in entries do
			counts[e.id] = (counts[e.id] or 0) + 1
		end
	end
	return counts
end

-- Número total de entradas en un conjunto de envíos.
local function totalEntries(log: { Sent }): number
	local total = 0
	for _, s in log do
		local _, _, entries = PacketCodec.decodeChunk(s.buf)
		total += #entries
	end
	return total
end

local function flat(_x: number, _z: number): number
	return 0
end

return function(T: any)
	T.suite("EnemyReplicator")

	T.test("solo envía enemigos a <= 140 studs del jugador", function()
		local pool = EnemyPool.new(8)
		local near = pool:spawn(1, 100, 0, 0, 10, 0, 1) :: number
		local far = pool:spawn(1, 200, 0, 0, 10, 0, 1) :: number
		local log, fn = makeSink()
		local rep = EnemyReplicator.new(pool, fn)
		rep:step(0, { { player = "P1", x = 0, z = 0 } })
		local counts = countAppearances(log)
		T.assertTrue(counts[near] ~= nil, "el enemigo a 100 studs debe enviarse")
		T.assertEq(counts[far], nil, "el enemigo a 200 studs no debe enviarse")
	end)

	T.test("cerca (<65) a 15 Hz y lejos (65..140) a 7.5 Hz en 1 s", function()
		local pool = EnemyPool.new(8)
		local near = pool:spawn(1, 30, 0, 0, 10, 0, 1) :: number
		local far = pool:spawn(1, 100, 0, 0, 10, 0, 1) :: number
		local log, fn = makeSink()
		local rep = EnemyReplicator.new(pool, fn)
		-- step a 60 Hz durante 1 s.
		for k = 0, 59 do
			rep:step(k / 60, { { player = "P1", x = 0, z = 0 } })
		end
		local counts = countAppearances(log)
		local nearCount = counts[near] or 0
		local farCount = counts[far] or 0
		T.assertTrue(nearCount >= 14 and nearCount <= 16, "cerca: " .. nearCount .. " envíos en 1 s (esperados ~15)")
		T.assertTrue(farCount >= 7 and farCount <= 9, "lejos: " .. farCount .. " envíos en 1 s (esperados ~7-8)")
	end)

	T.test("chunks <= 840 B y todas las entradas llegan (300 enemigos)", function()
		local pool = EnemyPool.new(512)
		-- Anillo de 60..90 studs alrededor del jugador en el origen (todos en rango).
		for i = 1, 300 do
			local a = i * 2.399963
			local r = 60 + (i % 31)
			pool:spawn(1, math.cos(a) * r, 0, math.sin(a) * r, 10, 0, 1)
		end
		local log, fn = makeSink()
		local rep = EnemyReplicator.new(pool, fn)
		rep:step(0, { { player = "P1", x = 0, z = 0 } })
		for _, s in log do
			T.assertTrue(buffer.len(s.buf) <= MAX_CHUNK_BYTES, "chunk de " .. buffer.len(s.buf) .. " B")
		end
		-- 300 entradas en un snapshot: ceil(300 / 69) = 5 chunks.
		T.assertEq(#log, 5, "número de chunks")
		T.assertEq(totalEntries(log), 300, "entradas totales")
	end)

	T.test("300 enemigos durante 1 s: tickId sube en cada snapshot y todos se refrescan", function()
		local pool = EnemyPool.new(512)
		for i = 1, 300 do
			local a = i * 2.399963
			local r = 60 + (i % 31)
			pool:spawn(1, math.cos(a) * r, 0, math.sin(a) * r, 10, 0, 1)
		end
		local log, fn = makeSink()
		local rep = EnemyReplicator.new(pool, fn)
		for k = 0, 59 do
			rep:step(k / 60, { { player = "P1", x = 0, z = 0 } })
		end
		local counts = countAppearances(log)
		for id = 1, 300 do
			T.assertTrue((counts[id] or 0) >= 7, "id " .. id .. " se refresca al menos 7 veces por segundo")
		end
		-- tickId: el primer chunk de cada snapshot. Deben ser consecutivos desde 1.
		local ticks: { number } = {}
		local lastTick = -1
		for _, s in log do
			local tickId, chunkIdx = PacketCodec.decodeChunk(s.buf)
			if chunkIdx == 0 then
				table.insert(ticks, tickId)
				lastTick = tickId
			end
		end
		T.assertEq(#ticks, 15, "snapshots en 1 s")
		T.assertEq(ticks[1], 1, "primer tickId")
		T.assertEq(lastTick, 15, "último tickId")
	end)

	T.test("tickId envuelve en u16", function()
		local pool = EnemyPool.new(4)
		pool:spawn(1, 10, 0, 0, 10, 0, 1)
		local log, fn = makeSink()
		local rep = EnemyReplicator.new(pool, fn)
		rep.tickId = 65535
		rep:step(0, { { player = "P1", x = 0, z = 0 } })
		local tickId = PacketCodec.decodeChunk(log[1].buf)
		T.assertEq(tickId, 0, "65535 + 1 debe envolver a 0")
	end)

	T.test("hpPct = floor(hp / maxHp * 255)", function()
		local pool = EnemyPool.new(4)
		local id = pool:spawn(1, 10, 0, 0, 10, 0, 1) :: number
		pool:damage(id, 5)
		local log, fn = makeSink()
		local rep = EnemyReplicator.new(pool, fn)
		rep:step(0, { { player = "P1", x = 0, z = 0 } })
		local _, _, entries = PacketCodec.decodeChunk(log[1].buf)
		T.assertEq(entries[1].hpPct, 127, "5 de 10 -> 127")
	end)

	T.test("un enemigo muerto deja de enviarse", function()
		local pool = EnemyPool.new(4)
		local id = pool:spawn(1, 10, 0, 0, 10, 0, 1) :: number
		local log, fn = makeSink()
		local rep = EnemyReplicator.new(pool, fn)
		rep:step(0, { { player = "P1", x = 0, z = 0 } })
		pool:damage(id, 10)
		local before = #log
		rep:step(1, { { player = "P1", x = 0, z = 0 } })
		T.assertEq(#log, before, "sin enemigos en rango no debe haber envíos")
	end)

	T.test("cada jugador recibe solo sus enemigos cercanos", function()
		local pool = EnemyPool.new(8)
		local a = pool:spawn(1, 10, 0, 0, 10, 0, 1) :: number
		local b = pool:spawn(1, 1000, 0, 0, 10, 0, 1) :: number
		local log, fn = makeSink()
		local rep = EnemyReplicator.new(pool, fn)
		rep:step(0, {
			{ player = "P1", x = 0, z = 0 },
			{ player = "P2", x = 1000, z = 0 },
		})
		T.assertEq(#log, 2, "un envío por jugador")
		for _, s in log do
			local _, _, entries = PacketCodec.decodeChunk(s.buf)
			T.assertEq(#entries, 1, "una entrada por jugador")
			if s.player == "P1" then
				T.assertEq(entries[1].id, a, "P1 recibe a")
			else
				T.assertEq(entries[1].id, b, "P2 recibe b")
			end
		end
	end)

	T.test("sin enemigos en rango no se envía nada", function()
		local pool = EnemyPool.new(4)
		pool:spawn(1, 500, 0, 0, 10, 0, 1)
		local log, fn = makeSink()
		local rep = EnemyReplicator.new(pool, fn)
		rep:step(0, { { player = "P1", x = 0, z = 0 } })
		T.assertEq(#log, 0, "no hay envíos")
	end)

	T.test("las posiciones replicadas reflejan la persecución del pool", function()
		local pool = EnemyPool.new(4)
		local id = pool:spawn(1, 100, 0, 0, 10, 10, 1) :: number
		local log, fn = makeSink()
		local rep = EnemyReplicator.new(pool, fn)
		for k = 0, 59 do
			pool:step(1 / 60, { { x = 0, z = 0 } }, flat)
			rep:step(k / 60, { { player = "P1", x = 0, z = 0 } })
		end
		local _, _, entries = PacketCodec.decodeChunk(log[#log].buf)
		T.assertTrue(entries[1].id == id, "id correcto")
		T.assertTrue(entries[1].x < 100 - 5, "x reflejada tras 1 s de persecución (cuantizada)")
	end)
end
