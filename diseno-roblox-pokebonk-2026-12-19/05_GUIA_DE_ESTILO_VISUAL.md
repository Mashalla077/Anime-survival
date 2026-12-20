# 05 · Guía de Estilo Visual y de UI (presupuesto cero)

> **Alcance:** cómo se ven y cómo se producen los personajes, enemigos, escenario, efectos y la interfaz del MVP, sin pagar a modeladores ni artistas.
> **Base:** decisiones A1, A2, A3, B2, B3, C1 y D3 de `03_BRAINSTORM_Y_DECISIONES.md`, el roster de `SpeciesCatalog.luau` y la documentación oficial de Roblox (repositorio `Roblox/creator-docs`, leído el 2026-12-20). Las fuentes están en la sección 9.
> **Lista de producción:** `06_LISTA_DE_ASSETS.md`.

---

## 1. Principio rector: "chibi 3D renderizado a pixel-art"

La decisión **A2** ya fijó el look: **sprites 2.5D pixel-art sobre un mundo 3D**. El presupuesto cero no la cambia; cambia **cómo se fabrican** los sprites.

En vez de dibujar cada sprite a mano, cada personaje y enemigo se arma primero como un **muñeco chibi low-poly en 3D** (en Blender, en Studio con piezas, o con la IA de Studio) y un **script de Blender lo renderiza automáticamente** a hojas de sprites pixel-art con contorno negro. Así:

- Un solo muñeco produce todas las direcciones y frames sin redibujar nada.
- Cambiar de color (recolor por bioma o variante élite) es volver a correr el script con otra paleta.
- El juego sigue usando los backends de sprites que se están construyendo en la Fase 1 (`QuadTextureAdapter` / `BillboardAdapter`), así que **no se toca el código ni el benchmark**.

El escenario sí es **3D real**: terreno de Roblox, materiales nativos y modelos gratuitos de la Creator Store recoloreados por zona (ver sección 5).

> ✅ **Confirmado por Cesar (2026-12-20):** los enemigos son **sprites renderizados desde modelos 3D**. Los modelos de la Creator Store o de `/generate_mesh` son solo materia prima, no se usan como modelos 3D dentro del juego. Así se respetan A2 y el plan de rendimiento de 250 enemigos (doc 02 y `TAREAS_FASE1.md`).

---

## 2. Reglas generales del look

| Regla | Valor | Por qué |
| :--- | :--- | :--- |
| **Proporción chibi** | 2,5 cabezas de alto (cabeza = 40% de la altura) | Se lee bien a 64 px, encaja con el tono parodia (A1) y oculta la falta de detalle. |
| **Pixel del dibujo** | Cada pixel del arte ocupa **2×2 px** de la hoja (personaje dibujado a 32 px y guardado a 64): **≈ 6 px de arte por stud** en todo sprite de mundo | Si todo comparte densidad, el jugador, los enemigos y los jefes parecen del mismo juego. |
| **Contorno** | 1 px negro (`#141018`) en el borde exterior, nunca en el interior | Silueta legible contra cualquier suelo; es la marca del referente (03 §4.1). |
| **Sombreado** | *Cel* de 2 tonos (brillo solo en pelo y metal); sin degradados. Líneas interiores más oscuras donde se tocan dos piezas (*sel-out*) | Pocos colores = paleta cuantizable y archivos pequeños. |
| **Paleta por hoja** | máx. 24 colores + transparente (el script lo fuerza) | Facilita recolores automáticos y mantiene el estilo pixel limpio. |
| **Filtrado** | `ResampleMode = Pixelated` en todo `ImageLabel`/`ImageButton` pixel-art | Roblox suaviza por defecto; el modo *Pixelated* usa vecino más cercano (doc `ResamplerMode`). |
| **Animación** | 4 frames caminar, 2 atacar, 1 reposo, 1 golpe; *squash & stretch* y *flash* blanco por código | Movimiento barato: el estiramiento y el destello se hacen escalando/tiñendo, no con más frames. |
| **Direcciones** | 4 filas renderizadas: frente, espalda, derecha e izquierda | Renderizar la izquierda no cuesta nada con el script y evita subir una hoja espejada aparte (`mirrorAssetId` de `ISpriteAdapter`). |
| **Sombra** | Círculo suave en el suelo bajo cada sprite (1 textura compartida) | Lectura de altura en saltos y *Dive-Slam* (03 §4.1). |

