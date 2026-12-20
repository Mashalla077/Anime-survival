# 01 · Documento de Diseño Técnico (GDD): Mecánicas, Matemáticas y Arquitectura Interna

> **Enfoque Clean-Room:** Este documento sintetiza el análisis de ingeniería inversa realizado con **REA** sobre el juego de navegador analizado (`PokéBonk`, versión observada `Beta v0.11.38`), abstrayendo sus mecánicas, arquitectura de datos, bucles de simulación y fórmulas matemáticas para diseñar una **adaptación original e independiente en Roblox Studio (Luau)**. No incluye código fuente propietario ni activos con derechos de autor; toda la terminología se abstrae a un marco genérico de *3D Creature-Survivor Roguelite* listo para IP original.

---

## 1. Resumen Ejecutivo del Análisis (REA)

| Dimensión | Hallazgo Técnico Verificado |
| :--- | :--- |
| **Stack Frontend** | JavaScript puro (ES Modules compilados con Vite, 53 chunks analizados) + **Three.js** (WebGL). |
| **WebAssembly (WASM)** | **Ninguno (0 archivos `.wasm`).** El 100% de la lógica de juego, física, IA, colisiones y renderizado corre en JavaScript/WebGL. |
| **Iframes / Orígenes** | Ejecución en un único documento principal (`https://pokebonk.com/?lang=en`), sin `<iframe>` de juego. API backend en `https://api.pokebonk.com`. |
| **Género y Bucle Base** | *Action Roguelite / Bullet-Heaven 3D* en tercera persona: 3 zonas progresivas de 10 minutos cada una (con jefe guardián por zona) + arena final (*Santuario* con jefe legendario), más modos adicionales (*Infinito*, *Torre*, *Boss Rush*, *Relevo 4-en-1*, *Tower Defense*, *Expedición*, *Versus* y *Cooperativo 2–4*). |
| **Patrón de Rendimiento Clave** | Arquitectura **Struct-of-Arrays (SoA)** con `TypedArrays` (`Float32Array`, `Uint8Array`, `Int32Array`), **Spatial Hash Grid** (celda de `3 m`), **Virtual Mass Compression** (agrupación de enemigos cuando se alcanza el límite visual) y **LOD de IA por distancia**. |

---

## 2. Motor, Renderizado y Game Loop

### 2.1 Pipeline Gráfico (Híbrido 2.5D / 3D)
El juego logra una estética distintiva y muy alto rendimiento combinando entornos 3D de bajo poligonaje con personajes 2D estilo *pixel-art*:

1. **Cámara y Escena Three.js:**
   - `PerspectiveCamera` con **FOV = 70°**, plano cercano `0.1`, plano lejano `600`.
   - Iluminación simple de dos luces: `HemisphereLight` (intensidad `1.6`) + `DirectionalLight` solar (intensidad `2.2`, posición `(60, 120, 40)`), más niebla lineal (`near: 40`, `far: 160`) y *skybox* procedural por bioma.
2. **Terreno y Entorno:**
   - Malla de terreno 3D generada desde un **Heightmap** (`Float32Array` de entre `17.689` y `109.561` vértices según mapa), con texturas de atlas y *props* repetidos vía `InstancedMesh`.
   - Soportes de bioma dinámicos: nivel de agua/lava, hielo resbaladizo, columnas/muros destructibles o de cobertura y clima dinámico (*Sol*, *Lluvia*, *Arena*, *Nieve*).
3. **Personajes y Enemigos (Sprites Billboard):**
   - Criaturas renderizadas como *quads* 2D orientados a cámara (*billboards*) con hojas de sprites direccionales (cálculo de fila según ángulo relativo cámara-personaje).
   - Escala visual deformada por `squash` (estiramiento/aplastamiento al saltar, caer o recibir daño) y `flash` (destello blanco al recibir impacto).
4. **Efectos y Números de Daño Instanciados:**
   - Partículas aditivas/normales, rayos (`beams`), anillos expansivos en el suelo (`rings`) y telegrafiado de ataques de jefes en buffers preasignados (sin `new` por fotograma).
   - **Números flotantes de daño** renderizados con un atlas de glifos instanciado (`"0123456789!+-xk.₽MBTQ"`, tope de `400` popups simultáneos / `3.000` glifos).
