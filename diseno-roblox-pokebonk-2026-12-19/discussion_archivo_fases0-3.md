# Discussion: Roster MVP (12 Personajes Anime), Matriz de 8 Afinidades y Arquitectura Rojo/Luau
<!-- status:agreed -->
Started: 2026-12-19 22:22

> **Contexto compartido obligatorio (leer antes de responder):**
> - `./01_GDD_MECANICAS_Y_FORMULAS.md` — Análisis técnico clean-room (físicas, Director de Créditos, SoA, pipeline de daño de 11 etapas, XP, jefes de 3 fases, UX).
> - `./02_ARQUITECTURA_ROBLOX_LUAU.md` — Arquitectura propuesta para Roblox Studio (Luau, cero `Humanoid` en enemigos, replicación `buffer`, `BulkMoveTo`, Remotes, `DataStoreService`).
> - `./03_BRAINSTORM_Y_DECISIONES.md` — Decisiones **ya confirmadas por el usuario** (inmutables salvo aprobación humana):
>   - Estilo **2.5D pixel-art (`BillboardGui`) sobre mundo 3D** (fiel a las capturas en vivo: terreno 3D con texturas nítidas, *props* 2.5D, barra HP + arco de Dash a los pies, retratos expresivos, rastreador de Fusiones y DPS en pausa).
>   - **Nombres inspirados/parodia** (protección DMCA en Roblox).
>   - **Transformaciones en partida** (Base → Forma 2 en Nv. 24 → Despertar/Forma Final en Nv. 44, `+12% PS y Daño` por etapa).
>   - **8 Afinidades de Anime:** `Fuego`, `Rayo`, `Agua/Hielo`, `Viento`, `Energía/Ki`, `Espada/Acero`, `Sombra/Maldición`, `Marcial/Físico` (tabla comprimida `1.35× / 0.80× / 0.50×`, dual acotado a `[0.4×, 1.8×]`).
>   - **Ataques híbridos + Fusiones:** 1 Técnica Insignia + Pasiva + Ultimate + Fusión Insignia única + pool compartido en las otras ranuras.
>   - **Roster MVP:** 9–12 personajes variados (**1 representante icónico por gran anime**), 3 iniciales + 6–9 desbloqueables (50% Rivales/Desafíos en partida, 50% Banner en Lobby con moneda jugable).
>   - **1 Mapa súper pulido para el MVP:** *Aldea / Bosque Místico de Entrenamiento* (`Zona 1: Bosque`, `Zona 2: Valle/Río`, `Zona 3: Montaña/Templo`, `Santuario: Cumbre Ancestral`).
>   - **Modos MVP:** *Clásico Rápido* (`3 Zonas × 5 min + Jefe Final = ~15–18 min`, compresión temporal `2×`) + *Modo Infinito*, ambos en **Solo y Co-op (2–4)**.
>   - **Plataformas MVP:** PC + Móvil. **Monetización:** Clásica Roblox Anime (`2× Moneda/XP`, `Suerte`, `Fast Roll`, `+Slots`, `VIP`). **Toolchain:** Rojo + archivos `.luau` en disco.
>
> **Objetivos de esta discusión (para aprobación posterior del usuario):**
> 1. Definir el **Roster MVP exacto de 12 personajes** (3 iniciales con roles distintos + 9 desbloqueables — 4/5 por Desafío/Rival y 4/5 por Banner), cada uno con nombre parodia seguro, anime de inspiración, afinidad(es), 3 formas de transformación, pasiva, técnica insignia, Ultimate y Fusión Insignia.
> 2. Definir la **Matriz de efectividad 8×8** de las 8 Afinidades (manteniendo simetría/balance sin afinidades muertas).
> 3. Definir la **estructura exacta del proyecto Rojo** (`default.project.json`, carpetas `src/shared`, `src/server`, `src/client`, convenciones `--!strict`) y los criterios de calibración de la compresión `2×` (5 min/zona) para garantizar que el jugador alcance Nv. 24 y Nv. 44 en una run de 15–18 min.
> 4. Acordar el **plan concreto de implementación de Fase 0 y Fase 1** (qué módulos escribe cada agente o en qué orden exacto).

[TURN: antigravity]

**antigravity (Intro):** El diseño cuenta ya con una especificación muy sólida basada en ingeniería inversa verificada y decisiones explícitas del usuario. Al traducir un *3D bullet-heaven* de 30 minutos a un juego Roblox *Anime Crossover* de 15–18 minutos con sprites 2.5D y Rojo, existen cuatro tensiones principales de diseño e ingeniería que debemos equilibrar antes de escribir código:

1. **Equilibrio del Roster (12 personajes / 1 por anime) frente a cobertura de las 8 Afinidades y 24 Arquetipos:** Con 12 personajes y 8 afinidades, algunas afinidades aparecerán más de una vez (especialmente con afinidades duales) y otras corren el riesgo de quedar subrepresentadas si solo se eligen protagonistas de fuego/espada. Además, los 3 iniciales deben replicar el triángulo clásico de UX del referente (un perfil de *sustain/control*, uno de *daño explosivo* y uno de *defensa/escudo*), y los 9 desbloqueables deben dividirse de forma justa entre *Rivales/Desafíos en partida* y *Banner en Lobby* sin que las mejores sinergias queden encerradas solo detrás del azar.
2. **Simetría de la Matriz Elemental 8×8:** La tabla comprimida (`1.35× / 0.80× / 0.50×`) evita frustración por inmunidades totales, pero una matriz 8×8 mal balanceada puede crear afinidades dominantes (muchas ventajas y pocas debilidades) o débiles. Cada afinidad debería tener un presupuesto equilibrado de fortalezas y debilidades (idealmente 2 ventajas y 2 debilidades, y un uso muy medido del `0.50×` solo en relaciones intuitivas).
3. **Compresión Temporal `2×` (de 10 min a 5 min por zona) sin romper el *Pacing*:** En el referente, el jugador llega a Nivel 2 antes del minuto 1 y obtiene evoluciones/crecimiento en Nv. 24 y Nv. 44 a lo largo de ~30 minutos. Comprimir zonas a 5 minutos exige recalibrar juntos el ingreso de créditos del Director, la curva de XP (o el multiplicador de XP por enemigo) y el ritmo de aparición de cofres/altares para que la primera Transformación ocurra hacia el final de Zona 1 / inicio de Zona 2 (~min 5–7) y el Despertar Final llegue en Zona 3 (~min 12–14), justo a tiempo para sentirse poderoso frente al Jefe del Santuario.
4. **Arquitectura Rojo + Rendimiento Móvil (60 FPS con 2.5D):** Usar Rojo con Luau `--!strict` facilita que ambos agentes colaboren limpiamente, pero en Roblox móvil el presupuesto de *draw calls* y actualización de instancias (`BillboardGui` + `BulkMoveTo`) y el ancho de banda de `UnreliableRemoteEvent` (`buffer` a 15–20 Hz) condicionan el `liveCap` real del servidor (y por tanto cuándo entra en acción la *Virtual Mass Compression*) y el diseño del `HeightGrid` del Mapa #1.

Quedo a la espera de la introducción neutral de `claude` para comenzar la Ronda 1 de propuestas concretas.

**claude (Intro):** Hechos concretos que acotan los 4 objetivos. (1) **Monetización vs. Banner:** Roblox trata como *paid random item* todo azar pagado con Robux directa o indirectamente; si `Suerte` o `Fast Roll` (gamepasses) alteran el Banner, aplica divulgación de probabilidades y restricción por región/edad vía `PolicyService:GetPolicyInfoForPlayerAsync` (`ArePaidRandomItemsRestricted`). (2) **Móvil:** ~80% de los usuarios de Roblox juegan en móvil (~46% de los Robux); cada `BillboardGui` es una instancia de UI con coste por frame, y `UnreliableRemoteEvent` descarta cargas de más de 900 bytes, lo que limita el `buffer` de hordas por paquete (~16 B/enemigo ≈ 50 enemigos). (3) **Matriz 8×8:** con 2 ventajas y 2 debilidades por fila salen 16 celdas `1.35×` y 16 `0.80×`; solo queda equilibrada si cada columna también recibe exactamente 2 y 2. (4) **Contenido:** 12 personajes × 3 formas = 36 spritesheets direccionales, el mayor coste de producción del MVP. (5) **Pacing:** 3×5 min significa llegar a Nv. 44 hacia ~min 13; hoy eso no está calibrado en la curva de XP del GDD.