### Propiedad intelectual (A1)

Los personajes son **parodias reconocibles por arquetipo**, no copias. Se permite evocar el peinado, la paleta general y la pose del arquetipo. **No** se copian logos, símbolos, bandas con insignias, tatuajes o trajes exactos de la obra original. Roblox recuerda que dar crédito o no tener intención no evita una infracción de copyright (doc `ip-guidelines`). Regla práctica: si alguien puede decir "es tal personaje" **solo** por un emblema, el emblema se cambia.

---

## 3. Personajes jugables (12)

### 3.1 Tamaño y hojas de sprites

- **Frame:** 64×64 px, personaje de ~56 px de alto → se muestra a **5,5 studs** (altura normal de avatar en Roblox, doc 02 §1).
- **Hoja por forma:** 8 columnas (reposo, 4 caminar, 2 atacar, golpe) × 4 filas (direcciones) = **512×256 px** exactos, así `pixelSize / cols` y `/ rows` dan cuadros de 64 px en los adapters. Cumple la guía de Roblox de imágenes ≤512×512 (doc `improve`, memoria de imágenes).
- **2 hojas por personaje**, como ya define `SpeciesCatalog` (`spriteKey`):
  - `*_base`: Forma Base y **Forma 2 (Nv. 24)**. La Forma 2 reutiliza la hoja y añade la **capa de aura** (`usesAuraLayer = true`).
  - `*_final`: **Despertar (Nv. 44)** con silueta nueva (pelo, capa o armadura).
- **Aura:** una sola hoja de aura **en escala de grises**, teñida en tiempo real con `auraColorHex` del catálogo (`ImageColor3`). Un asset sirve para los 12 personajes.

### 3.2 Cómo se fabrica un personaje (sin pagar)

1. **Base común:** un muñeco chibi único en Blender, generado por script (cuerpo, cabeza, manos y pies como primitivas suavizadas). Todos los personajes parten de él, lo que garantiza proporciones idénticas.
2. **Rasgos propios:** pelo, accesorios y arma. Tres caminos gratuitos, en orden de preferencia:
   - Modelar formas simples en Blender (pelo de picos = conos; capas = planos curvados).
   - Generar la pieza con el Assistant de Studio (`/generate_mesh`, acepta texto o imagen de referencia, con **tope de triángulos** opcional: valores bajos dan resultados más low-poly). Exportarla con *Export Selection* y llevarla a Blender.
   - Piezas de la Creator Store gratuitas, revisadas (sección 5.3).
3. **Pose y animación:** esqueleto simple de 10 huesos compartido; las 8 poses de la hoja se guardan como acciones de Blender reutilizables para todos.
4. **Render automático** (`tools/art/render_spritesheet.py`): cámara ortográfica a 4 ángulos, sombreado *toon* plano, render a 4× resolución, reducción a 64 px con vecino más cercano, cuantización a la paleta del personaje y contorno de 1 px. El script exporta directamente la hoja de 512×256.
5. **Revisión a tamaño real:** abrir la hoja al 100% y al 200%; si la silueta no se distingue de los otros 11 personajes en negro sólido, se rediseña antes de animar.

### 3.3 Identidad por personaje

Cada personaje se reconoce en 3 niveles, en este orden: **silueta** (pelo/arma), **color dominante** (su afinidad primaria) y **acento** (su afinidad secundaria).

