--!strict
-- Pruebas del núcleo puro de src/client/Rendering/EnemyRenderer.luau (EnemyRenderer.Core).
-- No usa servicios de Roblox: interpolación, retardo de render, extrapolación, caducidad y feedback.
local EnemyRenderer = require("../src/client/Rendering/EnemyRenderer")

local Core = EnemyRenderer.Core

type Sample = EnemyRenderer.Sample

-- Entrada decodificada de prueba (forma de PacketCodec.Entry).
local function mk(id: number, x: number, z: number, hpPct: number?, facing: number?): Sample
	return {
		id = id,
		x = x,
		y = 0,
		z = z,
		hpPct = hpPct or 100,
		state = 0,
		facing = facing or 0,
		flags = 0,
	}
end

return function(T: any)
	T.suite("EnemyRenderer.Core")

	T.test("un id nuevo aparece en `fresh` solo la primera vez", function()
		local st = Core.new()
		local fresh1 = Core.ingest(st, { mk(7, 0, 0) }, 1.0)
		T.assertEq(#fresh1, 1, "primera muestra: un id nuevo")
		T.assertEq(fresh1[1], 7)
		local fresh2 = Core.ingest(st, { mk(7, 1, 0) }, 1.1)
		T.assertEq(#fresh2, 0, "segunda muestra: ningún id nuevo")
	end)

	T.test("interpolación lineal en el punto medio", function()
		local st = Core.new()
		Core.ingest(st, { mk(1, 0, 0) }, 1.0)
		Core.ingest(st, { mk(1, 10, 4) }, 1.2)
		-- now 1.2 -> instante de render 1.1 = punto medio entre 1.0 y 1.2.
		local out = Core.sample(st, 1.2)
		T.assertNear(out[1].x, 5, 1e-6, "x en el punto medio")
		T.assertNear(out[1].z, 2, 1e-6, "z en el punto medio")
	end)

	T.test("retardo de render de 100 ms: en now=1.1 se muestra la muestra anterior", function()
		local st = Core.new()
		Core.ingest(st, { mk(1, 0, 0) }, 1.0)
		Core.ingest(st, { mk(1, 10, 0) }, 1.2)
		-- rt = 1.0 = prev.t -> posición de la muestra previa.
		local out = Core.sample(st, 1.1)
		T.assertNear(out[1].x, 0, 1e-6, "rt = prev.t")
		-- Antes de la primera muestra también se queda en prev (sin pasarse).
		local early = Core.sample(st, 1.0)
		T.assertNear(early[1].x, 0, 1e-6, "rt < prev.t se fija en prev")
	end)

	T.test("extrapolación limitada a 100 ms tras la última muestra", function()
		local st = Core.new()
		Core.ingest(st, { mk(1, 0, 0) }, 1.0)
		Core.ingest(st, { mk(1, 11, 0) }, 1.1) -- velocidad 110 studs/s
		-- now 1.25 -> rt 1.15 -> dentro del límite (1.2): alpha = 1.5 -> x = 16.5.
		local partial = Core.sample(st, 1.25)
		T.assertNear(partial[1].x, 16.5, 1e-6, "extrapolación dentro del límite")
		-- now 1.5 y 3.0 -> rt se recorta a 1.2 -> alpha = 2 -> x = 22, nunca más.
		local capped = Core.sample(st, 1.5)
		T.assertNear(capped[1].x, 22, 1e-6, "extrapolación recortada a 100 ms")
		local far = Core.sample(st, 3.0)
		T.assertNear(far[1].x, 22, 1e-6, "sin extrapolar más allá de 100 ms")
	end)

	T.test("caducidad: se suelta tras 0.5 s sin refresco (estrictamente mayor)", function()
		local st = Core.new()
		Core.ingest(st, { mk(3, 0, 0) }, 1.0)
		T.assertEq(#Core.stale(st, 1.5), 0, "a 0.5 s todavía no caduca")
		local stale = Core.stale(st, 1.51)
		T.assertEq(#stale, 1, "a 0.51 s caduca")
		T.assertEq(stale[1], 3)
		Core.remove(st, 3)
		T.assertEq(#Core.stale(st, 2.0), 0, "tras remove no queda nada que soltar")
	end)

	T.test("un refresco evita la caducidad", function()
		local st = Core.new()
		Core.ingest(st, { mk(4, 0, 0) }, 1.0)
		Core.ingest(st, { mk(4, 0, 0) }, 1.4)
		T.assertEq(#Core.stale(st, 1.8), 0, "refrescado en 1.4, no caduca en 1.8")
		T.assertEq(#Core.stale(st, 1.95), 1, "sin refresco desde 1.4 caduca en 1.95")
	end)

	T.test("destello de impacto al bajar hpPct y decae en 0.12 s", function()
		local st = Core.new()
		Core.ingest(st, { mk(5, 0, 0, 100) }, 1.0)
		Core.ingest(st, { mk(5, 0, 0, 60) }, 1.1)
		local hit = Core.sample(st, 1.1)
		T.assertNear(hit[5].flash, 1, 1e-6, "flash máximo al instante del golpe")
		local mid = Core.sample(st, 1.1 + 0.06)
		T.assertNear(mid[5].flash, 0.5, 1e-3, "flash a mitad de duración")
		local done = Core.sample(st, 1.1 + 0.2)
		T.assertEq(done[5].flash, 0, "flash apagado pasado el tiempo")
	end)

	T.test("subir hpPct no dispara destello", function()
		local st = Core.new()
		Core.ingest(st, { mk(6, 0, 0, 40) }, 1.0)
		Core.ingest(st, { mk(6, 0, 0, 90) }, 1.1)
		local out = Core.sample(st, 1.2)
		T.assertEq(out[6].flash, 0, "sin flash al curarse")
	end)

	T.test("caminar: cuadros 0..3 a 8 fps solo si se mueve", function()
		local st = Core.new()
		Core.ingest(st, { mk(8, 0, 0) }, 1.0)
		Core.ingest(st, { mk(8, 1, 0) }, 1.1) -- 10 studs/s
		local seen: { [number]: boolean } = {}
		local count = 0
		for k = 0, 3 do
			local out = Core.sample(st, 1.2 + k / 8)
			T.assertTrue(out[8].moving, "con velocidad 10 studs/s está en movimiento")
			local f = out[8].frame
			T.assertTrue(f >= 0 and f <= 3, "cuadro dentro de 0..3")
			if not seen[f] then
				seen[f] = true
				count += 1
			end
		end
		T.assertEq(count, 4, "4 cuadros distintos en medio segundo a 8 fps")
	end)

	T.test("parado: no camina y cuadro 0", function()
		local st = Core.new()
		Core.ingest(st, { mk(9, 2, 2) }, 1.0)
		Core.ingest(st, { mk(9, 2, 2) }, 1.1)
		local out = Core.sample(st, 1.5)
		T.assertEq(out[9].moving, false, "sin desplazamiento no hay movimiento")
		T.assertEq(out[9].frame, 0, "cuadro 0 parado")
	end)

	T.test("flipFor: la cabeza mira a la izquierda de cámara -> flip", function()
		-- Heading (sin f, cos f) en XZ; cámara con RightVector (1, 0).
		T.assertEq(Core.flipFor(math.pi / 2, 1, 0), false, "hacia la derecha: sin flip")
		T.assertEq(Core.flipFor(-math.pi / 2, 1, 0), true, "hacia la izquierda: flip")
		T.assertEq(Core.flipFor(0, 1, 0), false, "perpendicular a la pantalla: sin flip")
	end)

	T.test("sample reutiliza la tabla de salida", function()
		local st = Core.new()
		Core.ingest(st, { mk(10, 0, 0) }, 1.0)
		local out: { [number]: any } = {}
		local r1 = Core.sample(st, 1.5, out)
		local r2 = Core.sample(st, 1.6, out)
		T.assertTrue(r1 == out and r2 == out, "devuelve la tabla pasada")
		T.assertTrue(r1[10] ~= nil, "id presente")
	end)

	T.test("sample descarta de la salida los ids ya eliminados", function()
		local st = Core.new()
		Core.ingest(st, { mk(11, 0, 0), mk(12, 0, 0) }, 1.0)
		local out = Core.sample(st, 1.5)
		T.assertTrue(out[11] ~= nil and out[12] ~= nil, "ambos presentes")
		Core.remove(st, 11)
		local after = Core.sample(st, 1.5, out)
		T.assertEq(after[11], nil, "id 11 eliminado de la salida")
		T.assertTrue(after[12] ~= nil, "id 12 sigue")
	end)
end
