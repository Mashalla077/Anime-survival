# Fase 5 · Ciclo completo de partida, jefes y zonas

Roles (Cesar): **antigravity programa y prueba en Studio** (MCP, marcas `[STUDIO: ...]`). claude coordina, revisa solo el diff, corre Lune (tests, compilación, perf, pacing) y arma los builds. Fuentes: GDD §3.1, §5.7 (roles, jefes) y §5.8 (grietas, score); 02_ARQUITECTURA (líneas 81–82, 110–111, 155–159, 287–289); 05_GUIA §5 (paletas y presets por zona).

Punto de partida: `builds/AnimeSurvivor_Visual.rbxlx` (218 tests). Pendiente de antes: declarar `LightingStyle = Realistic` y `PrioritizeLightingQuality = false` en `default.project.json` (`Lighting.$properties`) en lugar de asignarlos desde el script.

## Bloques (cada uno se entrega y se prueba por separado)
1. **Ciclo de partida (RunManager + zonas).**
2. **Jefes (BossController + BossBannerUI).**
3. **Riesgo y recompensa: cofres, altares y grietas.**

## Bloque 1 · RunManager y zonas
- `src/server/RunManager.luau`: máquina de estados de la run, `play → transition → play … → over` (GDD §3.1). Son 3 zonas de **600 s** cada una. Al llegar a 600 s empieza el **Enjambre Final** (`K_swarm = 6` en `CreditDirector`) y aparece el jefe de zona (Bloque 2). Al derrotarlo se abre el **Portal** a la zona siguiente. Después de Z3 viene la **Arena del Santuario** (jefe final) y luego la victoria.
- Para poder probar: `GameConstants.DEBUG_ZONE_SECONDS` (por ejemplo `60`) acorta las zonas. En el build normal vale `nil`.
- Constructores de zona en `src/server/World/`: `ValleRioBuilder` (Z2) y `MontanaTemploBuilder` (Z3) al estilo de `BosqueMisticoBuilder`, más `SantuarioBuilder` (arena circular cerrada, `arenaR`). Usa materiales y paletas de 05 §5.1 y aplica los presets de `ZonePresets` al cambiar de zona. Al pasar de zona: limpia horda y pickups, conserva nivel, objetos y técnicas, `director:setStage(n)` y teletransporta al punto inicial con i-frames.
- **Fin de partida unificado:** la muerte (ya hecha) y la victoria van al mismo `over` con el resumen. El resumen muestra el **Score del GDD §5.8**: `round((2·kills + 3·time + damage/200 + 1500·(stage-1) + 800·bosses + 6000·win)·(1+0.5·tier))`. Agrégalo como función pura en `XpCurve` o en un `ScoreCalc` y testéalo.
- HUD: el progreso de zonas `Z1·Z2·Z3·☆` y el reloj de zona, según el esquema de 05 §7.5.

## Bloque 2 · Jefes
- Roles de enemigo en `CreditDirector` y `EnemyPool` con los multiplicadores de la tabla del GDD §5.7 (Élite 4.5×/1.4×/6×, Campeón, Alfa, Jefe 70×/2.2×/60×) y su escala visual. Por ahora el MVP solo necesita **Élite** y **Jefe**.
- `src/server/BossController.luau`: 3 fases (al 66 % y al 33 %, con 2.6 s de inmunidad y una onda de empuje en cada cambio), cadencia `[1.00, 1.12, 1.30]` y la **barrera de 18 s** (piso móvil de HP del GDD §5.7.8). Usa 3 ataques telegrafiados:
  - **Círculo saltable**: se esquiva si `playerY - groundY >= 2.2 m` (7.7 studs) cuando se resuelve el ataque. `JUMP_HEIGHT_STUDS = 8.8` ya alcanza: compruébalo con un test.
  - **Línea con cobertura**: se esquiva si un raycast del jefe al jugador choca con un obstáculo (`firstBlock`).
  - **Anillo de proyectiles**: proyectiles enemigos. Añade un dueño "enemigo" (`ownerId = 0`) a `ProjectilePool` que daña al jugador y no a los enemigos. Reutiliza `ProjectileSync` y su `kind`, y documenta el `kind` nuevo.
- El daño de los telegrafiados **lo resuelve el servidor** al terminar el wind-up, nunca el cliente.

### Contratos del Bloque 2
- **BossEvent** (S→C, fiable): `{ kind = "Spawn"|"Phase"|"Telegraph"|"Defeat", bossId, phase, telegraph? }`. Forma del telegrafiado: `{ shape = "Circle"|"Line"|"Ring", x, z, radius?, length?, width?, dirYaw?, windup, serverTime }`. El cliente dibuja la marca en el suelo y la cuenta atrás con `windup` y `workspace:GetServerTimeNow()`.
- **BossSync** (S→C, fiable, solo cuando el HP cambia ≥ 1 % o la fase/barrera cambia, máximo 5 Hz): `{ bossId, hp, maxHp, phase, barrierFloor }`. `BossBannerUI` muestra la barra con las marcas del 66 y el 33 % y el piso de la barrera.
- El jefe **no** usa `Humanoid`. Va en `EnemyPool` (o en un pool propio pequeño) y se dibuja como sprite grande (escala 2.6×) con el renderer de hordas.

## Bloque 3 · Cofres, altares y grietas
- Los **cofres de campo** cuestan oro de partida, con un precio que sube en cada compra. Abren `OfferUpgrade { kind = "Chest" }` con el mismo modal de cartas.
- Los **altares de riesgo/recompensa** activan un desafío (por ejemplo, 30 s de horda más fuerte) y dan una `OfferUpgrade { kind = "Altar" }` de rareza alta.
- **Grietas** (`RiftManager.luau`) para el MVP: 4 maldiciones (*Horda veloz* +35 %, *Caparazón* +70 % HP, *Furia* +30 % DMG, *Contrarreloj* −35 % tiempo) y 2 bendiciones (*Cosecha*, *Fiebre del oro* ×2). Más maldiciones suben el nivel del botín. Interacción con `PlayerAction { action = "Interact" }`, que el servidor valida por proximidad y rate limit.
- **Monetización (D3):** nada de esto se compra con Robux. Cofres y altares se pagan solo con oro de partida.

## Rendimiento y tests
- Con el jefe, 300 enemigos, 260 orbes y un anillo de proyectiles enemigos: `pool + combat + boss < 4 ms` por step. Agrega `tools/boss_perf.luau`.
- Tests en Lune (`tests/Fase5*.spec.luau`): transiciones de RunManager, Score, barrera de 18 s (no se puede matar una fase antes), círculo esquivado con salto, línea bloqueada por un obstáculo, proyectiles enemigos que dañan al jugador y no a los enemigos, precio creciente del cofre y afijos aplicados al director.

## Hito de cierre (lo verifica antigravity con el MCP y lo integra claude)
Con `DEBUG_ZONE_SECONDS = 60`, una run completa en Studio debe recorrer: Z1, Enjambre, Jefe Z1, Portal, Z2, Jefe Z2, Portal, Z3, Jefe Z3, Santuario y Victoria con su resumen y Score. Las marcas de los telegrafiados tienen que verse y poder esquivarse. Al menos 1 cofre y 1 altar usados. 0 errores en la Salida y 60 FPS. Adjunta `screen_capture` del jefe con su barra y de la pantalla de victoria.