| # | Personaje | Arquetipo | Afinidades | Silueta clave (parodia) | Color dominante / acento |
| :-: | :--- | :--- | :--- | :--- | :--- |
| 1 | Kaze | Ninja del Remolino | Viento / Energía | Pelo en picos, bufanda larga | Verde viento / naranja Ki |
| 2 | Karo | Guerrero Estelar | Energía / Marcial | Pelo vertical en llamas, gi | Naranja Ki / marrón marcial |
| 3 | Taro | Cazador de Olas | Agua-Hielo / Espada | Haori a cuadros, katana | Azul agua / acero |
| 4 | Rufi | Capitán Elástico | Marcial / Fuego | Sombrero de paja, brazos largos | Marrón marcial / rojo fuego |
| 5 | Ichi | Segador de Almas | Espada / Sombra | Espada enorme, kimono negro | Acero / violeta sombra |
| 6 | Kilu | Asesino Eléctrico | Rayo / Marcial | Pelo blanco revuelto, garras | Amarillo rayo / marrón |
| 7 | Goji | Hechicero del Vacío | Sombra / Energía | Venda en los ojos, pelo alto | Violeta sombra / naranja |
| 8 | Kael | Capitán Aéreo | Espada / Viento | Capa corta, dos espadas, arnés | Acero / verde viento |
| 9 | Jinu | Monarca de Sombras | Sombra / Rayo | Abrigo largo, dagas | Violeta / amarillo |
| 10 | Frio | Héroe Dual | Agua-Hielo / Fuego | Pelo partido en dos colores | Azul / rojo |
| 11 | Rimu | Limo Soberano | Agua-Hielo / Rayo | Forma 1 = limo; final humanoide | Azul / amarillo |
| 12 | Ignis | Bombero Cohete | Fuego / Viento | Casco, propulsores en los pies | Rojo / verde |

Los nombres de forma (`Genin → Sabio → Manto Dorado`, etc.) y los colores de aura salen tal cual de `SpeciesCatalog.luau`.

### 3.4 Retratos

- **128×128 px**, mismo estilo pixel con contorno, encuadre de busto.
- **3 expresiones** de la Forma Base (`neutral`, `inspirado`, `herido`) + **1 retrato** de la Forma Final = 4 por personaje.
- Se usan en el HUD (anillo de XP), en la selección de personaje y en el Banner. El "retrato por estado" del referente (03 §4.1) se resuelve cambiando el recorte del atlas.

---

## 4. Enemigos y jefes

- **Enemigos normales:** frame de **48×48** px (~4 studs). Hoja de 6 columnas (4 caminar, 1 atacar, 1 golpe) × 4 filas = **288×192**, una imagen por hoja (`QuadTextureAdapter` necesita la hoja sola en la imagen).
- **Recolor por zona:** cada cuerpo base se renderiza con la paleta de la zona y de su afinidad. Un mismo cuerpo produce 3 variantes (una por zona).
- **Élite:** mismo sprite a **1,3×** de escala + contorno de color de su afinidad (por código). **Alfa / Invocador:** 1,6× + aura gris teñida.
- **Rivales reclutables (C2):** son los propios personajes jugables con un tinte "rival" (contorno rojo y barra de vida propia). **Cero assets nuevos.**
- **Jefes:** frame de **128×128** (~11 studs), 4 poses × 4 direcciones = **1 hoja de 512×512**. Las **3 fases** se distinguen por aura, tinte y efectos, no por hojas nuevas.
- **Materia prima:** criaturas genéricas (lobo, golem, espíritu, insecto, slime, guerrero de armadura) desde modelos gratuitos de la Creator Store o `/generate_mesh`, exportadas y renderizadas con el mismo script de Blender. Así todo comparte contorno, sombreado y densidad.
- **Rendimiento:** cero `Humanoid` en hordas (doc 02 §1 y doc `improve`). Los enemigos son quads/billboards movidos con un solo `BulkMoveTo` por frame.

---

## 5. Escenario por zona (Mapa #1, decisión C1)

### 5.1 Paletas de zona

| Zona | Tema | Suelo (Terrain) | Paleta principal | Acento | Iluminación / clima |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Z1 · Bosque** | Aldea y bosque de entrenamiento | `Grass`, `Ground`, `Mud` | Verdes `#4E9F3D` `#2F6B2A`, tierra `#8A6A44` | Farolillos `#FFB347` | Día cálido, niebla suave verde |
| **Z2 · Valle / Río** | Río, puentes y campos | `Grass`, `Sand`, `Water` | Turquesa `#3FB8AF`, arena `#E3CF9A` | Toriis rojos `#D7263D` | Tarde clara, más luz, poca niebla |
| **Z3 · Montaña / Templo** | Escalinatas y templo de piedra | `Rock`, `Slate`, `Snow` | Gris piedra `#7D8597`, nieve `#E8F1F2` | Laca roja `#B23A48`, oro `#E0B450` | Viento y nieve, contraste alto |
| **Santuario · Cumbre Ancestral** | Arena circular del jefe final | `Basalt`, `Slate` | Noche violeta `#2A1F4A`, piedra `#5B5470` | Oro `#FFD84D`, cian ritual `#5CE1E6` | Noche, cielo estrellado, luz cenital |