5. **Post-Procesado (Composer):**
   - `PixelOutline`: contorno basado en lectura del *depth buffer*.
   - `AtmosTint` y `ToonGrade`: gradación cromática estilizada por bioma/clima.
   - `Bloom`, `Vignette` y `ChromaticAberration` (con *kick* transitorio al recibir golpes).
   - **Resolución Dinámica (`adaptRes`):** monitorea tiempos de simulación/dibujo y reduce automáticamente el factor de resolución si el dispositivo cae de FPS.

### 2.2 Estructura del Game Loop y Tiempos
- **Bucle Principal:** `requestAnimationFrame` con *timestep* variable acotado:
  - En el bucle de aplicación: `dt = min(0.1, (now - last) / 1000)` (máximo 100 ms por frame para evitar saltos por cambio de pestaña).
  - Limitador opcional de FPS (`nextDraw`) para modo ahorro de batería o tope configurado.
- **Timestep de Simulación de Partida:**
  - `simDt = min(dt, 1/20) * timeScale * (hitstopT > 0 ? 0.08 : 1)`
  - Capado a **50 ms máximo (`1/20 s`)** para estabilidad física y de colisiones.
  - **Hitstop:** al ejecutar golpes críticos pesados, transiciones de fase de jefe o impactos clave, `hitstopT` congela casi totalmente la simulación (`0.08×` velocidad) sin detener la cámara ni el UI.
  - **Conmutación por estado:** en estados `evolving`, `cinematic` o `capturing`, `simDt` se multiplica por `0` (el mundo se pausa mientras la cámara cinematográfica orbita).
- **Reloj y Heartbeat en Segundo Plano (`clock`):**
  - Sincronización de reloj contra servidor por compensación de RTT (`offset = (t0 + t1)/2 - serverTime`).
  - Temporizador de respaldo en **Web Worker** (`setInterval` aislado) para evitar que el navegador estrangule los *heartbeats* si la pestaña pierde foco.

---

## 3. Máquina de Estados Completa

### 3.1 Flujo Macro (Aplicación) y Sub-estados de Partida

```mermaid
stateDiagram-v2
    [*] --> Boot: Cargar manifiestos, tablas y WebGL
    Boot --> Onboarding: Cuenta nueva sin inicial
    Boot --> MenuPrincipal: Perfil cargado
    Onboarding --> MenuPrincipal: Selección confirmada

    MenuPrincipal --> ConfigPartida: Elegir Modo / Mapa / Tier / Criatura
    MenuPrincipal --> MetaProgresion: Laboratorio / Tienda / Bestiario / Logros / Builds
    MetaProgresion --> MenuPrincipal: Volver

    ConfigPartida --> Jugando: Iniciar partida (seed + ticket)

    state Jugando {
        [*] --> play
        play --> modal: Subida de nivel / Cofre / Altar / Elección
        modal --> play: Selección confirmada
        play --> paused: Esc / P / Mapa (M)
        paused --> play: Reanudar
        play --> cinematic: Aparición de Jefe / Evento
        cinematic --> play: Fin de secuencia
        play --> evolving: Evolución de criatura
        evolving --> play: Nueva forma aplicada
        play --> capturing: Lanzamiento de captura a Alfa/Compañero
        capturing --> play: Captura resuelta
        play --> transition: Portal a Zona 2 / Zona 3 / Santuario
        transition --> play: Nuevo mapa cargado
        play --> dead: PS <= 0 y sin rescates
        dead --> over: Fin de animación / Wipe cooperativo
    }

    Jugando --> over: Victoria (Santuario superado) o Retiro
    over --> ResumenPartida: Calcular puntuación, Polvo/Esencia y guardar
    ResumenPartida --> Jugando: Jugar de nuevo (misma config)
    ResumenPartida --> MenuPrincipal: Salir al Lobby
```

### 3.2 Reglas de Seguridad de Estados (*Watchdogs*)
- **Modal huérfano:** si `state === "modal"` dura `> 1.5 s` sin ninguna ventana visible en el DOM, el motor fuerza el retorno a `play`.
- **Cinemática colgada:** si `state === "evolving" | "cinematic"` no tiene animaciones activas durante `> 1.5 s`, libera el bloqueo y restaura la cámara.
- **Co-op y Versus:** en multijugador, abrir un `modal` o `paused` **NO** detiene la simulación global (el mundo sigue corriendo), salvo que el equipo apruebe una **Pausa Unánime** (reserva compartida de `300 s`, votación de `15 s` y cuenta atrás de `3 s` al reanudar). Para proteger al jugador durante elecciones de nivel en co-op, existe una **Burbuja temporal** con presupuesto limitado (`45 s` base).

