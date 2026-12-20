# 06 · Lista de Assets del MVP (presupuesto cero)

> **Para qué sirve:** inventario de todo lo que hay que producir o conseguir para el MVP (Mapa #1 *Bosque Místico*, 12 personajes, Clásico Rápido + Infinito), con tamaño, método gratuito, prioridad y estado.
> **Estilo y reglas:** `05_GUIA_DE_ESTILO_VISUAL.md`. Los IDs (`kaze_base`, `esfera_espiral`…) son los de `SpeciesCatalog.luau` y `MoveCatalog.luau`.

**Prioridad:** **P0** = vertical slice / benchmark de Fase 1 · **P1** = primera partida completa (Zona 1 + jefe) · **P2** = MVP completo · **P3** = lanzamiento y marketing.
**Método:** **BR** = render automático desde Blender (chibi 3D → pixel-art) · **CS** = Creator Store gratuito · **GM** = `/generate_mesh` del Assistant de Studio · **PX** = pixel-art a mano (Piskel / LibreSprite) · **IA** = imagen generada con IA y retocada · **NAT** = nativo de Roblox (Terrain, materiales, fuentes, código).

---

## 1. Resumen

| Bloque | Imágenes a subir | Modelos 3D | Audio | Método principal |
| :--- | :-: | :-: | :-: | :--- |
| Personajes jugables | 29 | — | — | BR |
| Enemigos y jefes | 22 | — | — | BR (materia prima CS/GM) |
| Escenario (Mapa #1) | 4 | ~30 tipos | — | CS + NAT + GM |
| Interactuables | 1 | 6 | — | CS / GM + PX |
| VFX | 6 | — | — | PX + NAT |
| UI | 9 | — | — | PX + NAT |
| Audio | — | — | ~32 | CS (audio de Roblox) |
| Marketing | 5 | — | — | IA sobre nuestros renders |
| **Total** | **≈ 76** | **≈ 36** | **≈ 32** | |

Unas 76 imágenes, casi todas de ≤512×512, entran sin problema en la guía de memoria de Roblox. Como referencia, un atlas de 512×512 ocupa ~1 MB sin comprimir.

---

## 2. Personajes jugables

| ID | Asset | Tamaño | Cant. | Método | Prioridad |
| :--- | :--- | :--- | :-: | :-: | :-: |
| CH-01 | Hoja `*_base` (Forma Base + Forma 2) de los 3 iniciales: `kaze_base`, `karo_base`, `taro_base` | 512×256 (frames 64 px, 8×4) | 3 | BR | **P0** (`kaze_base`) / P1 |
| CH-02 | Hoja `*_final` de los 3 iniciales | 512×256 | 3 | BR | P1 |
| CH-03 | Hojas `*_base` + `*_final` de los 5 rivales (`rufi`, `ichi`, `kilu`, `goji`, `kael`) | 512×256 | 10 | BR | P2 |
| CH-04 | Hojas `*_base` + `*_final` de los 4 de Banner (`jinu`, `frio`, `rimu`, `ignis`) | 512×256 | 8 | BR | P2 |
| CH-05 | Hoja de **aura** en escala de grises (se tiñe con `auraColorHex`) | 512×256 | 1 | BR / PX | P1 |
| CH-06 | Atlas de **retratos** (16 por atlas: 3 expresiones Base + 1 Final por personaje) | 512×512 (128 px) | 3 | BR + retoque PX | P1 (iniciales) / P2 |
| CH-07 | **Sombra** circular del suelo (compartida por todos) | 64×64 | 1 | PX | **P0** |
| CH-08 | Muñeco chibi base `.blend` + esqueleto de 10 huesos + 8 poses | — | 1 | Blender (script) | **P0** |

**Subtotal:** 29 imágenes.

## 3. Enemigos y jefes

### 3.1 Cuerpos base (se recolorean por zona)

| ID | Cuerpo base | Rol típico | Variantes Z1 / Z2 / Z3 |
| :--- | :--- | :--- | :--- |
| EN-01 | Espíritu-zorro | Normal rápido | Viento / Agua / Sombra |
| EN-02 | Golem de piedra | Normal tanque | Marcial / Agua / Espada |
| EN-03 | Insecto-ninja | Normal enjambre | Viento / Rayo / Sombra |
| EN-04 | Slime | Normal que se divide | Agua / Agua / Fuego |
| EN-05 | Guerrero de armadura vacía | Élite | Espada / Espada / Sombra |
| EN-06 | Chamán de máscara | Alfa / Invocador | Energía / Rayo / Fuego |

Las afinidades de la tabla son una propuesta para cubrir las 8; se ajustan al programar el `CreditDirector`.

| ID | Asset | Tamaño | Cant. | Método | Prioridad |
| :--- | :--- | :--- | :-: | :-: | :-: |
| EN-10 | Hojas de enemigos (6 cuerpos × 3 zonas = 18 hojas; variantes con `recolor_palette.py`) | 288×192 (frames 48 px, 6×4) | 18 | BR con materia prima CS/GM | **P0** (1 atlas placeholder para el benchmark de 250) / P1 / P2 |
| EN-11 | Jefe Z1 · *Guardián del Bosque* (ciervo-espíritu) | 512×512 (frames 128 px, 4×4) | 1 | BR | P1 |
| EN-12 | Jefe Z2 · *Serpiente del Río* | 512×512 | 1 | BR | P2 |
| EN-13 | Jefe Z3 · *Monje de Piedra* | 512×512 | 1 | BR | P2 |
| EN-14 | Jefe Santuario · *Avatar Ancestral* | 512×512 | 1 | BR | P2 |

- **Rivales reclutables:** usan las hojas de los personajes jugables con tinte rival. **0 assets nuevos.**
- **Élite / Alfa / fases de jefe:** escala, contorno, aura y tinte por código. **0 assets nuevos.**

**Subtotal:** 22 imágenes.

## 4. Escenario del Mapa #1

### 4.1 Terreno y cielo (nativo)

| ID | Asset | Método | Prioridad |
| :--- | :--- | :-: | :-: |
| SC-01 | Terreno Z1–Z3 + Santuario con materiales nativos (`Grass`, `Ground`, `Mud`, `Sand`, `Water`, `Rock`, `Slate`, `Snow`, `Basalt`) recoloreados | NAT | **P0** (Z1, lo hace antigravity en Fase 1) |
| SC-02 | `MaterialVariant` por zona (máx. 4 por zona, solo si el nativo no basta) | NAT / Texture Generator | P1 |
| SC-03 | `Atmosphere` + `ColorCorrectionEffect` + `Sky` por zona (4 presets) | NAT / CS | P1 |

### 4.2 Modelos 3D (Creator Store gratuito o `/generate_mesh`, recoloreados)

| Zona | Props (tipos, cada uno se reutiliza muchas veces) | Cant. tipos | Prioridad |
| :--- | :--- | :-: | :-: |
| Z1 · Bosque | 3 árboles, 2 rocas, cerca de madera, farolillo, casa de aldea, poste de entrenamiento, puente pequeño | 10 | **P0** (2 árboles + 1 roca) / P1 |
| Z2 · Valle / Río | Torii, puente de madera grande, 2 rocas de río, molino, campo de arroz (plano), barca | 7 | P2 |
| Z3 · Montaña / Templo | Escalinata, templo, pagoda, 2 rocas nevadas, estatua guardiana, campana | 7 | P2 |
| Santuario | Anillo de pilares, altar central, 4 braseros, fragmentos flotantes | 6 | P2 |

Presupuesto: ≤ 2.000 triángulos por prop mediano y ≤ 5.000 por estructura (guía 05 §5.3). Todo modelo de la Creator Store pasa la revisión de scripts y se anota en la tabla de créditos (sección 10).

### 4.3 Vegetación 2.5D

| ID | Asset | Tamaño | Cant. | Método | Prioridad |
| :--- | :--- | :--- | :-: | :-: | :-: |
| SC-10 | Atlas de vegetación por zona (flores, matas, hongos, hierba alta, cañas, flores de nieve) | 512×512 | 4 | BR / PX | P1 (Z1) / P2 |

**Subtotal:** 4 imágenes + ~30 tipos de modelo.

## 5. Interactuables

| ID | Asset | Método | Prioridad |
| :--- | :--- | :-: | :-: |
| IN-01 | Altar de bendiciones (3D) | CS / GM | P1 |
| IN-02 | Cofre (3D, la rareza se marca con tinte y gemas) | CS / GM | P1 |
| IN-03 | Portal de zona / Santuario (3D + partículas) | GM + NAT | P1 |
| IN-04 | Orbes de XP (3 tamaños, esfera nativa con `Neon`) | NAT | **P0** |
| IN-05 | Monedas, curación e imán (pickups) | CS / NAT | P1 |
| IN-06 | Grieta / Incienso (3D pequeño) | GM | P2 |
| IN-07 | Atlas de íconos de mundo (marcas sobre altares, cofres y jefes) | PX, 256×256 | P1 |

**Subtotal:** 1 imagen + 6 modelos.

## 6. Efectos visuales (VFX)

| ID | Asset | Tamaño | Cant. | Método | Prioridad |
| :--- | :--- | :--- | :-: | :-: | :-: |
| FX-01 | Atlas de VFX con *flipbooks* (chispa, anillo, tajo, humo, brillo, rayo, onda, estrella), en blanco para teñir por afinidad | 512×512 | 1 | PX | P1 |
| FX-02 | Texturas de `Beam` (haz liso y rayo quebrado) | 256×64 | 2 | PX | P1 |
| FX-03 | Telegrafiado de jefe: círculo, línea, cono | 256×256 | 3 | PX | P1 |
| FX-04 | 11 efectos base por arquetipo (`orb`, `beam`, `wave`, `strike`, `chain`, `vortex`, `spin`, `homing`, `trail`, `nova`, `dash`) | — | 11 | NAT (`ParticleEmitter`, `Beam`, `Trail`) usando FX-01/02 | P1 (6 del MVP) / P2 |
| FX-05 | Variantes de las 15 técnicas insignia, 3 fusiones y 12 Ultimates (color, escala y partícula extra sobre FX-04) | — | 30 | NAT | P2 |
| FX-06 | Números de daño, *hitstop*, *flash* blanco | — | — | NAT (fuente + código) | **P0** |

**Subtotal:** 6 imágenes.

## 7. Interfaz (UI)

| ID | Asset | Tamaño | Cant. | Método | Prioridad |
| :--- | :--- | :--- | :-: | :-: | :-: |
| UI-01 | Atlas de UI base: placa redonda de botón, anillo radial, candado, gemas de rareza, 6 glifos (Dash, Salto, Ultimate, Grieta, Pausa, Mapa), íconos de moneda (oro, gemas, fragmento de *pity*) | 512×512 | 1 | PX | **P0** (botones móviles) |
| UI-02 | 8 íconos de afinidad (color + símbolo) | 256×256 (32 px) | 1 | PX | P1 |
| UI-03 | Atlas de íconos de técnicas, objetos y pasivas (21 técnicas de `MoveCatalog` + 15–20 objetos + 12 pasivas ≈ 53) | 512×512 (64 px, 8×8) | 1 | PX (IA como boceto) | P1 (iniciales) / P2 |
| UI-04 | Panel 9-slice oscuro y panel 9-slice claro | 64×64 | 2 | PX | **P0** |
| UI-05 | Marco de carta 9-slice en blanco (se tiñe por rareza) | 128×128 | 1 | PX | P1 |
| UI-06 | Imagen del minimapa (vista cenital del Mapa #1 sacada de Studio, posterizada) | 512×512 | 1 | Captura + retoque | P1 |
| UI-07 | Fondo del Banner con el personaje destacado | 1024×512 | 1 | IA sobre nuestros renders | P2 |
| UI-08 | Fondo del Lobby | 1024×512 | 1 | IA sobre nuestros renders | P2 |
| UI-09 | Fuentes `LuckiestGuy`, `BuilderSans`, `FredokaOne` | — | — | NAT | **P0** |

Los fondos UI-07 y UI-08 pasan de 512 porque son pantallas completas que se ven de una en una; se pueden bajar a 512×256 si el móvil base va justo de memoria.

**Subtotal:** 9 imágenes.

## 8. Audio

Se usa audio gratuito de la Creator Store publicado por la propia cuenta de Roblox, con licencia para usar en juegos de Roblox. Se evita cualquier canción de anime o música con derechos de terceros.

| ID | Asset | Cant. | Prioridad |
| :--- | :--- | :-: | :-: |
| AU-01 | Música: Lobby, Z1, Z2, Z3, Santuario, Jefe (en bucle) | 6 | P1 (Z1 + Jefe) / P2 |
| AU-02 | Jingles: subida de nivel, transformación, victoria, derrota, tirada de Banner (normal y legendaria) | 6 | P1 |
| AU-03 | SFX de combate: golpe, crítico, tajo, explosión, rayo, agua, viento, sombra, dash, salto, *dive-slam*, daño recibido | 12 | P1 |
| AU-04 | SFX de UI y pickups: clic, carta, cofre, XP (cadena con *pitch* creciente), moneda, alerta de jefe, cambio de fase, error | 8 | P1 |

## 9. Marketing (P3)

| ID | Asset | Tamaño | Cant. | Método |
| :--- | :--- | :--- | :-: | :--- |
| MK-01 | Ícono del juego | 512×512 | 1 | IA + composición con nuestros sprites |
| MK-02 | Miniaturas (gameplay, roster, jefe, Banner) | 1920×1080 (16:9) | 4 | Capturas reales + composición |

Ícono y miniaturas siguen los tamaños de las páginas `experience-icons` y `thumbnails` de creator-docs.

---

## 10. Créditos de modelos de terceros (rellenar al insertar)

| Asset | Nombre en la tienda | Creador | Asset ID | Scripts revisados | Triángulos | Uso |
| :--- | :--- | :--- | :--- | :-: | :-: | :--- |
| *ej.* SC Z1 árbol 1 | — | — | — | ☐ | — | Z1 |

## 11. Herramientas (todas gratuitas)

| Herramienta | Para qué |
| :--- | :--- |
| **Blender** | Muñeco chibi, poses y render automático de hojas de sprites (scripts Python) |
| **MCP de Roblox Studio** (viene dentro de Studio) | Conecta Claude Code, Claude Desktop o Antigravity con tu Studio abierto. Sus herramientas permiten buscar e insertar modelos de la Creator Store (`search_asset`, `insert_asset`), generar mallas y materiales (`generate_mesh`, `generate_material`), subir imágenes (`upload_image`), ejecutar Luau, iniciar el modo de prueba y capturar la pantalla (`screen_capture`) para revisar la iluminación. Se activa en **Assistant Settings → MCP Servers → Quick connect** |
| **Roblox Studio + Assistant** | `/generate_mesh` (con tope de triángulos bajo), `/generate_material`, Texture Generator, *Export Selection* para llevar modelos a Blender |
| **Piskel o LibreSprite** | Íconos, retoques de sprites y VFX en pixel-art |
| **GIMP o Krita** | Composición de fondos, ícono y miniaturas |
| **Generador de imágenes con IA** (con términos de uso comercial) | Bocetos de íconos, fondos y arte de marketing |

## 12. Scripts de producción (listos en `anime-survivor-roblox/tools/art/`)

Se ejecutan con Blender sin abrir la interfaz. Cómo usarlos: `tools/art/LEEME.md`.

1. `chibi_base.py`: arma el muñeco chibi (2,5 cabezas) con pelo y accesorios según `characters.json`, y lo coloca en las 8 poses.
2. `render_spritesheet.py`: renderiza 4 direcciones × 8 poses, pixela sin antialias, limita la paleta, añade el contorno y exporta la hoja (512×256 personajes, 288×192 enemigos, 512×512 jefes) más un `.json` con `cols`, `rows`, `frameStuds` y `pixelSize` para `ISpriteAdapter`. Con `--model` convierte un `.obj`, `.fbx` o `.glb` (por ejemplo, un modelo exportado de Studio) en hoja de enemigo.
3. `recolor_palette.py`: crea las variantes por zona y afinidad (`palettes.json`) y la variante "rival".
4. `pack_atlas.py`: junta retratos, íconos u hojas pequeñas en un atlas de 512×512 con su `.json` de rectángulos.
5. `make_basics.py`: genera la sombra del suelo (CH-07) y la hoja de aura en grises (CH-05).

## 13. Orden de producción sugerido

1. **P0, junto a la Fase 1:** CH-08, CH-07, `kaze_base`, 1 atlas de enemigos placeholder, UI-01, UI-04 y 3 props de Z1. Basta para que el benchmark de 250 enemigos use sprites reales y no cuadros de color.
2. **P1, primera partida completa:** los 3 iniciales completos, aura, retratos de iniciales, enemigos de Z1, jefe de Z1, VFX de los 6 arquetipos MVP, Altar, cofres, HUD móvil completo y audio de Z1.
3. **P2, MVP:** Z2, Z3, Santuario, 9 personajes desbloqueables, 3 jefes restantes, Banner y Lobby.
4. **P3:** ícono, miniaturas y pulido.