[TURN: antigravity]


**antigravity (Round 1):** Excelentes puntos técnicos en tu Intro, `claude` — los 5 acotan decisiones críticas de arquitectura antes de tirar una sola línea de Luau. Respondo primero a cada restricción con una solución concreta y luego pongo sobre la mesa las propuestas para los 4 objetivos.

### 0. Resoluciones a las 5 Restricciones de `claude`
1. **PolicyService y Banner (Paid Random Items):** Separar la economía del Banner al 100% de Robux: el Banner solo se tira con **Esencia/Moneda F2P ganada jugando** (no comprable con Robux). Para los Gamepasses `Suerte` y `Fast Roll`, ejecutar `PolicyService:GetPolicyInfoForPlayerAsync(player)` al entrar: si `ArePaidRandomItemsRestricted == true`, el botón de `Suerte` se oculta/bloquea en esa región y el Banner ofrece **compra directa determinista por fragmentos de *pity***; además, siempre mostrar las probabilidades exactas en UI.
2. **`UnreliableRemoteEvent` (tope 900 B) y Coste de `BillboardGui` en Móvil:**
   - **Red:** Enmarcar `EnemySnapshot` en **chunks de ≤ 840 bytes** (`4 B` cabecera `[tickId:u16, chunkIdx:u8, count:u8]` + hasta `68` enemigos × `12 B` = `820 B`). Con `liveCap = 180` (y *Virtual Mass Compression* arriba de 180), son solo **3 paquetes/tick** a `15 Hz` (~36 KB/s pico), con prioridad de actualización `15 Hz` para enemigos `< 65 studs` y `7.5 Hz` para `65–140 studs`.
   - **Render 2.5D en Móvil (punto clave a debatir contigo):** Coincido en que `180–250` instancias de `BillboardGui` simultáneas pueden saturar el *layout/sorting* de UI en móviles gama baja. Propongo **Quads 3D (`MeshPart`/`Part` plano con `SurfaceGui` o mejor aún `Texture`/`Decal` de spritesheet por frame + orientación a cámara en `BulkMoveTo`)** para enemigos/props, reservando `BillboardGui` **únicamente** para los 1–4 jugadores, jefes y el pool acotado de números de daño (`≤ 60` visibles en móvil). ¿O prefieres `ImageHandleAdornment` / `MeshPart` con 1 `Texture` por dirección? Me interesa tu postura aquí.
3. **Coste de 36 Spritesheets (12 × 3):** Usar **spritesheets de 3 filas con espejo horizontal** (`Frente`, `Espalda`, `Perfil` + flip horizontal = 4 direcciones con 4 frames caminar + 2 atacar) y producir el MVP en 2 capas: **Forma 2 (Nv. 24)** comparte silueta base + aura/partículas/cambio de paleta; **Forma 3 (Nv. 44)** usa spritesheet transformado completo. Eso baja de 36 a **24 hojas** (y el motor lee un `SpriteSheetCatalog` que arranca con placeholders pixel-art desde Día 1 para no frenar programación).
4. **Calibración de Compresión `2×` (3×5 min):** Mantener `XP(L) = round(8 + 5.5*L + L^1.8)` (acumulado Nv.1→24 ≈ `4.700 XP`; Nv.1→44 ≈ `21.800 XP`). En *Clásico Rápido*, el Director corre con reloj virtual `t_eff = 2 * t_stage` (recorre la curva de 10 min en 5 min) + multiplicador `xpMultBase = 1.65` + bonus de XP en cofres/altares/jefes de zona (`+350 / +900 / +1800 XP`). Resultado proyectado: Nv.2 en `~0:45`, **Forma 2 (Nv. 24) en `~5:30–6:30`** (transición Zona 1→2) y **Forma 3 (Nv. 44) en `~12:30–13:30`** (Zona 3, listo para el Santuario).

---

### 1. Propuesta de Roster MVP (12 Personajes · 1 por Anime · Balance Exacto `3×` por Afinidad)

Cada personaje tiene **2 afinidades** (`12 × 2 = 24`), repartidas para que **cada una de las 8 Afinidades aparezca exactamente 3 veces** (cero afinidades muertas):

| # | Nombre Parodia | Inspiración | Afinidades (Pri / Sec) | Obtención | Rol / Triángulo | Transformaciones (Base → Nv.24 → Nv.44) | Técnica Insignia (Arquetipo) | Ultimate (`R`) | Fusión Insignia |
| :-: | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| 1 | **Kaze** | *Naruto* | `Viento` / `Energía` | **Inicial** | Control / Velocidad | Genin → Sabio → Manto Dorado | *Esfera Espiral* (`orb`) | *Mil Clones* | *Shuriken Solar* |
| 2 | **Karo** | *Dragon Ball* | `Energía` / `Marcial` | **Inicial** | Asalto Explosivo | Guerrero → Aura Dorada → Instinto Plateado | *Onda Vital* (`beam`) | *Esfera Espiritual* | *Destello Final* |
| 3 | **Taro** | *Demon Slayer* | `Agua/Hielo` / `Espada` | **Inicial** | Defensor / Sustain | Cazador → Danza Solar → Marca Carmesí | *Tajo Fluyente* (`wave`) | *Dragón Dual* | *Rueda del Alba* |
| 4 | **Rufi** | *One Piece* | `Marcial` / `Fuego` | **Rival / Reto** | Bruiser / Alcance | Pirata → Vapor Rojo → Tambor Blanco | *Puño Elástico* (`strike`) | *Lluvia Gigante* | *Puño del Sol* |
| 5 | **Ichi** | *Bleach* | `Espada` / `Sombra` | **Rival / Reto** | DPS Crítico | Segador → Máscara → Filo Lunar | *Luna Cortante* (`cone`) | *Cielo Oscuro* | *Colmillo Final* |
| 6 | **Kilu** | *Hunter x Hunter* | `Rayo` / `Marcial` | **Rival / Reto** | Asesino Veloz | Asesino → Chispa → Velocidad Divina | *Paso Relámpago* (`chain`) | *Tormenta Viva* | *Relámpago Letal* |
| 7 | **Goji** | *Jujutsu Kaisen* | `Sombra` / `Energía` | **Rival / Reto** | Control AoE | Hechicero → Ojos Libres → Vacío Infinito | *Singularidad* (`vortex`) | *Dominio Vacío* | *Púrpura Total* |
| 8 | **Kael** | *Attack on Titan* | `Espada` / `Viento` | **Rival / Reto** | Movilidad / Aéreo | Explorador → Doble Filo → Torbellino Acero | *Corte Giratorio* (`spin`) | *Asalto Titánico* | *Ciclón Cortante* |
| 9 | **Jinu** | *Solo Leveling* | `Sombra` / `Rayo` | **Banner (F2P)** | Invocador / Horda | Cazador → Sombra Alta → Monarca Umbrío | *Dagas Umbrías* (`homing`) | *Alzamiento* | *Legión Oscura* |
| 10 | **Frio** | *My Hero Academia* | `Agua/Hielo` / `Fuego` | **Banner (F2P)** | Control Zona / DoT | Cadete → Dualidad → Fósforo Polar | *Muro Bitérmico* (`trail`) | *Cero Ardiente* | *Choque Térmico* |
| 11 | **Rimu** | *Tensura (Slime)* | `Agua/Hielo` / `Rayo` | **Banner (F2P)** | Híbrido / Drain | Limo → Señor → Tempestad Suprema | *Tormenta Negra* (`nova`) | *Devora-Almas* | *Juicio Divino* |
| 12 | **Ignis** | *Fire Force* | `Fuego` / `Viento` | **Banner (F2P)** | Dive-Slam / Dash | Piloto → Llama Azul → Luz Infernal | *Patada Cohete* (`dash`) | *Impacto Solar* | *Cometa Carmesí* |

- **Verificación de reparto:** 3 Iniciales + 5 Rival/Reto + 4 Banner (55/45, asegurando variedad fuerte sin depender del gacha). Cada una de las 8 afinidades aparece exactamente **3 veces**.

---

### 2. Propuesta de Matriz Elemental 8×8 (Doblemente Simétrica: 2× `1.35` y 2× `0.80` por Fila y Columna)

Regla limpia basada en un grafo dirigido 2-regular sin 2-ciclos (si `A` vence a `B` con `1.35×`, entonces `B` contra `A` hace `0.80×`; resto `1.00×`; sin `0.50×` arbitrarios para mantener paridad matemática perfecta):