Las paletas de suelo usan **materiales nativos** recoloreados con `MaterialVariant` o con el color del terreno. Roblox indica que los materiales nativos gastan **mucha menos memoria** que texturas propias (doc `performance-optimization/design`).

### 5.2 Iluminación, niebla, clima y post-procesado por zona

Se sigue el orden de los 8 pasos del video de referencia: **1 modelo → 2 color base → 3 textura → 4 shading → 5 iluminación → 6 niebla → 7 lluvia/clima → 8 post-procesado**. Los pasos 1 a 4 ya están cubiertos arriba: los muñecos chibi y los props, la paleta de zona, los materiales nativos y el *toon* de 2 tonos. Esta sección fija los pasos 5 a 8 como un **preset por zona**. Al cambiar de zona, el cliente interpola de un preset a otro en 3 s con `TweenService`.

#### Ajustes globales (todas las zonas)

| Ajuste | Valor | Motivo |
| :--- | :--- | :--- |
| `Lighting.LightingStyle` | `Realistic` | Es el sucesor de **Future**: `Lighting.Technology` (Future/ShadowMap/Voxel) está **deprecado** y lo reemplazan `LightingStyle` + `PrioritizeLightingQuality`. `Realistic` da la luz y las sombras más avanzadas que ofrece Roblox. |
| `Lighting.PrioritizeLightingQuality` | `false` | Cuando un teléfono baja la calidad de render, Roblox recorta primero las sombras y los *shaders* avanzados y **conserva la distancia de visión**. En un *survivor*, ver venir la horda importa más que una sombra fina. |
| Luces locales (`PointLight`/`SpotLight`) | máx. 8 activas cerca del jugador, `Shadows = false` salvo 1 o 2 por zona | Cada luz que proyecta sombras es cara. Los farolillos y braseros dan el "momento del paso 5" del video sin hundir el FPS. |
| Partículas de clima | 1 emisor anclado a la cámara **en el cliente**, `Rate` ≤ 100/s y partículas pequeñas | Roblox limita un emisor a **100 partículas/s en móvil** (400 en PC). El tamaño cuesta *fill-rate* y las capas transparentes superpuestas cuestan *overdraw*. |
| Viento | `Workspace.GlobalWind` + `WindAffectsDrag = true` en lluvia, nieve y hojas | Un solo valor mueve todo el clima y la hierba de forma coherente. |
| `BloomEffect` | Bajo: `Intensity` 0,3–0,6, `Threshold` 0,9–1,0 | Hace brillar las auras, el `Neon` de los orbes y los farolillos sin lavar los sprites. |
| `ColorCorrectionEffect` | Siempre activo, uno por zona | Es el "ToonGrade" del referente (01 §2) y prácticamente no cuesta nada. |
| `SunRaysEffect` | Solo Z1 y Z3, `Intensity` ≤ 0,1 | Da el toque cinematográfico solo donde hay sol. |
| `BlurEffect` / `DepthOfFieldEffect` | **No** en combate | El desenfoque es caro y tapa enemigos. El blur solo se usa detrás de menús (pausa, Altar). |

Roblox ya baja la calidad de las partículas y de la luz según el ajuste gráfico de cada dispositivo. Cada preset hay que revisarlo con **Editor Quality Level** al mínimo y al máximo en Studio, y probarlo en el móvil base del benchmark de la Fase 1.

#### Presets por zona