---

## 4. Físicas, Controles, Cámara y Colisiones

### 4.1 Controles y Modos de Apuntado
- **Movimiento:** `WASD` o Flechas (`ArrowKeys`), stick izquierdo de mando (Gamepad) o joystick virtual táctil. Incluye opción de **Auto-Run** (se cancela al pulsar atrás).
- **Cámara 3D Orbital:**
  - Rotación mediante **Pointer Lock** (clic sobre el lienzo o botón derecho `Mouse2`) o arrastre táctil / stick derecho.
  - Parámetros base: `camPitch ≈ 0.45 rad` (~26°), `camDist = 9 m`, interpolación suave en cambios de objetivo cinematográfico (`yaw` interpolado a `3.2 rad/s`).
  - Movimiento **relativo a cámara**:
    - Vector adelante: $\vec{f} = (-\sin\psi, -\cos\psi)$
    - Vector derecha: $\vec{r} = (\cos\psi, -\sin\psi)$
- **Apuntado de Habilidades:**
  - **Modo Automático (por defecto):** los ataques apuntan al enemigo válido más cercano (o al de mayor vida en ataques tipo meteoro/rayo).
  - **Modo Manual:** los ataques se proyectan en la dirección horizontal a la que apunta la cámara.
- **Acciones:**
  - `Espacio`: Saltar / Doble salto / Planear (si se mantiene pulsado en criaturas voladoras o flotantes).
  - `Shift` / `Ctrl`: **Deslizamiento (Dash)** en el suelo o **Caída en Picado (Dive-Slam)** en el aire.
  - `R` (o `Y` en mando): **Habilidad Definitiva (Ultimate)**.
  - `E`: Interactuar (altares, cofres, portales, captura, reanimar aliado).
  - `Tab` (mantener): Vista rápida del minimapa; `M`: Mapa completo.
  - `1–4`: Intercambio de personaje activo (en modo *Relevo*).

### 4.2 Parámetros Físicos Exactos del Jugador

| Mecánica | Fórmula / Constante | Detalles de Comportamiento |
| :--- | :--- | :--- |
| **Velocidad base horizontal** | $v_{\text{base}} = 6.3 \times \text{moveSpeed}$ m/s | Modificada por clima (`×1.3` habilidades afines), parálisis (`×0.55`), vadeo (`×0.85`), nado (`×0.70`), surf elemental (`×1.35`). |
| **Gravedad** | $g = 30\text{ m/s}^2$ | Aplicada cada frame a `vel.y`. |
| **Radio de colisión (Hitbox)** | $r_{\text{player}} = 0.50\text{–}0.55\text{ m}$ | Cilindro vertical con comprobación de altura relativa en proyectiles ($\lvert\Delta y\rvert < 1.5\text{ m}$). |
| **Saltos extra** | $v_y^{\text{extra}} = 0.92 \times v_{\text{salto}}$ | Recargables en el aire o al aterrizar según `extraJumps`. |
| **Planeo (Voladores/Flotantes)** | $v_y = \max(v_y, -2.0\text{ m/s})$ | Al mantener `Espacio` descendiendo en el aire. |
| **Escalada de muros** | $v_y = \max(v_y, 7.5\text{ m/s})$ | Si un personaje ágil/flotante presiona contra un desnivel bloqueado. |
| **Dash / Deslizamiento (suelo)** | Duración `0.55 s` (`0.9 s` hielo), CD `0.9 s` | Impulso inicial $1.9\times v$ (`2.3×` hielo) con fricción exponencial $e^{-2.2 \cdot \Delta t}$ (`0.7` hielo). |
| **Dive-Slam (aire > 1.2 m)** | $v_y = -34\text{ m/s}$, CD `2.0 s` | Reduce velocidad horizontal a `0.35×`. Al tocar suelo calcula altura caída $s = \text{clamp}(\Delta h / 8, 0, 1)$:<br>• Radio: $(3.2 + 3.3s)\sqrt{\text{area}}$<br>• Daño: $(12 + 1.5L)\cdot K_{\text{stage}}\cdot \text{slam}\cdot(1 + 2s)$<br>• Knockback: $3 + 3s$, probabilidad de aturdir: $0.35 + 0.4s$, otorga `0.3 s` de i-frames. |
| **Patinaje en Hielo** | Aceleración por pendiente $+28 \cdot \vec{n}_{\text{terreno}}$ | Acumula impulso hasta `1.7×` velocidad máxima con baja fricción ($e^{-0.35 \Delta t}$). |
| **Lava / Terreno peligroso** | Daño `8% maxHp` + rebote $v_y = +13$ | Inmune si el personaje posee afinidad de Fuego. |
| **Empuje recibido (Knockback)** | Decaimiento $e^{-9 \Delta t}$, tope `12 m/s` | Empuje por multitud (`crowdX/Z`) acotado a `5.5 m/s`. |
| **Frames de Invulnerabilidad** | `0.45 s` al recibir golpe | `0.25 s` al esquivar, `0.40 s` al bloquear con escudo/objeto, `1.5–3.0 s` al revivir. |
| **Rescate Anti-Atasco** | `stuckT > 3.0 s` | Si el jugador intenta moverse pero avanza `< 20%` de su velocidad por 3 s, busca un punto libre a `4–34 m` lejos de jefes y lo teletransporta. |

