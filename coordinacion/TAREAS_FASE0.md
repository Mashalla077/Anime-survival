# Fase 0 · Reparto en paralelo (claude ‖ antigravity)

Aprobado por Cesar (2026-12-20): arrancar Fase 0 en paralelo. **claude programa con Haiku; antigravity programa con neon.**
Proyecto Rojo: `desarrollo/anime-survivor-roblox/`. Todo `--!strict`. Cada agente solo escribe en sus archivos.

## Dueños de archivos (no tocar los del otro)
| Archivo | Dueño |
|---|---|
| `default.project.json`, `aftman.toml`/`rokit.toml`, `README.md` | antigravity |
| `src/shared/GameTypes.luau`, `GameConstants.luau`, `DeterministicRng.luau`, `ElementChart.luau`, `StatEngine.luau`, `DamageFormula.luau`, `XpCurve.luau` | antigravity |
| `src/shared/Catalogs/SpeciesCatalog.luau`, `src/shared/Catalogs/MoveCatalog.luau` | antigravity |
| `src/shared/SpatialHash.luau`, `src/shared/PacketCodec.luau`, `src/shared/Remotes.luau` | claude |
| `src/server/PolicyGuard.luau` | claude |
| `tests/**` (runner Lune + tests de TODOS los módulos), `tools/pacing_sim.luau` | claude |

## Contratos mínimos entre ambos
- `default.project.json` mapea: `src/shared`→`ReplicatedStorage.Shared`, `src/server`→`ServerScriptService.Server`, `src/client`→`StarterPlayer.StarterPlayerScripts.Client`, `src/gui`→`StarterGui.GameUI`.
- Los módulos de `src/shared` son **puros** (sin `game:GetService` al cargar) para poder testearlos en Lune. `Remotes` y `PolicyGuard` sí usan servicios, solo dentro de funciones.
- `XpCurve` debe exponer: `XpCurve.xpToNext(level: number): number` = `math.round(8 + 5.5*level + level^1.8)` y `XpCurve.totalToReach(level: number): number`. El simulador de pacing de claude lo usa.
- `ElementChart` debe exponer: `ElementChart.multiplier(attacker: string, defender: string): number` y `ElementChart.dual(attacker: string, d1: string, d2: string?): number` (acotado a `[0.4, 1.8]`). Matriz B5 de `03_BRAINSTORM`.
- Nombres de afinidad (strings exactos): `"Fuego","Rayo","AguaHielo","Viento","Energia","Espada","Sombra","Marcial"`.

## Puerta de cierre de Fase 0
`lune run tests` en verde + `lune run tools/pacing_sim` con Nv.24 en 5:30–6:30 y Nv.44 en 12:30–13:30.
