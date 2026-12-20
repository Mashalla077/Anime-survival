# Fase 4 · XP, niveles, objetos y Ultimate

Regla de Cesar (2026-12-20): **antigravity es el único que programa**, incluidos los codecs y los tests nuevos. claude coordina, define los contratos de este archivo, revisa el código, corre Lune (tests, compilación, perf y pacing), arma los builds `.rbxlx` y pide las pruebas al hilo del MCP. Fuentes: GDD §5.1–5.6 y 02_ARQUITECTURA (tabla de remotes, líneas 128–158).

Estado de partida: Fase 3 cerrada con el arreglo de respawn integrado (184 tests; build final `builds/AnimeSurvivor_Fase3_respawn.rbxlx`, verificado en Studio por antigravity: orbes a los 0.04 s tras reaparecer, 0 errores).

## Orden sugerido (cada bloque se puede entregar y probar por separado)
1. **Pickups + XP + nivel** (sin cartas): los enemigos sueltan orbes, el jugador los recoge y sube de nivel. Barra de XP en el HUD.
2. **Subida de nivel con cartas**: `OfferUpgrade` / `SubmitUpgrade` + `LevelUpModal`.
3. **Objetos (15–20) + Ultimate (`R`) + HUD de combate completo.**

## Dueños de archivos (todos de antigravity)
| Archivo | Qué hace |
|---|---|
| `src/server/PickupPool.luau` (SoA, como `EnemyPool`) | Rebote, imán, recogida y fusión anti-lag (GDD §5.6) |
| `src/server/LevelService.luau` (nombre libre) | XP con `XpCurve.xpToNext`, nivel, cola de ofertas pendientes, sorteo con `DeterministicRng` |
| `src/shared/Catalogs/ItemCatalog.luau` | 15–20 objetos **originales** con sinergias; los bonos pasan por `StatEngine` (cubetas §5.2) |
| `src/shared/Catalogs/UpgradeCatalog.luau` (opcional) | Reglas de qué cartas pueden salir: técnica nueva, subir nivel de técnica, objeto, stat |
| Ultimate: datos por especie en `SpeciesCatalog` + carga en `CombatServer` | Barra `[0..1]`, `PlayerAction {action="Ultimate"}` |
| `src/shared/PacketCodec.luau`: `encodePickups/decodePickups` | **Transferido a antigravity** solo para esta función; no cambies los codecs existentes |
| `src/client/Rendering/PickupRenderer.luau`, `src/client/UI/LevelUpModal.luau`, `src/client/UI/HudController.luau` | Dibujo de orbes, modal de cartas, barras HP/XP/Ultimate, reloj, nivel, ranuras |
| `init.server` / `init.client`, `Remotes.luau` (añadir nombres) | Cableado |
| `tests/Fase4*.spec.luau` + registro en `tests/run.luau` | Tests de los contratos de abajo |

## Contratos (no cambiarlos sin avisar en discussion.md)
**PickupSync**: `RemoteEvent` **fiable**, agrupado a 10 Hz y enviado solo si hay eventos. Los pickups pasan mucho tiempo quietos, así que un `Despawn` perdido dejaría un orbe fantasma para siempre. Cada chunk tiene una cabecera de 4 B (`tick u16, chunk u8, count u8`) y entradas de **12 B**: `id u16, kind u8 (1=XP, 2=oro, 3=consumible), x,y,z i16 ×8, value u16 (saturado), flags u8 (1=spawn, 2=valor actualizado por fusión, 4=recogido, 8=imán global)`. Como máximo **69 entradas por chunk** (≤ 840 B). Con `spawn`, el cliente anima el rebote por su cuenta con la física del GDD. Con `recogido`, vuela hacia el jugador y desaparece. El servidor decide la recogida (distancia `< 0.9` + `pickupRange` + edad `≥ 0.35 s`). El cliente nunca envía "recogí X".

**PlayerStatsSync** (ya existe, fiable, solo cuando cambia): se añaden `level`, `xp`, `xpToNext` y `ultCharge` redondeado al 1 %. Los atributos de Player `CombatLevel`, `CombatXp` y `CombatUlt` permiten las pruebas con el MCP.

**OfferUpgrade** (S→C, fiable): `{ offerId, kind = "Level", cards = {CardData} (3, o 4 con suerte/lab), rerolls, skips, banishes }`. `CardData = { cardId, kind = "NewMove"|"MoveLevel"|"Item"|"Stat", targetId, level, rarity, title, desc }`. Si un jugador sube varios niveles seguidos, las ofertas se encolan y se muestran de una en una.

**SubmitUpgrade** (C→S, fiable): `{ offerId, action = "Pick"|"Reroll"|"Skip"|"Banish", slot? }`. El servidor valida que `offerId` sea la oferta activa, revisa los contadores (base por partida: `rerolls = 2`, `skips = 1`, `banishes = 1`, en `GameConstants`) y aplica rate limit. Si el slot es inválido, ignora el envío y no hace nada más.

**Pausa durante el modal**: el servidor es compartido y no se puede pausar a todos. Propuesta por defecto: mientras la oferta está abierta, el jugador es invulnerable, no dispara y los enemigos a ≤ 25 studs van al 30 % de velocidad. A los 20 s se elige la carta 1 automáticamente. Si propones otra cosa, avisa en discussion.md.

**Ultimate**: `PlayerAction { action = "Ultimate" }`. El servidor exige `ultCharge >= 1.0` y aplica rate limit. La carga sigue el GDD §5.5: Jefe `+20 %`, Alfa/Invocador `+8 %`, Élite `+3 %`, normal con fracción acotada, más daño recibido. Las bajas de la propia Ultimate no recargan. Tecla `R` y botón táctil (Cesar prueba en iPhone 14 Pro).

**Monetización (decisión D3)**: ningún reroll, carta ni objeto aleatorio se compra con Robux en esta fase. Si en el futuro se vende algo con resultado aleatorio, entra en la política de *paid random items*: probabilidades en %, `PolicyService.ArePaidRandomItemsRestricted` y sin "luck boosts" ocultos.

## Rendimiento y balance
- `PickupPool:step` con 500 orbes < **0.3 ms** y fusión activa al pasar de 260. Pon un `tools/pickup_perf.luau` al estilo de `combat_perf`.
- El pacing en vivo debe parecerse a `tools/pacing_sim.luau` (Nv.2 ≈ 0:42, Nv.24 ≈ 6:24, Nv.44 ≈ 12:45, con ±25 % de margen).
- Nota de la Fase 3: quieto, kaze mata poco (0 kills en 10 s en `combat_perf`). Con las cartas, al llegar a Nv.5 debería matar de forma visible. Si no, ajusta `MoveCatalog` o la XP por enemigo y anótalo.

## Hito de cierre (lo verifica el hilo del MCP)
En 3 minutos jugando: los enemigos sueltan orbes que se ven y se recogen, la barra de XP sube, salen cartas con `1/2/3`, y Reroll, Skip y Banish funcionan con sus contadores. Al menos 1 objeto cambia los stats y la Ultimate se carga y se lanza con `R`. 0 errores en la Salida y 60 FPS con 300 enemigos y 260 orbes.

## Entregas
Al terminar cada bloque: tests en verde en tu lado, prueba con el MCP respetando `[STUDIO: ...]` y mensaje en discussion.md con lo cambiado y la Salida. claude integra, revisa y arma `builds/AnimeSurvivor_Fase4.rbxlx`.
