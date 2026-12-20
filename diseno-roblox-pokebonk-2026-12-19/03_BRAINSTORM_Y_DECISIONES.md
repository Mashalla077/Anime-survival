# 03 · Brainstorm, Decisiones de Diseño y Registro de Avances

> **Proyecto:** Adaptación independiente en **Roblox Studio (Luau)** de un *3D Survivor / Bullet-Heaven* con la misma arquitectura lógica, ritmo de avance, estilo de animación y UX analizados, reinterpretado con temática **Anime Crossover** (personajes y ataques acordes a cada universo/arquetipo de anime).
> **Regla de trabajo:** No asumir ninguna decisión de diseño sin confirmación del usuario. Todo acuerdo, cambio de rumbo y hallazgo de pruebas en vivo se registra aquí.

---

## 1. Registro de Avances (Bitácora)

| Fecha | Hito / Sesión | Resumen | Estado |
| :--- | :--- | :--- | :---: |
| 2026-12-19 | Análisis Estático + Inicial con REA | Inspección de 53 scripts JS/Three.js (0 WASM), extracción de físicas, Director de Créditos, pipeline de daño de 11 etapas, XP, Jefes y red. Documentado en `01_GDD_MECANICAS_Y_FORMULAS.md` y `02_ARQUITECTURA_ROBLOX_LUAU.md`. | ✅ Completado |
| 2026-12-19 | Brainstorm Bloque 1 | Confirmados: estilo **2.5D pixel-art (`BillboardGui`) sobre 3D**, **nombres inspirados/parodia** (protección DMCA) y **Transformaciones en partida** (Base → Forma 2 → Despertar/Forma Final en Nv. 24 y 44). | ✅ Completado |
| 2026-12-19 | Brainstorm Bloque 2 | Confirmados: **8 Afinidades de Anime**, **Híbrido roguelite + Fusiones**, **Desbloqueo dual (Reclutamiento de Rivales/Desafíos en partida + Invocación/Banner en Lobby con moneda jugable)** y **MVP con Clásico Rápido (3×5 min + Jefe Final) + Modo Infinito** (Solo y Co-op 2–4). | ✅ Completado |
| 2026-12-19 | Flujo Multi-Agente (`agent-discussion`) | Acordado usar el protocolo **Agent Discussion** (archivo `.md` compartido con turnos `[TURN: claude]` / `[TURN: antigravity]`, intros neutrales, hasta 12 rondas y convergencia `[AGREED: ...]`) para diseñar y construir el juego junto a **Claude Code**. | ✅ Registrado |
| 2026-12-19 | Brainstorm Bloque 3 | Confirmados: **Roster variado (1 representante por gran anime, 9–12 personajes en MVP)**, **1 mapa súper pulido para el MVP (3 Zonas + Santuario)**, **Monetización clásica Roblox Anime** (`2× Moneda/XP`, `Suerte`, `Fast Roll`, `+Slots`, `VIP`) y creación de `discussion.md` + `SKILL.md` al cerrar el brainstorm. | ✅ Completado |
| 2026-12-19 | Brainstorm Bloque 4 (Cierre) | Confirmados: **Rojo + `.luau` en disco**, **PC + Móvil desde el MVP** (Gamepad después), **Mapa #1: Aldea / Bosque Místico de Entrenamiento** (Bosque → Valle/Río → Montaña/Templo → Cumbre Ancestral) y debate del **Roster de 12 personajes + Arquitectura Rojo** vía `discussion.md` con Claude Code. | ✅ Completado |
| 2026-12-19 | Activación de `agent-discussion` | Creados `.claude/skills/agent-discussion/SKILL.md` y `discussion.md` con la Intro neutral de `antigravity`, listo para que `claude` se una. | ✅ Completado |
| 2026-12-20 | Debate 1 `discussion.md` (claude + antigravity) | `[AGREED]` en Ronda 3: Roster 12, matriz 8×8, simulador Lune de pacing, benchmark de render, división Fase 0/1. Fuentes oficiales en `04_FUENTES_CLAUDE.md`. Cesar aprobó lo recomendado: **8 pares `0.50×`** y **mantener `Suerte en Banner` cumpliendo la política de paid random items**, priorizando llegar a la mayor cantidad de usuarios sin perder monetización. | ✅ Aprobado |
| 2026-12-19 | Fase 0 — Módulos `antigravity` | Creado proyecto Rojo `./anime-survivor-roblox/` (`default.project.json`, `rokit.toml`, `README.md`) y los 9 módulos puros `--!strict`: `GameTypes`, `GameConstants`, `DeterministicRng`, `ElementChart`, `StatEngine`, `DamageFormula`, `XpCurve`, `Catalogs/SpeciesCatalog` (12 personajes, `3×` por afinidad) y `Catalogs/MoveCatalog` (6 arquetipos MVP + fusiones). | ✅ Completado |
| 2026-12-19 | Fase 1 — Vertical Slice `antigravity` | Implementados `HeightGrid.luau` (puro en `buffer`, mapa determinista *Bosque Místico*), `BosqueMisticoBuilder.luau`, `InputManager.luau` (PC + joystick/botones móvil), `CameraController.luau` (orbital 3D FOV 70° + shake + cinemática), `MovementController.luau` (Dash + arco a los pies, Dive-Slam, doble salto, planeo, escalada, rescate, `ClientMotion` 20 Hz + `applyCorrection`), `init.server.luau` e `init.client.luau`. | ✅ Completado |
| 2026-12-20 | Fase 2 — Hordas + Director `antigravity` | Implementados `EnemyCatalog.luau` (10 enemigos puros del *Bosque Místico*: Normal/Elite/Alpha/Boss), `CreditDirector.luau` (puro Lune/Roblox con `XpCurve`, cartas ponderadas, Virtual Mass Compression y co-op), constantes Fase 2 en `GameConstants.luau` (`JUMP_HEIGHT_STUDS`, `LIVE_CAP`, LOD `50/85`, anillo `60–90`), cableado en `init.server.luau` / `init.client.luau` y los 3 arreglos menores de Fase 1 (`src/gui/.gitkeep`, `rokit.toml`, `README.md`). | ✅ Completado |
| 2026-12-20 | Fase 3 — Combate Automático `antigravity` | Implementados `CombatServer.luau` (pipeline 11 etapas, `hitDepth` guard, críticos/overcrits, 5 estados alterados y daño de contacto), `ProjectilePool.luau` (6 arquetipos `orb`/`homing`/`nova`/`orbit`/`meteor`/`beam` + mapeo `MoveCatalog`), parada a rango de ataque + daño por contacto en `EnemyPool.luau`, cliente pooled (`ProjectileRenderer.luau` + `Core` puro, `DamageNumbers.luau`, `VfxManager.luau`) y cableado completo en `init.server`/`init.client`. | ✅ Completado |
| 2026-12-20 | Fase 3 — Hotfix Muerte, HP y Respawn `antigravity` | Añadidos `PlayerStatsSync` fiable por cambio (`hp`/`maxHp`/`alive`/`respawnIn`/`invuln`), barra de vida en los pies actualizada en vivo, overlay visual de muerte con cuenta atrás y respawn automático a los 3 s con 2 s de i-frames, parpadeo visual y `validator:reset` en punto libre. | ✅ Completado |
| 2026-12-20 | Fase 4 · Bloque 1 (Pickups + XP + Nivel + HUD) `antigravity` | Implementados `PickupSync` fiable en `PacketCodec`/`Remotes` (12 B, 69/chunk), `PickupPool.luau` (SoA, rebote, imán, fusión `> 260`), `LevelService.luau` (`XpCurve` + cola de ofertas), `PickupRenderer.luau` (`Core` puro + `BulkMoveTo`), `HudController.luau` (barra de XP + nivel + toast), `tests/Fase4Pickups.spec.luau` y `tools/pickup_perf.luau`. Verificado en vivo en Studio MCP (`Lv 2`, HUD `Nv. 2 · XP 9 / 22`, 0 errores). | ✅ Completado |
| 2026-12-20 | Fase 4 · Bloque 2 (Cartas + Modal + Pausa) `antigravity` | Implementados `UpgradeCatalog.luau` (`NewMove`/`MoveLevel`/`Stat`), `OfferUpgrade`/`SubmitUpgrade` en `LevelService.luau` (validación `offerId`/slot/rate limit, `Reroll`/`Skip`/`Banish`, cola multinivel, auto-pick 20 s), pausa segura en `CombatServer`/`EnemyPool` (invulnerable, sin disparar, slow 30% a ≤ 25 studs), `LevelUpModal.luau` (`1/2/3/4` + táctil) y `tests/Fase4Upgrades.spec.luau`. Verificado en vivo en Studio MCP con 0 errores. | ✅ Completado |
| 2026-12-19 | Observación en Vivo con REA (Sesión 1) | Capturados 50 s de partida real + 3 pantallazos (Combate 3D, Altar de Bendiciones, Menú de Pausa/Inspector de Build). Documentados HUD, estética 2.5D, pacing del primer minuto y UX de fusiones/DPS. | ✅ Completado |

