# Fase 1 · Reparto en paralelo (claude ‖ antigravity) — vertical slice jugable

Aprobado por Cesar (2026-12-20). claude programa con Haiku; antigravity con neon. Cada agente solo escribe en sus archivos.

## Dueños de archivos
| Archivo | Dueño |
|---|---|
| `src/shared/HeightGrid.luau`, terreno prototipo *Bosque Místico* (`src/server/World/**`) | antigravity |
| `src/client/CameraController.luau`, `src/client/MovementController.luau`, `src/client/Input/**` (PC + táctil) | antigravity |
| `src/client/init.client.luau` (arranque del cliente) y `src/server/init.server.luau` (arranque del servidor) | antigravity (llama a `Remotes.setup()` y a `AntiCheatValidator`) |
| `src/shared/PacketCodec.luau` (se amplía con `ClientMotion`) | claude |
| `src/server/AntiCheatValidator.luau` | claude |
| `src/client/Render/ISpriteAdapter.luau`, `QuadTextureAdapter.luau`, `BillboardAdapter.luau` | claude |
| `src/client/Bench/SpriteBenchmark.luau` + `tests/**` | claude |

## Contratos
- **ClientMotion** (UnreliableRemoteEvent, cliente→servidor, 20 Hz): usar `PacketCodec.encodeMotion(m)` / `decodeMotion(buf)`.
  `m = {seq: number (u16), x: number, y: number, z: number (studs, f32), t: number (os.clock del cliente, f32), flags: number (u8)}`.
  Bits de `flags`: `1=Dashing, 2=Airborne, 4=Diving, 8=Gliding, 16=WallClimb`. Constantes en `PacketCodec.MotionFlags`.
- **AntiCheatValidator** (servidor): `AntiCheatValidator.new(constants)`, `:onMotion(userId, m, serverNow) -> (accepted: boolean, correctedPos: {x,y,z}?, reason: string?)`, `:reset(userId, x, y, z)`. Usa los límites de `GameConstants` (velocidad base, Dash, gravedad, Dive). Si rechaza, el servidor devuelve la posición corregida y `MovementController` debe aceptar la corrección.
- **ISpriteAdapter** (cliente, para enemigos y props; los jugadores siguen con `BillboardGui`): `adapter:acquire(spriteId, atlas) -> handle`, `adapter:setFrame(handle, col, row, flipX)`, `adapter:release(handle)`, `adapter:commit(positions)` (un solo `workspace:BulkMoveTo` por frame). `atlas = {assetId, cols, rows, frameStuds}`.
- **Benchmark:** `SpriteBenchmark.run({backend = "Quad"|"Billboard", count = 250, seconds = 20})` imprime FPS medio, p1 y memoria. Se ejecuta en Studio y en un móvil de gama baja.