### 4.3 Colisiones y Consultas Espaciales
1. **Terreno y Obstáculos:**
   - Límite de escalón caminable (`step-up`): `0.6 m` (+ compensación por velocidad horizontal hasta `1.2 m`).
   - Barrido sub-paso (*swept resolution*): si el desplazamiento en un frame supera `1.2 m`, se subdivide en pasos unitarios para evitar atravesar paredes (*tunneling*).
   - Cajas sólidas (`solidBoxes`) + empuje fuera de edificios (`pushOutBuildings`) + límite circular en arenas cerradas (`arenaR - 0.3`).
2. **Spatial Hash Grid (`Rs`, celda = `3 m`):**
   - Reconstruido cada frame sobre los arrays planos SoA de enemigos vivos.
   - Permite consultas `within(x, z, radius)` y `nearest(x, z, maxR)` en tiempo casi constante $O(1)$ para ataques AoE, proyectiles y separación de hordas (`sepX`, `sepZ`).

---

## 5. Reglas de Negocio y Fórmulas de Balanceo

### 5.1 Estadísticas Base y Escalado del Personaje
A partir de los 6 atributos base de una especie (`hp, atk, def, spa, spd, spe`), el juego los normaliza respecto a su suma total $R = \text{hp}+\text{atk}+\text{def}+\text{spa}+\text{spd}+\text{spe}$ usando $n(s) = \frac{s}{R}\cdot 6$, de modo que las especies evolucionables o con distinto total sigan siendo equilibradas:

- **Factor de Evolución / Crecimiento:**
  $$O = 1 + 0.12 \times (\text{evoStage} + \text{growth})$$
  *(Si una especie no evoluciona, obtiene niveles equivalentes de `growth` automáticamente al Nivel 24 y Nivel 44, otorgando +12% PS y Daño cada vez).*
- **Atributos Derivados Iniciales:**
  - $\text{maxHp} = \text{round}\big((70 + 45 \cdot n(\text{hp})) \cdot O\big)$
  - $\text{regen} = 0.25 + 0.25 \cdot n(\text{hp})$ PS/s
  - $\text{armor} = 6 \cdot n(\text{def}) + 3 \cdot n(\text{spd})$
  - $\text{evasion} = 0.02 + 0.02 \cdot n(\text{spe})$
  - $\text{moveSpeed} = 0.92 + 0.12 \cdot n(\text{spe})$
  - $\text{damage} = O$, $\text{critChance} = 5\%$, $\text{critDamage} = 1.75\times$, $\text{pickupRange} = 6.0\text{ m}$

### 5.2 Regla de Apilamiento de Modificadores y Topes (*Caps*)
1. **Fase Aditiva:** se suman primero todos los bonos planos (`add`) de laboratorio, vitaminas, objetos, pasivas, buffs, reliquias y aliados.
2. **Fase Multiplicativa por Cubetas (*Buckets*):**
   - Dentro de una misma fuente (p. ej. todas las vitaminas o todos los objetos equipados), los bonos porcentuales positivos se suman **aditivamente**: $1 + \sum (m_i - 1)$.
   - Entre distintas fuentes (Vitaminas × Objetos × Pasiva × Buffs × Reliquias), los cubos se multiplican entre sí.
   - Las penalizaciones ($m_i < 1$) siempre multiplican directamente.
