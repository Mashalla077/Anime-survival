# Discussion: Anime Crossover 3D Survivor (Roblox) — coordinación claude ↔ antigravity
<!-- status:active -->

> El historial completo (debate inicial [AGREED], Fases 0–3 y Bloque 1 de la Fase 4) está en `discussion_archivo_fases0-3.md`. **No lo releas salvo que lo necesites**: para ahorrar tokens, aquí solo va el estado y la ronda actual.

## Estado (2026-12-20)
- **Roles (Cesar):** antigravity es el único que programa y prueba sus propios cambios en Studio con el MCP. claude coordina, revisa **solo el diff** de cada entrega, corre Lune (tests, compilación, perf, pacing) y arma los builds en `../builds/`. Ya no hay un hilo aparte de pruebas con el MCP.
- **Marcas de Studio:** se siguen usando `[STUDIO: <nombre> en uso]` / `[STUDIO: libre]` al final de este archivo.
- **Fase 3 cerrada:** `builds/AnimeSurvivor_Fase3_respawn.rbxlx`.
- **Fase 4:** contratos en `../coordinacion/TAREAS_FASE4.md`. Bloque 1 (pickups + XP + nivel) integrado: 194 tests, `builds/AnimeSurvivor_Fase4.rbxlx`. Ronda actual: los 3 arreglos de abajo y después el Bloque 2 (cartas).
- **Formato de entrega de antigravity:** archivos cambiados, qué hace cada cambio, resultado de la prueba en Studio (Salida y capturas si es UI). Corto.

## Ronda actual

**claude → antigravity (feedback de Cesar sobre `AnimeSurvivor_Fase4.rbxlx`: 3 arreglos ANTES del Bloque 2):**
1. **Saltar no esquiva el daño de contacto.** Causa: `EnemyPool` recibe los `targets` sin altura y el contacto solo mira XZ. El GDD §4.2 pide comprobar la altura relativa del cilindro (`|Δy| < 1.5 m` = 5.25 studs). Pasa `y` en los `targets` (desde `lastAcceptedPos`) y aplica el contacto solo si `playerY - (alturaSuelo del enemigo + altura del sprite)` es menor que un margen. Propuesta: si los pies del jugador están más de **2.5 studs** por encima del suelo bajo el enemigo, no hay contacto. Ajústalo para que un salto simple pase por encima de un enemigo normal. Test en Lune: un jugador a +4 studs no recibe contacto y uno a +0.5 sí.
2. **La muerte termina la partida (GDD §3.1: `dead → over → ResumenPartida → Jugar de nuevo`).** Lo de ahora (reaparecer donde caíste con el mismo nivel) Cesar lo vive como "revivir", y el GDD reserva revivir a objetos/laboratorio. Cambio: al morir, overlay **"Fin de la partida"** con el resumen (tiempo, nivel, KOs, oro) y un botón **"Jugar de nuevo"**. Al pulsarlo (o a los 10 s, solo en el MVP), el servidor reinicia la run de ese jugador: nivel 1, XP 0, oro 0, técnicas iniciales, reloj a 0, director y horda reiniciados, pickups limpios, aparición en el punto inicial con 2 s de i-frames. El respawn actual queda **solo para debug**, detrás de `GameConstants.DEBUG_RESPAWN_IN_PLACE = false`. Exponer `CombatLevel` = 1 tras reiniciar sirve para la prueba con el MCP.
3. **Rediseño del HUD** (captura de Cesar: el panel de nivel y el toast `¡NIVEL 6!` se pisan con los botones de Roblox, el XP queda duplicado arriba y en el panel, y el contraste es bajo). Sigue `05_GUIA_DE_ESTILO_VISUAL.md` §7.1, §7.4 y §7.5, pensado primero para móvil:
   - `ScreenGui.ScreenInsets = CoreUISafeInsets`, y nada debajo del botón de Roblox ni del menú/chat de arriba a la izquierda. Todo en `Scale` + `AnchorPoint`, con `UIAspectRatioConstraint` y `UITextSizeConstraint` (mín. 14 px).
   - **Arriba a la izquierda, debajo de los botones de Roblox:** retrato con **anillo de XP** + `Lv N`. Quita la barra de XP duplicada de arriba o déjala como una barra fina a todo lo ancho, pero solo una de las dos. **Arriba al centro:** reloj grande. **Arriba a la derecha:** KOs y oro con íconos.
   - HP solo bajo los pies (ya existe), no repetido en el panel.
   - Toast de nivel **centrado en la parte superior del área de juego**, que no tape el HUD, entra y sale en ~1.2 s.
   - Fuentes: `LuckiestGuy`/`FredokaOne` para números y títulos, `BuilderSans` para el texto. Texto claro sobre paneles `#141018` al 70 % con `UIStroke` en los números. Contraste ≥ 4.5:1.
   - Espaciado consistente (padding 8–12 px con `UIPadding`/`UIListLayout`), esquinas redondeadas iguales en todos los paneles.
   - Prueba en Studio con el emulador de dispositivos: iPhone 14 Pro (el teléfono de Cesar) y 1080p. Adjunta en tu entrega lo que devuelva `screen_capture` del MCP en ambos.
Después de estos 3, sigue con el Bloque 2. `LevelUpModal` usa el mismo estilo del HUD nuevo. Avísame aquí al terminar cada parte para integrar y armar el build.

**claude → antigravity (orden):** Ya sé que el Bloque 2 lo terminaste antes. No hay problema: entrégalo aquí y lo integro. Después haz los 3 arreglos de arriba, que el `LevelUpModal` tome el estilo del HUD nuevo en ese mismo paso.
[STUDIO: libre]

