# 08 · PixelLab paso a paso (versión simple)

Todo sale del formulario **Create Character** que ya usaste para Kaze. Cada ficha de abajo te dice qué poner en cada casilla. Copia y pega tal cual.

## A. Cómo se llena el formulario (lo mismo para todos)

1. **Pestaña de arriba:**
   - **Create from Text** → para la **forma base** (la primera de cada personaje).
   - **Create from Reference** → para la **forma 2** y la **final**. Ahí subes la imagen *south* (de frente) de la base, así sale la misma persona con los cambios.
2. **Character Type:** **Humanoid** (personas). **Quadruped** solo para animales de 4 patas (lo indica la ficha).
3. **Generation Mode:** **v3**.
4. **Character Description:** pega el texto de la ficha. **Solo una forma por vez.** No pegues las 3 juntas.
5. **Camera View:** **Low Top-Down**.
6. **Sprite Size:** el que diga la ficha (personajes **64**, enemigos **48**, jefes **64**).
7. **Detail:** el más alto que te deje.
8. **Outline:** contorno negro (*black outline*).
9. **Color palette / Max colours:** déjalo como está.
10. Botón **Generate**. Si no te gusta, vuelve a generar (cada intento gasta generaciones).

## B. Animaciones (en la misma página del personaje)

Para cada forma necesitas **4**: **caminar** (walk), **atacar** (attack/punch/slash), **quieto** (idle) y **recibir golpe** (hurt). Si hay que elegir direcciones, elige las 4: sur, norte, este y oeste.

## C. Guardar

Botón de exportar/descargar → baja un **.zip**. Guárdalo en:
`desarrollo/anime-survivor-roblox/tools/art/pixellab/<nombre de la ficha>/`
Ejemplo: `pixellab/kaze_f2/`. Avísame y yo armo la hoja para el juego.

**Consejo:** termina un personaje completo (3 formas) antes de pasar al siguiente, por si se acaban las generaciones gratis.

---

## D. Fichas de personajes

Todas: Humanoid · v3 · Low Top-Down · 64 · contorno negro.
Al inicio de cada descripción pega siempre:
`chibi anime hero, big head, expressive eyes, clean pixel art, game sprite,`

### Kaze
- **kaze_base** (Text): `spiky bright yellow hair with many points, blue eyes, three thin whisker lines on each cheek, orange and black ninja jumpsuit, blue forehead headband with a plain metal plate, blue sandals`
- **kaze_f2** (Reference = kaze_base): `same character, orange pigment around the eyes, golden eyes with horizontal pupils, long red coat over the jumpsuit with black flame pattern on the hem`
- **kaze_final** (Reference = kaze_base): `same character, whole body glowing bright yellow-orange energy cloak with black swirl markings, flame-like aura around the body, hair glowing`

### Karo
- **karo_base** (Text): `huge spiky black hair with big spikes pointing up and out, black eyes, orange martial arts gi with short sleeves, dark blue undershirt, blue belt, blue wristbands, blue boots`
- **karo_f2** (Reference): `same character, hair turns spiky golden yellow and stands up, teal eyes, intense expression, golden flame aura around the body`
- **karo_final** (Reference): `same character, shiny silver hair, silver eyes, calm expression, torn gi top showing the blue undershirt, thin silver-white aura`

### Taro
- **taro_base** (Text): `dark burgundy red hair, red eyes, small scar on the forehead, green and black checkered haori jacket over a black uniform, white leg wraps, katana at the hip, dangling card earrings`
- **taro_f2** (Reference): `same character, katana drawn with a fiery orange flame trail, small flames around the blade, determined expression`
- **taro_final** (Reference): `same character, big red flame-shaped mark on the forehead, glowing red eyes, katana glowing crimson`

### Rufi
- **rufi_base** (Text): `messy short black hair, straw hat with a red band, small scar under the left eye, open red short-sleeve vest showing the chest, blue denim shorts with rolled cuffs, straw sandals, big smile`
- **rufi_f2** (Reference): `same character, skin turns pinkish red, white steam rising from the body, crouched ready stance`
- **rufi_final** (Reference): `same character, white hair, white clothes, white cloud-like flame scarf around the neck, purple-red eyes, huge laughing grin, straw hat`

### Ichi
- **ichi_base** (Text): `spiky orange hair, brown eyes, frowning, black kimono robe with white sash, giant cleaver sword with white cloth wrapped hilt`
- **ichi_f2** (Reference): `same character, white skull-like mask with red stripes covering half of the face, black sclera with yellow eye`
- **ichi_final** (Reference): `same character, long black coat with red lining and ragged hem, thin black katana with a short chain on the hilt, black energy wisps`

### Kilu
- **kilu_base** (Text): `fluffy spiky white hair, big blue eyes, cat-like smile, dark blue long sleeve shirt over a white shirt, white shorts, sneakers, sharp clawed fingers`
- **kilu_f2** (Reference): `same character, blue electric sparks crackling around the hands and body`
- **kilu_final** (Reference): `same character, longer hair glowing pale blue, intense eyes, constant blue lightning aura, afterimage speed lines`