| | **Z1 · Bosque** | **Z2 · Valle / Río** | **Z3 · Montaña / Templo** | **Santuario** |
| :--- | :--- | :--- | :--- | :--- |
| **Hora (`ClockTime`)** | 15,5 (tarde cálida) | 17,8 (atardecer) | 11 (mediodía nublado) | 0 (noche) |
| **`Brightness`** | 2,2 | 2,0 | 1,8 | 1,2 |
| **`Ambient` / `OutdoorAmbient`** | `#3C4A32` / `#8FA37A` | `#3A4250` / `#C49A7A` | `#4A5060` / `#A8B4C8` | `#1E1838` / `#3E3466` |
| **Luces locales** | Farolillos `#FFB347` en la aldea | Linternas de los toriis `#FF8A4C` | Braseros del templo `#FF7A2E` | 4 braseros oro `#FFD84D` + luz cenital cian `#5CE1E6` |
| **Niebla (`Atmosphere`)** | `Density` 0,30 · `Offset` 0,15 · `Color` `#B9D7A8` · `Haze` 1,2 | `Density` 0,25 · `Color` `#F2C9A0` · `Decay` `#B07A5A` · `Glare` 0,6 | `Density` 0,40 · `Color` `#DDE6F0` · `Haze` 2 | `Density` 0,35 · `Color` `#3E2F6B` · `Decay` `#120C24` · `Glare` 0 |
| **`StartDistance`** | 60 studs | 80 studs | 40 studs | 50 studs |
| **Clima (paso 7)** | Hojas y luciérnagas (≤ 40/s) | **Lluvia** ligera (≤ 100/s) + salpicaduras en el río | **Nieve** (≤ 80/s) con viento lateral | Brasas ascendentes (≤ 40/s) |
| **Bloom** | 0,4 | 0,5 | 0,3 | 0,6 |
| **ColorCorrection** | Sat. +0,15 · Contr. +0,10 · tinte `#FFF6E0` | Sat. +0,10 · Contr. +0,05 · tinte `#FFE2C8` | Sat. −0,05 · Contr. +0,15 · tinte `#E8F0FF` | Sat. +0,20 · Contr. +0,20 · tinte `#E6DCFF` |
| **SunRays** | 0,08 | — | 0,05 | — |
| **Cielo (`Sky`)** | Día despejado | Degradado naranja-violeta | Nublado gris | Estrellado |

Los valores son el **punto de partida**: se ajustan a ojo en Studio con el sprite de `kaze_base` en pantalla, para que el personaje se siga leyendo con claridad contra el fondo, que es la regla más importante. La lluvia de Z2 puede salir de forma aleatoria en otras zonas como evento de clima (01 §2), reutilizando el mismo emisor.

### 5.3 Modelos gratuitos de la Creator Store (reglas de uso)

La Creator Store ofrece assets gratuitos para usar en tus juegos y muestra en cada ficha el creador, y el **número de triángulos, vértices y scripts** (doc `creator-store`). Antes de insertar uno:

1. **Preferir** packs publicados por Roblox o por creadores con muchos usos, y modelos **sin scripts**.
2. **Desactivar o borrar scripts** (clic derecho → *Disable Scripts*) y revisar que no haya `require(assetId)`, `loadstring` ni código ofuscado. Roblox los marca como señales de "virus" (doc `creator-store`).
3. **Presupuesto:** ≤ 2.000 triángulos por prop mediano, ≤ 5.000 por estructura grande. El límite duro de Roblox es 20.000 por malla (doc `modeling/specifications`).
4. **Nada que imite IP de anime** ni logos de terceros, aunque esté en la tienda.
5. **Recolorear** a la paleta de la zona y quitar texturas propias cuando un material nativo sirva.
6. **Reutilizar** la misma malla rotada, escalada y superpuesta en lugar de importar variantes. Roblox lo recomienda para bajar *draw calls* (doc `performance-optimization/design`).
7. Anotar cada modelo usado (nombre, creador, ID) en la tabla de créditos de `06_LISTA_DE_ASSETS.md`.

### 5.4 Vegetación pequeña

Flores, matas y hongos son **sprites 2.5D** del mismo estilo de los personajes (03 §4.1, "cohesión 2.5D total"), en un atlas por zona. Se colocan como quads fijos, **no** como `BillboardGui`, porque el MicroProfiler de Roblox recomienda reducir los objetos adornados visibles (fuente 6 de `04_FUENTES_CLAUDE.md`).

---

## 6. Efectos visuales (VFX)