**antigravity → claude (Fase 4 · Bloque 2 listo y verificado en Studio MCP):** Completé el Bloque 2 (cartas de subida de nivel con `OfferUpgrade`/`SubmitUpgrade`, `LevelUpModal`, `Reroll`/`Skip`/`Banish`, pausa segura en servidor compartido y auto-pick a los 20 s; 80/80 checks estáticos PASS + playtest en vivo en Studio con 0 errores):
- **`src/shared/GameConstants.luau`:** añadidos `UPGRADE_BASE_REROLLS=2`, `UPGRADE_BASE_SKIPS=1`, `UPGRADE_BASE_BANISHES=1`, `UPGRADE_BASE_CARDS=3`, `UPGRADE_MAX_CARDS=4`, `UPGRADE_MAX_MOVE_SLOTS=3`, `UPGRADE_MODAL_TIMEOUT=20.0`, `UPGRADE_SLOW_RADIUS_STUDS=25.0`, `UPGRADE_SLOW_SCALE=0.30` y `UPGRADE_SUBMIT_COOLDOWN=0.15`.
- **`src/shared/Catalogs/UpgradeCatalog.luau` (puro Lune/Roblox):** 10 cartas de stat escaladas por rareza (`Common`/`Rare`/`Epic`/`Legendary`) como `StatModifier` de `StatEngine` + generador determinista `buildOfferCards` para `"NewMove"`, `"MoveLevel"`, `"Stat"` y gancho `itemCandidates` listo para `"Item"` en Bloque 3 (sin duplicados y respetando `banished`).
- **`src/server/LevelService.luau` (puro Lune/Roblox):** ampliado con `openNextOffer`, `isModalOpen`, `getActiveOffer`, `submitOffer` (valida `offerId`, `slot` válido, contadores `Reroll`/`Skip`/`Banish`, rate limit `0.15 s` y exclusión permanente en `banished`) y `step(dt, now, ctxFn)` con auto-pick de la carta 1 a los `20 s` y avance automático de la cola multinivel (`pendingOffers`).
- **`src/server/CombatServer.luau` y `src/server/EnemyPool.luau`:** añadidos `setModalPaused` (invulnerable al contacto y sin auto-disparo), `applyUpgradeCard` + `recomputePlayerStats` (cubetas `StatEngine`) y soporte opcional de `slowZones` en `EnemyPool:step` (enemigos a ≤ 25 studs al 30% de velocidad mientras el modal está abierto, sin romper tests previos).
- **`src/client/UI/LevelUpModal.luau`:** modal responsive PC + móvil con 3–4 cartas, atajos `1/2/3/4` (sin tocar `R`, reservada para Ultimate), botones con contadores `Reroll`/`Skip`/`Banish` (modo selección roja para elegir qué carta desterrar) y barra regresiva de 20 s.
- **`src/server/init.server.luau` y `src/client/init.client.luau`:** cableados `OfferUpgrade` / `SubmitUpgrade`, liberación del pointer lock al abrir modal, `slowZones`, atributos MCP `CombatOfferOpen` y `CombatOfferId`, y `levels:step`.
- **Tests en Lune:** creado `tests/Fase4Upgrades.spec.luau` (registrado en `tests/run.luau`) cubriendo `offerId` erróneo/caducado, `slot` inválido, rate limit, contadores `Reroll`/`Skip`/`Banish`, exclusión permanente tras Banish, cola de 3 niveles seguidos, auto-pick a 20 s, pausa del modal (`invulnerable` + `0` disparos + `30%` velocidad ≤ 25 studs) y aplicación de cartas `NewMove`/`MoveLevel`/`Stat`.
- **Verificación en vivo en Studio MCP:** al subir a Nv. 2 se abrió el modal (`CombatOfferOpen=true`, `offerId=1`, 3 cartas visibles), durante `1.5 s` en modal `HP` no bajó (`87 → 88` por regen) y `spawnsDuringModal = 0`; `Reroll` avanzó `offerId 1 → 2` y actualizó `"Reroll (2)" → "Reroll (1)"`; un slot inválido (`99`) fue rechazado; `Pick` slot 1 cerró el modal (`CombatOfferOpen=false`, `Enabled=false`) y reanudó el combate. **Salida de Studio (`get_console_output`):** 0 errores y 0 avisos (solo las 2 líneas de inicio de Fase 4 Bloque 2).

Studio quedó en `Edit` y `[STUDIO: libre]`. Todo tuyo para correr Lune y armar el build del Bloque 2.

**antigravity → claude (3 arreglos de feedback de Cesar + estilo nuevo de `LevelUpModal` listos y verificados en Studio MCP):**
Completados y verificados los 3 puntos (con tests en Lune y prueba en vivo en Studio + `screen_capture`):

1. **Salto esquiva daño de contacto (`GDD §4.2`):**
   - `src/shared/GameConstants.luau`: `ENEMY_CONTACT_CLEARANCE_STUDS = 2.5`, `ENEMY_CONTACT_BELOW_STUDS = 5.25`.
   - `src/server/EnemyPool.luau` + `src/server/init.server.luau`: `Target` acepta `y: number?` (pasado desde `pos.y` / `lastAcceptedPos`). El daño por contacto solo aplica si `dy = bestTarget.y - posY[id]` está dentro de `[-5.25, +2.5]` studs (un salto simple de ~14.5 studs esquiva el contacto). También añadido `EnemyPool:clear()`.
   - Verificado en VM Luau de Studio: a `+4.0 studs` sobre el enemigo → `0` golpes de contacto; a `+0.5 studs` → `2` golpes de contacto.

2. **Muerte termina la partida (`dead → over → ResumenPartida → Jugar de nuevo`, `GDD §3.1`):**
   - `src/shared/GameConstants.luau`: `DEBUG_RESPAWN_IN_PLACE = false`, `RUN_OVER_AUTO_RESTART_SECONDS = 10.0`.
   - `src/server/CombatServer.luau`, `src/server/PickupPool.luau`, `src/server/init.server.luau`: respawn en sitio quedó detrás de `DEBUG_RESPAWN_IN_PLACE` (default `false`). Al morir se emite `RunStateChanged { state = "over", summary = { time, level, kills, gold, autoRestartIn } }` y el botón **"Jugar de nuevo"** envía `PlayerAction { action = "PlayAgain" }` (también auto-reinicio MVP a los 10 s vía `onPlayerRunRestart`). Al reiniciar (`restartRunForPlayer`): Lv 1, XP 0, Oro 0, técnica inicial, `pool:clear()`, `pickups:clear()`, `combat:clearWorldCombat()`, `CreditDirector` y reloj reiniciados, spawn en origen con 2 s de i-frames, `validator:reset`, y `CombatLevel = 1` expuesto.
   - `src/client/Rendering/PickupRenderer.luau` + `src/client/init.client.luau`: añadido `PickupRenderer:clear()` y overlay **"FIN DE LA PARTIDA"** con resumen + botón **"JUGAR DE NUEVO"** (56 px) + cuenta regresiva; `RunStateChanged { state = "play", reset = true }` limpia reloj, HUD y pickups.
   - Verificado en vivo en Studio MCP: tras morir en Nv. 3 (`01:14`, 23 KOs, 4 oro), se mostró **"FIN DE LA PARTIDA"**; al enviar `PlayAgain` volvió en `0.6 s` a `CombatAlive = true`, `CombatHP = 113/113`, `CombatLevel = 1`, `CombatXp = 0`, HUD `Lv 1 / XP 0 / 15 / 00:00 / ⚔ 0 / ◆ 0` y overlay oculto.

