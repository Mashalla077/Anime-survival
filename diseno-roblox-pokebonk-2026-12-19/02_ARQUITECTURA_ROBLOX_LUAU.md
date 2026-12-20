# 02 · Arquitectura e Implementación desde Cero en Roblox Studio (Luau)

> **Objetivo:** Traducir las mecánicas, fórmulas y arquitectura de alto rendimiento documentadas en [01_GDD_MECANICAS_Y_FORMULAS.md](./01_GDD_MECANICAS_Y_FORMULAS.md) a una arquitectura nativa, segura y escalable en **Roblox Studio (Luau)** bajo un diseño *clean-room* (100% código y assets originales, sin copiar scripts JS ni contenido con copyright).

---

## 1. Decisiones Arquitectónicas Clave para Roblox

### 1.1 Conversión de Escala (`metros` → `studs`)
En Roblox, un personaje estándar R6/R15 mide ~5–5.5 studs de altura (~1.5–1.6 m), por lo que usamos una conversión limpia de **`1 metro = 3.5 studs`**:

| Parámetro Original (m / s) | Equivalente Recomendado en Roblox (`studs`) |
| :--- | :--- |
| Velocidad base (`6.3 m/s`) | **`22 studs/s`** (`× moveSpeed`) |
| Gravedad (`30 m/s²`) | **`105 studs/s²`** (o `Workspace.Gravity` ajustado / física custom) |
| Radio jugador (`0.55 m`) | **`2.0 studs`** |
| Celda Spatial Hash (`3 m`) | **`12 studs`** |
| Rango recolección base (`6 m`) | **`21 studs`** |
| Distancia cámara (`9 m`) | **`30–32 studs`** (FOV `70°`) |
| Radio spawn alrededor jugador (`24–36 m`) | **`85–125 studs`** |
| Altura salto sobre ondas jefe (`2.2 m`) | **`8 studs`** |
| Umbral Dive-Slam (`1.2 m` altura) | **`4.5 studs`** sobre el suelo |

### 1.2 Regla de Oro de Rendimiento: Cero `Humanoid` en Enemigos
El mayor cuello de botella al hacer un *Survivor* en Roblox es crear cientos de NPCs con `Humanoid` (física, estado interno y replicación automática colapsan a partir de ~60–80 NPCs). Para soportar **300–1.000 enemigos fluidos a 60 FPS** replicando la estrategia **SoA** del juego analizado:

1. **En el Servidor (`ServerScriptService`):** los enemigos **NO existen como `Model` ni `BasePart` en `Workspace`**. Son únicamente índices enteros `1..MAX_ENEMIES` en tablas paralelas Luau (SoA: `posX`, `posY`, `posZ`, `velX`, `velZ`, `hp`, `maxHp`, `speciesId`, `roleFlags`, `statusMask`, `weight`), consultados mediante un **Spatial Hash Grid** en Luau puro.
2. **Replicación Binaria con `buffer`:** a **15–20 Hz**, el servidor empaqueta solo los enemigos visibles/cercanos al equipo usando la librería nativa **`buffer`** de Luau (**12 bytes por enemigo**: `u16 id`, `i16 x`, `i16 y`, `i16 z` cuantizados a `×10`, `u8 hpPct`, `u8 statusBits`, `u8 animAndDir`, `u8 roleAndSpeciesHint`) y los envía por **`UnreliableRemoteEvent`**.
3. **En el Cliente (`StarterPlayerScripts`):** un pool preasignado de instancias ligeras (`BasePart` anclados con `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, renderizando sprites 2.5D en `BillboardGui` o mallas 3D low-poly originales) interpola posiciones cada `RunService.RenderStepped` y las mueve en un solo lote con **`Workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)`**.
4. **Virtual Mass Compression:** cuando `vCap` supera el tope de entidades activas (`liveCap`, p. ej. `220` en móvil / `350` en PC o `300` fijo por servidor), el servidor aumenta el peso `weight = vCap / liveCap` en HP y XP igual que el original.

### 1.3 Ventaja frente al Juego de Navegador (Multijugador Nativo)
Mientras el juego de navegador requiere WebRTC P2P + validación heurística cliente para Co-op, en Roblox **el Servidor ya es autoritativo por defecto**. Un mismo código de servidor sirve tanto para **Solo (1 jugador)** como para **Cooperativo (2–4 jugadores)** usando **Reserved Servers** (`TeleportService:ReserveServer`) desde un Lobby central.

---

## 2. Estructura de Carpetas en Roblox Studio

```text
ReplicatedStorage/
├── Shared/
│   ├── Config/
│   │   ├── GameConstants.luau        -- Escalas, caps, gravedad, i-frames, fases
│   │   ├── SpeciesCatalog.luau       -- Catálogo original de criaturas (6 stats, elementos, pasiva)
│   │   ├── MoveCatalog.luau          -- 24 arquetipos de habilidades, cooldowns, niveles 1..8
│   │   ├── ItemCatalog.luau          -- Objetos equipables, vitaminas, reliquias y sinergias
│   │   ├── ElementChart.luau         -- Matriz elemental comprimida [0.4..1.8] (1.35 / 0.8 / 0.5)
│   │   ├── BiomeCatalog.luau         -- Zonas, mapas, tamaños, climas y pools de enemigos
│   │   ├── LabCatalog.luau           -- Árbol de mejoras permanentes y costes exponenciales
│   │   └── RiftAffixCatalog.luau     -- Afijos (Maldiciones, Bendiciones, Giros)
│   ├── Math/
│   │   ├── DeterministicRng.luau     -- Mulberry32 + FNV-1a (semillas reproducibles por run)
│   │   ├── StatEngine.luau           -- Normalización, cubetas Add/Mul, Caps, Armadura DR
│   │   ├── DamageFormula.luau        -- Pipeline de 11 etapas + Overcrit (compartido para UI/Server)
│   │   ├── XpCurve.luau              -- round(8 + 5.5*L + L^1.8) y cálculo de Score/Esencia
│   │   └── SpatialHash.luau          -- Grid 2D (celda 12 studs) para consultas O(1)
│   ├── Net/
│   │   ├── PacketCodec.luau          -- Serialización/deserialización Luau `buffer` (enemigos, VFX)
│   │   └── Remotes.luau              -- Referencias tipadas a RemoteEvents/Functions
│   └── Types/
│       └── GameTypes.luau            -- Tipos estrictos Luau (`--!strict`)
├── Remotes/                          -- Instancias creadas en boot o edit-time
│   ├── Reliable/                     -- RemoteEvents (estados, nivel, elecciones, tienda, boss)
│   ├── Unreliable/                   -- UnreliableRemoteEvents (snapshots enemigos, proyectiles, dmg)
│   └── Functions/                    -- RemoteFunctions (compras Lab, inicio de partida, perfil)
└── Assets/                           -- Modelos 3D propios, spritesheets propios, SFX/VFX Templates

ServerScriptService/
└── Server/
    ├── Bootstrap.server.luau         -- Inicializa servicios, DataStore y bucle RunService.Heartbeat
    ├── Core/
    │   ├── RunManager.luau           -- Máquina de estados de partida (play/modal/transition/over)
    │   ├── PlayerSession.luau        -- Estado autoritativo por jugador (HP, escudo, XP, build, i-frames)
    │   └── AntiCheatValidator.luau   -- Validación de velocidad, posición, cooldowns y elecciones
    ├── Simulation/
    │   ├── EnemyPool.luau            -- Pool SoA de enemigos, IA con LOD por distancia, separación
    │   ├── CreditDirector.luau       -- Director de créditos, cartas, Virtual Mass, Enjambre Final
    │   ├── CombatServer.luau         -- Resolución autoritativa de golpes, 24 arquetipos, estados
    │   ├── ProjectilePool.luau       -- Simulación SoA de proyectiles (flags: boomerang, lob, vortex, mine)
    │   ├── PickupPool.luau           -- Orbes de XP/monedas con fusión anti-lag y magnetismo
    │   ├── BossController.luau       -- 3 fases (66%/33%), barrera de 18 s, ataques telegrafiados
    │   └── RiftManager.luau          -- Grietas con afijos, eventos dinámicos y altares/cofres
    ├── Meta/
    │   ├── ProfileService.luau       -- Wrapper DataStoreService (Session Lock + ProfileStore)
    │   ├── EconomyService.luau       -- Compras en Laboratorio, Tienda, Recompensas de fin de run
    │   └── LeaderboardService.luau   -- OrderedDataStore por temporada, mapa y categoría
    └── Coop/
        ├── CoopDirector.luau         -- Escalado multijugador, revivir aliados, burbuja de nivel
        └── PauseVoteService.luau     -- Pausa unánime con reserva de 300 s