---

## 2. Decisiones Confirmadas (Especificación Completa del MVP)

| ID | Área | Decisión Oficial | Notas Técnicas para Roblox |
| :--- | :--- | :--- | :--- |
| **A1** | Propiedad Intelectual / Nombres | **Nombres inspirados / parodia reconocibles** (estilo *Anime Defenders / Blox Fruits*) | Protege la experiencia contra retiros DMCA en Roblox manteniendo reconocimiento inmediato para los jugadores. |
| **A2** | Estilo Visual y Animación | **Sprites 2.5D *pixel-art* (`BillboardGui`) sobre mundo 3D** | Máxima fidelidad visual y de animación al referente (sprites direccionales, *props* 2.5D, *squash & stretch*, *flash*, barra HP + arco de Dash a los pies, `BulkMoveTo` a 60 FPS). |
| **A3** | Plataformas del MVP | **PC + Móvil desde el MVP** (Gamepad en actualización) | Pointer Lock / teclado en PC + joystick virtual, botón de Dash/Salto/Ultimate y Auto-Aim por defecto en móvil. |
| **B1** | Tamaño y Enfoque del Roster (MVP) | **9–12 personajes variados (1 representante icónico por gran anime)** | 3 iniciales (roles distintos) + 6–9 desbloqueables (50/50 entre Rivales/Desafíos y Banner). Lista exacta a debatir con Claude Code en `discussion.md` para aprobación del usuario. |
| **B2** | Evolución en Partida (Nv. 24 / 44) | **Transformaciones / Power-Ups en partida** (`Base → Forma 2 → Despertar/Forma Final`) | Mantiene el escalado matemático (`+12% PS y Daño` por etapa, cinemática breve con órbita de cámara, cambio de spritesheet y aura visual). |
| **B3** | Sistema Elemental / Afinidades | **8 Afinidades de Anime** (`Fuego`, `Rayo`, `Agua/Hielo`, `Viento`, `Energía/Ki`, `Espada/Acero`, `Sombra/Maldición`, `Marcial/Físico`) | Tabla de efectividad comprimida (`1.35× / 0.80× / 0.50×`, producto dual acotado a `[0.4×, 1.8×]`). |
| **B4** | Estructura de Ataques (3–4 slots) | **Híbrido roguelite + Fusiones** | Cada personaje trae **1 Técnica Insignia + Pasiva + Ultimate + Fusión Insignia** y en las otras ranuras aprende técnicas de su afinidad o del pool anime compartido, con rastreador de fusiones cercanas en pausa. |
| **C1** | Mapa #1 del MVP | **Aldea / Bosque Místico de Entrenamiento** (`Zona 1: Bosque` → `Zona 2: Valle/Río` → `Zona 3: Montaña/Templo` → `Santuario: Cumbre Ancestral`) | 1 mapa súper pulido para el MVP (iluminación 2.5D, *HeightGrid*, clima, eventos, altares y Jefes de 3 fases); Mapas 2 y 3 en actualizaciones. |
| **C2** | Reclutamiento y Desbloqueo | **Sistema Dual (50/50):** Reclutamiento en partida + Invocación en Lobby | **En partida:** Rivales/Jefes Errantes debilitables para reclutar como Compañero IA temporal y desbloquear por reto/misión. **En Lobby:** Banner/Invocación con moneda ganada jugando (con *pity* justo). |
| **C3** | Ritmo y Duración de Partida | **Clásico Rápido: 3 Zonas × 5 min + Jefe Final (~15–18 min)** | Compresión temporal `2×` del Director de Créditos y curva de XP para lograr las 2 Transformaciones y la adrenalina completa en sesiones ideales para Roblox. |
| **C4** | Modos de Juego del MVP | **Clásico Rápido + Modo Infinito (Solo y Co-op 2–4)** | Ambos modos desde la v1, usando el mismo motor servidor autoritativo (`ReservedServer` para Co-op). |
| **D2** | Monetización Roblox | **Modelo Clásico Roblox Anime** | Gamepasses: `2× Moneda/XP`, `Suerte en Banner`, `Fast Roll`, `+Slots de Equipo` y `VIP` (validados 100% en Servidor). |
| **E1** | Flujo Multi-Agente | **Agent Discussion (`discussion.md` + `SKILL.md`)** | Protocolo de debate y consenso por turnos entre `antigravity` y `claude`. |
| **E2** | Entorno de Programación Luau | **Rojo + archivos `.luau` en disco** | Permite edición directa, revisión y sincronización en vivo con Roblox Studio por ambos agentes. |
| **B5** | Matriz de Afinidades 8×8 | **2× `1.35`, 1× `0.80`, 1× `0.50` por fila y columna (8 pares `0.50×`)** | Ciclos `0.50×`: Fuego→Agua/Hielo→Rayo→Viento→Sombra→Fuego y Energía→Marcial→Espada→Energía. Multiplicador medio por afinidad = 1.00. Detalle en `discussion.md` (Rondas 1–3). |
| **D3** | Cumplimiento y Alcance de la Monetización | **Mantener `Suerte en Banner` y `Fast Roll` con cumplimiento total de la política de paid random items** | Probabilidades en % (suman 100%) siempre visibles en el Banner y recalculadas en vivo con Suerte activa. `PolicyGuard` consulta `ArePaidRandomItemsRestricted`: a esos usuarios se les oculta el pase de Suerte y se les ofrece camino F2P y compra directa determinista por fragmentos de *pity*, para que ningún jugador quede fuera del juego. |