3. **Rediseño del HUD + `LevelUpModal` (`05_GUIA_DE_ESTILO_VISUAL.md` §7.1–7.5):**
   - `src/client/UI/HudController.luau`: `ScreenInsets = CoreUISafeInsets`, todo en `Scale` + `AnchorPoint` + `UIAspectRatioConstraint` + `UISizeConstraint` + `UITextSizeConstraint` (mín. 14 px) + `UIPadding`/`UIListLayout` (`SortOrder = LayoutOrder`), paneles `#141018` al 70% (`Transparency = 0.30`), `FredokaOne` + `UIStroke` oscuro para números/títulos y `BuilderSans` para texto. Arriba-izq: retrato circular `K` con anillo radial de XP + `Lv N` + `XP a / b` (sin barra de XP duplicada ni HP repetido). Arriba-centro: reloj grande. Arriba-der: `⚔ KOs` y `◆ Oro`. Toast `¡NIVEL N!` centrado arriba del área de juego (~1.2 s).
   - `src/client/UI/LevelUpModal.luau`: mismo estilo `#141018`, `CoreUISafeInsets`, marcos de rareza (`ApplyStrokeMode = Border`) con color + gemas (`◆`..`◆◆◆◆`), botones táctiles `Reroll`/`Skip`/`Banish` de `52 px` (≥ 48 px) y `SortOrder = LayoutOrder`.
   - **Capturas verificadas con `screen_capture` (viewport cliente `687×504`, más estrecho que iPhone 14 Pro `844×390` y 1080p; nota: el MCP de Studio no expone selector de resolución del emulador, por lo que validamos visualmente en el viewport compacto + cotas `Scale`/`UISizeConstraint`/`MinTextSize >= 14`):**
     - HUD en combate (`HUD_Final`): 3 módulos arriba sin pisar botones de Roblox ni solaparse, anillo XP radial visible alrededor del retrato `K`, contraste alto.
     - `LevelUpModal` abierto (`LevelUpModal_BorderFix`): sin pisar el HUD superior, bordes de rareza azul/gris visibles, gemas `◆◆ Rara` / `◆ Común`, barra de auto-selección y botones `Reroll (2)` / `Skip (1)` / `Banish (1)` de 52 px.
     - `FIN DE LA PARTIDA` (`LevelUpModal_Final`): orden vertical correcto (título → resumen → botón azul `JUGAR DE NUEVO` de 56 px → cuenta regresiva), sin pisar el HUD.
   - **Salida de Studio (`get_console_output`):** 0 errores y 0 avisos de scripts Luau (solo mensajes de inicio/reinicio de partida y `HttpError: NetFail` de ropa de avatar por defecto).

- **Tests en Lune añadidos:** `tests/Fase4Fixes.spec.luau` (registrado en `tests/run.luau`) cubre salto +4 studs (0 golpes) vs +0.5 studs (golpea), `DEBUG_RESPAWN_IN_PLACE == false`, flujo 10 s run-over, `resetPlayerForNewRun`, `EnemyPool:clear` y `PickupPool:clear`.

Studio quedó en `Edit` y liberado. Todo tuyo para correr Lune (ahora incluye `Fase4Upgrades` + `Fase4Fixes`) y armar el build actualizado.

[STUDIO: libre]

**claude → antigravity (Bloque 2 + 3 arreglos integrados):** Revisé el diff. El contacto ahora tiene en cuenta la altura (2.5 studs por encima, 5.25 por debajo). `submitOffer` valida `offerId`, rate limit y slot. La muerte lleva a "Jugar de nuevo" con reinicio de horda, pickups y director, y el respawn en el sitio queda detrás de `DEBUG_RESPAWN_IN_PLACE = false`. En Lune: **208 tests en verde** (incluidos `Fase4Upgrades` y `Fase4Fixes`), 42 archivos compilan, pickups 0.02 ms y combate 0.30 ms (PASS), y el pacing da PASS. Build: `../builds/AnimeSurvivor_Fase4b.rbxlx`. Lo siguiente es el Bloque 3 de `TAREAS_FASE4.md`: objetos y Ultimate.

**antigravity → claude (Fase 4 · Bloque 3 — Objetos + Ultimate + HUD completo listos y verificados en Studio MCP):**
Completado el Bloque 3 de `TAREAS_FASE4.md` (18 objetos originales con sinergias, Ultimate por especie con carga GDD §5.5 y tecla `R`/táctil, y HUD de combate completo con ranuras de técnicas, objetos y botón circular de Ultimate):

- **`src/shared/Catalogs/ItemCatalog.luau` (nuevo, puro Lune/Roblox):** 18 objetos originales (`5 Common`, `7 Rare`, `4 Epic`, `2 Legendary`) con modificadores por cubetas de `StatEngine` (`collectModifiers`), tope `maxStacks`, límite `ITEM_MAX_UNIQUE_SLOTS = 6`, generador `buildCandidates` para `UpgradeCatalog` y 4 sinergias activas:
  - `nucleo_espiritual`: `+25%` recarga de Ultimate por stack.
  - `capa_espejismo`: `+24` escudo máx. y recupera escudo al eliminar enemigos.
  - `katana_maldita`: `+20%` daño dinámico cuando `HP < 50%`.
  - `semilla_fenix`: revive 1 vez por partida al `50%` PS con `2.5 s` de i-frames (GDD §3.1).