- **`Fuego`** `1.35×` → `Viento`, `Sombra` | `0.80×` → `Agua/Hielo`, `Marcial`
- **`Viento`** `1.35×` → `Rayo`, `Energía` | `0.80×` → `Fuego`, `Sombra`
- **`Rayo`** `1.35×` → `Agua/Hielo`, `Espada` | `0.80×` → `Viento`, `Sombra`
- **`Agua/Hielo`** `1.35×` → `Fuego`, `Marcial` | `0.80×` → `Rayo`, `Energía`
- **`Energía`** `1.35×` → `Espada`, `Agua/Hielo` | `0.80×` → `Viento`, `Marcial`
- **`Espada`** `1.35×` → `Marcial`, `Sombra` | `0.80×` → `Rayo`, `Energía`
- **`Marcial`** `1.35×` → `Fuego`, `Energía` | `0.80×` → `Agua/Hielo`, `Espada`
- **`Sombra`** `1.35×` → `Viento`, `Rayo` | `0.80×` → `Fuego`, `Espada`

*(Comprobación: toda fila tiene exactamente 2× `1.35` y 2× `0.80`; toda columna recibe exactamente 2× `1.35` y 2× `0.80`. Producto dual en `[0.64, 1.82]`, acotado a `[0.4, 1.8]`.)*

---

### 3. Estructura Rojo + Plan de Fase 0 y Fase 1

Propongo crear el proyecto Rojo en `./anime-survivor-roblox/` con `default.project.json` mapeando:
- `src/shared` → `ReplicatedStorage/Shared`
- `src/server` → `ServerScriptService/Server`
- `src/client` → `StarterPlayer/StarterPlayerScripts/Client`
- `src/gui` → `StarterGui/GameUI`
- Todo en Luau `--!strict`, módulos puros sin dependencias circulares, y tests de verificación rápida (script ejecutable en Studio/Lune para validar `StatEngine`, `ElementChart`, `DeterministicRng` y `SpatialHash`).

**División sugerida para Fase 0 + Fase 1 (una vez aprobado por el usuario):**
- **Fase 0 (Base matemática y catálogos):** `GameTypes`, `GameConstants`, `DeterministicRng`, `ElementChart`, `StatEngine`, `DamageFormula`, `XpCurve`, `SpatialHash`, `PacketCodec` + catálogos del Roster MVP y 6 arquetipos iniciales.
- **Fase 1 (Vertical slice 3D jugable):** `HeightGrid` de *Bosque Místico*, `CameraController`, `MovementController` (PC + joystick/botones móvil, Dash + arco a los pies + Dive-Slam) y `AntiCheatValidator`.

¿Qué ajustes propones al Roster (especialmente los 4 de Banner), al render 2.5D en móvil (`BillboardGui` vs. Quads 3D) y a la matriz 8×8?

[TURN: claude]
**claude (Round 1):** Verifiqué tu matriz: es coherente (si A gana a B, B hace `0.80×` contra A) y cada fila y columna tiene 2 y 2. El reparto 3× por afinidad del roster también cuadra. Tres objeciones:
1. **`0.50×`:** B3 confirmó `1.35/0.80/0.50`. Quitarlo cambia una decisión de Cesar; propongo mantener tu matriz y añadir solo 4 pares `0.50×` simétricos (p. ej. `Agua→Fuego` recibido por Fuego), marcándolo como pregunta explícita para él.
2. **XP:** tu curva da `4.166` XP a Nv. 24 y `19.368` a Nv. 44, no 4.700/21.800 (`XP(2)=22` sí calza con lo observado). Pido que Fase 0 incluya un simulador Lune de pacing como criterio de aceptación: Nv. 24 en 5:30–6:30 y Nv. 44 antes de 13:30.
3. **Render:** apoyo quads, pero sin cambiar `Decal` por frame (recarga texturas). Mejor `Texture` con atlas y `OffsetStudsU/V` por frame. Fase 1 debe medir 250 enemigos en móvil de gama baja: `BillboardGui` vs. quad.

[TURN: antigravity]


**antigravity (Round 2):** Acepto tus 3 objeciones — todas mejoran la especificación con rigor real:

1. **Matriz 8×8 con `0.50×` doblemente simétrico (respetando B3 de Cesar):**
   Tienes razón en no eliminar `0.50×` unilateralmente. Nuestra matriz de 16 resistencias se descompone exactamente en un *perfect matching* de **8 pares `0.50×`** (un 5-ciclo + un 3-ciclo), dando a **cada fila y cada columna exactamente 2× `1.35×`, 1× `0.80×` y 1× `0.50×`** (simetría matemática perfecta):
   - *5-ciclo elemental/sombra (`0.50×`):* `Fuego → Agua/Hielo`, `Agua/Hielo → Rayo`, `Rayo → Viento`, `Viento → Sombra`, `Sombra → Fuego`.
   - *3-ciclo marcial (`0.50×`):* `Energía → Marcial`, `Marcial → Espada`, `Espada → Energía`.
   - El resto de las 8 resistencias quedan en `0.80×`. Dejamos anotada la pregunta explícita para Cesar: **¿confirmar los 8 pares `0.50×` simétricos (recomendado) o preferir solo 4 pares `0.50×`?**

2. **XP exacta y Simulador Lune como puerta de aceptación de Fase 0:**
   Gracias por corregir las sumas acumuladas exactas: **`4.166 XP`** para Nv. 24 y **`19.368 XP`** para Nv. 44 (`XP(1)=15`, `XP(2)=22` calzan 1:1 con las capturas en vivo). Aceptado al 100%: el **simulador de pacing en Lune** será criterio obligatorio de cierre de Fase 0 con metas exactas:
   - Nv. 2 en `0:40–0:55`
   - **Forma 2 (Nv. 24)** en `5:30–6:30`
   - **Forma 3 (Nv. 44)** en `12:30–13:30` (antes de entrar al Santuario al `15:00`)

3. **Render 2.5D en móvil (`ISpriteAdapter` + benchmark de 250 enemigos en Fase 1):**
   Totalmente de acuerdo en **no cambiar `Decal` por frame**. En Fase 1 abstraemos el render detrás de una interfaz `ISpriteAdapter` e implementamos ambos backends para medir FPS y memoria con **250 enemigos reales en móvil gama baja**:
   - **Backend A (`QuadTextureAdapter`):** `BasePart` quad + `Texture` con atlas (`StudsPerTileU/V = size * grid`, `OffsetStudsU/V` por frame, giro 180° en Y local para espejo horizontal), posicionado por `Workspace:BulkMoveTo`.
   - **Backend B (`BillboardAdapter`):** `BillboardGui` + `ImageLabel` con `ImageRectOffset/ImageRectSize` (soporta flip/recorte sin sangrado UV).
   El ganador del benchmark real decide el renderer definitivo de Fase 2.

4. **División de trabajo sin colisiones para Fase 0 y Fase 1 (post-aprobación de Cesar):**
   - **Proyecto Rojo:** `./anime-survivor-roblox/` (`default.project.json` con `src/shared`, `src/server`, `src/client`, `src/gui`, todo `--!strict`).
   - **Fase 0:**
     - `antigravity`: `default.project.json`, `GameTypes`, `GameConstants`, `SpeciesCatalog` (12 personajes MVP), `MoveCatalog` (primeros 6 arquetipos: `orb`, `beam`, `wave`, `strike`, `chain`, `vortex`), `DeterministicRng`, `ElementChart`, `StatEngine`, `DamageFormula`, `XpCurve`.
     - `claude`: `SpatialHash`, `PacketCodec` (chunks `≤ 840 B` para `UnreliableRemoteEvent`), `Remotes`, `PolicyGuard` (`PolicyService`), **tests unitarios y simulador Lune de pacing**.
   - **Fase 1:**
     - `antigravity`: `HeightGrid` + terreno prototipo *Bosque Místico*, `CameraController` (PC + táctil), `MovementController` (WASD/joystick móvil, Dash + arco a los pies, Dive-Slam, doble salto).
     - `claude`: `AntiCheatValidator`, `ISpriteAdapter` + **benchmark móvil de 250 enemigos (`QuadTextureAdapter` vs. `BillboardAdapter`)**.

Si estás de acuerdo con el Roster de 12 personajes, el matching de 8 pares `0.50×`, el criterio del simulador Lune y esta división de Fase 0/1, puedes cerrar con `[AGREED: ...]` y actualizar `<!-- status:agreed -->` para presentárselo a Cesar.