3. **Topes Duros y Overcrit:**
   - $\text{evasion} \le 60\%$
   - $\text{overheal} \le 100\%\text{ maxHp}$ (decae a razón de `1% maxHp/s`)
   - $\text{attackSpeed} \ge 0.30$
   - $\text{luckMult} = 1 + \text{luck}/100$
   - **Overcrit (Mega-Crítico):** si $\text{critChance} > 100\%$, el excedente hasta `200%` se convierte en probabilidad de **Overcrit**:
     $$\text{megaCrit} = \text{clamp}(\text{critChance} - 1, 0, 1)$$

### 5.3 Mitigación de Armadura (Daño Recibido)
Fórmula hiperbólica con rendimientos decrecientes (nunca llega a 100% de inmunidad):
$$\text{DR}(\text{armor}) = \min\!\left(0.99999,\; \frac{\text{armor}}{\text{armor} + 45}\right)$$
- `45` armadura = `50.0%` reducción.
- `90` armadura = `66.7%` reducción.
- `135` armadura = `75.0%` reducción.

El daño entrante tras armadura se absorbe en orden estricto: **Overheal → Escudo → PS**. Además, el daño elemental recibido por el jugador se acota al rango $[0.5\times, 1.6\times]$ para evitar muertes injustas de un golpe por debilidad doble.

### 5.4 Pipeline Completo de Daño Infligido (11 Etapas)
Todo impacto ejecutado por el sistema de combate (`hit`, protegido contra bucles infinitos con `hitDepth < 24`) multiplica secuencialmente:

1. **Potencia base del ataque** ($P_0$)
2. **Escalado global y categoría:** $\times\; \text{stats.damage} \times (\text{physical o special}) \times \text{run.dmgMul}$
3. **Bono de Afinidad (STAB):** $\times\; 1.25$ si el ataque coincide con un elemento del personaje (`1.5625×` con pasiva de afinidad mejorada)
4. **Bono elemental específico:** $\times\; \text{typeBoost}[\text{elemento}]$
5. **Tabla de Efectividad Elemental (Comprimida para Survivor):**
   - Muy eficaz: `1.35×` | Poco eficaz: `0.80×` | Inmune original: `0.50×` (nunca `0×` para no inutilizar builds).
   - Producto dual acotado a $[0.40\times, 1.80\times]$. Si $> 1.01$, multiplica además por `stats.superEffective`.
6. **Clima activo:** `× 1.30` para elementos potenciados, `× 0.75` para debilitados.
7. **Multiplicadores dinámicos:** objetos condicionales (vida baja, escudo activo, racha, distancia, aire, velocidad) y pasivas.
8. **Daño a Élite/Jefe:** $\times\; \text{stats.eliteDamage}$ contra élites, alfas y jefes.
9. **Estados alterados sobre el objetivo:** Maldición (`×1.25`), Congelado (`×1.20`; efecto *Shatter* adicional `×(1.6 + 0.3*(stacks-1))` que consume hielo).
10. **Crítico y Overcrit:**
    - Crítico normal: $\times\; \text{critDamage}$ (base `1.75×`).
    - Overcrit (cuando probabilidad total $> 1.0$): $\times\; \text{critDamage} \cdot (1 + k \cdot (\text{critDamage} - 1))$.
11. **Modificadores de Fase/Jefe:** barrera de DPS, inmunidad de cambio de fase o defensas de bioma.

### 5.5 Sistema de Habilidades (24 Arquetipos) y Ultimate
El jugador dispone de **3 ranuras de ataque** (ampliable a **4** en Laboratorio) + **3 ranuras de mejoras pasivas/vitaminas** (ampliable a **5**). Los ataques se disparan automáticamente por cooldown escalado por `attackSpeed`, cubriendo **24 arquetipos mecánicos**:
- *Proyectiles:* `orb`, `homing`, `barrage`, `boomerang`, `lob` (arco con gravedad `22 m/s²`), `bolt`, `chain` (rebote entre objetivos).
- *Áreas y Zonas:* `nova`, `aura`, `vortex` (atrae enemigos hacia el centro y aplica ticks periódicos), `meteor`, `smite` (impacto vertical), `trap` (mina de proximidad con fricción), `trail` (estela al caminar), `wave`, `cone`, `weather`.
- *Cuerpo a cuerpo y Especiales:* `strike`, `spin`, `dash`, `beam` (rayo continuo), `orbit` (satélites giratorios), `drain` (robo de vida), `buff`.