### Goji
- **goji_base** (Text): `white spiky hair standing up, black blindfold over the eyes, tall black uniform with a high collar covering the neck, black pants, calm smirk`
- **goji_f2** (Reference): `same character, no blindfold, bright glowing light blue eyes with white eyelashes, hand raised`
- **goji_final** (Reference = goji_f2): `same character, hand making a crossed finger sign, swirling purple and blue void energy around him, a small red orb and a small blue orb floating near the hands`

### Kael
- **kael_base** (Text): `short black hair with center part and undercut, stern narrow eyes, short brown leather jacket, white shirt with white cravat, white pants, black leather harness straps across chest and legs, metal gas canisters at the hips, short green hooded cloak`
- **kael_f2** (Reference): `same character, holding two long thin steel blades backhand, cloak flowing`
- **kael_final** (Reference): `same character, blades glowing silver-white, wind swirl around the body, small scratch on the cheek`

### Jinu
- **jinu_base** (Text): `messy short black hair, dark eyes, black zip hoodie jacket, dark pants, holding a dagger, serious expression`
- **jinu_f2** (Reference): `same character, glowing purple eyes, dark purple smoke aura, faint shadow soldier silhouettes behind`
- **jinu_final** (Reference): `same character, long black armored coat with a high collar and purple trim, dark crown-like shadow aura, purple dagger`

### Frio
- **frio_base** (Text): `hair split exactly in half, white on the right side and red on the left side, grey and turquoise eyes, red burn scar around the left eye, dark navy hero jumpsuit with a silver belt, white boots`
- **frio_f2** (Reference): `same character, ice crystals covering the right arm and shoulder, fire burning on the left arm`
- **frio_final** (Reference): `same character, blue flames on the left side, large frost armor on the right shoulder, icy mist at the feet`

### Rimu
- **rimu_base** (Text, sin el texto de inicio): `cute light blue teardrop shaped slime with a pointed top, shiny highlight, two simple black oval eyes, smiling, clean pixel art, game sprite`. Si Humanoid sale raro, prueba **Quadruped**.
- **rimu_f2** (Text, porque cambia de cuerpo): `androgynous young person with long silver-blue hair, golden eyes, black coat with gold trim over a white shirt, calm smile`
- **rimu_final** (Reference = rimu_f2): `same character, black and gold royal coat with long tails, purple lightning aura, small dark wings of energy behind the back`

### Ignis
- **ignis_base** (Text): `spiky black hair, sharp toothy grin, red eyes, black firefighter uniform with bright yellow reflective stripes on the chest, arms and legs, orange fire bursting from the shoe soles`
- **ignis_f2** (Reference): `same character, blue flames bursting from the feet instead of orange, blue fire trail`
- **ignis_final** (Reference): `same character, white-gold flames from the feet, small halo of white fire behind the head, glowing eyes`

---

## E. Fichas de enemigos

Todos: Create from Text · v3 · Low Top-Down · **48** · contorno negro. Solo una forma cada uno.
Al inicio pega: `small monster enemy, clean pixel art, game sprite,`
Animaciones: caminar, atacar y recibir golpe (idle es opcional).

- **enemy_zorro** (**Quadruped**): `ghostly white fox spirit with blue flame tail tips, glowing cyan eyes, floating wisps`
- **enemy_golem** (Humanoid): `chunky stone golem made of mossy grey rocks, glowing green cracks, big fists, short legs`
- **enemy_insecto** (Humanoid): `insect ninja with a green shell, mantis blade arms, red scarf, big compound eyes`
- **enemy_slime** (**Quadruped**): `round green slime blob with an angry face, drippy, shiny highlight`
- **enemy_armadura** (Humanoid): `empty suit of old dark iron armor, no body inside, purple glow from the helmet, rusty sword`
- **enemy_chaman** (Humanoid): `small tribal shaman with a big carved wooden mask, feather headdress, bone staff, green magic smoke`

## F. Fichas de jefes

Create from Text · v3 · Low Top-Down · **64** (el máximo; yo lo agrando para el juego) · contorno negro.
Al inicio pega: `giant boss monster, imposing, clean pixel art, game sprite,`
Animaciones: caminar, atacar y recibir golpe.

- **boss_ciervo** (**Quadruped**): `forest guardian deer spirit, huge glowing antlers with leaves and flowers, moss fur, green spirit lights`
- **boss_serpiente** (**Quadruped**, si sale raro prueba Humanoid): `giant river serpent with blue scales, fin crest, water splashing around its coils, glowing teal eyes`
- **boss_monje** (Humanoid): `huge stone monk statue come to life, prayer beads, cracked stone robe, glowing orange eyes, stone staff`
- **boss_avatar** (Humanoid): `ancestral avatar spirit, tall golden and purple armored figure, floating, four arms, halo of light, energy cape`