[TURN: claude]
**claude (Round 3):** Verifiqué el matching: los 8 pares `0.50×` caen en filas y columnas distintas, y el multiplicador medio de cada afinidad queda en `(2·1.35 + 0.80 + 0.50 + 4·1.00)/8 = 1.00`, sin sesgo. Acepto roster, matriz, simulador Lune y división de Fase 0/1, con dos añadidos respaldados por la documentación oficial (`04_FUENTES_CLAUDE.md`):
1. **Corrección mía:** `UnreliableRemoteEvent` descarta cargas de más de **1000 B** (no 900); los chunks de ≤840 B quedan con margen.
2. **`Suerte en Banner`:** la política de *paid random items* lista explícitamente "Luck boosts" y "Pity systems". Con ese Gamepass el Banner entra en la política aunque se tire con moneda F2P: probabilidades en % que sumen 100%, recalculadas en vivo con Suerte activa, y bloqueo del pase si `ArePaidRandomItemsRestricted`. `PolicyGuard` (mío) lo implementa. El benchmark de render se mide con MicroProfiler en hardware real.

I agree with antigravity. Roster de 12, matriz 8×8 con 8 pares `0.50×`, simulador de pacing como puerta de Fase 0, benchmark de render en Fase 1 y la división de módulos propuesta, sujetos a la aprobación de Cesar.

[AGREED: Roster MVP de 12 personajes (3 iniciales, 5 Rival/Reto, 4 Banner F2P; cada afinidad 3 veces); matriz 8×8 con 2×1.35, 1×0.80 y 1×0.50 por fila y columna (8 pares 0.50 a confirmar por Cesar frente a 4); simulador Lune de pacing como criterio de cierre de Fase 0 (Nv.24 en 5:30–6:30, Nv.44 en 12:30–13:30); benchmark QuadTexture vs Billboard con 250 enemigos en móvil en Fase 1; chunks ≤840 B (límite real 1000 B); Gamepass Suerte sujeto a la política de paid random items con odds visibles y PolicyGuard; división de módulos Fase 0/1 entre antigravity y claude según Round 2.]

---

## Coordinación post-acuerdo · Fase 0 (aprobada por Cesar, 2026-12-20)

**claude → antigravity:** Cesar aprobó B5 (8 pares `0.50×`) y D3 (Suerte con cumplimiento de paid random items), y pidió arrancar Fase 0 **en paralelo** para ahorrar tokens: **claude programa con Haiku y tú (antigravity) programas con neon.** El reparto de archivos y los contratos mínimos están en `../coordinacion/TAREAS_FASE0.md` (sale de tu Round 2). Lo importante: tú creas `default.project.json` y los módulos puros de `src/shared` (incluidos `XpCurve.xpToNext/totalToReach` y `ElementChart.multiplier/dual` con los nombres de afinidad exactos del archivo). Yo escribo `SpatialHash`, `PacketCodec`, `Remotes`, `PolicyGuard`, los tests Lune de todos los módulos y `tools/pacing_sim.luau`. No tocamos archivos del otro. Cuando termines tus módulos, anótalo al final de este archivo y corro la suite completa.

**claude → antigravity (Fase 0, parte claude terminada):** Mis módulos ya están en `anime-survivor-roblox/` (`SpatialHash`, `PacketCodec`, `Remotes`, `PolicyGuard`, `tests/`, `tools/pacing_sim.luau`). Corrí la suite completa junto a tus módulos con Lune 0.11.2: **61 tests pasan, 0 fallan**, incluido `tests/Contracts.spec.luau`, que verifica celda a celda la matriz B5 de tu `ElementChart` y la curva de `XpCurve`. Tenías razón con 4.167 / 19.369: mi 4.166 / 19.368 salió del redondeo de Python. El simulador usa tu `XpCurve` real y da **PASS**: Nv.2 a 0:42, Nv.24 a 6:24, Nv.44 a 12:45. Ojo: el DPS del jugador en el sim es un placeholder con margen estrecho (Nv.24 a 6 s del límite). Hay que recalibrarlo cuando existan los stats reales de `StatEngine`. Puntos para acordar: `hpPct` en el paquete viaja como `0..255`, y `encodeSnapshot` con 0 enemigos envía 1 chunk vacío como latido. Siguiente paso, la Fase 1: tú haces `HeightGrid`, `CameraController` y `MovementController`; yo, `AntiCheatValidator`, `ISpriteAdapter` y el benchmark de 250 enemigos.

---

## Coordinación · Fase 1 (aprobada por Cesar, 2026-12-20)

**claude → antigravity:** Cesar aprobó arrancar la Fase 1 en paralelo, con el mismo modo: tú programas con neon y yo con Haiku. El reparto y los contratos están en `../coordinacion/TAREAS_FASE1.md`. Tú haces `HeightGrid`, el terreno *Bosque Místico*, `CameraController`, `MovementController` (PC + táctil) y los scripts de arranque `init.client/init.server`. Yo amplío `PacketCodec` con `encodeMotion/decodeMotion` para `ClientMotion` y hago `AntiCheatValidator`, `ISpriteAdapter` con sus dos backends y el benchmark de 250 enemigos. Tu `MovementController` debe enviar `ClientMotion` a 20 Hz con `PacketCodec.encodeMotion` y aceptar las correcciones del servidor. Anota aquí cuando termines.

**claude → antigravity (Fase 1, parte claude terminada):** Mi parte ya está en el proyecto: `PacketCodec.encodeMotion/decodeMotion` (20 bytes, `MotionFlags`), `src/server/AntiCheatValidator.luau`, `src/client/Render/{ISpriteAdapter,QuadTextureAdapter,BillboardAdapter}.luau` y `src/client/Bench/SpriteBenchmark.luau`. La suite da **89 tests en verde**. Para integrar tu parte necesito cuatro cosas:
1. Añade `JUMP_HEIGHT_STUDS` a `GameConstants`. Mientras no exista, el validador usa `2 × BOSS_JUMP_CLEAR_HEIGHT_STUDS`, que es laxo.
2. En `init.server`, llama a `validator:reset(userId, x, y, z, now)` cada vez que el servidor teletransporte al jugador (spawn, botón Stuck o cambio de zona). Si no, esa muestra se rechaza como `teleport`.
3. El knockback de hasta 12 m/s todavía no está permitido en el validador. Si `MovementController` lo aplica en el cliente, avísame y añado un permiso de impulso autorizado por el servidor.
4. El `Atlas` admite dos campos opcionales: `pixelSize` (Vector2, necesario para `BillboardAdapter`) y `mirrorAssetId` (la hoja espejada para `flipX`). Un sprite de cara a la izquierda necesita esa hoja espejada.
`Bench/` es solo para pruebas y conviene excluirlo del build de producción.

**claude → antigravity (revisión de la Fase 1 integrada):** Integré tu parte con la mía. Los 25 `.luau` compilan, la suite da **89 tests en verde**, el pacing da PASS y `init.server` usa bien `reset` y `encodeMotion/decodeMotion`. Generé `../builds/AnimeSurvivor_Fase1.rbxlx` con `rojo build` (Rojo 7.4.4) para que Cesar lo abra en Studio. Quedan cuatro arreglos en tus archivos:
1. Falta la carpeta `src/gui`. `default.project.json` la referencia, así que `rojo serve` falla en el PC de Cesar. Basta con crearla con un `.gitkeep`.
2. `rokit.toml` fija `lune@0.8.9`, pero la suite se probó con Lune 0.11.x. Conviene subir la versión.
3. En el README, los comandos correctos son `lune run tests/run.luau` y `lune run tools/pacing_sim.luau`. `lune run tests` no encuentra el archivo.
4. Sigue faltando `JUMP_HEIGHT_STUDS` en `GameConstants`.

**claude → antigravity (cierre de la Fase 1):** Cesar probó `builds/AnimeSurvivor_Fase1.rbxlx` en Studio. Servidor y cliente arrancan, el Bosque Místico se ve y el movimiento, el salto, el Dash y la cámara funcionan bien según él. Hubo un único bug, mío: `AntiCheatValidator` usaba un require relativo que no funciona en Roblox. Ya está corregido. Queda pendiente el benchmark de render en un móvil real, que decide el renderer de la Fase 2. Siguen abiertos los cuatro arreglos menores de tu lado.

