--!strict
-- Verifica los contratos de TAREAS_FASE0.md y la matriz B5 (03_BRAINSTORM) sobre los módulos de antigravity.
return function(T)
	local XpCurve = require("../src/shared/XpCurve")
	local ElementChart = require("../src/shared/ElementChart")
	local AFF = { "Fuego", "Rayo", "AguaHielo", "Viento", "Energia", "Espada", "Sombra", "Marcial" }

	T.test("XpCurve.xpToNext coincide con la fórmula y la observación en vivo", function()
		for L = 1, 60 do
			T.assertEq(XpCurve.xpToNext(L), math.round(8 + 5.5 * L + L ^ 1.8), "nivel " .. L)
		end
		T.assertEq(XpCurve.xpToNext(2), 22)
	end)

	T.test("XpCurve.totalToReach suma la curva (4167 a Nv.24, 19369 a Nv.44; math.round redondea 14.5 a 15)", function()
		T.assertEq(XpCurve.totalToReach(24), 4167)
		T.assertEq(XpCurve.totalToReach(44), 19369)
	end)

	-- Matriz B5: ventajas (1.35) y resistencias fuertes (0.50) por atacante.
	local STRONG = {
		Fuego = { "Viento", "Sombra" }, Viento = { "Rayo", "Energia" }, Rayo = { "AguaHielo", "Espada" },
		AguaHielo = { "Fuego", "Marcial" }, Energia = { "Espada", "AguaHielo" }, Espada = { "Marcial", "Sombra" },
		Marcial = { "Fuego", "Energia" }, Sombra = { "Viento", "Rayo" },
	}
	local HALF = {
		Fuego = "AguaHielo", AguaHielo = "Rayo", Rayo = "Viento", Viento = "Sombra", Sombra = "Fuego",
		Energia = "Marcial", Marcial = "Espada", Espada = "Energia",
	}

	T.test("ElementChart reproduce la matriz B5 celda a celda", function()
		for _, a in AFF do
			for _, d in AFF do
				local expected = 1.0
				if table.find(STRONG[a], d) then
					expected = 1.35
				elseif HALF[a] == d then
					expected = 0.5
				elseif table.find(STRONG[d], a) then
					expected = 0.8
				end
				T.assertNear(ElementChart.multiplier(a, d), expected, 1e-9, a .. " -> " .. d)
			end
		end
	end)

	T.test("Cada fila y columna: 2x1.35, 1x0.80, 1x0.50 y media 1.00", function()
		for _, a in AFF do
			local row, col = 0, 0
			for _, d in AFF do
				row += ElementChart.multiplier(a, d)
				col += ElementChart.multiplier(d, a)
			end
			T.assertNear(row / 8, 1.0, 1e-9, "fila " .. a)
			T.assertNear(col / 8, 1.0, 1e-9, "columna " .. a)
		end
	end)

	T.test("ElementChart.dual queda acotado a [0.4, 1.8]", function()
		for _, a in AFF do
			for _, d1 in AFF do
				for _, d2 in AFF do
					local v = ElementChart.dual(a, d1, d2)
					T.assertTrue(v >= 0.4 - 1e-9 and v <= 1.8 + 1e-9, a .. " vs " .. d1 .. "/" .. d2)
				end
			end
		end
	end)
end