StarterPlayer/
└── StarterPlayerScripts/
    └── Client/
        ├── ClientBootstrap.client.luau
        ├── Controls/
        │   ├── CameraController.luau -- Cámara orbital 3D (Pointer Lock / Touch / Gamepad) + Trauma/Shake
        │   ├── MovementController.luau -- WASD relativo a cámara, Dash, Dive-Slam, Doble salto, Planeo, Hielo
        │   └── InputManager.luau     -- ContextActionService / UserInputService + remapeo + Auto-Run
        ├── Rendering/
        │   ├── EnemyRenderer.luau    -- Pool visual + interpolación + BulkMoveTo + squash/flash
        │   ├── ProjectileRenderer.luau -- Pool visual de proyectiles, rayos, vórtices y minas
        │   ├── PickupRenderer.luau   -- Orbes XP/monedas con estelas e imán visual
        │   ├── VfxManager.luau       -- Anillos, telegrafiado de jefes, explosiones, Hitstop visual
        │   └── DamageNumbers.luau    -- Pool de BillboardGui / TextLabel para números flotantes
        ├── Audio/
        │   └── AudioController.luau  -- Música dinámica (bioma/jefe), SFX, pitch de rachas y XP chain
        └── UI/
            ├── HudController.luau    -- Barras HP/Escudo/XP/Ultimate, reloj, zona, ranuras de ataques
            ├── LevelUpModal.luau     -- 3–4 cartas de mejora + Reroll / Skip / Banish
            ├── BossBannerUI.luau     -- Barra de jefe con marcas de fase (66%/33%) y barrera
            ├── MinimapUI.luau        -- Minimapa (Tab) y Mapa completo (M) con iconos de altares/jefes
            └── LobbyUI.luau          -- Menú principal, selección de inicial, Laboratorio y Rankings