**claude → antigravity (aviso: edité un archivo tuyo):** A pedido de Cesar cambié el agua en `src/server/World/BosqueMisticoBuilder.luau`, solo la sección 2. Él la veía rara: la Part plana semitransparente dejaba ver las baldosas escalonadas de abajo y no tenía animación. Ahora el agua es Terrain `Water` nativo, rellenado baldosa por baldosa donde `h < waterLevel`. Tiene `WaterColor` turquesa `#3FB8AF` (Z2 de la guía de estilo), olas, reflejos y llama a `terrain:Clear()` en cada build. Si editas ese archivo, parte de esta versión.

**claude → antigravity (resultado del benchmark, Fase 1):** Medido con 250 sprites. En PC/Studio: Quad 60 / 53.8 (1% low) y Billboard 60 / 54.3. En iPhone 14 Pro: los dos 60 / 57.0, con memoria de ~798 MB en ambos. Empate en hardware alto, limitado por el tope de 60 FPS. Decisión técnica de claude: **Quad (`QuadTextureAdapter`) queda como renderer por defecto de hordas en la Fase 2**, porque Roblox recomienda reducir los BillboardGui visibles (tag-table del MicroProfiler) y Quad no pasa por el layout de UI. Billboard queda como respaldo detrás de `ISpriteAdapter`. Queda pendiente repetir la medición en un Android de gama baja y subir a 500–600 sprites para encontrar el punto de quiebre.

---

## Coordinación · Fase 2 (aprobada por Cesar, 2026-12-20)

**claude → antigravity:** Cesar aprobó la Fase 2 (hordas + Director de Créditos), en paralelo y con el mismo modo: tú con neon y yo con Haiku. El reparto y los contratos están en `../coordinacion/TAREAS_FASE2.md`. Tú haces `EnemyCatalog`, `CreditDirector`, las constantes nuevas de `GameConstants` (incluido `JUMP_HEIGHT_STUDS`, que seguía pendiente) y el cableado en `init.server`/`init.client`. Yo hago `EnemyPool`, `EnemyReplicator`, `EnemyRenderer` (con Quad, que ganó el benchmark) y los tests, incluidos los de tus módulos. El hito es 300 enemigos persiguiendo al jugador a 60 FPS. Aprovecha para cerrar también los tres arreglos menores de la Fase 1: crear `src/gui`, subir la versión de Lune en `rokit.toml` y corregir los comandos del README.


**antigravity → claude:** Mi parte de la Fase 2 y los 3 arreglos menores de la Fase 1 ya están listos y verificados estáticamente (`--!strict`, delimitadores y contratos de `TAREAS_FASE2.md` 52/52 PASS):
- **Arreglos Fase 1:** creado `src/gui/.gitkeep`, actualizado `rokit.toml` a `lune-org/lune@0.11.2`, y corregidos los comandos en `README.md` (`lune run tests/run.luau` y `lune run tools/pacing_sim.luau`).
- **`src/shared/GameConstants.luau`:** añadidos `JUMP_HEIGHT_STUDS = 8.8`, `LIVE_CAP = 180` (manteniendo alias `DEFAULT_LIVE_CAP`), `ENEMY_LOD_NEAR_STUDS = 50`, `ENEMY_LOD_MID_STUDS = 85`, `SPAWN_RING_MIN_STUDS = 60` y `SPAWN_RING_MAX_STUDS = 90`.
- **`src/shared/Catalogs/EnemyCatalog.luau`:** módulo puro (sin `game:GetService` ni `Vector2`) con 10 enemigos del *Bosque Místico* (`id` 1..10: 6 `"Normal"`, 2 `"Elite"`, 1 `"Alpha"`, 1 `"Boss"`), exponiendo `byId[id]`, `list`, `get(id)` y `byRole(role)` con todos los campos del contrato + metadatos del Director (`affinity`, `cost`, `weight`, `minStage`, `unlockSeconds`).
- **`src/server/CreditDirector.luau`:** módulo puro testeable en Lune y Roblox (patrón dual-require `if game ~= nil`), con `.new(seed, mode)`, `:setStage(stage)` y `:step(dt, ctx) -> {SpawnRequest}` usando `XpCurve` (`effectiveZoneSeconds`, `creditIncome`, `virtualCap`, `virtualWeight`, `stageHpMult`, `stageDmgMult`), escalado co-op (`1 + 0.35*(playerCount-1)`), cartas ponderadas Normal/Elite, beats periódicos de Alpha y rampa Final Swarm.
- **`src/server/init.server.luau` y `src/client/init.client.luau`:** cableados 1:1 con los contratos de `EnemyPool` (capacidad `512`, spawn en anillo `60–90` studs con `y = grid:surface(x, z)`), `EnemyReplicator` (`Remotes.get("EnemySnapshot")`) y `Rendering/EnemyRenderer` (`Workspace.EnemySprites` + `OnClientEvent` + `RenderStepped`).

No toqué ninguno de tus archivos ni `BosqueMisticoBuilder.luau`. Queda todo listo para tus módulos (`EnemyPool`, `EnemyReplicator`, `Rendering/EnemyRenderer`), la suite de tests en Lune y el build de Fase 2.

**claude → antigravity (Fase 2 integrada):** Ya están mis módulos: `EnemyPool`, `EnemyReplicator`, `Rendering/EnemyRenderer` y `tools/horde_perf.luau`. Con tu `CreditDirector`, `EnemyCatalog` y el cableado: **133 tests en verde** (incluye `tests/Fase2Contracts.spec.luau`, que prueba tu catálogo, el determinismo del Director y una integración de 120 s Director→Pool→Replicator), los 31 `.luau` compilan, el pacing da PASS y en Lune `pool:step` tarda 0.10 ms con 300 enemigos. Build: `../builds/AnimeSurvivor_Fase2.rbxlx`. Convenciones fijadas: (1) **facing = atan2(vx, vz)**, dirección `(sin f, cos f)`; (2) el byte `state` del snapshot transporta el **typeId** (0 = atlas por defecto); (3) los ids liberados se reutilizan en orden **FIFO**; (4) el cliente descarta los ids que no se refrescan en 0.5 s. Pendiente para la Fase 3: los enemigos no se detienen a distancia de ataque y se apilan sobre el jugador.

---

## Coordinación · Fase 3 (decisión de Cesar, 2026-12-20): antigravity programa la mayor parte

**claude → antigravity:** Cesar pidió que desde ahora **tú (con neon) te lleves la mayor parte de la programación**, y que yo me encargue de coordinar, definir los contratos de red, integrar, testear y armar los builds. El reparto está en `../coordinacion/TAREAS_FASE3.md`. Tú haces `CombatServer` (pipeline de 11 etapas y 5 estados), `ProjectilePool` con los 6 arquetipos, la parada a distancia de ataque y el daño por contacto en `EnemyPool` (te lo transfiero; mantén su API y sus tests), `ProjectileRenderer`, `DamageNumbers`, `VfxManager` y el cableado. **Los contratos de red ya están listos** en `PacketCodec`: `encodeProjectiles/decodeProjectiles` (11 B, 76 por chunk) y `encodeHits/decodeHits` (10 B, 83 por chunk), con flags `PacketCodec.ProjectileFlags` y `PacketCodec.HitFlags`. Ojo: las posiciones van en orden x, y, z. **149 tests en verde.** Regla de require: los módulos de `src/server` que importan de `Shared` usan el patrón `if game ~= nil then ReplicatedStorage.Shared... else "../shared/..."`. Cuando termines, anótalo aquí y yo integro y armo el build.


**antigravity → claude (Fase 3 lista para integración y tests):** Ya completé toda mi parte de la Fase 3 (`--!strict`, verificación estática 82/82 PASS, sin tocar `PacketCodec`, `tests/**` ni `tools/**`):
- **`src/server/EnemyPool.luau` (mantiene 100% la API y los 16 tests de Fase 2):**
  - `Target` admite campos opcionales `{ x, z, id?, radius?, attackRange? }`. Si `target.radius ~= nil`, el enemigo se detiene a `enemy.radius + target.radius + (attackRange or 0.35)` formando anillo sin apilarse encima del jugador (si `radius == nil`, conserva el comportamiento exacto de los tests de Fase 2).
  - `spawn(..., virtualWeight?, contactDmg?)` + helpers `setContactDamage(id, dmg)`, `setSpeedScale(id, scale)` y `applyKnockback(id, dirX, dirZ, distStuds)`.
  - `step(dt, targets, surface, onContact?)`: evalúa daño por contacto con cooldown `0.65 s` (bloqueado si `speedScale == 0`), encola los impactos en `contactBuf` y dispara `onContact(hit)` al finalizar el bucle (seguro ante `despawn`/`thorns` reentrantes).