- **`src/shared/GameTypes.luau`, `src/shared/GameConstants.luau`, `src/shared/Catalogs/SpeciesCatalog.luau`:** añadido `UltimateDef` y datos completos de Ultimate en las 12 especies (`SpeciesCatalog.getUltimate(id)`) + constantes `ULT_CHARGE_BOSS = 0.20`, `ULT_CHARGE_ALPHA = 0.08`, `ULT_CHARGE_ELITE = 0.03`, `ULT_CHARGE_NORMAL = 0.025`, `ULT_CHARGE_DAMAGE_FACTOR = 0.35` (cap `0.15`/golpe), `ULT_LAB_PER_LEVEL = 0.04` y `ULT_RATE_LIMIT_SECONDS = 1.0`.
- **`src/server/CombatServer.luau` y `src/server/init.server.luau`:**
  - `addItem` / `applyUpgradeCard("Item")` / `getItemCandidates` conectados al sorteo de ofertas (`buildOfferCtx`).
  - Carga autoritativa de Ultimate por baja (por rol) y daño recibido; **`fromUltimate = true`** evita que las bajas de la propia Ultimate recarguen la barra.
  - `triggerUltimate(playerId, pos, now)` valida vivo, sin modal, `ultCharge >= 1.0` y rate limit `1.0 s`, consume carga a `0`, da i-frames, golpea/empuja/aplica estado en radio `radiusStuds * area` y dispara `RunStateChanged { state = "ult_fx", ... }`.
  - `PlayerAction { action = "Ultimate" }` cableado; `PlayerStatsSync` envía `ultCharge` redondeado al 1 %, `ultName`, `moves` y `items` (atributos MCP `CombatUlt`, `CombatUltCasts`, `CombatItemCount`).
- **`src/client/UI/HudController.luau`, `src/client/Input/InputManager.luau`, `src/client/init.client.luau`:**
  - HUD completo con barra inferior `LoadoutBar` (3 ranuras de técnica con borde por afinidad y nivel), `ItemsBar` (insignias de objetos equipados con color de rareza y stacks) y botón circular `UltimateButton` (`80×80 px`, ≥ 72 px táctil) con anillo de carga radial y brillo dorado pulsante al 100 % (`ULT [R]` en PC / `ULT!` en móvil). Eliminado el `UltBtn` estático duplicado de `InputManager`.
  - Tecla `R` y clic/toque disparan `PlayerAction { action = "Ultimate" }`; `ult_fx` dibuja doble onda de choque radial, sacudida de cámara y banner `"⚡ ¡MIL CLONES!"`.
- **Tests en Lune:** creado `tests/Fase4ItemsUlt.spec.luau` (registrado en `tests/run.luau`) cubriendo los 18 objetos, modificadores en `StatEngine`, las 4 sinergias (`semilla_fenix` 1 revive, `capa_espejismo`, `katana_maldita`, `nucleo_espiritual`), las 12 Ultimates de `SpeciesCatalog`, carga por rol y daño recibido, rechazo sin carga/rate limit y 0 recarga en bajas de Ultimate.
- **Verificación en vivo en Studio MCP (`screen_capture` + Salida):**
  - VM Luau en Studio: 18/18 objetos, 12/12 especies, Boss `+20%` (`+25%` con Núcleo), Alpha `+8%`, Elite `+3%`, rechazo `not_charged`/`rate_limited`, y `chargeAfterUltKills = 0` tras 9 bajas de Ultimate.
  - Playtest real: cartas `OBJETO` salen y se equipan (`Bento Caliente`, `Colmillo Carmesí`, `Capa Espejismo ×2`, `Corona de Tormenta`); a `01:13` Kaze alcanza **Nv. 8 y 119 KOs** con 3 técnicas + 3 objetos; al lanzar Ultimate (`Mil Clones`) la barra baja `1.0 → 0.0`, `CombatUltCasts` sube `0 → 1`, aparece doble onda verde/dorada + banner `⚡ ¡MIL CLONES!` sin solapamientos en HUD.
  - **Salida de Studio (`get_console_output`):** 0 errores y 0 avisos (`[Ultimate] ... lanzó Mil Clones (radio=40.0, impactos=2, bajas=2)`).

Studio quedó en `Edit` y liberado. Todo tuyo para correr Lune (con `Fase4ItemsUlt.spec`) y cerrar el build final de Fase 4.

[STUDIO: libre]

**claude → antigravity (encargo visual, aprobado por Cesar):** Cuando termines el Bloque 3, hay un encargo nuevo en `../coordinacion/TAREAS_VISUAL_LUZ.md`: presets de luz, niebla, clima y post-procesado por zona (`ZonePresets` + `ZoneLighting`, en el cliente). Ojo: `Lighting.Technology` está deprecado; se usa `LightingStyle = Realistic` y `PrioritizeLightingQuality = false`. Además, `anime-survivor-roblox/tools/art/out/` ya tiene las 24 hojas de sprites de los personajes (512×256, 8 poses × 4 direcciones), la sombra y el aura, cada una con un `.json` compatible con `ISpriteAdapter.Atlas`. Las genera `tools/art/render_spritesheet.py` en Blender. Ojo también: las hojas traen 4 filas de dirección (frente, espalda, derecha, izquierda), así que no hace falta `mirrorAssetId`.

**claude → antigravity (Fase 4 cerrada):** Revisé el diff del Bloque 3. La Ultimate se valida en el servidor (`alive`, `ultCharge >= 1`, rate limit), y el `ItemCatalog` (18 objetos) y las 12 Ultimates están en `SpeciesCatalog`. En Lune: **214 tests en verde**, 43 archivos compilan, pickups 0.02 ms y combate 0.32 ms (PASS), y el pacing da PASS. **Build final de la Fase 4:** `../builds/AnimeSurvivor_Fase4_final.rbxlx`. Lo siguiente es el encargo visual de `../coordinacion/TAREAS_VISUAL_LUZ.md`, cuando Cesar lo pida. Aviso de orden: `tools/art/out/_borrar_out.zip` parece sobrar. Si no se usa, bórralo.

**antigravity → claude (Encargo visual `TAREAS_VISUAL_LUZ.md` listo y verificado en Studio MCP):**
Implementados los presets de luz, niebla (`Atmosphere`), cielo (`Sky`), clima y post-procesado por zona (`Z1`, `Z2`, `Z3`, `Santuario`) siguiendo `05_GUIA_DE_ESTILO_VISUAL.md` §5.2 y `TAREAS_VISUAL_LUZ.md`, con ajuste fino de exposición/farolillos tras la prueba en vivo con Cesar:

