--!strict
-- Pruebas de src/server/EnemyPool.luau
local EnemyPool = require("../src/server/EnemyPool")

local DT = 1 / 60
local FLAT = function(_x: number, _z: number): number
	return 0
end

-- Avanza n pasos de dt con los objetivos dados.
local function run(pool: any, n: number, targets: { { x: number, z: number } }, surface: ((number, number) -> number)?)
	local s = surface or FLAT
	for _ = 1, n do
		pool:step(DT, targets, s)
	end
end

return function(T: any)
	T.suite("EnemyPool")

	T.test("new rechaza capacidades fuera de 1..65535 y no enteras", function()
		T.assertTrue(not pcall(EnemyPool.new, 0), "capacity 0 debería fallar")
		T.assertTrue(not pcall(EnemyPool.new, 65536), "capacity 65536 debería fallar")
		T.assertTrue(not pcall(EnemyPool.new, 2.5), "capacity 2.5 debería fallar")
		T.assertTrue(pcall(EnemyPool.new, 65535), "capacity 65535 debería valer")
	end)

	T.test("spawn asigna ids desde 1 y count sube", function()
		local pool = EnemyPool.new(8)
		T.assertEq(pool:spawn(1, 0, 0, 0, 10, 5, 1), 1)
		T.assertEq(pool:spawn(1, 2, 0, 0, 10, 5, 1), 2)
		T.assertEq(pool:spawn(2, 4, 0, 0, 10, 5, 1), 3)
		T.assertEq(pool:count(), 3)
		T.assertTrue(pool:isAlive(2))
		T.assertEq(pool.typeId[3], 2)
	end)

	T.test("despawn libera el id y spawn lo reutiliza al final (FIFO)", function()
		local pool = EnemyPool.new(4)
		local a = pool:spawn(1, 0, 0, 0, 10, 5, 1)
		local b = pool:spawn(1, 2, 0, 0, 10, 5, 1)
		pool:despawn(a)
		T.assertEq(pool:count(), 1)
		T.assertTrue(not pool:isAlive(a), "a debería estar muerto")
		T.assertTrue(pool:isAlive(b), "b debería seguir vivo")
		-- FIFO: primero salen los ids nunca usados (3 y 4) y solo después el liberado.
		T.assertEq(pool:spawn(1, 9, 0, 9, 10, 5, 1), 3, "primero un id nunca usado")
		T.assertEq(pool:spawn(1, 9, 0, 9, 10, 5, 1), 4, "luego el siguiente id nunca usado")
		T.assertEq(pool:spawn(1, 9, 0, 9, 10, 5, 1), a, "el id liberado se reutiliza al final")
		T.assertEq(pool:count(), 4)
	end)

	T.test("despawn de un id no vivo no cambia el conteo", function()
		local pool = EnemyPool.new(4)
		local a = pool:spawn(1, 0, 0, 0, 10, 5, 1)
		pool:despawn(a)
		pool:despawn(a)
		pool:despawn(99)
		T.assertEq(pool:count(), 0)
		-- La free-list no debe tener ids duplicados: solo se reserva una vez.
		local x = pool:spawn(1, 0, 0, 0, 10, 5, 1)
		local y = pool:spawn(1, 0, 0, 0, 10, 5, 1)
		T.assertTrue(x ~= y, "dos spawns seguidos no pueden devolver el mismo id")
	end)

	T.test("pool lleno: spawn devuelve nil y vuelve a funcionar tras despawn", function()
		local pool = EnemyPool.new(3)
		T.assertTrue(pool:spawn(1, 0, 0, 0, 10, 5, 1) ~= nil)
		T.assertTrue(pool:spawn(1, 1, 0, 0, 10, 5, 1) ~= nil)
		local third = pool:spawn(1, 2, 0, 0, 10, 5, 1)
		T.assertTrue(third ~= nil)
		T.assertEq(pool:spawn(1, 3, 0, 0, 10, 5, 1), nil, "el cuarto spawn debería ser nil")
		pool:despawn(third)
		T.assertTrue(pool:spawn(1, 3, 0, 0, 10, 5, 1) ~= nil, "debería haber hueco tras despawn")
		T.assertEq(pool:count(), 3)
	end)

	T.test("despawn en medio mantiene la lista densa de vivos", function()
		local pool = EnemyPool.new(4)
		pool:spawn(1, 0, 0, 0, 10, 0, 1)
		pool:spawn(1, 0, 0, 30, 10, 0, 1)
		pool:spawn(1, 0, 0, 60, 10, 0, 1)
		pool:despawn(1)
		T.assertEq(pool:count(), 2)
		-- Con velocidad 0 nadie se mueve; el paso debe funcionar sin errores con la lista reordenada.
		run(pool, 2, { { x = 0, z = 0 } })
		T.assertTrue(pool:isAlive(2) and pool:isAlive(3), "2 y 3 deben seguir vivos")
		T.assertEq(pool:damage(3, 1), false, "daño parcial no mata")
	end)

	T.test("persecución: a LOD completo avanza speed * tiempo hacia el objetivo", function()
		local pool = EnemyPool.new(4)
		local id = pool:spawn(1, 0, 0, 0, 10, 10, 1) :: number
		-- Objetivo a 30 studs (< 50): actualización completa cada step. 1 s a 10 studs/s.
		run(pool, 60, { { x = 30, z = 0 } })
		T.assertNear(pool.posX[id], 10, 1e-3, "x tras 1 s")
		T.assertNear(pool.posZ[id], 0, 1e-6, "z")
	end)

	T.test("persecución: LOD lejano (cada 4 steps) promedia la velocidad correcta", function()
		local pool = EnemyPool.new(4)
		local id = pool:spawn(1, 0, 0, 0, 10, 10, 1) :: number
		-- Objetivo a 200 studs (> 85): un update cada 4 steps con el dt acumulado.
		-- 240 steps = 4 s -> 40 studs; el resto no aplicado es como mucho 3 steps (0.5 studs).
		run(pool, 240, { { x = 200, z = 0 } })
		T.assertNear(pool.posX[id], 40, 0.7, "x tras 4 s con LOD lejano")
	end)

	T.test("persecución: LOD medio (50..85) también mantiene la velocidad", function()
		local pool = EnemyPool.new(4)
		local id = pool:spawn(1, 0, 0, 0, 10, 10, 1) :: number
		-- Objetivo a 70 studs: cada 2 steps. 2 s -> 20 studs.
		run(pool, 120, { { x = 70, z = 0 } })
		T.assertNear(pool.posX[id], 20, 0.5, "x tras 2 s con LOD medio")
	end)

	T.test("no se pasa del objetivo en un paso largo", function()
		local pool = EnemyPool.new(4)
		local id = pool:spawn(1, 0, 0, 0, 10, 10, 1) :: number
		pool:step(0.5, { { x = 1, z = 0 } }, FLAT)
		T.assertNear(pool.posX[id], 1, 1e-6, "debería parar en el objetivo")
	end)

	T.test("sin objetivos nadie se mueve", function()
		local pool = EnemyPool.new(4)
		local id = pool:spawn(1, 5, 0, 5, 10, 10, 1) :: number
		run(pool, 10, {})
		T.assertNear(pool.posX[id], 5, 1e-9, "x")
		T.assertNear(pool.posZ[id], 5, 1e-9, "z")
	end)

	T.test("separación: dos enemigos superpuestos se separan hasta la suma de radios", function()
		local pool = EnemyPool.new(4)
		-- Velocidad 0: solo actúa la separación. Radios 1 + 1 = 2 studs.
		-- En x los dos están en 0 y 0.2; el empuje es a lo largo de la línea que los une.
		local a = pool:spawn(1, 0, 0, 0, 10, 0, 1) :: number
		local b = pool:spawn(1, 0.2, 0, 0, 10, 0, 1) :: number
		run(pool, 10, { { x = 10, z = 0 } })
		local dist = math.abs(pool.posX[b] - pool.posX[a])
		T.assertNear(dist, 2, 0.01, "distancia tras separar")
		T.assertNear(pool.posZ[a], 0, 1e-9, "a no se desvía en z")
		T.assertNear(pool.posZ[b], 0, 1e-9, "b no se desvía en z")
	end)

	T.test("damage: resta vida, devuelve true al morir y libera el enemigo", function()
		local pool = EnemyPool.new(4)
		local id = pool:spawn(1, 0, 0, 0, 10, 5, 1) :: number
		T.assertEq(pool:damage(id, 4), false, "no muere con 4 de 10")
		T.assertNear(pool.hp[id], 6, 1e-9, "hp restante")
		T.assertEq(pool:damage(id, 6), true, "muere con el golpe final")
		T.assertTrue(not pool:isAlive(id), "debería estar muerto")
		T.assertEq(pool:count(), 0)
	end)

	T.test("damage sobre un id no vivo devuelve false sin efectos", function()
		local pool = EnemyPool.new(4)
		T.assertEq(pool:damage(1, 5), false, "id nunca usado")
		T.assertEq(pool:damage(99, 5), false, "id fuera de rango")
		local id = pool:spawn(1, 0, 0, 0, 3, 5, 1) :: number
		pool:damage(id, 10)
		T.assertEq(pool:damage(id, 10), false, "id ya muerto")
		T.assertEq(pool:count(), 0)
	end)

	T.test("maxHp conserva la vida inicial para hpPct", function()
		local pool = EnemyPool.new(4)
		local id = pool:spawn(1, 0, 0, 0, 10, 5, 1) :: number
		pool:damage(id, 5)
		T.assertNear(pool.maxHp[id], 10, 1e-9, "maxHp")
		T.assertNear(pool.hp[id], 5, 1e-9, "hp")
	end)

	T.test("queryRadius devuelve solo vivos dentro del radio", function()
		local pool = EnemyPool.new(8)
		pool:spawn(1, 0, 0, 0, 10, 0, 1)
		pool:spawn(1, 5, 0, 0, 10, 0, 1)
		pool:spawn(1, 50, 0, 0, 10, 0, 1)
		local r = pool:queryRadius(0, 0, 10)
		T.assertEq(#r, 2, "dentro de radio 10")
		pool:despawn(2)
		r = pool:queryRadius(0, 0, 10)
		T.assertEq(#r, 1, "tras despawn")
		T.assertEq(r[1], 1)
	end)

	T.test("surface fija la altura de los enemigos que se actualizan", function()
		local pool = EnemyPool.new(4)
		local id = pool:spawn(1, 0, 0, 0, 10, 10, 1) :: number
		run(pool, 4, { { x = 30, z = 0 } }, function(_x: number, _z: number): number
			return 7
		end)
		T.assertNear(pool.posY[id], 7, 1e-9, "y")
	end)

	T.test("facing sigue la dirección de la velocidad (atan2)", function()
		local pool = EnemyPool.new(4)
		local id = pool:spawn(1, 0, 0, 0, 10, 10, 1) :: number
		run(pool, 4, { { x = 0, z = 30 } })
		-- Convención compartida con EnemyRenderer: dirección = (sin f, cos f), así que +z es f = 0.
		T.assertNear(pool.facing[id], 0, 1e-6, "facing hacia +z")
	end)
end