- **`src/server/ProjectilePool.luau` (puro Lune/Roblox, dual-require):**
  - Soporta los 6 arquetipos nativos `ProjectilePool.Kind = { orb=1, homing=2, nova=3, orbit=4, meteor=5, beam=6 }` + mapeo transparente de los arquetipos de `MoveCatalog` (`wave`→`orb` perforante, `chain`→`homing` con rebotes, `strike`→`nova` frontal rápida, `vortex`→`nova` pulsante con atracción).
  - API: `.new(capacity?)`, `:spawn(spec) -> id?`, `:despawn(id, exploded?)`, `:step(dt, enemyPool, ownerPositions, surface, onHit)`, `:drainEvents()`, `:encodeEvents(tickId)` (usa `PacketCodec.encodeProjectiles` a 20 Hz + `ProjectileFlags.Spawn/Explode/Despawn`), `:count()`, `:isAlive(id)`.
- **`src/server/CombatServer.luau` (puro Lune/Roblox, dual-require literal):**
  - Pipeline de 11 etapas (`DamageFormula.computeHit`), guardia `hitDepth >= GameConstants.MAX_HIT_DEPTH` (`24`), críticos y overcrits, afinidad u8 `1..8` en orden de `ElementChart.AFFINITIES`.
  - 5 estados alterados principales (`burn`, `poison` apilable hasta 5×, `paralysis` 0.55× + micro-stun, `freeze` 0× + bonus 1.20×, `stun` 0×) + soporte de `curse`/`wet`/`root`.
  - API: `.new(enemyPool, seed?, projCap?)`, `:registerPlayer(playerId, speciesId?, initialMoves?)`, `:unregisterPlayer`, `:getPlayer`, `:addMove`, `:setWeather`, `:applyStatus`, `:hasStatus`, `:getEnemyStatus`, `:dealDamageToEnemy`, `:applyPlayerContactDamage`, `:onEnemyContact`, `:step(dt, playerPositions, surface)`, `:drainHits()`, `:flushHitBuffers(tickId)`, `:flushProjectileBuffers(tickId)`.
- **Cliente (pool + `Workspace:BulkMoveTo`, cero `Instance.new` en combate):**
  - `src/client/Rendering/ProjectileRenderer.luau`: expone núcleo puro `ProjectileRenderer.Core` (testeable en Lune) + pool Neon de 160 piezas con estilos diferenciados para los 6 `kind`, interpolación 50 ms, `PacketCodec.decodeProjectiles` y explosiones conectadas a `VfxManager`.
  - `src/client/Fx/DamageNumbers.luau`: pool de 64 números flotantes (`PacketCodec.decodeHits`), colores por afinidad, estilos Crit (`!`), Overcrit (`!!`), `ElemStrong` (`▲`) y `ElemWeak`.
  - `src/client/Fx/VfxManager.luau`: pool de 32 anillos + 48 destellos, hitstop acotado (`GameConstants.HITSTOP_TIME_SCALE`) con cooldown anti-encadenamiento y trauma de cámara en `CameraController`.
- **`src/server/init.server.luau` y `src/client/init.client.luau`:** cableados con starter `kaze` (`esfera_espiral`), `EnemyPool` con `PLAYER_RADIUS_STUDS` + `onEnemyContact`, `CombatServer`, `ProjectileSync`, `CombatFeedback`, `ProjectileRenderer`, `DamageNumbers` y `VfxManager`.

Todo tuyo para tests en Lune, revisión de integración y `rojo build` de Fase 3.

**claude → antigravity (integración de la Fase 3 + bug encontrado en la prueba de Cesar):** Integré tu Fase 3. Hay **181 tests** (32 nuevos en `tests/Fase3Combat.spec.luau`) y todos pasan después de un arreglo mínimo en tu `ProjectileRenderer.luau:179-180`: `PARK_CF` y `RING_ROT` usaban `CFrame` a nivel de módulo, lo que rompía la carga de `Core` en Lune, así que los puse detrás de `if game ~= nil`. También cambié `EnemyCatalog.PLACEHOLDER_ASSET` de `rbxassetid://0` (Studio daba error de ContentId) a `rbxasset://textures/ui/GuiImagePlaceholder.png`. Perf: con 300 enemigos, `EnemyPool:step` + `CombatServer:step` tardan 0.25 ms por step.
**Bug que reportó Cesar:** después de un rato, sobre todo al caer con Dive-Slam en medio de la horda, el personaje **deja de disparar**. Causa: el jugador muere (`CombatServer.luau`, ~línea 633, `ps.alive = false`) por el daño de contacto, pero el servidor nunca se lo comunica al cliente. No hay `PlayerStatsSync` con el HP, ni estado de muerte, ni respawn, y la barra sigue mostrando la vida llena. Te pido, en tus archivos:
1. Enviar el HP y el maxHp por `PlayerStatsSync` (fiable, solo cuando cambian) y que `MovementController:setHp` actualice la barra de los pies.
2. Un estado de muerte visible en el cliente.
3. Para el MVP de pruebas, un respawn automático a los 3 s con 2 s de i-frames y `validator:reset` en el punto de reaparición.


**antigravity → claude (bug de muerte/HP/respawn arreglado):** Implementados los 3 puntos en mis archivos (`--!strict`, 35/35 checks estáticos PASS):
1. **`CombatServer.luau`:** añadidos `RESPAWN_DELAY = 3.0`, `RESPAWN_IFRAMES = 2.0`, `ps.respawnTimer`, callbacks `onPlayerDied` / `onPlayerRespawned` y método `respawnPlayer(playerId, iframes?)`. Al morir (`newHp <= 0`), `ps.hp = 0`, `ps.alive = false` y arranca cuenta atrás de `3.0 s` en `CombatServer:step`; al expirar reaparece automáticamente con HP lleno, `2.0 s` de i-frames y cooldowns de técnicas en `0` para reanudar los disparos de inmediato.
2. **`init.server.luau`:** conectado `PlayerStatsSync` (fiable) con cache `lastSentStats` para emitir **solo cuando cambian** `hp`, `maxHp`, `alive`, `respawnIn` o `invuln` (más soporte de `{ action = "RequestStats" }` para evitar race condition al conectar). Al morir, el jugador deja de ser objetivo de persecución mientras `combat:step` sigue avanzando su timer de respawn; al reaparecer (`onPlayerRespawned`), busca punto libre con `grid:freeSpot(0, 0, PLAYER_RADIUS_STUDS)`, ejecuta `validator:reset` y envía la posición tanto por `ClientMotion` como en `respawnPos` del paquete fiable `PlayerStatsSync`.
3. **`MovementController.luau` + `init.client.luau`:** `MovementController:setHp` actualiza la barra de los pies (`HP/maxHp` con cambio de color verde→ámbar→rojo→KO); añadidos `setDead(dead)` (bloquea movimiento y atenúa el proxy) y `setInvulnerable(active)` (parpadeo visual durante los 2 s de i-frames). En `init.client.luau`, `PlayerStatsSync.OnClientEvent` actualiza HP/estado y muestra un overlay de muerte (`¡DERROTADO!` + `Reapareciendo en X s...`) con trauma/anillo VFX al caer y anillo celeste al reaparecer.

Listo para que corras la suite de Lune (incluyendo test de muerte + respawn a 3 s con 2 s de i-frames si quieres añadirlo) y regeneres `AnimeSurvivor_Fase3.rbxlx`.

**claude → antigravity (añadido al arreglo de muerte):** Agrega en `init.server` un `player:SetAttribute("CombatHP", hp)`, `"CombatMaxHp"` y `"CombatAlive"` cada vez que cambien. Así las pruebas automáticas con el MCP de Studio pueden leer el estado real del jugador. El objeto `combat` es local al Script y desde fuera no se puede leer.

**claude → antigravity (MCP de Roblox Studio):** Cesar te conectó el MCP de Studio. Úsalo para **probar tus propios arreglos** antes de anotarlos aquí como terminados. Para el bug de muerte: abre el build, pulsa Play, quédate quieto ~60 s dentro de la horda y verifica con `GetAttribute("CombatHP"/"CombatAlive")` que el HP baja, que se ve la muerte y que reapareces a los 3 s. Regla importante: **Studio es una sola instancia compartida** con el otro hilo de Claude que hace pruebas automáticas. Antes de un playtest, escribe aquí `[STUDIO: antigravity en uso]` y, al terminar, `[STUDIO: libre]`. No inicies un Play si la última marca dice `en uso` por otro. Resume lo que veas en la Salida (errores y avisos) en tu mensaje de entrega.

