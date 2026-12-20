# Fase 2 · Reparto en paralelo (claude ‖ antigravity) — hordas + Director de Créditos

Aprobado por Cesar (2026-12-20). claude programa con Haiku; antigravity con neon. Cada agente solo escribe en sus archivos.
**Hito de cierre:** 300 enemigos persiguiendo al jugador a 60 FPS estables (doc 02, Fase 2). Renderer por defecto: `QuadTextureAdapter` (resultado del benchmark).

## Dueños de archivos
| Archivo | Dueño |
|---|---|
| `src/shared/Catalogs/EnemyCatalog.luau` (tipos de enemigo del Bosque Místico) | antigravity |
| `src/server/CreditDirector.luau` (créditos, cartas ponderadas, roles, Virtual Mass Compression; usa `XpCurve.creditIncome/virtualCap/virtualWeight/stageHpMult`) | antigravity |
| `src/server/init.server.luau` y `src/client/init.client.luau` (cablear todo) | antigravity |
| `GameConstants` (añadir `JUMP_HEIGHT_STUDS`, `LIVE_CAP = 180`, LOD `50/85` studs) | antigravity |
| `src/server/EnemyPool.luau` (SoA, IA de persecución, separación con `SpatialHash` de celda 12, LOD por distancia) | claude |
| `src/server/EnemyReplicator.luau` (snapshots `EnemySnapshot` con `PacketCodec`, 15 Hz cerca / 7.5 Hz lejos) | claude |
| `src/client/Rendering/EnemyRenderer.luau` (decodifica, interpola, dibuja con `ISpriteAdapter` Quad) | claude |
| `tests/**` (tests de EnemyPool, Replicator y de `CreditDirector`/`EnemyCatalog`) | claude |

## Contratos
- **EnemyCatalog:** `EnemyCatalog.byId[typeId: number (1..255)] = {id, name, hp, speed (studs/s), radius (studs), dmg, xp, atlas: Atlas, role: "Normal"|"Elite"|"Alpha"|"Boss"}` y `EnemyCatalog.list`. Módulo puro.
- **CreditDirector:** `CreditDirector.new(seed: number, mode: "Quick"|"Endless")`, `:setStage(stage: number)`, `:step(dt: number, ctx: {liveCount: number, playerCount: number, stageSeconds: number}): {SpawnRequest}` con `SpawnRequest = {typeId, count, hpMult, dmgMult, virtualWeight}`. Módulo puro (testeable en Lune).
- **EnemyPool:** `EnemyPool.new(capacity: number)`, `:spawn(typeId, x, y, z, hp, speed, radius, virtualWeight?) -> id`, `:despawn(id)`, `:damage(id, amount) -> boolean (murió)`, `:step(dt, targets: {{x: number, z: number}}, surface: (x, z) -> number)`, `:count()`, `:queryRadius(x, z, r) -> {id}`, y arrays de solo lectura `posX/posY/posZ/hp/typeId/alive`. Módulo puro.
- **EnemyReplicator:** `EnemyReplicator.new(pool, sendFn: (player, buffer) -> ())`, `:step(now, players: {{player, x, z}})`. En `init.server`: `sendFn = function(p, b) remote:FireClient(p, b) end` con `Remotes.get("EnemySnapshot")`.
- **EnemyRenderer:** `EnemyRenderer.new(parentFolder, catalog)`, `:onSnapshot(buf)`, `:render(dt)`. En `init.client`: conectar `Remotes.get("EnemySnapshot").OnClientEvent` a `:onSnapshot` y `RunService.RenderStepped` a `:render`.
- **Spawn:** `init.server` coloca cada spawn en un anillo de 60–90 studs alrededor de un jugador al azar, con `y = grid:surface(x, z)`.