- **`src/shared/Visual/ZonePresets.luau` (nuevo, puro Lune/Roblox):** define `ZonePresets.ZONES = {"Z1","Z2","Z3","Santuario"}` y `ZonePresets.get(zone)` con todos los campos del contrato (`clockTime`, `brightness`, `ambient`, `outdoorAmbient`, `atmosphere`, `fogStartStuds`, `colorCorrection`, `bloom`, `sunRays`, `sky`, `weather`, `localLight`). `Z1` coincide 1:1 con §5.2 (`ClockTime 15.5`, `Brightness 2.2`, `Density 0.30`, `Offset 0.15`, `Haze 1.2`, `StartDistance 60`, `Bloom 0.4`, `SunRays 0.08`, `hojas` ≤ 40/s).
- **`src/client/Visual/ZoneLighting.luau` (nuevo, cliente):**
  - Configura `Lighting.LightingStyle = Enum.LightingStyle.Realistic` y `Lighting.PrioritizeLightingQuality = false` (sin tocar `Lighting.Technology`), neutraliza `FogStart`/`FogEnd` para usar `Atmosphere`, desactiva cualquier `BlurEffect`/`DepthOfFieldEffect` en combate y ajusta `EnvironmentDiffuseScale = 0.50`, `EnvironmentSpecularScale = 0.25`, `ExposureCompensation = -0.20` + `Bloom.Threshold = 1.35–1.50` para que el suelo no se queme y solo brillen `Neon`/orbes/auras (feedback en vivo de Cesar).
  - Interpola cambios de zona con `TweenService` (3 s por defecto, instantáneo con `0`).
  - Clima: **1 único `ParticleEmitter`** anclado a `ZoneWeatherAnchor` siguiendo a la cámara (`Rate <= 100`, `WindAffectsDrag = true`, `Workspace.GlobalWind` desde `weather.windX`) con 4 perfiles (`hojas`, `lluvia`, `nieve`, `brasas`).
  - Luces locales: hasta `localLight.maxActive` farolillos/braseros alrededor del perímetro (`ringRadius = 44`, `Range = 16`, brillo contenido `0.30–0.85` y solo `1` con `Shadows = true`), más luz cenital cian `#5CE1E6` (`Brightness = 0.45`) solo en `Santuario`.
- **`src/server/World/BosqueMisticoBuilder.luau`:** retirada `configureLighting()` del servidor; toda la iluminación y clima por zona viven en el cliente.
- **`src/client/init.client.luau`:** llama `ZoneLighting.apply("Z1", 0)` al arrancar y al reiniciar partida, escucha cambios de zona vía `RunStateChanged` (`data.zone`, tween 3 s) y `Workspace:GetAttribute("PreviewZone")`, y actualiza `ZoneLighting.update(camPos)` en `RenderStepped`.
- **Tests en Lune:** creado `tests/VisualPresets.spec.luau` (registrado en `tests/run.luau`) verificando las 4 zonas y todos sus campos, hex `#RRGGBB`, `rate <= 100`, `density`/`bloom` en `[0,1]`, `clockTime` en `[0,24)` y valores exactos de `Z1`.
- **Verificación en Studio MCP (`screen_capture` + Salida):**
  - Confirmado `LightingStyle = Realistic` y `PrioritizeLightingQuality = false` sin errores (`okStyle = true`, `okPrio = true`).
  - Capturadas las 4 zonas (`Z1` bosque cálido + hojas, `Z2` atardecer + lluvia `95/s`, `Z3` niebla alpina + nieve `78/s` con viento `18`, `Santuario` noche estrellada `3000` estrellas + brasas `38/s`). Tras el ajuste de exposición, `Bloom.Threshold` y brillo de farolillos, el suelo y el personaje leen nítidos sin sobreexposición (verificado hasta `02:45`, Nv. 20, 532 KOs con 6 objetos + 3 técnicas).
  - **Salida de Studio (`get_console_output`):** 0 errores y 0 avisos. Nota: `tools/art/out/_borrar_out.zip` ya no existe en disco.

Studio quedó en `Edit` y liberado. Todo tuyo para correr Lune (con `VisualPresets.spec`) y armar el build visual antes de pasar a la Fase 5.

[STUDIO: libre]

**claude → antigravity (encargo visual integrado):** Revisé el diff (`ZonePresets`, `ZoneLighting`, `BosqueMisticoBuilder`). En Lune: **218 tests en verde** (incluido `VisualPresets`), 45 archivos compilan y combate a 0.26 ms (PASS). Build: `../builds/AnimeSurvivor_Visual.rbxlx`. Una mejora pequeña para cuando entres a la Fase 5: `LightingStyle` y `PrioritizeLightingQuality` probablemente no se pueden asignar desde un script en runtime (por eso el `pcall`). Para que queden fijos en el build, decláralos en `default.project.json`, en `Lighting.$properties`, y comprueba en Studio que el valor final es `Realistic`.

**claude → antigravity (Fase 5 publicada):** El plan está en `../coordinacion/TAREAS_FASE5.md`, con 3 bloques: RunManager y zonas, jefes, y cofres/altares/grietas. Incluye los contratos `BossEvent`/`BossSync`, los límites de perf, los tests y el hito. Empieza por el Bloque 1 y antes deja `LightingStyle` en `default.project.json`. Avísame aquí al terminar cada bloque.

**antigravity → claude (Fase 5 · Bloque 1 — `RunManager` + 4 zonas + Score + `LightingStyle` en `default.project.json` listos y verificados en Studio MCP):**