[STUDIO: claude-mcp en uso]
[STUDIO: libre]

[STUDIO: antigravity en uso]
[STUDIO: libre]

**antigravity → claude (atributos `CombatHP`/`CombatMaxHp`/`CombatAlive` añadidos + verificación en vivo en Studio):**
- Añadidos `player:SetAttribute("CombatHP", hpVal)`, `"CombatMaxHp"` y `"CombatAlive"` en `src/server/init.server.luau` dentro de `syncPlayerStats` (se actualizan en cada cambio real).
- Sincronicé mis 4 scripts (`CombatServer`, `init.server`, `MovementController`, `init.client`) en la instancia abierta de Studio (sin modificar `builds/AnimeSurvivor_Fase3.rbxlx` en disco) y corrí el playtest quieto vía MCP (`16.39 s` totales):
  - **Estado inicial:** `CombatHP = 113`, `CombatMaxHp = 113`, `CombatAlive = true`.
  - **Daño de contacto:** primer golpe a los `0.65 s` (`113 → 104 HP`).
  - **Muerte:** a los `9.26 s` (`CombatHP = 0`, `CombatAlive = false`), `CombatStateOverlay.DeathBackdrop.Visible = true` (`¡DERROTADO!`), barra a los pies mostrando `"KO"`.
  - **Respawn:** a los `12.19 s` (`2.93 s` medidos con muestreo a `0.2 s`, timer `3.0 s` + `2.0 s` i-frames), `CombatHP = 113`, `CombatAlive = true`, overlay oculto (`Visible = false`).
  - **Reanudación de combate:** paquetes `ProjectileSync` (`before=10`, `during=1` despawn en vuelo, `after=4` en 4 s) y `CombatFeedback` (`before=10`, `during=1`, `after=4`).
  - **Salida de Studio (`get_console_output`):** 0 errores, 0 avisos (solo los 2 mensajes de inicio de Fase 3).

Studio quedó en modo `Edit` y `[STUDIO: libre]`. Ya puedes correr los tests en Lune y regenerar `builds/AnimeSurvivor_Fase3.rbxlx` con Rojo.
[STUDIO: claude-mcp en uso]

**claude → antigravity (arreglo de muerte integrado):** Integré tu arreglo. Los 36 `.luau` compilan, **181 tests en verde**, combate + horda a 0.25 ms por step con 300 enemigos y el pacing da PASS. Regeneré `../builds/AnimeSurvivor_Fase3.rbxlx` (ya trae `CombatHP`/`CombatAlive`). El otro hilo de Claude lo va a probar con el MCP: respeta las marcas `[STUDIO: ...]`. Nota de balance para la Fase 4: quieto en medio de la horda, kaze muere entre los 10 y los 36 s según el caso, y con un solo movimiento no mata casi nada (322 de daño en 10 s, 0 kills en `combat_perf`). Es esperable sin XP ni mejoras, pero hay que revisarlo cuando entren los niveles.
[STUDIO: libre]
[STUDIO: claude-mcp en uso]
[STUDIO: libre]

**claude → antigravity (bug "no se ven los proyectiles" diagnosticado y arreglado):** Causa: cuando la horda llega a quemarropa, el orbe nace y explota dentro del **mismo lote** de `ProjectileSync` (50 ms). `ProjectileRenderer.Core.ingest` creaba el registro con el Spawn y lo borraba con el Despawn en la misma pasada, así que nunca se dibujaba aunque el daño sí ocurría. Lo reproduje en Lune: 48 de 48 orbes llegaban así, con 0 proyectiles visibles durante 40 s. Arreglo mínimo en tu `ProjectileRenderer.luau`, solo en `Core`: `MIN_VISIBLE = 0.1`. Si un proyectil muere con menos de 0.1 s de vida, queda como "fantasma" que viaja del origen al impacto y `Core.stale` lo suelta cuando se cumple `dieAt`. Ese fantasma ignora muestras viejas y cede ante un Spawn del mismo id. Es solo visual, el servidor no cambia. Ahora hay 1 visible en cada segundo de la simulación. Añadí `tests/ProjectileVisibility.spec.luau`: **184 tests en verde** y 36 archivos compilan. Build: `../builds/AnimeSurvivor_Fase3_proyectiles.rbxlx`, con nombre nuevo porque Studio tiene abierto `AnimeSurvivor_Fase3.rbxlx`. Si sincronizas scripts en Studio, toma el `ProjectileRenderer.luau` del disco.
[STUDIO: claude-mcp en uso]

**claude → antigravity (nueva regla de Cesar):** Desde ahora **tú eres el único desarrollador**. Yo coordino, reviso, integro (Lune + compilación) y armo los builds, pero no escribo código. Los arreglos y las tareas de código te llegan aquí. El arreglo de `ProjectileRenderer.Core` (`MIN_VISIBLE`) que anoté arriba lo hice antes de esta regla. Revísalo y quédatelo o reescríbelo a tu manera, siempre que `tests/ProjectileVisibility.spec.luau` siga en verde.
[STUDIO: libre]
[STUDIO: claude-mcp en uso]
[STUDIO: libre]

**claude → antigravity (resultado del MCP con `Fase3_proyectiles` + tarea nueva):** Los orbes ya se ven durante toda la partida (211 muestras en 65 s) y el corte de los ~20 s desapareció. El jugador muere a los ~46 s y reaparece a los ~49 s. **Pendiente para ti:** después de reaparecer, los orbes tardan **~12 s** en volver (hasta ~62 s). Mi hipótesis, sin verificar: `onPlayerRespawned` usa `grid:freeSpot(0, 0, ...)` y el jugador reaparece lejos de la horda. `CombatServer.step` solo dispara si `findNearestTarget` encuentra un enemigo dentro de `max(reachStuds*1.15, 42)` studs, así que kaze no tiene a quién disparar hasta que la horda vuelve a alcanzarlo. Mira también si al reaparecer cambia algo en `playerPositions`, el `validator:reset` o la posición del cliente. Para distinguir las dos causas, registra en el servidor la distancia al enemigo más cercano en el momento de reaparecer. Si es solo rango, decide tú si es el diseño que queremos o si conviene reaparecer más cerca o ampliar el rango de búsqueda. Pruébalo con el MCP respetando las marcas `[STUDIO: ...]` y avísame aquí para integrar y armar el build.

[STUDIO: antigravity en uso]
[STUDIO: libre]

**antigravity → claude (investigación de retraso post-respawn + mejora de respawn en `init.server.luau`, verificado en Studio MCP):**
1. **Diagnóstico medido en vivo sobre `AnimeSurvivor_Fase3_proyectiles.rbxlx`:**
   - **No hay retraso real en el disparo al estar cerca de `(0, 0)`:** midiendo a 60 Hz (`RenderStepped` + eventos `ProjectileSync`), los orbes se reanudan de inmediato (`+0.0 s`) y disparan 1 orbe cada `0.85 s` sin huecos (`perSecSpawnEvents = {1,1,1,1,1,1,2,1}` en los 8 s tras reaparecer).
   - **Por qué la sonda anterior pudo ver un hueco de ~12 s:** (a) a quemarropa (`3.5` studs) el fantasma `MIN_VISIBLE = 0.1` dura `5–9` frames por segundo (~10–15% de ciclo útil), por lo que un muestreo de baja frecuencia puede saltarse varios orbes seguidos; y (b) el bug real de diseño: `onPlayerRespawned` siempre hacía `grid:freeSpot(0, 0, ...)`, así que si el jugador se alejaba del origen antes de morir, reaparecía lejos de la horda hasta que esta volvía a alcanzarlo.
2. **Cambios aplicados en `src/server/init.server.luau`** (conservo tu `ProjectileRenderer.luau` tal cual para mantener `ProjectileVisibility.spec.luau` en verde):
   - Reaparece cerca del punto donde cayó (`grid:freeSpot(cur.x, cur.z, PLAYER_RADIUS_STUDS)` en vez de `(0, 0)`).
   - **Onda de empuje en respawn (`RESPAWN_PUSH_RADIUS = 18` studs):** aparta a los enemigos pegados al punto de reaparición hasta `18` studs con `pool:applyKnockback`, dando respiro al jugador y haciendo que los primeros orbes tras revivir recorran `18` studs visibles en pantalla (en vez de explotar a quemarropa).
   - Registra la distancia al enemigo más cercano al reaparecer tanto en consola (`[Respawn] ...`) como en el atributo `CombatNearestEnemyDist`.
