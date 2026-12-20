# Encargo visual · Presets de luz, niebla, clima y post-procesado por zona

Aprobado por Cesar (2026-12-20). Por su regla, **antigravity programa** y claude define el contrato, revisa y corre Lune. Diseño completo: `diseno-roblox-pokebonk-2026-12-19/05_GUIA_DE_ESTILO_VISUAL.md` §5.2 (valores por zona, tabla "Presets por zona").

## Dueños de archivos (antigravity)
| Archivo | Qué hace |
|---|---|
| `src/shared/Visual/ZonePresets.luau` | **Datos puros** (sin `game:GetService` al cargar): un preset por zona `"Z1" | "Z2" | "Z3" | "Santuario"` con los valores de la tabla del §5.2 |
| `src/client/Visual/ZoneLighting.luau` | Aplica un preset en el cliente con `TweenService` (3 s) y crea el clima |
| `tests/VisualPresets.spec.luau` + registro en `tests/run.luau` | Tests del contrato de abajo |
| `src/server/World/BosqueMisticoBuilder.luau` | Quitar `configureLighting()` del servidor (o dejar solo valores neutros). La luz por zona pasa al cliente |
| `init.client` | Llamar `ZoneLighting.apply("Z1", 0)` al arrancar y en cada cambio de zona |

## Contrato
```lua
export type ZonePreset = {
	clockTime: number, brightness: number,
	ambient: string, outdoorAmbient: string,            -- hex "#RRGGBB"
	atmosphere: { density: number, offset: number, color: string, decay: string?, glare: number, haze: number },
	fogStartStuds: number,                               -- 05 §5.2 "StartDistance"
	colorCorrection: { saturation: number, contrast: number, tint: string },
	bloom: { intensity: number, threshold: number },
	sunRays: number?,                                     -- nil = sin SunRays
	sky: string,                                          -- clave de Sky, p. ej. "dia", "atardecer", "nublado", "estrellas"
	weather: { kind: "hojas" | "lluvia" | "nieve" | "brasas", rate: number, windX: number },
	localLight: { color: string, maxActive: number },
}
ZonePresets.get(zone: string): ZonePreset
ZonePresets.ZONES: { string }  -- {"Z1","Z2","Z3","Santuario"}
ZoneLighting.apply(zone: string, tweenSeconds: number?)
```

## Reglas (de la doc de Roblox, ver 05 §5.2 y §9)
- `Lighting.LightingStyle = Realistic` y `Lighting.PrioritizeLightingQuality = false`. **No usar `Lighting.Technology`**: está deprecado.
- Usar `Atmosphere` para la niebla, no `FogStart/FogEnd`.
- Clima: **1** `ParticleEmitter` en una parte anclada que sigue a la cámara, solo en el cliente. `Rate` ≤ 100 (tope de Roblox en móvil), partículas pequeñas, `WindAffectsDrag = true` y `Workspace.GlobalWind` desde `weather.windX`.
- Sin `BlurEffect` ni `DepthOfFieldEffect` en combate. El blur solo va detrás de menús.
- Luces locales: máx. `maxActive` encendidas cerca del jugador y `Shadows = false`, salvo 1 o 2 por zona.

## Tests mínimos (`VisualPresets.spec.luau`, en Lune)
1. Existen las 4 zonas y cada una tiene todos los campos del tipo.
2. Todos los colores son hex válidos (`^#%x%x%x%x%x%x$`).
3. `weather.rate <= 100`, `0 <= atmosphere.density <= 1`, `bloom.intensity <= 1` y `clockTime` está en `[0, 24)`.
4. Los valores de Z1 coinciden con la tabla del §5.2 (ClockTime 15,5 y Density 0,30).

## Cierre
Tests en verde, captura de Studio de cada zona con el MCP (`screen_capture`) y sprite de `kaze_base` visible en primer plano. Prueba en el iPhone de Cesar a 60 FPS con 300 enemigos y la lluvia de Z2 activa. Avisa en `discussion.md`.

## Sprites listos para usar
`anime-survivor-roblox/tools/art/out/` ya tiene las 24 hojas de los personajes (`*_base`, `*_final`), la sombra y el aura, cada una con su `.json` para `ISpriteAdapter.Atlas`. Son *placeholders* buenos para el HUD, la selección de personaje y el benchmark. Falta subirlas a Roblox y poner el `assetId`.