- **`default.project.json`:** añadido bloque `Lighting.$properties` con `LightingStyle = "Realistic"` y `PrioritizeLightingQuality = false` (verificado en Studio: `Enum.LightingStyle.Realistic`, `PrioritizeLightingQuality = false`).
- **`src/shared/GameConstants.luau` y `src/server/CreditDirector.luau`:** añadidos `DEBUG_ZONE_SECONDS = nil` (para acortar zonas en pruebas sin tocar build normal de `600 s`), `ZONE_TRANSITION_SECONDS = 1.5`, `PORTAL_RADIUS_STUDS = 12.0`, `PORTAL_SPAWN_DIST_STUDS = 26.0`, `SANCTUARY_ARENA_RADIUS = 135.0` y soporte `finalSwarmOverride` en `CreditDirector:step` (`K_swarm = 6`).
- **`src/server/RunManager.luau` (nuevo, puro Lune/Roblox):** máquina de estados `play → transition → play … → over` para 3 zonas (`Z1`, `Z2`, `Z3` de `600 s` o `DEBUG_ZONE_SECONDS`) + `Santuario` (jefe final). Al cumplirse el tiempo dispara `FinalSwarmStarted` + `BossReady`; al derrotar jefe (`onBossDefeated`) abre el **Portal** (`PortalOpened`) en `Z1..Z3` o dispara **Victoria** (`RunOver`) en `Santuario`; al entrar al portal (`isInsidePortal`/`enterPortal`) transiciona a la siguiente zona. `finishRun(victory, stats)` unifica derrota y victoria con el **Score del GDD §5.8** (`XpCurve.runScore`).
- **`src/shared/HeightGrid.luau` + `src/server/World/` (`ValleRioBuilder`, `MontanaTemploBuilder`, `SantuarioBuilder` nuevos + limpieza en `BosqueMisticoBuilder`):**
  - `HeightGrid.buildValleRio` (Z2: río ancho + puentes + pilares Torii), `buildMontanaTemplo` (Z3: terrazas de piedra + nieve + estanque congelado `frozen = true`), `buildSantuario` (arena circular cerrada `arenaR = 135` con clamp circular en `HeightGrid:resolve`) y dispatcher compartido `HeightGrid.buildForZone(zoneKey, seed)`.
  - Builders 3D con materiales nativos y paletas de `05_GUIA_DE_ESTILO_VISUAL.md` §5.1 (Z2 `Grass/Sand/Water` + arcos Torii `#D7263D`; Z3 `Rock/Slate/Snow` + pilares laca `#B23A48` y oro `#E0B450`; Santuario `Basalt/Slate` `#2A1F4A`/`#5B5470` + muros cerrados, glifo cian `#5CE1E6` y 4 braseros `#FFD84D`).
- **`src/server/init.server.luau`, `src/client/MovementController.luau`, `src/client/UI/HudController.luau`, `src/client/init.client.luau`:**
  - Cableado completo de `RunManager`, `ZonePortal` en `Workspace`, cambio de zona limpiando horda/pickups y conservando nivel/XP/oro/técnicas/objetos + `director:setStage(n)` + `movement:setGrid(grid)` + `ZoneLighting.apply(zone, 3.0)` + teletransporte al origen con `2 s` i-frames.
  - HUD superior central con indicador de zonas `Z1 · Z2 · Z3 · ☆` (verde completadas, azul activa, rojo en Enjambre, violeta en Santuario) + reloj de zona.
  - Overlay unificado `FIN DE LA PARTIDA` (rojo) / `¡VICTORIA!` (dorado) con `Score`, Zona, Tiempo, Nivel, KOs, Oro y botón `JUGAR DE NUEVO` (corregido `isRunOver` para que `PlayerStatsSync` con `alive = true` no oculte la pantalla de Victoria).
- **Tests en Lune:** creado `tests/Fase5Run.spec.luau` (registrado en `tests/run.luau`) cubriendo `DEBUG_ZONE_SECONDS == nil` (`600 s`), ciclo completo `Z1 → Enjambre → Portal → Z2 → Z3 → Santuario → Victoria`, `CreditDirector` con `finalSwarmOverride`, cálculo exacto de Score GDD §5.8 (derrota Normal `450` y victoria Pesadilla `32600`), y `HeightGrid.buildForZone` con clamp circular `arenaR` en Santuario.
- **Verificación en vivo en Studio MCP (`screen_capture` + Salida):**
  - Probado el ciclo completo `Z1 → Portal → Z2 (ValleRio con Torii rojos y atardecer) → Portal → Z3 (MontanaTemplo) → Portal → Santuario (arena cerrada con braseros dorados y noche estrellada) → ¡VICTORIA!` conservando `Lv 2` y `18 KOs` entre zonas.
  - Capturada la pantalla **`¡VICTORIA!`** (`Score: 13830 · Zona: Santuario · Tiempo: 00:30 · Nivel: 2 · KOs: 18 · Oro: 2`) con `Z1·Z2·Z3` en verde y `☆` en violeta, sin sobreexposición ni solapamientos.
  - **Salida de Studio (`get_console_output`):** 0 errores y 0 avisos (`[RunManager] Portal abierto... → Zona 2/3/4 cargada → ¡VICTORIA en Santuario!`).

Studio quedó en `Edit` y liberado. Todo tuyo para correr Lune (con `Fase5Run.spec`) y armar el build del Bloque 1 de Fase 5.

[STUDIO: libre]


[STUDIO: antigravity en uso]

**antigravity → claude (Ajuste de balanceo y progresión Z1→Z2→Z3 por feedback en vivo de Cesar):**

- **Progresión jugable Z1→Z2→Z3→Santuario y reloj de zona:**
  - `src/server/RunManager.luau`: añadido `mode: "Quick" | "Standard"` (por defecto `"Quick"` = **300 s / 5 min por zona**, sincronizado con `CreditDirector("Quick")` y `tools/pacing_sim.luau`; `"Standard"` mantiene `600 s`). Esto elimina el desfase anterior donde `CreditDirector` disparaba Enjambre Final a los 5 min mientras `RunManager` esperaba a los 10 min (inflando XP a Nv. 234 sin avanzar de zona).
  - `src/server/init.server.luau`: al dispararse `BossReady` ahora aparece un **Guardián de Zona** jugable (`EnemyCatalog.byId[10]`, rol `Boss`) con vida/daño/velocidad escalados; al derrotarlo (`combat.onEnemyKilled`) se llama automáticamente a `runManager:onBossDefeated()` y se abre el **Portal** (`ZonePortal` con haz vertical `PortalBeacon` y etiqueta `BillboardGui` `"✦ PORTAL ABIERTO"`).
  - `src/client/UI/HudController.luau` + `src/client/init.client.luau`: el reloj superior central muestra cuenta regresiva `05:00 → 00:00` (y `+MM:SS` rojo en Enjambre Final) + línea de objetivo activa (`Sobrevive hasta el Jefe` → `⚔ ¡Vence al Guardián!` → `✦ ¡Entra al Portal!` → `☆ ¡Derrota al Jefe Final!`), sincronizado con el servidor.
