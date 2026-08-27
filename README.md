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

- **RightShift** o el logo → abrir/cerrar (desenrollado de 150 ms)
- El panel abre **grande, al centro** (78% de la pantalla) y se
  **redimensiona** del agarre de la esquina + se **arrastra** de la barra
- **Ctrl+K** → buscar
- Grid de **tarjetas**: el toggle activa · click en la tarjeta (o **+**)
  despliega las opciones **en línea**, sin ventanas por módulo
- Las únicas ventanas flotantes son de **categoría** (botón **»** en la
  cabecera): se despegan y se arrastran a cualquier lado
- **Tabs** arriba (Todo / categoría / Pegatinas) + búsqueda combinada
- **Pegatinas**: reloj, fecha, FPS, posición y módulos activos — tarjetas
  arrastrables que viven fuera del menú
- **Mundo** (categoría nueva): **Filtros** (presets + sliders, restaura al
  apagar) y **Cielo** custom por asset ids. Todo client-side. El plan de
  packs y cielos curados está en
  [`docs/pollov2/plan-estetica.md`](docs/pollov2/plan-estetica.md)
- Los módulos de gameplay son stubs que imprimen hasta el paso 8; la
  adaptación por juego ya está lista en `src/game/Bridge.luau` (una fuente
  por juego, cero forks — plantilla en `src/game/sources/ejemplo.lua`)

## Temas

El pie del riel cambia de tema con un click: **Angélico** (marfil + ámbar,
el default pedido) y **Nocturno** (el oscuro curado del doc). El estado del
menú sobrevive al cambio. Todo pasa por `src/core/Theme.luau` — el tema es
dato, y el gate de paleta lo vigila igual (nunca `#FFFFFF`).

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
