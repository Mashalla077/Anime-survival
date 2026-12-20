# Anime Survivor Roblox (Clean-Room Luau / Rojo)

Juego *3D Action Roguelite / Bullet-Heaven* en **Roblox Studio (Luau `--!strict`)** con estética **2.5D pixel-art sobre mundo 3D**, diseñado bajo arquitectura limpia (*clean-room*) orientada a datos (**SoA**, cero `Humanoid` en enemigos, replicación binaria `buffer` en chunks `≤ 840 B` y *Virtual Mass Compression*).

## Estructura del Proyecto (Rojo)

| Carpeta local | Destino en Roblox DataModel | Propósito |
| :--- | :--- | :--- |
| `src/shared` | `ReplicatedStorage.Shared` | Tipos, constantes, matemáticas puras, catálogos, `SpatialHash`, `PacketCodec` y `Remotes`. |
| `src/server` | `ServerScriptService.Server` | Simulación autoritativa, Director de Créditos, combate, economía, `PolicyGuard` y `DataStoreService`. |
| `src/client` | `StarterPlayer.StarterPlayerScripts.Client` | Cámara orbital, movimiento PC + móvil, renderer 2.5D (`BulkMoveTo`), VFX y audio. |
| `src/gui` | `StarterGui.GameUI` | HUD de combate, inspector de build/DPS, modales de subida de nivel y Lobby. |
| `tests` | *(solo local / Lune)* | Suite de tests unitarios de módulos puros. |
| `tools` | *(solo local / Lune)* | Simulador determinista de *pacing* (calibración `2×` para Nv. 24 y Nv. 44). |

## Requisitos y Comandos

1. Instala **Rokit** y ejecuta:
   ```powershell
   rokit install
   ```
2. Ejecutar tests unitarios y simulador de pacing de Fase 0 con **Lune**:
   ```powershell
   lune run tests/run.luau
   lune run tools/pacing_sim.luau
   ```
3. Sincronizar en vivo con **Roblox Studio** mediante **Rojo**:
   ```powershell
   rojo serve
   ```
   *(Conecta el plugin Rojo en Roblox Studio a `localhost:34872`.)*

## Documentación de Diseño y Coordinación
- `../diseno-roblox-pokebonk-2026-12-19/01_GDD_MECANICAS_Y_FORMULAS.md`
- `../diseno-roblox-pokebonk-2026-12-19/02_ARQUITECTURA_ROBLOX_LUAU.md`
- `../diseno-roblox-pokebonk-2026-12-19/03_BRAINSTORM_Y_DECISIONES.md`
- `../diseno-roblox-pokebonk-2026-12-19/discussion.md`
- `../coordinacion/TAREAS_FASE0.md`