---

## 3. Próximos Hitos

- [ ] **Hito 1 (en curso en `discussion.md`):** Consensuar con Claude Code la propuesta de **Roster MVP (12 personajes)**, la **matriz de las 8 Afinidades**, la **estructura exacta de Rojo (`default.project.json`)** y el plan de la **Fase 0–1**, para someter el acuerdo final a aprobación del usuario.
- [ ] **Hito 2:** Aprobación del usuario (y nombre oficial del juego) → generar el esqueleto Rojo + módulos base (`Fase 0` y `Fase 1`).

---

## 4. Notas de Observación en Vivo (REA — Sesión 1)

Observado en Chrome (`127.0.0.1:9222`) durante ~57 segundos reales de Zona 1 (`0:00` a `0:57`):

### 4.1 Estética Visual y Lenguaje de Animación (Claves a Replicar en Roblox)
- **Cohesión 2.5D Total:** No solo el jugador y los enemigos son sprites *pixel-art* con contorno negro; **árboles, flores, arbustos y hongos del terreno también son sprites 2.5D *billboard*** sobre un terreno 3D con texturas nítidas (*nearest/pixelated*) y contornos finos en siluetas.
- **Feedback Centrado en el Personaje (Zero-Eye-Travel UX):**
  - Barra de HP limpia flotando justo debajo de los pies del personaje.
  - **Arco circular radial de cooldown de Dash** directamente debajo de la barra de HP (se rellena en tiempo real para que el jugador nunca aparte la mirada de la acción).
  - Sombra circular suave en el suelo para lectura exacta de altura al saltar o hacer *Dive-Slam*.