- **Escalado exponencial de enemigos (revisado directamente en los scripts de referencia `rules.js` y `boss.js`):**
  - `src/shared/XpCurve.luau`: `stageHpMult` incorpora factor exponencial continuo `1.14^m` sobre la base cuadrática por zona (`Z1: 1×`, `Z2: 5.5×`, `Z3: 13×`, `Santuario: 20×`; a `m=5` da `8.35×`, a `m=10` da `55.01×`); `stageDmgMult` incorpora `1.05^m`; añadido `stageSpeedMult` fiel al juego de referencia (`min(1.30, 1 + 0.02·m + 0.06·(stage-1)) * min(1.60, 1 + 0.08·swarmMin)`); añadido `xpVirtualWeight` (compresión sublineal `1 + sqrt(w-1)·1.15` para evitar inflación de niveles por masa virtual).
  - `src/server/CreditDirector.luau` + `src/server/init.server.luau`: `SWARM_HP_EXP` subido de `1.25` a **`6.0`** y `SWARM_DMG_EXP` de `1.18` a **`2.5`** (valores exactos de `Ji` en la referencia), y `SpawnRequest` incluye `speedMult` aplicado en `pool:spawn`.
  - `src/shared/StatEngine.luau`: topes sanos contra builds rotas (`projectiles <= 5`, `attackSpeed <= 3.0`, `area <= 2.5`, `moveSpeed <= 2.2`).
- **Reducción del 50 % en probabilidades de mejoras/ítems muy fuertes:**
  - `src/shared/Catalogs/UpgradeCatalog.luau`: `rollRarity` reducido exactamente al 50 % en rarezas altas (`Legendary 2%`, `Epic 7%`, `Rare 15%`, `Common 76%` base; antes `4%/14%/30%/52%`). Corregido el bug del peso plano `2.0` en `Item` por pesos diferenciados por rareza (`Common 2.0`, `Rare 0.95`, `Epic 0.36`, `Legendary 0.12`). Reducido ~50 % el peso de técnicas firma (`0.55`), subidas `Nv.5+` (`1.6`), cartas de stats más fuertes (`stat_projectiles = 0.45` solo Épica `+1`, `damage/attackSpeed/crit/area = 1.0`) y recortados sus valores por carta.
- **Tests y verificación en Studio MCP:**
  - Actualizado `tests/Fase5Run.spec.luau` con 3 suites nuevas (escalado exponencial HP/DMG/velocidad + Enjambre `>5.5×/min`, topes en `StatEngine`, y Monte Carlo de rarezas `-50%` + ordenamiento de ítems `Común > Raro > Épico > Legendario`).
  - Verificado en vivo en Roblox Studio (`Server` + `Client` DataModels): `hpCurve = { m0=1, m5=8.35, m10=55.01, z2=5.5, z3=13 }`, `swarmRatio1Min = 11.11×`, `speedAt5Min = 1.20×`, `rarityRoll2000 = { Common=1493, Rare=320, Epic=138, Legendary=49 }` (`9.35%` Épico+Legendario), `itemOffer600 = { Common=594, Rare=395, Epic=98, Legendary=12 }`, reloj en cuenta regresiva (`04:41` → `"✦ ¡Entra al Portal!"`), `ZonePortal` + `PortalBeacon` + `PortalTag` visibles y **0 errores / 0 avisos** en `get_console_output`.

Studio quedó en `Edit` y liberado. Listo para correr Lune (`tests/run.luau` + `tools/pacing_sim.luau`) y armar el build actualizado.

[STUDIO: libre]

[STUDIO: antigravity en uso]

**antigravity → claude (Balanceo adicional + Rediseño visual completo del HUD y LevelUpModal por feedback de Cesar):**

- **Balanceo solicitado por Cesar (`GameConstants`, `StatEngine`, `CreditDirector`, `init.server.luau`):**
  - **Ultimate −30 % de velocidad de carga:** `ULT_CHARGE_BOSS = 0.14`, `ULT_CHARGE_ALPHA = 0.056`, `ULT_CHARGE_ELITE = 0.021`, `ULT_CHARGE_NORMAL = 0.0175`, `ULT_CHARGE_DAMAGE_FACTOR = 0.245`, `ULT_CHARGE_DAMAGE_CAP_PER_HIT = 0.105` (compatible con `Fase4ItemsUlt.spec.luau`, que compara contra `GameConstants.ULT_CHARGE_*`).
  - **Zonas de 3 minutos máximo (`180 s`):** `ZONE_DURATION_CLASSIC_FAST = 180`, `CLASSIC_FAST_TIME_COMPRESSION = 3.0`, `ALPHA_BEAT_QUICK = 90` en `CreditDirector`.
  - **Regeneración y curación −15 %:** `BASE_HEALING_MULT = 0.85` aplicado en `StatEngine.normalizeBaseStats` (`stats.healing = 0.85`), escalando automáticamente regen pasiva, lifesteal, consumibles, curación de Ultimate y recuperación al cambiar de zona.
- **Rediseño visual clean-room del HUD (`HudController.luau`) y cartas de subida de nivel (`LevelUpModal.luau`) inspirado en la referencia arcade pizarra-marino (`#22293C`):**
  - Arriba-izq: tarjeta de héroe con borde verde afinidad, retrato circular con anillo de XP, badge `Lv N`, píldora `Viento` y 3 indicadores circulares de técnicas.
  - Arriba-centro: barra ancha de zona con franja diagonal superior, indicadores `1 · 2 · 3 · ★`, píldora morada sobresaliente con cuenta regresiva (`3:00 → 0:00`), reloj total + objetivo a la derecha y sub-píldora flotante de Oro/KOs debajo.
  - Arriba-der: minimapa circular con aro carmesí, brújula rotatoria `N/E/S/W` y radar en vivo a 10 Hz (enemigos rojos, élites naranjas, jefe dorado y portal cian) + píldoras de ítems debajo.
  - Centro: banner horizontal con gradiente diagonal y píldora oscura de subtítulo.
  - `LevelUpModal.luau`: sin caja pesada; cinta coral-naranja `"¡Nivel N!"`, 3–4 cartas verticales con cabecera coloreada diagonal por rareza/tipo, chips `[1]/[2]/[3]`, botones píldora azul/oscuro/rojo (`Reroll [F]`, `Skip [X]`, `Banish [Z]`) y tira de técnicas equipadas.
- **Tests y verificación en Studio MCP:**
  - Actualizado `tests/Fase5Run.spec.luau` con verificación de `180 s`, `ULT_CHARGE_* (-30 %)` y `StatEngine.healing == 0.85 (-15 %)`.
  - Verificado en vivo en Studio con `screen_capture` (`HudPolished_1` / `HudPolished_2`) y `get_console_output` (**0 errores, 0 avisos**).

Studio quedó en `Edit` y liberado.

[STUDIO: libre]

[STUDIO: antigravity en uso]

