--!strict
-- Pruebas de ProjectileSync y CombatFeedback en src/shared/PacketCodec.luau
local PacketCodec = require("../src/shared/PacketCodec")

local TAU = 2 * math.pi
local POS_EPS = 1 / 16 + 1e-9 -- error máximo de cuantizar a 1/8 de stud
local ANGLE_EPS = math.pi / 256 + 1e-9 -- error máximo de cuantizar a 256 niveles
local MAX_CHUNK = 840

type ProjEvent = PacketCodec.ProjectileEvent
type HitEvent = PacketCodec.HitEvent

-- Distancia mínima entre dos ángulos (considera el envoltorio 2*pi).
local function angleDiff(a: number, b: number): number
	local d = (a - b) % TAU
	if d > math.pi then
		d = TAU - d
	end
	return d
end

-- Genera n proyectiles con ids 1..n y valores dentro de rango.
local function makeProjs(n: number): { ProjEvent }
	local list: { ProjEvent } = {}
	for i = 1, n do
		list[i] = {
			id = i,
			kind = i % 256,
			x = (i % 50) - 25 + 0.5,
			y = (i % 3) * 1.25,
			z = -((i * 7) % 60) + 10.25,
			dirYaw = (i * 0.37) % TAU,
			flags = i % 8,
		}
	end
	return list
end

-- Genera n hits con valores dentro de rango.
local function makeHits(n: number): { HitEvent }
	local list: { HitEvent } = {}
	for i = 1, n do
		list[i] = {
			x = (i % 50) - 25 + 0.25,
			y = (i % 3) * 1.5,
			z = -((i * 5) % 60) + 3.75,
			dmg = (i * 37) % 5000 + 1,
			flags = i % 16,
			affinity = i % 256,
		}
	end
	return list
end

-- Concatena los proyectiles decodificados de todos los chunks, en orden.
local function decodeProjAll(chunks: { buffer }): ({ ProjEvent }, { number })
	local all: { ProjEvent } = {}
	local indices: { number } = {}
	for _, buf in chunks do
		local _tick, idx, events = PacketCodec.decodeProjectiles(buf)
		table.insert(indices, idx)
		for _, e in events do
			table.insert(all, e)
		end
	end
	return all, indices
end

-- Concatena los hits decodificados de todos los chunks, en orden.
local function decodeHitsAll(chunks: { buffer }): ({ HitEvent }, { number })
	local all: { HitEvent } = {}
	local indices: { number } = {}
	for _, buf in chunks do
		local _tick, idx, hits = PacketCodec.decodeHits(buf)
		table.insert(indices, idx)
		for _, h in hits do
			table.insert(all, h)
		end
	end
	return all, indices
end