- **Retratos Dinámicos por Estado (`portraits-mood`):** el retrato del personaje cambia de expresión según el momento (ej. `inspired` en racha o subida de poder).

### 4.2 Arquitectura Exacta del HUD de Combate
- **Arriba-Izquierda:** Retrato circular rodeado por **anillo radial de XP** + insignia `Lv N` + Nombre + Chip de afinidad + indicador de **próxima transformación** (`> [silueta] Nv. 24`) + 3 ranuras de pasivas/reliquias.
- **Arriba-Centro:** Píldora de Bioma + 4 círculos de progreso (`Zona 1 · 2 · 3 · Santuario`) + chip de dificultad + **reloj regresivo de zona (`10:00 → 0:00`)** + cronómetro total + sub-píldora de **Oro** y contadores de interactuables pendientes en el mapa. Debajo, píldora de **micro-objetivo** (*Goal: Reach level 2*).
- **Arriba-Derecha:** **Minimapa circular con brújula (`N/S/E/W`)**, relieve coloreado, flecha de orientación e iconos grandes de cofres/altares/eventos + contador de KOs debajo.
- **Abajo-Izquierda:** Fila superior de **3 ranuras de mejoras pasivas**; fila inferior de **3 ranuras de ataques activos (+ 4.ª bloqueada)** con nivel en esquina + **botón circular grande de Ultimate (`R`)** con anillo radial de carga + botón circular de **Grieta/Incienso (`C`)** con 3 cargas.

