# Fase 3 · Combate automático (reparto nuevo: antigravity programa la mayor parte)

Decisión de Cesar (2026-12-20): **antigravity (neon) se lleva la mayor parte de la programación**; claude coordina, define contratos de red, integra, escribe tests y arma los builds. Cada agente solo escribe en sus archivos.

## Dueños de archivos
| Archivo | Dueño |
|---|---|
| `src/server/CombatServer.luau` (pipeline de 11 etapas, `hitDepth` guard, críticos/overcrit, 5 estados: Quemadura, Veneno, Parálisis, Congelado, Aturdimiento) | antigravity |
| `src/server/ProjectilePool.luau` + los 6 arquetipos `orb`, `homing`, `nova`, `orbit`, `meteor`, `beam` (datos en `MoveCatalog`) | antigravity |
| `EnemyPool`: parar a distancia de ataque y daño por contacto al jugador (**se transfiere a antigravity**; mantener la API y los tests existentes) | antigravity |
| `src/client/Rendering/ProjectileRenderer.luau`, `src/client/Fx/DamageNumbers.luau`, `src/client/Fx/VfxManager.luau` (anillos, destellos, hitstop) | antigravity |
| `init.server` / `init.client` (cableado) | antigravity |
| `src/shared/PacketCodec.luau`: `encodeProjectiles/decodeProjectiles` (`ProjectileSync`) y `encodeHits/decodeHits` (`CombatFeedback`) | claude |
| `tests/**`, `tools/**`, builds `.rbxlx` y revisión de integración | claude |

## Contratos de red (los escribe claude primero; antigravity los usa)
- **ProjectileSync** (Unreliable, 20 Hz, ≤840 B por chunk): evento por proyectil `{id: u16, kind: u8 (índice de arquetipo), x, y, z: i16 ×8, dirYaw: u8, flags: u8 (1=spawn, 2=explode, 4=despawn)}` = 11 B.
- **CombatFeedback** (Unreliable, un buffer agrupado por tick, ≤840 B): hit `{x, y, z: i16 ×8, dmg: u16 (saturado a 65535), flags: u8 (1=crit, 2=overcrit, 4=elemental fuerte, 8=elemental débil), affinity: u8}` = 10 B.
- El combate es 100% autoritativo en el servidor; el cliente solo dibuja.

## Hito de cierre
El personaje inicial ataca solo, los enemigos mueren y sueltan nada todavía (XP es Fase 4), se ven números de daño y 300 enemigos se mantienen a 60 FPS.