return function(T: any)
	-- Comprueba cabecera y tamaño de cada chunk: u8 de índice, count coherente, <= 840 B.
	local function checkChunks(chunks: { buffer }, n: number, entryBytes: number, perChunk: number, expectedChunks: number)
		T.assertEq(#chunks, expectedChunks, "número de chunks")
		local total = 0
		for i, buf in chunks do
			local len = buffer.len(buf)
			T.assertTrue(len <= MAX_CHUNK, "chunk de " .. len .. " B supera 840")
			T.assertEq(buffer.readu8(buf, 2), i - 1, "chunkIdx")
			local count = buffer.readu8(buf, 3)
			T.assertTrue(count <= perChunk, "count supera el máximo por chunk")
			T.assertEq(len, 4 + count * entryBytes, "longitud del chunk vs count")
			total += count
		end
		T.assertEq(total, n, "suma de counts")
	end

	T.suite("CombatCodec")

	T.test("constantes de tamaño y flags coherentes", function()
		T.assertEq(PacketCodec.PROJ_ENTRY_BYTES, 11)
		T.assertEq(PacketCodec.PROJ_MAX_PER_CHUNK, 76)
		T.assertEq(4 + PacketCodec.PROJ_MAX_PER_CHUNK * PacketCodec.PROJ_ENTRY_BYTES, 840)
		T.assertEq(PacketCodec.HIT_ENTRY_BYTES, 10)
		T.assertEq(PacketCodec.HIT_MAX_PER_CHUNK, 83)
		T.assertTrue(4 + PacketCodec.HIT_MAX_PER_CHUNK * PacketCodec.HIT_ENTRY_BYTES <= MAX_CHUNK)
		T.assertEq(PacketCodec.ProjectileFlags.Spawn, 1)
		T.assertEq(PacketCodec.ProjectileFlags.Explode, 2)
		T.assertEq(PacketCodec.ProjectileFlags.Despawn, 4)
		T.assertEq(PacketCodec.HitFlags.Crit, 1)
		T.assertEq(PacketCodec.HitFlags.Overcrit, 2)
		T.assertEq(PacketCodec.HitFlags.ElemStrong, 4)
		T.assertEq(PacketCodec.HitFlags.ElemWeak, 8)
	end)

	-- ProjectileSync

	T.test("proyectil: roundtrip dentro de la cuantización", function()
		local src: { ProjEvent } = {
			{ id = 7, kind = 3, x = 12.34, y = 1.5, z = -40.06, dirYaw = 1.0, flags = 5 },
		}
		local chunks = PacketCodec.encodeProjectiles(99, src)
		local tick, idx, out = PacketCodec.decodeProjectiles(chunks[1])
		T.assertEq(tick, 99)
		T.assertEq(idx, 0)
		T.assertEq(#out, 1)
		local e = out[1]
		T.assertEq(e.id, 7)
		T.assertEq(e.kind, 3)
		T.assertEq(e.flags, 5)
		T.assertNear(e.x, 12.34, POS_EPS, "x")
		T.assertNear(e.y, 1.5, POS_EPS, "y")
		T.assertNear(e.z, -40.06, POS_EPS, "z")
		T.assertNear(e.dirYaw, 1.0, ANGLE_EPS, "dirYaw")
	end)

	T.test("proyectil: yaw con envoltorio de 2*pi", function()
		local yaws = { 0, math.pi / 2, math.pi, -0.1, TAU + 0.01, -TAU - 0.3, 5 * TAU }
		for _, yaw in yaws do
			local chunks = PacketCodec.encodeProjectiles(1, { { id = 1, kind = 0, x = 0, y = 0, z = 0, dirYaw = yaw, flags = 0 } })
			local _, _, out = PacketCodec.decodeProjectiles(chunks[1])
			local d = angleDiff(out[1].dirYaw, yaw)
			T.assertTrue(d <= ANGLE_EPS, "yaw " .. yaw .. " diferencia " .. d)
			T.assertTrue(out[1].dirYaw >= 0 and out[1].dirYaw < TAU, "yaw decodificado fuera de [0, 2*pi)")
		end
		-- -0.1 y 2*pi-0.1 son el mismo ángulo: deben producir el mismo byte.
		local a = PacketCodec.encodeProjectiles(1, { { id = 1, kind = 0, x = 0, y = 0, z = 0, dirYaw = -0.1, flags = 0 } })
		local b = PacketCodec.encodeProjectiles(1, { { id = 1, kind = 0, x = 0, y = 0, z = 0, dirYaw = TAU - 0.1, flags = 0 } })
		T.assertEq(buffer.readu8(a[1], 4 + 9), buffer.readu8(b[1], 4 + 9), "byte de yaw envuelto")
	end)

	T.test("proyectil: saturación de posiciones, id, kind y flags", function()
		local src: { ProjEvent } = {
			{ id = 70000, kind = 300, x = 1e6, y = -1e6, z = 0, dirYaw = 0, flags = 300 },
			{ id = -5, kind = -1, x = -1e6, y = 1e6, z = 0, dirYaw = 0, flags = -2 },
		}
		local chunks = PacketCodec.encodeProjectiles(1, src)
		local _, _, out = PacketCodec.decodeProjectiles(chunks[1])
		T.assertEq(out[1].id, 65535, "id saturado superior")
		T.assertEq(out[1].kind, 255, "kind saturado")
		T.assertEq(out[1].flags, 255, "flags saturado")
		T.assertEq(out[1].x, 32767 / 8, "x saturado superior")
		T.assertEq(out[1].y, -32768 / 8, "y saturado inferior")
		T.assertEq(out[2].id, 0, "id saturado inferior")
		T.assertEq(out[2].kind, 0, "kind saturado inferior")
		T.assertEq(out[2].flags, 0, "flags saturado inferior")
		T.assertEq(out[2].x, -32768 / 8, "x saturado inferior")
		T.assertEq(out[2].y, 32767 / 8, "y saturado superior")
	end)

	T.test("proyectil: 0 eventos producen un chunk vacío con cabecera", function()
		local chunks = PacketCodec.encodeProjectiles(500, {})
		checkChunks(chunks, 0, 11, 76, 1)
		local tick, idx, out = PacketCodec.decodeProjectiles(chunks[1])
		T.assertEq(tick, 500)
		T.assertEq(idx, 0)
		T.assertEq(#out, 0)
	end)

	T.test("proyectil: troceado en 0, 1, max, max+1 y 300 eventos", function()
		local cases = {
			{ n = 0, chunks = 1 },
			{ n = 1, chunks = 1 },
			{ n = 76, chunks = 1 },
			{ n = 77, chunks = 2 },
			{ n = 300, chunks = 4 },
		}
		for _, c in cases do
			local chunks = PacketCodec.encodeProjectiles(1, makeProjs(c.n))
			checkChunks(chunks, c.n, 11, 76, c.chunks)
			local all, indices = decodeProjAll(chunks)
			T.assertEq(#all, c.n, "eventos decodificados n=" .. c.n)
			for i, e in all do
				T.assertEq(e.id, i, "orden de ids n=" .. c.n)
			end
			for i, idx in indices do
				T.assertEq(idx, i - 1, "chunkIdx secuencial n=" .. c.n)
			end
		end
	end)

	T.test("proyectil: 76 eventos ocupan exactamente 840 B y 300 eventos dejan 4+72*11 en el último", function()
		local full = PacketCodec.encodeProjectiles(1, makeProjs(76))
		T.assertEq(buffer.len(full[1]), 840)
		local split = PacketCodec.encodeProjectiles(1, makeProjs(300))
		T.assertEq(buffer.len(split[1]), 840)
		T.assertEq(buffer.len(split[2]), 840)
		T.assertEq(buffer.len(split[3]), 840)
		T.assertEq(buffer.len(split[4]), 4 + 72 * 11)
	end)

	T.test("proyectil: cabecera (tickId mod 65536, chunkIdx, count)", function()
		local chunks = PacketCodec.encodeProjectiles(70000, makeProjs(100))
		T.assertEq(#chunks, 2)
		T.assertEq(buffer.readu16(chunks[1], 0), 4464, "tickId envuelto")
		T.assertEq(buffer.readu16(chunks[2], 0), 4464, "tickId en el segundo chunk")
		T.assertEq(buffer.readu8(chunks[1], 2), 0)
		T.assertEq(buffer.readu8(chunks[2], 2), 1)
		T.assertEq(buffer.readu8(chunks[1], 3), 76)
		T.assertEq(buffer.readu8(chunks[2], 3), 24)
	end)

	T.test("proyectil: decode rechaza longitud inconsistente con count", function()
		local good = PacketCodec.encodeProjectiles(1, makeProjs(3))[1]
		local bad = buffer.create(buffer.len(good) + 1)
		buffer.copy(bad, 0, good)
		local ok = pcall(PacketCodec.decodeProjectiles, bad)
		T.assertTrue(not ok, "debería fallar con longitud incorrecta")
	end)

	-- CombatFeedback

	T.test("hit: roundtrip dentro de la cuantización", function()
		local src: { HitEvent } = {
			{ x = 12.34, y = 2.0, z = -7.77, dmg = 1234, flags = 3, affinity = 9 },
		}
		local chunks = PacketCodec.encodeHits(42, src)
		local tick, idx, out = PacketCodec.decodeHits(chunks[1])
		T.assertEq(tick, 42)
		T.assertEq(idx, 0)
		T.assertEq(#out, 1)
		local h = out[1]
		T.assertNear(h.x, 12.34, POS_EPS, "x")
		T.assertNear(h.y, 2.0, POS_EPS, "y")
		T.assertNear(h.z, -7.77, POS_EPS, "z")
		T.assertEq(h.dmg, 1234)
		T.assertEq(h.flags, 3)
		T.assertEq(h.affinity, 9)
	end)

	T.test("hit: saturación y redondeo de dmg, flags, affinity y posiciones", function()
		local src: { HitEvent } = {
			{ x = 1e6, y = -1e6, z = 0, dmg = 1e9, flags = 300, affinity = 999 },
			{ x = 0, y = 0, z = 0, dmg = -5, flags = -1, affinity = -3 },
			{ x = 0, y = 0, z = 0, dmg = 12.6, flags = 0, affinity = 0 },
			{ x = 0, y = 0, z = 0, dmg = 12.4, flags = 0, affinity = 0 },
		}
		local chunks = PacketCodec.encodeHits(1, src)
		local _, _, out = PacketCodec.decodeHits(chunks[1])
		T.assertEq(out[1].dmg, 65535, "dmg saturado superior")
		T.assertEq(out[1].flags, 255, "flags saturado")
		T.assertEq(out[1].affinity, 255, "affinity saturado")
		T.assertEq(out[1].x, 32767 / 8, "x saturado superior")
		T.assertEq(out[1].y, -32768 / 8, "y saturado inferior")
		T.assertEq(out[2].dmg, 0, "dmg saturado inferior")
		T.assertEq(out[2].flags, 0, "flags saturado inferior")
		T.assertEq(out[2].affinity, 0, "affinity saturado inferior")
		T.assertEq(out[3].dmg, 13, "dmg redondeado hacia arriba")
		T.assertEq(out[4].dmg, 12, "dmg redondeado hacia abajo")
	end)

	T.test("hit: 0 entradas producen un chunk vacío con cabecera", function()
		local chunks = PacketCodec.encodeHits(500, {})
		checkChunks(chunks, 0, 10, 83, 1)
		local tick, idx, out = PacketCodec.decodeHits(chunks[1])
		T.assertEq(tick, 500)
		T.assertEq(idx, 0)
		T.assertEq(#out, 0)
	end)

	T.test("hit: troceado en 0, 1, max, max+1 y 300 eventos", function()
		local cases = {
			{ n = 0, chunks = 1 },
			{ n = 1, chunks = 1 },
			{ n = 83, chunks = 1 },
			{ n = 84, chunks = 2 },
			{ n = 300, chunks = 4 },
		}
		for _, c in cases do
			local chunks = PacketCodec.encodeHits(1, makeHits(c.n))
			checkChunks(chunks, c.n, 10, 83, c.chunks)
			local all, indices = decodeHitsAll(chunks)
			T.assertEq(#all, c.n, "hits decodificados n=" .. c.n)
			for i, idx in indices do
				T.assertEq(idx, i - 1, "chunkIdx secuencial n=" .. c.n)
			end
		end
	end)

	T.test("hit: 83 hits ocupan 834 B y 300 hits dejan 4+51*10 en el último", function()
		local full = PacketCodec.encodeHits(1, makeHits(83))
		T.assertEq(buffer.len(full[1]), 834)
		local split = PacketCodec.encodeHits(1, makeHits(300))
		T.assertEq(buffer.len(split[1]), 834)
		T.assertEq(buffer.len(split[2]), 834)
		T.assertEq(buffer.len(split[3]), 834)
		T.assertEq(buffer.len(split[4]), 4 + 51 * 10)
	end)

	T.test("hit: cabecera (tickId mod 65536, chunkIdx, count)", function()
		local chunks = PacketCodec.encodeHits(70000, makeHits(90))
		T.assertEq(#chunks, 2)
		T.assertEq(buffer.readu16(chunks[1], 0), 4464, "tickId envuelto")
		T.assertEq(buffer.readu16(chunks[2], 0), 4464, "tickId en el segundo chunk")
		T.assertEq(buffer.readu8(chunks[1], 2), 0)
		T.assertEq(buffer.readu8(chunks[2], 2), 1)
		T.assertEq(buffer.readu8(chunks[1], 3), 83)
		T.assertEq(buffer.readu8(chunks[2], 3), 7)
	end)

	T.test("hit: decode rechaza longitud inconsistente con count", function()
		local good = PacketCodec.encodeHits(1, makeHits(3))[1]
		local bad = buffer.create(buffer.len(good) - 1)
		buffer.copy(bad, 0, good, 0, buffer.len(good) - 1)
		local ok = pcall(PacketCodec.decodeHits, bad)
		T.assertTrue(not ok, "debería fallar con longitud incorrecta")
	end)
end