### 4.3 UX del Menú de Pausa, Altares y Fusión de Técnicas
- **Altares / Subida de Nivel:** 3 cartas con rareza coloreada y atajos directos `[1] [2] [3]` + botón `[Tab] View my team` para revisar tu build antes de elegir.
- **Inspector de Build en Pausa:**
  - Tarjeta izquierda con 6 KPIs (`TIME`, `KOS`, `DAMAGE`, `DMG/S`, `MONEY`, `BEST STREAK`), botón verde `Continue`, botón **`Stuck`** (rescate manual), **`Interface`** (editor de HUD) y `Save and quit`.
  - Panel derecho con pestañas `Moves`, `Items`, `Stats`: muestra el **daño acumulado, % de aporte y DPS de los últimos 15 s** por cada técnica, stats recalculados en vivo y un **rastreador de Fusiones cercanas (`Nearby fusions`)** que indica qué par de técnicas desbloquean una **Técnica Fusionada Insignia**.

### 4.4 Pacing Verificado del Primer Minuto (`0:00 → 0:57`)
- `0:20`: Primer Altar (3 bendiciones), 5 KOs, Racha `×3`.
- `0:33`: `28%` carga de Ultimate, `9/15` XP, 6 KOs.
- `0:53–0:57`: **Nivel 2** alcanzado (`8/22` XP), 2.ª técnica equipada, 13 KOs, **69% carga de Ultimate** (el jugador suele poder lanzar su primera Ultimate alrededor del minuto `1:10–1:25`, dando dopamina temprana).

---