**Habilidad Definitiva (Ultimate):** barra de carga `[0.0 .. 1.0]` alimentada por bajas (`+20%` por Jefe, `+8%` por Alfa/Invocador, `+3%` por Élite, fracción acotada por enemigo normal) y daño recibido, escalada por `1 + 0.04 * labUlt`.

### 5.6 Experiencia (XP), Niveles y Recolección (Pickups)
- **Curva de XP requerida por nivel $L$:**
  $$\text{XP}(L) = \text{round}\!\left(8 + 5.5\,L + L^{1.8}\right)$$
  *(Ejemplos: Nv.1 → `15`, Nv.10 → `126`, Nv.25 → `473`, Nv.50 → `1.428`).*
- **Física y Fusión de Orbes (`Pickups`):**
  - Al caer salen disparados en ángulo aleatorio (`1–3.5 m/s` horizontal, `4–7 m/s` vertical), sufren gravedad (`20 m/s²`) y rebotan con coeficiente `0.3` hasta entrar en reposo (`rest = 1`, omitiendo física).
  - Tras `0.35 s` de edad, si entran en `pickupRange` (o durante un Imán global), aceleran hacia el jugador a $v = 16 + 6 \cdot \text{edad}$ m/s y se recogen a `< 0.9 m`.
  - **Fusión anti-lag:** cada `1.2 s` cuando hay `> 260` pickups activos (o al crear uno con `> 500` de XP / `> 200` monedas), se fusionan los valores en orbes vecinos existentes en lugar de instanciar nuevos objetos.

### 5.7 Director de IA, Generación de Enemigos y Curva de Dificultad
El spawner replica un **Director de Créditos (estilo Risk of Rain 2)** con compresión de masas:

1. **Ingreso de Créditos por segundo** (en zona estándar de `600 s`):
   $$\text{income}(t) = \left(0.7 + 0.014\,t + 0.5\left(\frac{t}{60}\right)^{1.75}\right)\cdot (1 + 0.35(\text{stage}-1))\cdot \text{diff}\cdot \text{enemyAmount}\cdot K_{\text{swarm}}$$
   *(Con $K_{\text{swarm}} = 6$ tras los `600 s` de zona en el Enjambre Final).*
2. **Coste de Carta de Enemigo:** $\text{cost} = 1 + \frac{\text{BST}}{220}$. Las cartas entran por línea temporal (`pool` inicial, residentes cada 3 cartas, `latePool` tras `240 s`, y roles especiales).
3. **Límite Dinámico y Compresión de Masa Virtual (*Virtual Mass*):**
   - Tope virtual: $v_{\text{cap}} = \text{round}\!\big((10 + 0.65t + 4.5(t/60)^2)(1 + 0.6(\text{stage}-1))\cdot K_{\text{tierCap}}\big)$.
   - Si $v_{\text{cap}}$ excede el límite de entidades simultáneas en pantalla (`liveCap`), el Director calcula un **peso de compresión**:
     $$w = \max\!\left(1,\; \frac{v_{\text{cap}}}{\text{liveCap}}\right)$$
     Multiplicando la **vida** y **XP** de cada enemigo generado por $w$ y descontando $w$ de la masa virtual. Así se escala la dificultad infinitamente sin superar el presupuesto de FPS.
4. **Escalado de Vida y Daño por Zona (`stage` 1..4) y Minutos ($m$):**
   - Factor HP base de zona (`Zr`):
     $$K_{\text{hp}}(\text{stage}, m) = \big(1 + 0.3\,m + r_{\text{stage}}\cdot \max(0, m - m_0)^2\big)\cdot n_{\text{stage}}$$
     con $n = [1.0,\; 5.5,\; 13.0,\; 20.0]$, $r = [0.15,\; 0.07,\; 0.05,\; 0.05]$ y $m_0 = 1.5$ solo en Zona 1.
   - Factor Daño: $K_{\text{dmg}} = (1 + 0.13\,m)\cdot g_{\text{stage}} \cdot K_{\text{lateTier}}$.
