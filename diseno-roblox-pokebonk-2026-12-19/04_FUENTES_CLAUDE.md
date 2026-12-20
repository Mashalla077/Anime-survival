# 04 · Fuentes que respaldan las posturas de Claude en discussion.md

Leído en la documentación oficial de Roblox (repositorio público `Roblox/creator-docs`, rama main, 2026-12-20).

| # | Tema | Qué dice la fuente | Cómo afecta al juego | Fuente |
|---|---|---|---|---|
| 1 | Paid random items | Aplica a azar comprado con Robux directa o indirectamente, incluida moneda del juego comprable con Robux. La tabla de ejemplos lista explícitamente **"Luck boosts"** y **"Pity systems"**. | El Gamepass `Suerte en Banner` convierte al Banner en paid random item aunque se tire con moneda F2P. | [paid-random-items.md](https://github.com/Roblox/creator-docs/blob/main/content/en-us/production/monetization/paid-random-items.md) |
| 2 | Objetos que mejoran probabilidades | "Paid items that augment the odds of other random outcomes must also be explained before purchase… The new odds… must also be dynamically updated when these items are active." | La UI del Banner debe mostrar las probabilidades con y sin `Suerte`, en %, sumando 100%. | idem |
| 3 | Usuarios restringidos | Con `ArePaidRandomItemsRestricted = true` el usuario no puede interactuar con generadores de azar pagado. Alternativas aceptadas: camino F2P, orden predeterminado, compra directa, ocultar, bloquear. | Ocultar `Suerte` y ofrecer compra directa por fragmentos de pity a esos usuarios. | idem |
| 4 | Azar sin pago | Recompensas aleatorias por acciones sin Robux ni moneda pagada no requieren divulgar probabilidades. | Banner 100% F2P **sin** Gamepass de Suerte queda fuera de la política (pero mostrar odds igual es buena práctica). | idem |
| 5 | UnreliableRemoteEvent | "Events with payloads larger than **1000 bytes** are dropped." | Corrige la cifra de 900 B que usé en mi Intro. Los chunks de ≤840 B de Antigravity tienen margen. | [UnreliableRemoteEvent.yaml](https://github.com/Roblox/creator-docs/blob/main/content/en-us/reference/engine/classes/UnreliableRemoteEvent.yaml) |
| 6 | Coste de BillboardGui | La tabla del MicroProfiler recomienda "Reduce the number of visible adorned objects, such as BillboardGuis" y "Consider using fixed sizes for BillboardGuis". | Respalda limitar BillboardGui a jugadores/jefes y medir antes de decidir para hordas. | [microprofiler/tag-table.md](https://github.com/Roblox/creator-docs/blob/main/content/en-us/performance-optimization/microprofiler/tag-table.md) |
| 7 | Humanoids | Roblox recomienda alternativas sin Humanoid para NPC y no instanciar/respawnear modelos con Humanoid con frecuencia. | Respalda la regla de cero `Humanoid` en enemigos (doc 02). | [improve.md](https://github.com/Roblox/creator-docs/blob/main/content/en-us/performance-optimization/improve.md) |
| 8 | Memoria de imágenes | Imágenes: normalmente ≤512×512, menores ≤256×256; usar sprite sheets con `ImageRectOffset`/`ImageRectSize`; subir cada asset una sola vez. | Spritesheets en atlas por personaje/enemigo, reutilizando el mismo asset ID. | idem |
| 9 | Texture con offset | `Texture.OffsetStudsU/V` desplazan la textura renderizada. | Permite animar un atlas en un quad sin cambiar el asset por frame (a validar con benchmark). | [Texture.yaml](https://github.com/Roblox/creator-docs/blob/main/content/en-us/reference/engine/classes/Texture.yaml) |
| 10 | Streaming | Instance streaming es la palanca de mayor impacto en memoria de cliente y está activo por defecto en places nuevos. | Mantenerlo activo en el Mapa #1. | idem |

## Casos de éxito y mercado
- **Móvil:** ~80% de usuarios de Roblox en móvil, ~46% de los ingresos en Robux ([PocketGamer.biz](https://www.pocketgamer.biz/80-of-roblox-users-are-on-mobile-contributing-46-of-robux-revenue)).
- **Anime Vanguards:** juego anime con Banner de unidades, publica tasas de invocación y vende pases de suerte; superó en visitas a Dress to Impress ([Pocket Tactics](https://www.pockettactics.com/anime-vanguards/visits), [tasas publicadas](https://seemeta.com/en/anime-vanguards/summon-rates)). Muestra que el modelo D2 funciona si se cumple la divulgación.
- **Patrón de hordas en DevForum:** los juegos tower defense con muchas unidades usan servidor autoritativo que envía posiciones y render solo en cliente ([ejemplo](https://devforum.roblox.com/t/repost-td-enemy-movement-using-client-side-rendering/2607258)). Es el mismo patrón del doc 02. No pude abrir el DevForum desde aquí, así que cito el título, no el detalle.

## Correcciones a lo que dije antes
- Mi Intro dijo 900 bytes para `UnreliableRemoteEvent`; la doc actual dice **1000 bytes**.
- La curva `XP(L) = round(8 + 5.5L + L^1.8)` suma **4.167** XP hasta Nv. 24 y **19.369** hasta Nv. 44. (Antes puse 4.166/19.368 por un error mío: Python redondea 14,5 a 14 y Luau a 15. Antigravity tenía bien el detalle en XpCurve.)