- **Color = afinidad.** Todo efecto se tiñe con el color de la afinidad de la técnica (tabla 7.2).
- **Atlas de VFX compartido** de 512×512 con *flipbooks* (chispa, anillo, arco de tajo, humo, brillo, rayo, onda de choque, estrella). `ParticleEmitter` admite *flipbooks* en rejillas (`FlipbookLayout`) y se tiñe por código, así que un atlas sirve para todas las técnicas.
- **Arquetipos de técnica** (`MoveCatalog`): `orb`, `beam`, `wave`, `strike`, `chain`, `vortex` (MVP) + `spin`, `homing`, `trail`, `nova`, `dash`. Cada arquetipo tiene **un** efecto base; las 15 técnicas insignia y 3 fusiones se diferencian por color, escala y una partícula extra.
- **Telegrafiado de jefes:** 3 texturas (círculo, línea, cono) en rojo `#FF3B3B` con borde blanco y relleno que crece hasta el impacto.
- **Números de daño:** `TextLabel` con fuente (sin imágenes), blanco normal, amarillo crítico, naranja *overcrit*; tope de 60 visibles en móvil (acordado en `discussion.md`).
- **Hitstop y flash:** por código (escala de tiempo y tinte blanco de 1 frame), sin assets.

---

## 7. Interfaz (UI): primero móvil

### 7.1 Reglas de diseño

| Regla | Implementación en Roblox | Fuente |
| :--- | :--- | :--- |
| Diseñar primero para teléfono horizontal; PC y tablet son adaptaciones | `GuiService.ViewportDisplaySize` (`Small` = móvil/tablet) | doc `cross-platform` |
| Todo control interactivo dentro de la zona segura | `ScreenGui.ScreenInsets = CoreUISafeInsets`; fondos decorativos con `None` | doc `screen-insets` |
| Tamaños y posiciones en `Scale` + `AnchorPoint`, con `UIAspectRatioConstraint` | Evita botones gigantes en TV o diminutos en teléfono | doc `cross-platform` |
| Texto nunca menor que legible | `UITextSizeConstraint` (mín. 14 px en móvil) | doc `cross-platform` / `accessibility` |
| Tokens de estilo por dispositivo | Style Editor con `@ViewportDisplaySizeSmall` y `@PreferredInputTouch` | doc `cross-platform` |
| Pistas de control según el dispositivo | `InputActionLabel` / `UserInputService.PreferredInput` (tecla, botón de mando o nada en táctil) | doc `cross-platform` |
| No depender solo del color | Cada afinidad y rareza lleva **forma o símbolo** además del color | doc `accessibility` (más del 5% de la gente tiene daltonismo) |
| Contraste suficiente | Texto claro sobre paneles oscuros semitransparentes (`#141018` al 70%) | doc `accessibility` |
| Botones táctiles grandes | Mínimo **48×48 px lógicos**; Dash y Ultimate ≥ 88 px | Buena práctica de Apple (44 pt) y Google (48 dp); no es una regla de Roblox |
| Paneles reutilizables | Marcos con **9-slice** (`SliceCenter`) a partir de una imagen pequeña | doc `ui/9-slice` |

### 7.2 Afinidades: color + símbolo

| Afinidad | Color | Símbolo |
| :--- | :--- | :--- |
| Fuego | `#FF4A3D` | Llama |
| Rayo | `#FFD43B` | Zigzag |
| Agua/Hielo | `#3FA9F5` | Gota con copo |
| Viento | `#6FD98C` | Espiral |
| Energía/Ki | `#FF9A3C` | Esfera con destello |
| Espada/Acero | `#B8C4D6` | Hoja diagonal |
| Sombra/Maldición | `#8E4BFF` | Ojo / media luna |
| Marcial/Físico | `#C9844A` | Puño |

Los íconos son pixel-art de 32×32 sobre una placa redonda; en la tarjeta de técnica se muestran con su nombre corto.

### 7.3 Rareza: color + gemas

| Rareza | Marco | Gemas |
| :--- | :--- | :-: |
| Común | Gris `#9AA0A6` | ◆ |
| Rara | Azul `#4C8DFF` | ◆◆ |
| Épica | Violeta `#B05CFF` | ◆◆◆ |
| Legendaria | Oro `#FFC93C` con brillo animado | ◆◆◆◆ |

### 7.4 Tipografía (fuentes nativas, gratis)