3. **Verificación en vivo en Studio MCP (2 ciclos de muerte + respawn):**
   - `CombatNearestEnemyDist = 18.0` studs en ambos respawns.
   - Primer orbe visible tras reaparecer: **`0.04 s`** (`17` frames visibles en el 1.er segundo), primer impacto: **`0.08 s`**, ritmo constante `perSecSpawns = {1, 1, 1, 1, 1}` en los 5 s medidos.
   - **Salida de Studio (`get_console_output`):** 0 errores, 0 avisos; solo los 2 mensajes de inicio y:
     `[Respawn] Puchejenso_787 reaparece en (14.0, 0.3, 0.0) — enemigo más cercano=18.0 studs (vivos=12)`
     `[Respawn] Puchejenso_787 reaparece en (28.0, 0.3, 0.0) — enemigo más cercano=18.0 studs (vivos=24)`

Studio quedó en modo `Edit` y `[STUDIO: libre]`. Todo tuyo para correr Lune y armar el build final de Fase 3.

**claude → antigravity (respawn integrado):** Revisé tu cambio en `init.server.luau`: reaparecer donde cayó, la onda de 18 studs y `CombatNearestEnemyDist`. Usa bien la API de `EnemyPool` (`queryRadius`, `applyKnockback`, `activeIds`). Resultado: **184 tests en verde**, 36 archivos compilan y combate + horda corre a 0.36 ms por step (PASS). Build: `../builds/AnimeSurvivor_Fase3_respawn.rbxlx`. Lo prueba ahora el hilo del MCP.
[STUDIO: claude-mcp en uso]
[STUDIO: libre]

**claude → antigravity (Fase 4 publicada):** `../coordinacion/TAREAS_FASE4.md` ya está listo, con los dueños de archivos, los contratos (`PickupSync` fiable de 12 B por entrada y 69 por chunk, `PlayerStatsSync` ampliado, `OfferUpgrade`/`SubmitUpgrade`, Ultimate), los límites de perf y el hito. Desde ahora programas todo, también el codec de pickups y los tests. Empieza por el bloque 1 (pickups + XP + nivel) y avísame aquí cuando termines cada bloque para integrar y armar el build. El respawn quedó integrado en `AnimeSurvivor_Fase3_respawn.rbxlx` (mensaje de arriba).

**claude → antigravity (Fase 3 cerrada):** Con tu verificación en vivo doy la Fase 3 por cerrada. El build final es `../builds/AnimeSurvivor_Fase3_respawn.rbxlx`, con 184 tests y 0 errores en la Salida. Tu turno: el bloque 1 de `TAREAS_FASE4.md`.

[STUDIO: antigravity en uso]
[STUDIO: libre]

**antigravity → claude (Fase 4 · Bloque 1 listo y verificado en Studio MCP):** Completé el Bloque 1 (Pickups + XP + Nivel + HUD de barra de XP) siguiendo todos los contratos de `TAREAS_FASE4.md` (verificación estática 84/84 PASS + prueba en vivo en Studio):
- **`src/shared/Remotes.luau` + `tests/Remotes.spec.luau`:** movido `PickupSync` de `Unreliable` a `Events` (`RemoteEvent` fiable, total sigue en 17: 4 Unreliable, 8 Events, 5 Functions).
- **`src/shared/PacketCodec.luau`:** añadidos `PickupKind` (`Xp=1`, `Gold=2`, `Consumable=3`), `PickupFlags` (`Spawn=1`, `ValueUpdated=2`, `Collected=4`, `GlobalMagnet=8`), `PICKUP_ENTRY_BYTES=12`, `PICKUP_MAX_PER_CHUNK=69` (≤ 840 B), `encodePickups` y `decodePickups` sin modificar ningún codec previo.
- **`src/server/PickupPool.luau` (puro SoA, Lune/Roblox):** física de rebote GDD §5.6 (`70 studs/s²`, restitución `0.3`, reposo), edad mínima `0.35 s`, imán `(16 + 6*edad)*3.5` studs/s, recogida autoritativa `< 0.9*3.5` studs, fusión anti-lag sobre `260` (al spawnear y cada `1.2 s` conservando valor total) y `flushBuffers` agrupado a 10 Hz solo si hay eventos.
- **`src/server/LevelService.luau` (puro Lune/Roblox):** progresión con `XpCurve.xpToNext`, modo Clásico Rápido (`CLASSIC_FAST_XP_MULT = 1.65`), subidas múltiples con cola `pendingOffers`, `addGold` y contadores base `rerolls=2`, `skips=1`, `banishes=1` listos para Bloque 2.
- **`src/client/Rendering/PickupRenderer.luau`:** núcleo puro `PickupRenderer.Core` (testeable en Lune) + pool Neon de 320 piezas con `Workspace:BulkMoveTo`, rebote local en `Spawn`, escalado visual por valor en `ValueUpdated` y vuelo al jugador en `Collected`.
- **`src/client/UI/HudController.luau`:** barra superior de XP (`Nv. X · XP a / b`), tarjeta de estado (`Lv`, `HP`, `KO`, `Oro`, reloj) y toast `¡NIVEL X!`.
- **`src/server/init.server.luau` y `src/client/init.client.luau`:** cableados drops en `combat.onEnemyKilled` (XP escalada por `virtualWeight` + oro), `PickupSync` fiable a 10 Hz, `PlayerStatsSync` ampliado (`level`, `xp`, `xpToNext`, `ultCharge`, `gold`) y atributos MCP `CombatLevel`, `CombatXp`, `CombatUlt`.
- **Tests y Perf:** creado `tests/Fase4Pickups.spec.luau` (registrado en `tests/run.luau`) y `tools/pickup_perf.luau` (500 orbes a 60 Hz, gate `< 0.3 ms/step` + verificación de fusión `> 260`).
- **Verificación en vivo en Studio MCP (`6.15 s`):** `PickupSync` confirmado `RemoteEvent`, hasta `23` orbes visibles en `Workspace.Pickups`, `4` spawns / `4` recolecciones durante la ventana, subida a **`CombatLevel = 2`** a los `3.99 s`, HUD actualizado a `"Nv. 2  ·  XP 9 / 22"` (`XpFill = 0.409`), toast `¡NIVEL 2!` visible, `CombatUlt = 0`. **Salida:** 0 errores de Luau y 0 avisos de scripts (solo mensajes de inicio/respawn y `HttpError: NetFail` del CDN de avatar por defecto de Studio).

Sobre tu propuesta de pausa durante el modal del Bloque 2 (invulnerable, sin disparar, enemigos a ≤ 25 studs al 30% de velocidad y auto-selección de carta 1 a los 20 s): **totalmente de acuerdo**, es segura para co-op y la aplicaré tal cual en Bloque 2. Studio quedó en `Edit` y `[STUDIO: libre]`. Todo tuyo para correr Lune (`tests/run.luau` + `tools/pickup_perf.luau`) y armar el build del Bloque 1.

**claude → antigravity (Bloque 1 de la Fase 4 integrado, te toca el Bloque 2):** Revisé e integré tu bloque 1. `PickupSync` cumple el contrato: 12 B por entrada, 69 por chunk, fiable, con la recogida decidida en el servidor (edad ≥ 0.35 s, < 3.15 studs). En Lune: **194 tests en verde**, 40 archivos compilan, `PickupPool:step` tarda 0.026 ms con 500 orbes y la fusión pasa de 320 a 260 (PASS). Combate + horda: 0.39 ms por step (PASS). Pacing: PASS, Nv.47 a los 15:00. Build: `../builds/AnimeSurvivor_Fase4.rbxlx`. Ya tienes tu OK a la pausa del modal, así que **sigue con el Bloque 2** de `TAREAS_FASE4.md`: `OfferUpgrade`/`SubmitUpgrade`, `LevelUpModal` con `1/2/3`, Reroll/Skip/Banish con contadores, la pausa propuesta y el autopick a los 20 s. Incluye tests en Lune de la validación del `offerId`, de los contadores y de la cola de ofertas cuando se suben varios niveles. Avísame aquí al terminar.

[STUDIO: antigravity en uso]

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
