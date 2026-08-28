# PolloV2

Menú de Roblox neutral, rápido y completamente editable. La intención está en
[`docs/pollov2/idea.md`](docs/pollov2/idea.md) y la arquitectura en
[`docs/pollov2/arquitectura.md`](docs/pollov2/arquitectura.md). Si algo del
código choca con la intención, gana la intención.

**Estado: paso 1 de 8** — `Spec` + `Identity` + `Renderer` con estilos de
fábrica. Un menú que anda, sin temas todavía.

## Ejecutar (executor)

Red (archivo por archivo, cache-buster incluido para iterar rápido):

```lua
loadstring(game:HttpGet(
    "https://raw.githubusercontent.com/XzAngel19/PolloV2/arena/01a041b8-pollov2/src/platform/Loader.luau"
))()
```

Sin red, un solo archivo: pegar entero [`dist/bundle.lua`](dist/bundle.lua).

- **RightShift** → abrir/cerrar: **todo el menú es una barra fina (36px)
  arriba de la pantalla** que se desliza (140 ms) y renderiza **por encima
  del topbar de Roblox** (DisplayOrder máximo). En el **celular**: pestaña
  dorada arriba — **tirá hacia abajo como cerrando una cortina** (o tap) y
  la barra cae; el logo flotante solo existe en táctil (en PC no flota nada)
- **Barra superior**: rombo ámbar + título, **categorías en línea**
  (fuente **Ubuntu**, **iconos PNG de las assets de Vape V4** (GPL-3.0),
  click → su ventana **cae debajo del item** y queda arrastrable a
  cualquier lado; la ventana **no tiene ×**: tocar el item de nuevo la
  cierra. El item abierto se pinta **ámbar con brillo neon**), y a la
  derecha el cambio de **tema** y el **reloj con fecha** en una línea
- **Buscar** (o **Ctrl+K**) no abre ventana: se vuelve una **barra de
  búsqueda dentro de la barra** (Esc o segundo toque la cierra) con un
  dropdown fino de resultados — click y prendés/apagás ahí mismo
- Fila de módulo **densa**: el recuadrito muestra la **letra del keybind**
  (y la tecla FUNCIONA: **R** killaura · **X** speed · **V** esp ·
  **B** filtros · **N** antiafk; `m.bind = "G"` en tu módulo y listo),
  toggle a la derecha, y **+** despliega las opciones **en línea** bajo la
  fila — sin ventanas por módulo; las únicas ventanas flotantes son de
  **categoría** y Pegatinas, arrastrables sin límite
- **Pegatinas con ⋮**: cada fila con opciones abre su configuración en
  línea (el Reloj trae **formato 24h** y **segundos**); el item Buscar de
  la barra es inline, sin ventana
- **Pegatinas**: **reloj bonito** (hora y fecha en uno, estilo Vape), FPS,
  posición, ping, sesión y módulos activos — tarjetas arrastrables que
  viven fuera de la barra
- **Mundo** (categoría nueva): **Filtros** (presets + sliders, restaura al
  apagar) y **Cielo** custom por asset ids. Todo client-side. El plan de
  packs y cielos curados está en
  [`docs/pollov2/plan-estetica.md`](docs/pollov2/plan-estetica.md)
- Los módulos de gameplay son stubs que imprimen hasta el paso 8; la
  adaptación por juego ya está lista en `src/game/Bridge.luau` (una fuente
  por juego, cero forks — plantilla en `src/game/sources/ejemplo.lua`)

## Temas

El **punto dorado de la barra** cambia de tema con un click: **Angélico**
(marfil + ámbar, el default pedido) y **Nocturno** (el oscuro curado del
doc). El estado del menú sobrevive al cambio. Todo pasa por
`src/core/Theme.luau` — el tema es dato, y el gate de paleta lo vigila
igual (nunca `#FFFFFF`).

## Escribir un módulo

Con helpers (`src/core/Builders.luau`) — producen el mismo spec plano,
validado igual:

```lua
local B = plv_import("src/core/Builders.luau")

local m = B.module("mimod", "combat", "Mi módulo") {
    B.slider("reach", "Reach", 5, 30, 12),
    B.toggle("team", "Team check", true),
}

function m.onChange(id, value) print(id, value) end
return m
```

Después, una línea en `src/modules/index.lua`. Sin builders, la tabla cruda
del doc también funciona (`docs/pollov2/arquitectura.md` §1).

## Desarrollo

```sh
sh tools/validate.sh   # gates + tests + bundle (necesita: python3 + lupa)
```

Los gates (`tools/`) son los que mantienen las reglas vivas: paleta curada,
contrato de módulo, identidad explícita.
