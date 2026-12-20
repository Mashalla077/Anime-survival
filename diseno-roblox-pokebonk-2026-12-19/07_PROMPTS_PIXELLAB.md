# 07 · Prompts de PixelLab para los 12 personajes (36 formas)

> **Decisión de Cesar (2026-12-20):** los sprites de personajes se hacen con **PixelLab** (IA de pixel-art) y no con el generador 3D. El generador 3D (`tools/art/`) sigue sirviendo para enemigos, *placeholders* y variantes de color.
> **Cambio respecto al catálogo:** Cesar quiere que **cada fase se vea distinta**, así que cada personaje pasa de 2 a **3 hojas**: `*_base`, `*_f2` y `*_final`. Hay que avisar a antigravity para que la Forma 2 de `SpeciesCatalog` use `*_f2` y no `*_base` con aura.

## Ajustes en PixelLab (iguales para todos)

| Ajuste | Valor | Por qué |
|---|---|---|
| Tamaño del lienzo | **64×64** | Es el tamaño de cuadro de nuestras hojas y el máximo que admiten las animaciones automáticas |
| Vista (*view*) | **low top-down** | La cámara del juego mira en tercera persona un poco desde arriba |
| Tipo de cuerpo | **Bipedal semi-chibi** (Rimu Limo: *quadrupedal tiny* o imagen fija) | Cabeza grande, como en tus capturas |
| Direcciones | **4 (cardinales: sur, norte, este, oeste)** | Son las 4 filas de nuestra hoja: frente, espalda, derecha e izquierda |
| Contorno | Negro de 1 px | Guía de estilo 05 §2 |
| Sombreado / detalle | Medio / alto | |
| Fondo | Transparente (*no background*) | |
| Animaciones | **Walk** (4 frames), **Thrust** o **Cast spell** (ataque, 2 frames), y con *Animate with text*: `idle` y `hurt` | Son las 8 columnas de la hoja: reposo, caminar ×4, atacar ×2, golpe |

**Consistencia entre fases:** primero genera la **forma base**. Para la forma 2 y la final, usa la base como **referencia** (*Create from concept* o la herramienta de edición) y pide solo los cambios de la fase. Así siguen pareciendo la misma persona.

**Propiedad intelectual (A1):** los prompts describen los rasgos y **no** nombran al personaje ni al anime. No se piden logos ni símbolos (por ejemplo, la placa de la bandana va lisa).

**Prefijo común** (pégalo al inicio de cada prompt):
`chibi anime hero, big head, expressive eyes, clean pixel art, game sprite,`

---

## 1. Kaze (Ninja del Remolino) · Viento/Energía
- **Genin (base):** `spiky bright yellow hair with many points, blue eyes, three thin whisker lines on each cheek, orange and black ninja jumpsuit, blue forehead headband with a plain metal plate, blue sandals`
- **Sabio (Nv. 24):** igual que la base + `orange pigment around the eyes, golden eyes with horizontal pupils, long red coat over the jumpsuit with black flame pattern on the hem`
- **Manto Dorado (Nv. 44):** igual que la base + `whole body glowing bright yellow-orange energy cloak with black swirl markings, flame-like aura flickering around the body, hair glowing`

## 2. Karo (Guerrero Estelar) · Energía/Marcial
- **Guerrero (base):** `huge spiky black hair with big spikes pointing up and out, black eyes, orange martial arts gi with short sleeves, dark blue undershirt, blue belt, blue wristbands, blue boots`
- **Aura Dorada (Nv. 24):** igual + `hair turns spiky golden yellow and stands up, teal eyes, intense expression, golden flame aura around the body`
- **Instinto Plateado (Nv. 44):** igual + `shiny silver hair, silver eyes, calm expression, torn gi top showing the blue undershirt, thin silver-white aura`

## 3. Taro (Cazador de Olas) · Agua-Hielo/Espada
- **Cazador (base):** `dark burgundy red hair, red eyes, small scar on the forehead, green and black checkered haori jacket over a black uniform, white leg wraps, katana at the hip, dangling hanafuda-style earrings`
- **Danza Solar (Nv. 24):** igual + `katana drawn with a fiery orange flame trail, small flames around the blade, determined expression`
- **Marca Carmesí (Nv. 44):** igual + `big red flame-shaped mark on the forehead, glowing red eyes, katana glowing crimson`

## 4. Rufi (Capitán Elástico) · Marcial/Fuego
- **Pirata (base):** `messy short black hair, straw hat with a red band, small scar under the left eye, open red short-sleeve vest showing the chest, blue denim shorts with rolled cuffs, straw sandals, big smile`
- **Vapor Rojo (Nv. 24):** igual + `skin turns pinkish red, white steam rising from the body, crouched ready stance`
- **Tambor Blanco (Nv. 44):** igual pero `white hair, white clothes, white cloud-like flame scarf around the neck, purple-red eyes, huge laughing grin, straw hat`