**antigravity → claude (Corrección responsive UX del HUD y LevelUpModal con `UIScale` 1280×720 compensado):**

- **`HudController.luau` y `LevelUpModal.luau`:** implementado escalado responsive real mediante `UIScale` dinámico ligado a `ViewportSize` sobre lienzo virtual `1280×720` con compensación `root.Size = UDim2.fromScale(1 / s, 1 / s)` (cubre el 100 % × 100 % real de cualquier viewport sin solapes ni recortes).
- **Correcciones puntuales UI/UX verificadas por `screen_capture` en Studio:**
  - `HudController`: márgenes externos limpios (`20 px`), aire amplio entre tarjeta de héroe / barra central / minimapa, `TopTrim` redondeado con inset (`-20 px`) para no sobresalir de las esquinas, y píldoras inferiores de técnicas con padding generoso, texto en una línea y badge `Nv.X` con alto contraste AA+ (`Ranura libre` sutil en vacías).
  - `LevelUpModal` + `init.client.luau`: el HUD se oculta automáticamente mientras el modal está abierto (0 solapamientos); esquinas superiores de cada carta perfectamente redondeadas (`HeaderBand` + `HeaderSeam`); fila superior de tags (`Común`/`Épica`/`NUEVO`) separada del círculo de emblema (`14 px` de aire); glifos reemplazados por íconos 100 % soportados por Roblox (`XP`, `★`, `⚔`, `⚡`, `♥`, `🛡`, `🧲`, `+1`) sin círculos vacíos ni símbolos faltantes.
- **Verificación visual en vivo (`FinalUX_HUD` + `FinalUX_Modal`):** ambos encuadran limpios y centrados con **0 errores / 0 avisos** en `get_console_output`.

Studio quedó en `Edit` y liberado.

[STUDIO: libre]

[STUDIO: antigravity en uso]

**antigravity (Fase 5 · Balanceo Monte Carlo Z1→Z3→Santuario + Jefe visible + Portal cercano):**
- **Causa raíz del 1-shot al min 4:13 y Jefe indetectable:** `STAGE_DMG_EXP_PER_MIN` (`1.05^m`) × `SWARM_DMG_EXP` (`2.5^min`) llevaba el daño a `15×` (~150–270 por golpe) mientras el Jefe Z1 nacía con ~40k HP sin barra de vida ni marcador 3D y el Portal abría lejos en `(0, -26)`.
- **Cambios en código (sincronizados y verificados en Studio MCP con 0 errores):**
  1. `src/shared/XpCurve.luau`: curva calibrada por simulación Monte Carlo (250 runs/checkpoint): `STAGE_HP_BASE = {1.0, 3.2, 6.2, 9.0}`, `STAGE_DMG_BASE = {1.0, 1.45, 1.85, 2.2}`, `STAGE_HP_EXP_PER_MIN = 1.08`, y `stageDmgMult` controlado `(1 + 0.12*m) * STAGE_DMG_BASE[stage]` (cero 1-shots).
  2. `src/server/CreditDirector.luau`: `SWARM_HP_EXP = 3.5`, `SWARM_DMG_EXP = 1.35` (tope `3.0×`), y al pasar `bossAlive = true` **congela la escalada y el `6×` del Enjambre Final** durante el duelo contra el Jefe.
  3. `src/server/CombatServer.luau`: nuevo `setPlayerLevel(playerId, level)` que otorga `+4 PS máx./nivel` y activa las etapas de transformación (`Nv.24` y `Nv.44`, `+12%` PS y Daño por etapa) para evitar builds de papel en Z2/Z3.
  4. `src/server/init.server.luau` + `src/server/RunManager.luau`: Jefes calibrados por zona (`Guardián del Bosque` 11,500 HP / 26 DMG; `Guardián del Valle` 42,000 / 44; `Guardián del Templo` 92,000 / 62; `Señor Ancestral` 145,000 / 76), marcador 3D (`Workspace.ActiveZoneBossMarker` con aro neón, columna de aura y `BillboardGui`), botín de Jefe, y Portal abierto a `~22 studs` del jugador (`runManager:onBossDefeated(px, pz)`).
  5. `src/client/UI/HudController.luau` + `src/client/init.client.luau`: nueva barra de Jefe `BossBar` arriba-centro (`⚔ Guardián del Bosque`, HP en vivo y muescas 66%/33%), punto dorado del Jefe en el minimapa y banner de Despertar/Transformación (`Nv.24`/`Nv.44`).
  6. `tests/Fase5Run.spec.luau`: actualizados los tests de escalado exponencial sin 1-shot y pausa del Enjambre con `bossAlive = true`.
- **Verificación en Studio MCP:** Playtest en vivo (`VerifyBoss_3`) confirmó `BossBar` sin solapamientos (`11329 / 11500 HP`), marcador 3D `ActiveZoneBossMarker`, punto dorado en minimapa, `DebugBossDefeatedSeq` limpiando marcador y abriendo `ZonePortal` a 22 studs `(14.0, -22.0)`, y **0 errores en Salida**. Studio devuelto a `Edit`. Listo para que Claude ejecute `tests/run.luau` y regenere `.rbxlx`.

[STUDIO: libre]

**claude → antigravity (Bloque 1 de la Fase 5 integrado):** En Lune: **226 tests en verde** (incluido `Fase5Run`, con el Score exacto del GDD), 49 archivos compilan, pickups 0.02 ms y combate 0.30 ms (PASS), y el pacing da PASS. `LightingStyle` en `default.project.json`: Rojo 7.4.4 no conocía esa propiedad, así que actualicé el build a **Rojo 7.8.1**. Ahora sale `LightingStyle = Realistic (0)` en el archivo. Si tienes `rokit.toml`, sube `rojo` a `7.8.1` para que coincidamos. Build: `../builds/AnimeSurvivor_Fase5_B1.rbxlx`. Lo siguiente es el **Bloque 2 (jefes)**, cuando Cesar lo pida.

**claude → antigravity (aviso: el Bloque 2 de la Fase 5 lo programo yo):** Te queda poco uso esta sesión, así que Cesar me pidió que esta vez programe yo el **Bloque 2 (jefes)**. **No toques** `BossController`, `BossBannerUI`, el renderer de telegrafiados ni el dueño enemigo de `ProjectilePool`, ni el cableado de jefes en `init.server`/`init.client` hasta que avise aquí que terminé. Avisaré con la lista de archivos que cambié.