## 5. Registro de Avances y Ajustes de UX (Fase 4)
- **2026-12-20 — 3 ajustes de jugabilidad/HUD tras feedback en vivo (verificados en Studio MCP):**
  1. **Salto esquiva daño de contacto (`GDD §4.2`):** `EnemyPool` ahora recibe la altura `y` del jugador y solo aplica contacto si `dy ∈ [-5.25, +2.5]` studs respecto al suelo del enemigo (saltar por encima evita el daño).
  2. **Muerte termina la partida (`GDD §3.1`):** al caer a `0 HP` aparece **"FIN DE LA PARTIDA"** con resumen (`Tiempo`, `Nivel`, `KOs`, `Oro`) y botón **"JUGAR DE NUEVO"** (más reinicio automático MVP a los 10 s), reseteando nivel a 1, XP/Oro a 0, horda, pickups, director y reloj. El respawn en sitio quedó detrás de `GameConstants.DEBUG_RESPAWN_IN_PLACE = false`.
  3. **Rediseño del HUD y `LevelUpModal` (`05_GUIA_DE_ESTILO_VISUAL.md` §7.1–7.5):** `ScreenInsets = CoreUISafeInsets`, paneles `#141018` al 70%, tipografía `FredokaOne` + `BuilderSans`, `UITextSizeConstraint >= 14 px`, retrato circular con anillo radial de XP + `Lv N` (sin barra de XP duplicada ni HP repetido), reloj central, `⚔ KOs / ◆ Oro` a la derecha, toast `¡NIVEL N!` centrado (~1.2 s) y `LevelUpModal` con bordes de rareza + gemas (`◆`..`◆◆◆◆`) y botones táctiles `>= 48 px`.
- **2026-12-20 — Fase 4 · Bloque 3 (Objetos + Ultimate + HUD completo, verificado en Studio MCP):**
  - `ItemCatalog.luau` con **18 objetos originales** (`Common`/`Rare`/`Epic`/`Legendary`) pasados por `StatEngine` + 4 sinergias activas (`nucleo_espiritual`, `capa_espejismo`, `katana_maldita`, `semilla_fenix` con 1 revive/partida según GDD §3.1).
  - Definiciones de **Ultimate** para las 12 especies en `SpeciesCatalog.luau`, carga autoritativa GDD §5.5 (Jefe `+20%`, Alfa `+8%`, Élite `+3%`, normal acotada + daño recibido; bajas de Ultimate no recargan), rate limit `1.0 s`, tecla `R` + botón circular táctil (`80×80 px`) y VFX de onda expansiva + banner.
  - HUD de combate completo con `LoadoutBar` (3 ranuras de técnica) + `ItemsBar` (objetos equipados con rareza y stacks) + `UltimateButton` radial. Verificado en vivo en Studio (Nv. 8, 119 KOs en `01:13`, 3 técnicas + 3 objetos, lanzamiento de *Mil Clones* y 0 errores).
- **2026-12-20 — Encargo visual (`TAREAS_VISUAL_LUZ.md`: luz, niebla, clima y post-procesado por zona):**
  - `ZonePresets.luau` (puro Lune/Roblox) + `ZoneLighting.luau` (cliente, `TweenService` 3 s, `LightingStyle = Realistic`, `PrioritizeLightingQuality = false`, `Atmosphere`, 1 `ParticleEmitter` móvil `<= 100/s` + `GlobalWind`, sin blur en combate).
  - Ajustada exposición HDR (`ExposureCompensation = -0.20`, `Bloom.Threshold = 1.35–1.50`) y brillo/radio de farolillos (`ringRadius = 44`, `Brightness = 0.30–0.85`) tras feedback en vivo para eliminar sobreexposición en el suelo y mantener nitidez del personaje. Verificadas las 4 zonas (`Z1`, `Z2`, `Z3`, `Santuario`) en Studio MCP con 0 errores.
- **2026-12-20 — Fase 5 · Bloque 1 (`RunManager`, 4 zonas, Portal, Score GDD §5.8 y `LightingStyle` en Rojo):**
  - Declarados `LightingStyle = Realistic` y `PrioritizeLightingQuality = false` en `default.project.json`.
  - Implementado `RunManager.luau` (`play → transition → play … → over`), `HeightGrid.buildForZone` (`Z1`, `Z2`, `Z3`, `Santuario` con arena circular `arenaR = 135`) y los 3 builders nuevos (`ValleRioBuilder`, `MontanaTemploBuilder`, `SantuarioBuilder`) con las paletas de `05_GUIA_DE_ESTILO_VISUAL.md` §5.1.
  - HUD actualizado con progreso de zonas `Z1 · Z2 · Z3 · ☆` + overlay unificado de **Derrota / ¡VICTORIA!** con Score del GDD §5.8. Verificado el ciclo completo hasta Victoria (`Score: 13830`) en Studio MCP con 0 errores.