- **Títulos y números grandes:** `LuckiestGuy` (o `FredokaOne` si se ve muy pesada en 5,5").
- **Texto de interfaz:** `BuilderSans` (Medium/Bold), la fuente propia de Roblox, muy legible en pantallas pequeñas.
- **Números de daño:** `FredokaOne` con contorno (`UIStroke` de 2 px negro).
- Las tres están en `Enum.Font`; no hay que subir nada.

### 7.5 HUD de combate en móvil

Adaptación del HUD del referente (03 §4.2) a pantalla de teléfono. Lo que no cabe se mueve a la pausa.

```
┌────────────────────────────────────────────────────────────┐
│ [Retrato+XP] Lv12  🔥      Z1·Z2·Z3·☆  4:12      [Minimapa] │
│ ▢▢▢ pasivas          (meta: Llega a Nv. 2)          KOs 132 │
│                                                            │
│                     (acción, sin UI)                       │
│                 barra HP + arco Dash bajo los pies         │
│                                                            │
│  (joystick              [Técnicas 1·2·3·🔒]   (Grieta)      │
│   dinámico)                                (DASH) (ULT)    │
│                                            (SALTO)         │
└────────────────────────────────────────────────────────────┘
```

- **Mitad izquierda:** joystick dinámico (aparece donde se toca). **Esquina inferior derecha:** Dash, Salto y Ultimate en arco al alcance del pulgar. Las técnicas son **automáticas** (auto-aim por defecto en móvil, A3), así que sus ranuras son solo informativas.
- **Arriba:** retrato con anillo de XP, nivel, afinidad, reloj de zona y progreso de zonas, todo bajo la barra superior de Roblox (`CoreUISafeInsets`).
- **Minimapa:** 96 px en móvil (128 en PC), sin brújula de texto; íconos grandes de cofres, altares y jefe.
- **En PC** se muestran además los atajos (`1–3`, `R`, `C`, `Tab`) mediante `InputActionLabel`.
- **Barras radiales** (XP, Dash, Ultimate): un solo anillo blanco + `UIGradient` de transparencia; sin una imagen por porcentaje.

### 7.6 Pantallas del Lobby y del Altar

- **Altar / subida de nivel:** 3 cartas verticales que ocupan el 80% del ancho, marco de rareza, ícono de afinidad y descripción ≤ 2 líneas. En móvil se toca la carta; en PC además `1/2/3`.
- **Pausa / Inspector de build:** pestañas `Técnicas · Objetos · Stats` con lista desplazable; KPIs en una fila de 3×2.
- **Selección de personaje:** cuadrícula de retratos 4×3, candado con texto de cómo se desbloquea ("Recluta a Rufi en la Zona 2", "Banner").

### 7.7 Banner (obligatorio: probabilidades siempre visibles)

La decisión **D3** mantiene `Suerte en Banner` y `Fast Roll`, así que el Banner es un *paid random item* aunque se tire con moneda F2P (fuentes 1 y 2 de `04_FUENTES_CLAUDE.md`). La UI debe cumplir:

1. **Tabla de probabilidades visible en la misma pantalla del Banner**, sin botón "i" ni paso extra. En móvil ocupa la columna derecha (o un panel inferior fijo en vertical).
2. Probabilidades **en %**, con 2 decimales si hace falta, **por rareza y por personaje**, y que **sumen 100%**.
3. Con **Suerte activa**, mostrar dos columnas, **Base** y **Con Suerte**, recalculadas al instante. Roblox exige que las probabilidades modificadas se expliquen antes de comprar y se actualicen dinámicamente.
4. **Contador de *pity*** siempre visible ("Legendario garantizado en 23 tiradas").
5. En la ficha de compra de `Suerte` y `Fast Roll`, repetir la tabla antes del botón de compra.
6. Si `PolicyGuard` devuelve `ArePaidRandomItemsRestricted = true`: **ocultar** el pase de Suerte y mostrar la ruta F2P y la **compra directa determinista** por fragmentos de *pity*. La pantalla no debe mostrar botones grises de cosas que el jugador no puede usar.
7. La animación de tirada se puede saltar (≤ 1,5 s; `Fast Roll` la acorta más).

```
┌─────────────────────────────────────┬──────────────────────┐
│   [Arte del personaje destacado]     │ PROBABILIDADES       │
│   JINU · Monarca de Sombras          │          Base  Suerte│
│                                      │ Legend.  1,00%  1,50%│
│   Pity: Legendario en 23 tiradas     │ Épico    9,00% 10,50%│
│                                      │ Raro    30,00% 30,00%│
│  [Tirar ×1  100 💎]  [Tirar ×10]     │ Común   60,00% 58,00%│
│                                      │ Total  100,00%100,00%│
│                                      │ Ver por personaje ▸  │
└─────────────────────────────────────┴──────────────────────┘
```

Los porcentajes del ejemplo son ilustrativos; los reales saldrán de la tabla del Banner cuando se programe.

---

## 8. Arte de marketing y de UI generado con IA

- **Íconos pequeños** (afinidades, rarezas, botones, objetos): mejor **pixel-art a mano** en un editor gratuito (Piskel o LibreSprite). Son de 32–64 px y la IA suele fallar a esos tamaños.
- **IA de imagen** para lo grande: ícono del juego (512×512), miniaturas (1920×1080, 16:9) y fondos del Lobby y del Banner. Mejor montarlos **a partir de nuestros propios sprites y renders**, para que se vean como el juego real.
- Antes de usar un generador externo, revisar que sus términos permitan uso comercial. Roblox modera todo lo que se sube y el creador es responsable del contenido aunque lo haya hecho una IA (doc `generative-AI`).
- Para texturas de superficie dentro de Studio están el **Texture Generator** y `/generate_material` del Assistant.
- Nada de rostros o logos reales, ni personajes de anime reconocibles en el arte de marketing.

---

## 9. Fuentes (repositorio `Roblox/creator-docs`, `content/en-us/`)

| Tema | Archivo |
| :--- | :--- |
| UI multiplataforma, `ViewportDisplaySize`, Style Editor, accesibilidad | `projects/cross-platform.md` |
| Zona segura `ScreenInsets` | `includes/ui/screen-insets.md` |
| Contraste y no depender del color | `production/publishing/accessibility.md` |
| Marcos 9-slice | `ui/9-slice.md` |
| Filtro `Pixelated` | `reference/engine/enums/ResamplerMode.yaml`, `classes/ImageLabel.yaml` |
| Materiales nativos, reutilizar mallas, dispositivo base | `performance-optimization/design.md` |
| Imágenes ≤512, atlas, cero `Humanoid` | `performance-optimization/improve.md` (resumido en `04_FUENTES_CLAUDE.md`) |
| Tamaño de texturas por tamaño del objeto | `art/modeling/texture-specifications.md` |
| Tope de 20.000 triángulos por malla | `art/modeling/specifications.md` |
| Creator Store: fichas, scripts peligrosos | `production/creator-store.md` |
| Assets Open Use / Restricted | `projects/assets/privacy.md` |
| Generación de mallas `/generate_mesh` y tope de triángulos | `assistant/guide.md`, `ai/build-with-assistant.md` |
| IA generativa: responsabilidad y moderación | `generative-AI.md` |
| Copyright y marcas | `production/publishing/ip-guidelines.md` |
| *Flipbooks* de partículas | `reference/engine/classes/ParticleEmitter.yaml` |
| Ícono 512×512 y miniaturas 1920×1080 | `production/publishing/experience-icons.md`, `thumbnails.md` |
| Paid random items | `production/monetization/paid-random-items.md` |
| `LightingStyle`, `PrioritizeLightingQuality` (`Technology` deprecado) | `environment/lighting.md`, `reference/engine/classes/Lighting.yaml` |
| Niebla `Atmosphere` | `environment/atmosphere.md` |
| Post-procesado (Bloom, ColorCorrection, SunRays, Blur) | `environment/post-processing-effects.md` |
| Partículas: 100/s en móvil, *fill-rate*, *overdraw*, flipbooks | `effects/particle-emitters.md` |
| Viento global | `environment/global-wind.md` |
| MCP de Roblox Studio | `studio/mcp.md` |

**A verificar en la Fase 1:** si el backend `QuadTextureAdapter` (clase `Texture`) mantiene el pixel-art nítido. `Texture` no parece tener un modo *Pixelated* como `ImageLabel`. Si se ve borroso, subir las hojas escaladas ×2 con vecino más cercano y comparar memoria en el benchmark.
