--!strict
-- Pruebas de Fase 5 · Bloque 2 (cliente): núcleos puros de BossBannerUI y TelegraphRenderer.
-- No usan servicios de Roblox: fracciones, barrera, marcas de fase, texto de fase, progreso y caducidad.

return function(T)
	local BossBannerUI = require("../src/client/UI/BossBannerUI")
	local TelegraphRenderer = require("../src/client/Rendering/TelegraphRenderer")

	local B = BossBannerUI.Core
	local R = TelegraphRenderer.Core

	T.suite("Fase5 Bloque 2 (cliente) · BossBannerUI.Core")

	T.test("fillFraction se acota a [0, 1] y es 0 si maxHp no es positivo", function()
		T.assertNear(B.fillFraction(50, 100), 0.5, 1e-9, "mitad de vida")
		T.assertNear(B.fillFraction(-20, 100), 0, 1e-9, "HP negativo se acota a 0")
		T.assertNear(B.fillFraction(250, 100), 1, 1e-9, "HP por encima del máximo se acota a 1")
		T.assertNear(B.fillFraction(10, 0), 0, 1e-9, "maxHp 0 no divide")
		T.assertNear(B.fillFraction(10, -5), 0, 1e-9, "maxHp negativo no divide")
	end)

	T.test("barrierFraction marca el suelo de la barrera en la barra y se acota", function()
		T.assertNear(B.barrierFraction(33, 100), 0.33, 1e-9, "barrera al 33 %")
		T.assertNear(B.barrierFraction(0, 100), 0, 1e-9, "sin barrera")
		T.assertNear(B.barrierFraction(150, 100), 1, 1e-9, "barrera por encima del máximo se acota")
		T.assertNear(B.barrierFraction(20, 0), 0, 1e-9, "maxHp 0 no divide")
	end)

	T.test("las marcas de fase están en 0.33 y 0.66 en orden ascendente", function()
		local ticks = B.tickPositions()
		T.assertEq(#ticks, 2, "dos marcas")
		T.assertNear(ticks[1], 0.33, 1e-9, "marca 1")
		T.assertNear(ticks[2], 0.66, 1e-9, "marca 2")
	end)

	T.test("tickPositions devuelve una tabla nueva (no expone estado interno)", function()
		local a = B.tickPositions()
		a[1] = 0.9
		T.assertNear(B.tickPositions()[1], 0.33, 1e-9, "la marca no cambia al modificar la copia")
	end)

	T.test("phaseLabel muestra 'Fase N/3' y acota la fase a 1..3", function()
		T.assertEq(B.phaseLabel(1), "Fase 1/3")
		T.assertEq(B.phaseLabel(2), "Fase 2/3")
		T.assertEq(B.phaseLabel(3), "Fase 3/3")
		T.assertEq(B.phaseLabel(0), "Fase 1/3", "fase 0 se acota a 1")
		T.assertEq(B.phaseLabel(7), "Fase 3/3", "fase 7 se acota a 3")
	end)

	T.test("phaseChanged solo es verdadero si cambia la fase efectiva", function()
		T.assertTrue(B.phaseChanged(1, 2), "1 -> 2")
		T.assertTrue(B.phaseChanged(2, 3), "2 -> 3")
		T.assertTrue(not B.phaseChanged(2, 2), "misma fase")
		T.assertTrue(not B.phaseChanged(3, 9), "9 se acota a 3: sin cambio real")
	end)

	T.test("hpText redondea y no muestra valores negativos", function()
		T.assertEq(B.hpText(11499.6, 11500), "HP 11500 / 11500")
		T.assertEq(B.hpText(-4, 900), "HP 0 / 900")
	end)

	T.test("shakeOffset es 0 sin destello y acotado por la amplitud", function()
		T.assertNear(B.shakeOffset(0), 0, 1e-9, "sin destello")
		T.assertNear(B.shakeOffset(-1), 0, 1e-9, "tiempo negativo")
		local ok = true
		for i = 1, 40 do
			local off = B.shakeOffset(i * 0.01)
			if math.abs(off) > 10 + 1e-9 then
				ok = false
			end
		end
		T.assertTrue(ok, "el temblor nunca supera 10 px")
	end)

	T.suite("Fase5 Bloque 2 (cliente) · TelegraphRenderer.Core")

	T.test("progress es clamp((now - startTime) / windup, 0, 1)", function()
		T.assertNear(R.progress(10.0, 10.0, 1.0), 0, 1e-9, "al inicio")
		T.assertNear(R.progress(10.25, 10.0, 1.0), 0.25, 1e-9, "a un cuarto del windup")
		T.assertNear(R.progress(10.5, 10.0, 1.0), 0.5, 1e-9, "a la mitad")
		T.assertNear(R.progress(11.0, 10.0, 1.0), 1, 1e-9, "al terminar el windup")
		T.assertNear(R.progress(12.0, 10.0, 1.0), 1, 1e-9, "después del windup se queda en 1")
		T.assertNear(R.progress(9.0, 10.0, 1.0), 0, 1e-9, "antes del inicio se queda en 0")
		T.assertNear(R.progress(10.0, 10.0, 0), 1, 1e-9, "windup 0 ya está completo")
	end)

	T.test("el aviso caduca en startTime + windup + 0.15 s", function()
		T.assertNear(R.expireAt(10.0, 1.2), 11.35, 1e-9, "instante de retirada")
		T.assertTrue(not R.isExpired(11.34, 10.0, 1.2), "todavía visible a 11.34")
		T.assertTrue(R.isExpired(11.35, 10.0, 1.2), "retirado a 11.35")
		T.assertTrue(R.isExpired(20.0, 10.0, 1.2), "retirado mucho después")
	end)

	T.test("dirVector sigue la convención del servidor (sin yaw, cos yaw)", function()
		local dx, dz = R.dirVector(0)
		T.assertNear(dx, 0, 1e-9, "yaw 0 -> x 0")
		T.assertNear(dz, 1, 1e-9, "yaw 0 -> z 1")
		dx, dz = R.dirVector(math.pi * 0.5)
		T.assertNear(dx, 1, 1e-9, "yaw 90 -> x 1")
		T.assertNear(dz, 0, 1e-9, "yaw 90 -> z 0")
	end)

	T.test("lineEnd avanza la longitud desde el origen en la dirección dirYaw", function()
		local ex, ez = R.lineEnd(5, -3, math.pi * 0.5, 10)
		T.assertNear(ex, 15, 1e-9, "x final")
		T.assertNear(ez, -3, 1e-9, "z final")
	end)

	T.test("parse valida el payload de BossEvent Telegraph", function()
		local good = R.parse({
			shape = "Circle",
			x = 1,
			z = 2,
			radius = 8,
			windup = 1.2,
			startTime = 100,
		})
		T.assertTrue(good ~= nil, "círculo válido")
		if good ~= nil then
			T.assertEq(good.shape, "Circle")
			T.assertNear(good.radius, 8, 1e-9, "radio")
			T.assertNear(good.width, 1.5, 1e-9, "ancho por defecto")
		end
		T.assertTrue(R.parse({ shape = "Triangle", x = 1, z = 1, windup = 1, startTime = 0, radius = 2 }) == nil, "forma desconocida")
		T.assertTrue(R.parse({ shape = "Circle", x = 1, z = 1, windup = 1, startTime = 0 }) == nil, "círculo sin radio")
		T.assertTrue(R.parse({ shape = "Line", x = 1, z = 1, windup = 1, startTime = 0 }) == nil, "línea sin longitud")
		T.assertTrue(R.parse({ shape = "Circle", x = 1, z = 1, radius = 3, startTime = 0 }) == nil, "sin windup")
		T.assertTrue(R.parse("nada") == nil, "no es tabla")
	end)
end
