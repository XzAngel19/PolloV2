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
  (fuente **Ubuntu**, **iconos pixel dibujados a mano** + el **pollito PNG
  de la marca** (`assets/`, propios), el texto en reposo va con
  **halo neón blanco** y el abierto brilla
  **ámbar neon**; todas las ventanas llevan **keyline ámbar** —
  outline serio estilo la referencia; **los botones son SIEMPRE naranjas
  o blancos** (token `cta` del tema)), y a la derecha el cambio de
  **tema** y el **reloj con fecha** en una línea
- **Buscar** (o **Ctrl+K**) no abre ventana: se vuelve una **barra de
  búsqueda dentro de la barra** (Esc o segundo toque la cierra) con un
  dropdown fino de resultados — click y prendés/apagás ahí mismo
- **El menú es UNA ventana compuesta** — artefacto celestial: **aura
  dorada radiante** detrás del panel, **mármol etéreo** bajo el contenido,
  **tabs como cajas** con borde arriba (activo = oro + herradura de luz,
  inactivo = plata azulada), cabecera en **tres compartimentos** (marca /
  build+fecha / build+tema), lista de módulos con punto dorado con halo
  (no checkbox), y a la derecha los **groupbox** con la etiqueta montada
  en el borde. Sin ×; arrastrable. Los sprites (`glow/dotglow/marble`)
  son propios y tintables por tema
- Las ventanitas flotantes: **Pegatinas** y **Temas** (galería con
  muestra) caen bajo su item, arrastrables. **Dex** e **Yield** ejecutan
  directo los scripts de siempre (Dex Recontinued / Infinite Yield /
  **Hydroxide** vía `loadstring`, con pcall y aviso en consola). La ventana **Active** dice qué hay inyectado y permite **desinyectar**
  con podadora profunda por substring (`dex`, `iy/yield`, `hydro`) sobre
  CoreGui/gethui/PlayerGui — cierra hasta las GUI raras (Dex dejaba
  restos); hooks internos pueden seguir vivos, eso vive en el ejecutor
- Fila de módulo: el recuadrito es la **letra del keybind** — **en blanco
  por defecto**: clickealo y pulsá una tecla para grabarlo de verdad (**Esc
  limpia**); las binds solo funcionan si las pusiste vos
- **Pegatinas con ⋮**: el Reloj es **análogo, con círculo y manijas**
  (segundero opcional desde ⋮) más la fecha chica abajo; el **watermark
  PolloV2** (pollito + nombre con brillo, cromado idéntico a las demás);
  FPS, posición, ping, sesión y activos siguen en texto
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

El **punto dorado de la barra** — o la ventana Temas — cambia de tema con
un click: **Angélico** (marfil + ámbar, el default pedido) y **Nocturno**
(oscuro curado). El "neón" vive en el TEXTO, no en un tema: halo blanco en
reposo, halo del acento al abrir. El estado del menú sobrevive al cambio.
Todo pasa por `src/core/Theme.luau` — el tema es dato.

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