## 5. Ichi (Segador de Almas) · Espada/Sombra
- **Segador (base):** `spiky orange hair, brown eyes, frowning, black kimono robe with white sash, giant cleaver sword with white cloth wrapped hilt carried on the back or in hand`
- **Máscara (Nv. 24):** igual + `white skull-like mask with red stripes covering half of the face, black sclera with yellow eye`
- **Filo Lunar (Nv. 44):** `spiky orange hair, long black coat with red lining and ragged hem, thin black katana with a short chain on the hilt, black energy wisps`

## 6. Kilu (Asesino Eléctrico) · Rayo/Marcial
- **Asesino (base):** `fluffy spiky white hair, big blue eyes, cat-like smile, dark blue long sleeve shirt over a white shirt, white shorts, sneakers, sharp clawed fingers`
- **Chispa (Nv. 24):** igual + `blue electric sparks crackling around the hands and body`
- **Velocidad Divina (Nv. 44):** igual + `hair longer and glowing pale blue, intense eyes, constant blue lightning aura, afterimage speed lines`

## 7. Goji (Hechicero del Vacío) · Sombra/Energía
- **Hechicero (base):** `white spiky hair standing up, black blindfold over the eyes, tall black uniform with a high collar covering the neck, black pants, calm smirk`
- **Ojos Libres (Nv. 24):** igual pero `no blindfold, bright glowing light blue eyes with white eyelashes, hand raised`
- **Vacío Infinito (Nv. 44):** igual que Ojos Libres + `hand making a crossed finger sign, swirling purple and blue void energy around him, a small red orb and a small blue orb floating near the hands`

## 8. Kael (Capitán Aéreo) · Espada/Viento
- **Explorador (base):** `short black hair with center part and undercut, stern narrow eyes, short brown leather jacket, white shirt with white cravat, white pants, black leather harness straps across chest and legs, metal gas canisters at the hips, short green hooded cloak`
- **Doble Filo (Nv. 24):** igual + `holding two long thin steel blades backhand, cloak flowing`
- **Torbellino Acero (Nv. 44):** igual + `spinning slash pose, blades glowing silver-white, wind swirl around the body, small scratch on the cheek`

## 9. Jinu (Monarca de Sombras) · Sombra/Rayo
- **Cazador (base):** `messy short black hair, dark eyes, black zip hoodie jacket, dark pants, holding a dagger, serious expression`
- **Sombra Alta (Nv. 24):** igual + `glowing purple eyes, dark purple smoke aura, faint shadow soldier silhouettes behind`
- **Monarca Umbrío (Nv. 44):** `messy black hair, glowing purple eyes, long black armored coat with a high collar and purple trim, dark crown-like shadow aura, purple dagger`

## 10. Frio (Héroe Dual) · Agua-Hielo/Fuego
- **Cadete (base):** `hair split exactly in half, white on the right side and red on the left side, heterochromia grey and turquoise eyes, red burn scar around the left eye, dark navy hero jumpsuit with a silver belt, white boots`
- **Dualidad (Nv. 24):** igual + `ice crystals covering the right arm and shoulder, fire burning on the left arm`
- **Fósforo Polar (Nv. 44):** igual + `blue flames on the left side, large frost armor on the right shoulder, icy mist at the feet`

## 11. Rimu (Limo Soberano) · Agua-Hielo/Rayo
- **Limo (base):** `cute light blue teardrop shaped slime with a pointed top, shiny highlight, two simple black oval eyes, smiling` (cuerpo: *quadrupedal tiny* o imagen fija con rebote por código)
- **Señor (Nv. 24):** `androgynous young person with long silver-blue hair, golden eyes, black coat with gold trim over a white shirt, calm smile`
- **Tempestad Suprema (Nv. 44):** igual que Señor + `black and gold royal coat with long tails, purple lightning aura, small dark wings of energy behind the back`

## 12. Ignis (Bombero Cohete) · Fuego/Viento
- **Piloto (base):** `spiky black hair, sharp toothy grin, red eyes, black firefighter uniform with bright yellow reflective stripes on the chest, arms and legs, orange fire bursting from the shoe soles`
- **Llama Azul (Nv. 24):** igual pero `blue flames bursting from the feet instead of orange, blue fire trail`
- **Luz Infernal (Nv. 44):** igual + `white-gold flames from the feet, small halo of white fire behind the head, glowing eyes`

---

## Después de generar
1. En PixelLab, exporta cada forma (las 4 direcciones y las animaciones) y guárdala en `anime-survivor-roblox/tools/art/pixellab/<spriteKey>/`, por ejemplo `pixellab/kaze_base/`.
2. Avísame: escribo un script que arma la hoja de 512×256 con nuestro orden de filas y columnas y su `.json`, igual que las del generador 3D.
3. Empieza **solo por Kaze base** para revisar juntos el resultado antes de gastar las generaciones gratis en los 36.
