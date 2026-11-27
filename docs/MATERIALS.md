# Materials

| Material | Behavior |
|---|---|
| Sand | Powder. Falls and piles up. Eaten by acid. |
| Water | Liquid. Spreads sideways. Feeds plants, freezes next to ice, puts out fire. |
| Stone | Static and solid. Survives explosions. Eaten by acid. |
| Wood | Static. Burns slowly. Eaten by acid. |
| Fire | Spreads to flammable neighbors, rises, dies out. Turns water into steam. |
| Oil | Light liquid that floats on water. Burns very easily. |
| Steam | Gas. Rises, then condenses back into water or fades away. |
| Lava | Thick, hot liquid. Ignites flammables. Turns into stone and steam when it meets water. |
| Acid | Liquid. Dissolves sand, stone, wood, plants, ice and gunpowder, and is used up doing it. |
| Plant | Grows through adjacent water and sprouts upward from it. Burns. |
| Gunpowder | Powder. Explodes (radius 5, stone survives) when fire or lava touches it. Explosions chain. |
| Ice | Freezes adjacent water slowly. Melts next to fire or lava. |
| Snow | Light powder. Falls and piles up, lighter than sand. |
| Dirt | Heavy powder. Sinks through sand and water. Eaten by acid. |
| Salt | Powder. Piles up like sand. Dissolves (turns into water) when it touches water. Eaten by acid. |
| Coal | Dark powder. Burns slowly when fire touches it. |
| Ash | Very light powder. Floats on water. |
| Mud | Thick liquid. Sinks through water, spreads sideways. |
| Metal | Static and solid. Acid cannot dissolve it (explosions still destroy it, only stone survives). |
| Glass | Static and solid. Made when lava melts sand. Acid cannot dissolve it. Explosions still destroy it. |
| TNT | Static block. When fire or lava touches it, a fireball grows to radius 20 over a few ticks: everything except stone is destroyed or turns into fire, sand and water are thrown outward, and other TNT in range chains. |
| Gasoline | Light liquid, floats on water. Catches fire very easily (90%). |
| Concrete | Powder. Sets into stone when it touches water. Eaten by acid. |
| Seed | Light powder. Resting on dirt or mud with water touching it, it sprouts into a plant. Burns. |
| Smoke | Gas. Left behind by some dying flames. Rises and fades away quickly. |
| Natural Gas | Gas. Rises and thins out very slowly, so it can be pooled. Burns away at once when lit, and a burning cell sometimes pops with a small blast. |
| Void | Static. Erases one neighbouring cell every tick (never the map border). |
| Spring | Static. Pours water into the empty cell below it, or beside it when blocked. |
| C4 | Static block, harder to ignite than TNT. Same kind of growing fireball but bigger (radius 28, up to 30 when piles merge). |
| Rust | Powder. While water touches it, the metal next to it crumbles into more rust. Metal never rusts by itself, rust has to be painted next to it. |

Heavier materials sink through lighter ones (sand sinks in water, oil floats on water, and so on).

## Adding a material

1. Create `resources/materials/<name>.tres` (copy an existing one). Set a unique `id`, `kind`,
   `density`, `movable`, colors and reaction fields.
2. Add it to `resources/material_library.tres` (both the `ext_resource` line and the
   `materials` array).
3. Add the id to `MaterialData.Id` in `resources/material_data.gd`.

Ids are stored in 5 bits: use 0 - 30. Id 31 is reserved for the border. **All ids 0 - 30 are now
used**, so the next material needs a wider cell (a second byte per cell, or fewer shade bits). Plan
that as its own task: it touches `SimTables`, the save format and the chunk loop.

If the new material only needs existing behavior (a powder, a liquid, something flammable or
explosive, something acid can eat), that is all. New behavior goes in `SandWorld`: add a branch
for its `Kind` in `_simulate_chunk` and a reaction function next to `_acid_react`, `_plant` and
`_ice`. Keep reactions within a few cells of the cell they run on, because that is what makes the
parallel chunk scheduling safe.

If you change a reaction, update the matching entry in `features/ui/reaction_catalog.gd` (see
`SYSTEMS.md`, "Reactions tab").