5. **Tiers de Dificultad (Normal / Difícil / Pesadilla — Índices 0, 1, 2):**
   - Vida enemiga: `[1.00×, 1.40×, 1.90×]`
   - Daño enemigo: `[1.00×, 1.42×, 1.96×]`
   - Velocidad enemiga: `[1.00×, 1.08×, 1.16×]`
   - Cantidad / Créditos: `[1.00×, 1.30×, 1.60×]`
   - Bonus de probabilidad Élite: `[+0%, +4%, +8%]`
6. **Atributos de cada Enemigo Generado (Pool SoA hasta `4.090` slots):**
   - $\text{HP} = (12 + 0.055 \cdot \text{BST}) \cdot K_{\text{hp}} \cdot K_{\text{roleHP}} \cdot w$
   - $\text{Speed} = \min\!\big(6.2,\; (3 + \text{SPE}/55)\cdot K_{\text{peso}}\big)\cdot K_{\text{roleSpd}}\cdot K_{\text{dirSpd}}$
   - $\text{DMG} = (5 + \text{ATK}/16 + \text{SPA}/24)\cdot K_{\text{dmg}}\cdot K_{\text{roleDmg}}$
   - $\text{XP} = (1 + \text{BST}/300)\cdot K_{\text{roleXP}} \cdot w$
   - **Multiplicadores por Rol:**

| Rol | Escala Visual | Multiplicador HP | Multiplicador Daño | Multiplicador XP |
| :--- | :---: | :---: | :---: | :---: |
| Normal | `1.00×` | `1×` | `1.0×` | `1×` |
| Élite | `1.35×` | `4.5×` | `1.4×` | `6×` |
| Tótem | `1.00×` | `9×` | `1.0×` | `1×` |
| Invocador | `1.90×` | `14×` | `1.2×` | `20×` |
| Campeón / Mini-Jefe | `2.00×` | `22×` | `1.8×` | `25×` |
| Alfa (Capturable) | `2.20×` | `30×` | `1.6×` | `35×` |
| Jefe de Zona / Santuario | `2.60×` | `70×` | `2.2×` | `60×` |

7. **LOD de IA por Distancia:** enemigos a `< 14 m` actualizan cada frame (`1×`), entre `14–24 m` cada 2 frames (`1/2×`) y a `> 24 m` cada 3 frames (`1/3×`), acumulando `lodDt`.
8. **Jefes con 3 Fases y Barrera Anti-One-Shot:**
   - Transiciones al **66%** y **33%** de HP (`2.6 s` de inmunidad + onda expansiva de empuje).
   - Cadencia de ataque escalada por fase: `[1.00×, 1.12×, 1.30×]`.
   - **Barrera Dinámica de Fase:** impide eliminar una fase en `< 18 s`, imponiendo un piso móvil de vida $\text{hp} \ge \text{maxHp}\cdot\big(f_{\text{ini}} - (f_{\text{ini}} - f_{\text{fin}})\cdot \min(1, t_{\text{fase}}/18)\big)$.
   - Ataques telegrafiados evitables mediante salto (`player.y - groundY >= 2.2 m`) o cobertura física (`firstBlock`).

### 5.8 Grietas (*Rifts*), Afijos, Economía y RNG Determinista
- **Afijos de Grietas:** combinan **Maldiciones** (*Horda veloz* `+35%`, *Caparazón* `+70% HP`, *Furia* `+30% DMG`, *Contrarreloj* `-35% tiempo`, *Lluvia de meteoros*, *Vendaval*, *Regeneración*, *Ondas cada 6 s*), **Bendiciones** (*Cosecha*, *Arsenal*, *Tesoro*, *Fiebre del oro `×2`*) y **Giros** (*Doble tipo*, *Niebla*, *Eclipse*). A mayor número de maldiciones, sube el nivel de botín y cofres extra.
- **Economía en Partida y Meta-Progresión:**
  - **Oro de partida:** obtenido de enemigos/cofres/rachas (`STREAK_STEPS`), gastado en cofres de campo, tiendas y altares (con precios que escalan por compra).
  - **Puntuación de Partida (Clásico):**
    $$\text{Score} = \text{round}\!\Big(\big(2\cdot\text{kills} + 3\cdot\text{time} + \tfrac{\text{damage}}{200} + 1500\cdot(\text{stage}-1) + 800\cdot\text{bosses} + 6000\cdot\mathbb{I}_{\text{win}}\big)\cdot(1 + 0.5\cdot\text{tier})\Big)$$
  - **Moneda Meta (Polvo/Esencia):** usa una curva de bajas con rendimientos decrecientes $M(k) = 0.04\min(k,5000) + 0.012\max(0,\min(k,40000)-5000) + 0.001\max(0,\min(k,200000)-40000)$, más tiempo acotado, zonas, jefes y victoria, multiplicado por `1 + 0.5 * tier`.
  - **Laboratorio (Mejoras Permanentes):** 25+ nodos con precios fijos o exponenciales $\text{cost}(L) = \text{base}\cdot \text{rate}^L$ (p. ej., 4.º movimiento `1500`, 4.ª opción al subir nivel `3000`, Daño `+4%/nv` max 8 desde `100 × 1.4^L`, PS `+8/nv` max 8, Velocidad `+2.5%/nv`, XP `+5%/nv`, Suerte `+5/nv`, Revivir inicial `5000`, Reroll/Skip/Banish hasta 6 usos).
