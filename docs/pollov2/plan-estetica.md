# PolloV2 — plan de estética del mundo

Deriva de `idea.md` §Efectos ("cosméticos del juego son módulos, no tema") y del
feedback del paso 1+: cielo, efectos y packs **desde el mismo cliente**.

Las reglas que ya existen y también gobiernan esto:

1. **Restaurar siempre.** Todo lo que se aplica sabe volver atrás. Apagar un
   módulo deja el juego *exactamente* como estaba. Lo hace `World`, no el
   módulo — por eso un módulo nunca toca `Lighting` directo.
2. **El techo duro aplica también acá.** Cada efecto del mundo declara su
   `cost` y entra al `Budget` cuando aterrice (paso 6). Ya quedan contados
   en `World.applied()`.
3. **Cero costo escondido.** Nada de loops por estética que no se está viendo;
   el cielo y los filtros son instancias estáticas (costo de render del
   motor, no nuestro).
4. **La paleta curada manda también en el mundo.** Los filtros salen de los
   mismos tonos; la cámara no se pinta con un primario jamás.

---

## Estado actual (ya funciona)

| Pieza | Qué hace | Dónde |
|---|---|---|
| Filtros | Presets Nocturno/Cine/Frío/Cálido/Gris + sliders de brillo, contraste, saturación, tonalidad, neblina. Retoque en vivo, restauración al apagar. | `src/modules/world/filtros.lua` |
| Cielo | 6 caras por asset id, retoque en vivo, restauración automática. | `src/modules/world/sky.lua` |
| World API | `applyFilter`, `applySky`, `restore`, `applied()` — la ÚNICA puerta a `Lighting`. | `src/game/World.luau` |

---

## El plan, por oleadas

### 1. Presets de cielo curados *(siguiente)*
Una biblioteca de skies que vengan con el menú (ids fijados, verificados uno
por uno al agregarlos) + la opción custom actual. Idea: ciclo día/noche
suave con un único tween de `ClockTime` client-side si el juego lo permite.

### 2. Filtros con nombre de escena *(siguiente)*
Guardar tus combinaciones de filtro como escenas (serializan con el sistema
de temas del paso 5: mismo formato `PLV2-1-…`, sección aparte — la
apariencia del mundo NO se mezcla con la del menú, igual que los keybinds
no se mezclan con el tema).

### 3. Packs de texturas *(cuando haya Config/persistencia)*
El "custom pack" honesto en Roblox tiene dos vías:

- **Vía assets (recomendada):** ids de `rbxassetid://` para reemplazar
  texturas coleccionables (tools, capas del cielo, decals del juego). Sin
  filesystem, funciona en todo executor. El pack es una lista `{de → a}`.
- **Vía disco (`writefile`/`getcustomasset`):** packs con archivos propios
  del usuario (PNG locales). Más potente, pero depende del executor y carga
  assets no moderados — va claramente marcado como "avanzado" y con vista
  previa antes de aplicar.

Ambas vías aterrizan como `World.applyPack(pack)` con cleanup/especular —
nunca como un módulo que hace `Instance.new` a lo loco.

### 4. Rechazado de entrada (por el doc y por la práctica)
- Efectos que re-rendericen el viewport por frame ("vidrio real" del
  juego, motion blur falso): van contra el techo duro.
- Packs que toquen `ReplicatedStorage` del juego o estado remoto: eso deja
  de ser cosmético — rompe "client-side y restaurable".
- Audio packs por ahora: mismo problema de assets que las texturas + foco
  de reportes. Revisar después de 3.

---

## Adaptar a juegos específicos (recordatorio de diseño)

La estética del mundo es **universal** (no depende del juego). Lo que se
adapta por juego es el *gameplay* — a través del bridge de una fuente por
juego (`src/game/Bridge.luau` + `sources/<juego>.lua`). Adaptar = un
archivo. Los módulos no se tocan.