StarterGui/
└── ScreenGuis/                       -- Templates limpios controlados por código (ResetOnSpawn = false)
```

---

## 3. División de Autoridad: Servidor vs. Cliente

| Sistema | Dueño Autoritativo | Rol del Servidor | Rol del Cliente |
| :--- | :---: | :--- | :--- |
| **Movimiento y Físicas del Jugador** | **Híbrido (Cliente predice, Servidor valida)** | Valida posición cada tick contra velocidad máxima + tolerancia de Dash/Knockback; aplica empujes de jefes y daño de lava/peligros. | Ejecuta `WASD`, Dash, Dive-Slam, Doble Salto, Planeo y Patinaje en `RenderStepped` para respuesta instantánea a 0 ms. |
| **Cámara y Apuntado** | **Cliente** | Recibe vector de mirada (`aimX, aimZ`) cuando el jugador usa *Manual Aim* o activa habilidades direccionales. | Controla `camYaw/camPitch/camDist`, Pointer Lock, *Auto-Aim* visual, *Camera Shake* y cámara cinematográfica. |
| **Director de IA y Pool de Enemigos** | **Servidor (100%)** | Acumula créditos, gestiona `EnemyPool` SoA, Spatial Hash, LOD, Virtual Mass y genera snapshots binarios a 15–20 Hz. | Recibe snapshots `buffer`, interpola posiciones/rotaciones y actualiza el pool visual con `BulkMoveTo` en `RenderStepped`. |
| **Combate, Daño y Estados Alterados** | **Servidor (100%)** | Dispara cooldowns de habilidades, calcula colisiones contra `SpatialHash`, aplica pipeline de 11 etapas, críticos, armadura y estados. | Reproduce animaciones de disparo, proyectiles locales interpolados, *Hitstop* visual (`0.08×`), números de daño y sonidos. |
| **XP, Subida de Nivel y Ofertas** | **Servidor (100%)** | Valida recogida de orbes, sube nivel, sortea 3–4 cartas usando `DeterministicRng`, guarda ofertas pendientes y aplica la elegida. | Muestra modal de selección, envía el índice elegido (`1..4`) o acción (`reroll`/`skip`/`banish`). |
| **Jefes y Transición de Zonas** | **Servidor (100%)** | Controla fases (66%/33%), barrera de 18 s, ataques telegrafiados y carga de Zona 1→2→3→Santuario. | Dibuja círculos/líneas de telegrafiado con anticipación, muestra banner de fase y ejecuta cámara cinemática. |
| **Economía, Laboratorio y DataStore** | **Servidor (100%)** | Valida compras en tienda/cofres/lab, calcula puntuación y Esencia al terminar, y persiste con `DataStoreService`. | Muestra saldos, árboles de mejora y catálogos recibidos del servidor; nunca modifica monedas ni desbloqueos. |

### Medidas Anticheat Clave en Servidor
- **Validación de Posición:** verificar en `Heartbeat` que $\Delta\text{pos} \le (v_{\max}\cdot K_{\text{dash}} + v_{\text{knock}})\cdot \Delta t \cdot 1.35$; corregir mediante *rubber-banding* si excede repetidamente.
- **Cero Confianza en Elecciones:** cuando el cliente envía `SelectUpgrade(index)`, el servidor comprueba que el jugador tiene `pendingChoices > 0` y que `index` corresponde a la lista exacta generada por el servidor (nunca aceptar un `moveId` o `itemId` arbitrario del cliente).
- **Cero Confianza en Daño/Bajas:** el cliente nunca envía "hice X daño al enemigo Y"; el servidor ejecuta los ticks de habilidades y proyectiles directamente sobre el `EnemyPool` SoA.
- **Rate Limiting por Remote:** descartar o limitar peticiones de acciones (`Dash`, `DiveSlam`, `CastUltimate`, `Interact`, `BuyLab`) usando timestamps `os.clock()` en el servidor.

---

## 4. Contrato de Red (`RemoteEvents` y `RemoteFunctions`)

### 4.1 `UnreliableRemoteEvents` (Alta Frecuencia, Tolerantes a Pérdida)
| Nombre | Dirección | Frecuencia | Payload | Propósito |
| :--- | :---: | :---: | :--- | :--- |
| `EnemySnapshot` | Server → Client | 15–20 Hz | `buffer` (header + `N × 12 bytes`) | Posiciones cuantizadas, HP%, estado y animación de enemigos cercanos. |
| `ProjectileSync` | Server → Client | 20 Hz | `buffer` (eventos spawn/update/explode) | Sincronización ligera de proyectiles activos y zonas (vórtices/minas). |
| `PickupSync` | Server → Client | 10 Hz | `buffer` (spawns, fusiones y magnetismo) | Orbes de XP, monedas y consumibles en el mapa. |
| `CombatFeedback` | Server → Client | Agrupado por tick | `buffer` (batch de hits: pos, dmg, flags crit/super/elem) | Números flotantes de daño, destellos y SFX de impacto sin saturar la red. |
| `ClientMotion` | Client → Server | 20 Hz | `buffer` (`x, y, z, aimX, aimZ, stateBits`) | Posición predicha y dirección de apuntado para validación y habilidades manuales. |

### 4.2 `RemoteEvents` Fiables (Eventos de Estado y Acciones)
| Nombre | Dirección | Payload | Validación en Servidor |
| :--- | :---: | :--- | :--- |
| `PlayerAction` | Client → Server | `{ action: "Dash" \| "DiveSlam" \| "Ultimate" \| "Interact" \| "Swap", dir?: Vector2 }` | Verifica cooldown en servidor, altura para Dive-Slam, `ultCharge >= 1.0` o proximidad al interactuable. |
| `RunStateChanged` | Server → Client | `{ state: RunState, zone: number, timeLeft: number, weather: string }` | Autoritativo del servidor (`play`, `modal`, `cinematic`, `transition`, `over`). |
| `PlayerStatsSync` | Server → Client | `{ hp, maxHp, shield, overheal, xp, xpNext, level, gold, ult, statsSummary }` | Enviado solo al cambiar valores (*dirty flag*) o cada 0.5 s. |
| `OfferUpgrade` | Server → Client | `{ offerId: number, kind: "Level" \| "Chest" \| "Altar", cards: {CardData}[], rerolls, skips, banishes }` | Generado con `DeterministicRng` del servidor. |
| `SubmitUpgrade` | Client → Server | `{ offerId: number, action: "Pick" \| "Reroll" \| "Skip" \| "Banish", slot?: number }` | Valida `offerId` activo, contadores de reroll/skip/banish y aplica modificación en `PlayerSession`. |
| `BossEvent` | Server → Client | `{ kind: "Spawn" \| "Phase" \| "Telegraph" \| "Defeat", bossId, phase, telegraphData }` | Dispara banners, cámara cinemática y marcadores de ataques en el suelo. |
| `CoopPauseVote` | Bidireccional | `{ action: "Ask" \| "Vote", accept?: boolean }` / `{ phase, secondsLeft, votes }` | Gestionado por `PauseVoteService` (reserva de 300 s). |

### 4.3 `RemoteFunctions` (Solicitud-Respuesta en Lobby / Meta)
| Nombre | Dirección | Parámetros | Retorno |
| :--- | :---: | :--- | :--- |
| `GetProfile` | Client → Server | ninguno | Perfil sanitizado del jugador (moneda, criaturas, lab, logros, ajustes). |
| `SelectStarter` | Client → Server | `{ region: number, speciesId: string }` | `{ ok: boolean, profile?: Profile }` (solo si esa región no fue elegida aún). |
| `BuyLabUpgrade` | Client → Server | `{ upgradeId: string }` | `{ ok: boolean, newLevel?: number, essenceLeft?: number, err?: string }` |
| `StartMatch` | Client → Server | `{ mode, biomeId, tier, speciesId, coopParty? }` | Valida desbloqueos y crea/teleporta al servidor de partida (`ReservedServer`). |
| `GetLeaderboard` | Client → Server | `{ season, category, biomeId? }` | Top 100 desde `OrderedDataStore` (cacheado en memoria del servidor 60 s). |

---

## 5. Esquema de Persistencia (`DataStoreService`)

### 5.1 Perfil del Jugador (`PlayerProfile_v1`, Clave: `"u_" .. player.UserId`)
Se recomienda usar **`DataStoreService` con `UpdateAsync` y bloqueo de sesión** (librería estándar de comunidad como `ProfileStore` o implementación propia de *session locking* con autoguardado cada 180 s + `BindToClose`):

```luau
export type PlayerProfile = {
    SchemaVersion: number,          -- 1 (para migraciones seguras)
    CreatedAt: number,
    UpdatedAt: number,

    -- Monedas y Meta
    MetaEssence: number,            -- Equivalente a Polvo/Esencia de laboratorio
    PremiumTokens: number,          -- Opcional (cosméticos sin pay-to-win)
    SelectedAvatar: string,

    -- Onboarding y Criaturas Desbloqueadas
    StartersPicked: { [string]: string }, -- p.ej. { Region1 = "ember_fox" }
    UnlockedSpecies: { [string]: {
        UnlockedAt: number,
        MasteryXp: number,
        ShinyUnlocked: boolean,
        BestTierCleared: number,
    } },

    -- Mejoras Permanentes del Laboratorio (id -> nivel)
    LabLevels: { [string]: number }, -- p.ej. { dmg = 4, hp = 3, slot_move = 1, reroll = 2 }
    ArchivedItems: { string },       -- Objetos excluidos del pool

    -- Contadores, Logros y Récords
    Counters: {
        RunsPlayed: number,
        Wins: number,
        TotalKills: number,
        BossesDefeated: number,
        Slams: number,
        Dodges: number,
        BestLevel: number,
        BestSurvivalSeconds: number,
    },
    ClaimedAchievements: { [string]: boolean },
    BestByBiome: { [string]: {
        MaxTier: number,
        BestScore: number,
        BestKills: number,
        FastestWinSec: number?,
    } },

    -- Preferencias del Cliente
    Settings: {
        AimMode: "Auto" | "Manual",
        Quality: "Low" | "Medium" | "High",
        CameraSensitivity: number,
        VolumeMaster: number,
        VolumeMusic: number,
        VolumeSfx: number,
        ReduceFlashes: boolean,
        ShowDamageNumbers: boolean,
    },
}
```

### 5.2 Rankings y Sesiones Temporales
- **`OrderedDataStore` (`LB_S{season}_{category}_{biome}`):** guarda `Score` (o `Kills` / `SurvivalSeconds` codificado en entero con compresión logarítmica si supera `2^53`). El servidor actualiza el score al finalizar cada partida válida y cachea el Top 100 en RAM cada 60 segundos para no agotar el presupuesto de peticiones de DataStore.
- **`MemoryStoreService` (Opcional para Co-op / Matchmaking):** almacena salas abiertas (`SortedMap` con TTL de 15 min) con código de sala, bioma, tier y `ReservedServerAccessCode`.

---

## 6. Notas Técnicas Clave de Implementación en Luau

1. **Spatial Hash sin Asignaciones de Basura (GC):**
   Preasigna dos tablas/buffers (`cellCounts`, `cellStarts`, `sortedIndices`) igual que el `Rs` analizado y reutilízalos en cada `Heartbeat`. Reutiliza una sola tabla `queryResult` al consultar `within(x, z, r)` para evitar presión en el Garbage Collector de Luau.
2. **Batching de Golpes (Lump Queue):**
   Cuando un ataque AoE masivo golpea a 150 enemigos en el mismo tick, distribuye el procesamiento o agrupa los mensajes de `CombatFeedback` en un único `buffer` por frame para evitar picos de CPU y ancho de banda.
3. **Hitstop sin Congelar al Servidor:**
   En multijugador, el *Hitstop* (`0.08×` de `0.06–0.12 s`) debe ser un **efecto puramente visual en Cliente** (pausa breve de animaciones y cámara local) para no desincronizar el tiempo del servidor con otros jugadores. En modo 1 jugador puede ralentizar localmente el paso del servidor privado si se desea.
4. **Físicas de Terreno / Alturas:**
   Si el mapa usa `Workspace.Terrain` o mallas modulares, pre-hornea (*bake*) en servidor una tabla `HeightGrid` (`buffer` de `f32` cada `4 studs`) durante el arranque del mapa. Así, consultar la altura del suelo para 500 enemigos y 300 pickups cuesta **un acceso a array $O(1)$** en vez de 800 `Workspace:Raycast()` por frame.
5. **Estética 2.5D vs. 3D Original:**
   - *Opción A (2.5D fiel al estilo analizado):* sprites pixel-art originales en `BillboardGui` (`AlwaysOnTop = false`, tamaño en studs) con `ImageRectOffset` para animar caminar/atacar en 4 u 8 direcciones. Extremadamente liviano en GPU.
   - *Opción B (3D Low-Poly nativo Roblox):* modelos `MeshPart` estáticos o con animación procedural de rebote/inclinación (`squash & stretch` modificando `CFrame` y escala), sin `Humanoid` ni `Animator` pesados por mob.

---

## 7. Checklist Paso a Paso para Empezar a Programarlo

### Fase 0 · Preparación del Proyecto y Base Compartida
- [ ] Crear el lugar base (*Place*) en Roblox Studio (y opcionalmente configurar Rojo + Git + Wally si se desarrolla desde VS Code).
- [ ] Crear la estructura de carpetas en `ReplicatedStorage`, `ServerScriptService`, `StarterPlayerScripts` y `StarterGui`.
- [ ] Implementar `GameConstants.luau`, `DeterministicRng.luau` (Mulberry32 + FNV-1a) y `ElementChart.luau` (matriz propia de 6–12 elementos comprimida a `1.35× / 0.8× / 0.5×`).
- [ ] Implementar `StatEngine.luau` (normalización de 6 stats, apilamiento por cubetas Add/Mul, `DR = armor/(armor+45)` y topes) y probarlo con tests unitarios en Studio.

### Fase 1 · Movimiento 3D, Cámara y Terreno (Vertical Slice Jugable)
- [ ] Construir un mapa de prueba (`360 × 360 m` ≈ `1260 × 1260 studs`) y generar su `HeightGrid` de lectura rápida $O(1)$.
- [ ] Programar `CameraController.luau` (orbital 3D, `FOV 70°`, Pointer Lock opcional, *camera shake*) y `MovementController.luau` (WASD relativo a cámara, salto + doble salto, Dash con CD `0.9 s` y Dive-Slam en el aire).
- [ ] Implementar `ClientMotion` y validación básica de posición/velocidad en `AntiCheatValidator.luau`.

### Fase 2 · Motor de Hordas SoA + Director de Créditos
- [ ] Implementar `SpatialHash.luau` (celda `12 studs`) y `EnemyPool.luau` (arrays paralelos SoA, separación de masas, LOD por distancia `<50 / <85 / >85 studs`).
- [ ] Implementar `CreditDirector.luau` con acumulación de créditos, cartas ponderadas, roles (Normal/Élite/Alfa/Jefe) y **Virtual Mass Compression**.
- [ ] Implementar `PacketCodec.luau` (`buffer` de 12 bytes/enemigo) + `EnemySnapshot` (`UnreliableRemoteEvent` a 20 Hz).
- [ ] Programar `EnemyRenderer.luau` en Cliente con pool de `BasePart` + `Workspace:BulkMoveTo()` e interpolación lineal. **Hito:** probar 300 enemigos persiguiendo al jugador a 60 FPS estables.

### Fase 3 · Combate Automático y Primeros Arquetipos
- [ ] Implementar `CombatServer.luau` con el pipeline de 11 etapas, `hitDepth` guard, críticos/overcrit y 5 estados alterados iniciales (*Quemadura*, *Veneno*, *Parálisis*, *Congelado*, *Aturdimiento*).
- [ ] Implementar `ProjectilePool.luau` y los primeros **6 arquetipos clave**: `orb`, `homing`, `nova`, `orbit`, `meteor` y `beam` (expandiendo luego hasta los 24).
- [ ] Añadir `CombatFeedback` + `DamageNumbers.luau` + `VfxManager.luau` (anillos, destellos y *hitstop* visual).

### Fase 4 · XP, Niveles, Objetos y Ultimate
- [ ] Implementar `PickupPool.luau` (física de rebote, imán, recolección y fusión automática cuando `count > 260`).
- [ ] Implementar `XpCurve.luau` (`round(8 + 5.5*L + L^1.8)`), `OfferUpgrade` / `SubmitUpgrade` y `LevelUpModal.luau` con 3–4 cartas + `Reroll` / `Skip` / `Banish`.
- [ ] Implementar 15–20 objetos equipables originales con sinergias y la barra de **Ultimate** (`R`).

### Fase 5 · Ciclo Completo de Partida, Jefes y Zonas
- [ ] Implementar `RunManager.luau` con el ciclo de 3 zonas (`600 s` por zona + Enjambre Final) + Portal de transición + Arena de Santuario.
- [ ] Implementar `BossController.luau` con 3 fases (`66%` y `33%`), barrera de 18 s y 3 tipos de ataques telegrafiados (círculos saltables, líneas con cobertura y anillos de proyectiles).
- [ ] Añadir altares de riesgo-recompensa, cofres con oro de partida y Grietas con afijos (*Maldiciones/Bendiciones*).

### Fase 6 · Meta-Progresión, Lobby y Persistencia
- [ ] Implementar `ProfileService.luau` sobre `DataStoreService` (con *session locking*, migración de esquema y `BindToClose`).
- [ ] Crear `LobbyUI.luau` (selección de criatura inicial, selector de mapa/dificultad, Laboratorio de mejoras permanentes y pantalla de resumen con cálculo de Score/Esencia).
- [ ] Conectar `LeaderboardService.luau` con `OrderedDataStore` para rankings de temporada.

### Fase 7 · Cooperativo (2–4 Jugadores) y Pulido Final
- [ ] Implementar `CoopDirector.luau` (Reserved Servers, reanimación de aliados, burbuja de protección de 45 s durante elecciones de nivel y `PauseVoteService`).
- [ ] Optimización móvil/consola: calidad adaptativa (`Low/Medium/High`), controles táctiles + soporte Gamepad (`UserInputService`) y balanceo final con telemetría de partidas.