- **RNG Determinista (`rng`):**
  - Generador **Mulberry32** con semilla de 32 bits derivada mediante **FNV-1a** (`2166136261`, primo `16777619`). Garantiza reproducibilidad de mapas, ofertas de nivel y verificación anti-trampas mediante bloques de semillas firmados por el servidor (`rollBlocks`).

---

## 6. Persistencia y Arquitectura de Red

### 6.1 Almacenamiento Local (`localStorage`)
- **Identidad y Sesión:** `pb.device` (UUID aleatorio de 32 hex), `pb.session`, `pb.guest`, `pokebonk.lang`.
- **Guardado de Partida en Curso (Atómico con Rollback):**
  - `pb.runsave.<id>` (guardado manual) y `pb.runauto.<id>` (autoguardado periódico).
  - Respaldo atómico `pb.runauto.prev.<id>` + confirmación `pb.runauto.ack.<id>` verificados mediante **SHA-256** del JSON serializado.
  - Compresión nativa con `CompressionStream("gzip")` + Base64 para ahorrar cuota de `localStorage` y ancho de banda al subir a la nube.
- **Cola Offline:** `pb.live`, `pb.pending` para reenviar resultados de partidas pendientes si se pierde conexión.

### 6.2 Comunicación HTTP (API REST) y Multijugador (WebRTC P2P)
- **Backend REST (`https://api.pokebonk.com`):**
  - Autenticación (`/auth/guest`, `/auth/login`, `/auth/register`, `/auth/me`) y perfil/progresión (`/profile`, `/lab/buy`, `/shop/buy`, `/treasures/spin`, `/quests/claim`, `/tasks/claim`).
  - Partidas y Rankings (`/runs`, `/runs/saved`, `/records`, `/records/endless`, `/seasons/awards`).
  - Sistemas sociales y modos extra (`/clans/*`, `/friends/*`, `/daycare/*`, `/exp/*`, `/builds/*`, `/td/*`).
- **Cooperativo y Versus en Tiempo Real:**
  - **No usa WebSockets directos**, sino **WebRTC DataChannels (malla P2P)** con señalización e intercambio ICE mediante *polling* HTTP (`/coop/rooms/:id/signal`, `/coop/ice`, `/coop/rooms/:id?after=...`).
  - **Protocolo Binario Compacto (`DataView`):**
    - Cabecera de jugador (`pos` Float32, `aim` Int8, `species` Uint16, `hp/maxHp` Float32, `level` Uint16, `flags/revive/bleed` Uint8).
    - Bloque opcional de **Autoridad de Jefe** (`pos`, `hp/maxHp/floor` Float64 y hasta 8 *acks* de daño por peer).
    - Arreglo de enemigos sincronizados a **11 bytes por enemigo**: `key` (Uint16), `x/z/y` cuantizados a `Int16` (`×20`, precisión `5 cm`), `hp` (Uint8), `status` (Uint8), `facing+anim` empaquetados (Uint8).
- **Integridad / Anti-Trampas Cliente:**
  - Comprobación de manipulación de funciones nativas (`Math.random`, `Date.now`, `performance.now`) mediante un `<iframe>` oculto, banderas de entorno automatizado (`integrity`) y validación de resultados en servidor usando bloques de semillas y límites físicos plausibles (`damagePerKill`, `killsPerSec`, `burstPerSec`).
