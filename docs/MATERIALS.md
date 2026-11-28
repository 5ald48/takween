# Materials

| Material | Behavior |
|---|---|
| Sand | Powder. Falls and piles up. Eaten by acid. |
| Water | Liquid. Spreads sideways. Feeds plants, freezes next to ice, puts out fire. |
| Stone | Static and solid. Survives gunpowder (radius 5) but not TNT or C4 blasts. Eaten by acid. |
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
| Metal | Static and solid. Acid cannot dissolve it (explosions still destroy it). |
| Glass | Static and solid. Made when lava melts sand. Acid cannot dissolve it. Explosions still destroy it. |
| TNT | Static block. When fire or lava touches it, a fireball grows to radius 20 over a few ticks: everything except blast-proof materials (bedrock, diamond, obsidian) is destroyed or turns into fire, sand and water are thrown outward, and other TNT in range chains. |
| Gasoline | Light liquid, floats on water. Catches fire very easily (90%). |
| Concrete | Powder. Sets into stone when it touches water. Eaten by acid. |
| Seed | Light powder. Resting on dirt or mud with water touching it, it sprouts into a plant. Burns. |
| Smoke | Gas. Left behind by some dying flames. Rises and fades away quickly. |
| Natural Gas | Gas. Rises and thins out very slowly, so it can be pooled. Burns away at once when lit, and a burning cell sometimes pops with a small blast. |
| Void | Static. Erases one neighbouring cell every tick (never the map border or bedrock). Blast-proof itself: survives explosions. |
| Spring | Static. Pours water into the empty cell below it, or beside it when blocked. |
| C4 | Static block, harder to ignite than TNT. Same kind of growing fireball but bigger (radius 28, up to 30 when piles merge). Only blast-proof materials survive. |
| Rust | Powder. While water touches it, the metal next to it crumbles into more rust. Metal never rusts by itself, rust has to be painted next to it. |

### Added with the 7-bit cell layout (ids 31 - 60)

These only use the existing behaviors (kind, density, flammability, acid), so they have no
reaction code of their own. They are data in `resources/materials/*.tres`.

| Material | Behavior |
|---|---|
| Gravel | Powder, heavier than sand. Eaten by acid. |
| Clay | Powder, as heavy as dirt. Eaten by acid. |
| Sugar | Powder, sinks in water, burns slowly. Does not dissolve in water. |
| Thermite | Heavy powder that catches fire very easily (70%). No special blast or heat. |
| Gold Dust | Very heavy powder (sinks through sand, water, mud). Acid does not touch it. |
| Sawdust | Light powder that floats on water. Burns easily. |
| Red Sand, Black Sand | Same as sand, different color. |
| Leaves | Very light powder, floats on water. Burns. |
| Hay | Very light powder, floats on water. Burns easily. |
| Honey | Liquid, heavier than water. Same flow as water (no extra viscosity). |
| Mercury | Very heavy liquid: sinks through water, mud and sand. |
| Slime | Liquid, same weight as mud. Eaten by acid. |
| Blood | Liquid, same weight as water (it sits next to water instead of mixing). |
| Napalm | Liquid that catches fire almost always (95%). It does not stick to things. |
| Alcohol | Light liquid, floats on water. Burns easily (60%). |
| Milk | Liquid, same weight as water. |
| Hydrogen | Gas that burns away at once when lit, without a blast. Thins out slowly. |
| Helium | Gas, inert. Thins out slowly. |
| Chlorine | Gas, inert (no poison effect yet). Thins out slowly. |
| Cloud | White gas, inert. Thins out slowly. |
| Brick | Static and solid. Eaten by acid. |
| Obsidian | Static and solid. Acid cannot dissolve it. Blast-proof: survives gunpowder, TNT and C4. It is not created by lava + water (that still makes stone). |
| Wax | Static. Burns. Eaten by acid. It does not melt. |
| Copper | Static and solid. Eaten by acid. |
| Gold | Static and solid. Acid cannot dissolve it. |
| Diamond | Static and solid. Acid cannot dissolve it. Blast-proof: survives gunpowder, TNT and C4. |
| Grass | Static. Burns. Eaten by acid. |
| Packed Ice | Same as Ice (freezes water, melts next to fire or lava), another color. |
| Moss | Same as Plant (grows through water; water next to it turns into plant cells), another color. |
| Bedrock | Static and solid. Blast-proof, and nothing else in the simulation destroys it either: void, acid, fire, lava and rust all leave it alone. Only the eraser, Clear map and undo remove it. |

Heavier materials sink through lighter ones (sand sinks in water, oil floats on water, and so on).
Materials of the same density do not swap places.

## Adding a material

1. Create `resources/materials/<name>.tres` (copy an existing one). Set a unique `id`, `kind`,
   `density`, `movable`, colors and reaction fields.
2. Add it to `resources/material_library.tres` (both the `ext_resource` line and the
   `materials` array).
3. Add the id to `MaterialData.Id` in `resources/material_data.gd` (the enum value must equal
   the `id` in the `.tres`).

A cell is one byte: 7 bits for the material id and 1 bit for the shade (two tones per
material). Usable ids are 0 - 126; id 127 is the map border. **Ids 0 - 61 are used, 62 - 126 are
free.** If you ever need more than 127 materials, the cell has to become two bytes: plan that as
its own task (it touches `SimTables`, the save format and the chunk loop).

If a material should survive explosions, tick `blast_proof` in its `.tres` (currently Bedrock,
Diamond, Obsidian, Void). Stone is the one hard-coded exception: it survives gunpowder only.

If the new material only needs existing behavior (a powder, a liquid, something flammable or
explosive, something acid can eat), that is all. New behavior goes in `SandWorld`: add a branch
for its `Kind` in `_simulate_chunk` and a reaction function next to `_acid_react`, `_plant` and
`_ice`. A powder or liquid that reacts **while it rests** (like salt, concrete, seed, rust) must
also fall inside the id check `mid == SALT or (mid >= CONCRETE and mid <= RUST)` in
`_simulate_chunk`: extend that range or add an id to the condition, otherwise its reaction never
runs. Keep reactions within a few cells of the cell they run on, because that is what makes the
parallel chunk scheduling safe.

If you change a reaction, update the matching entry in `features/ui/reaction_catalog.gd` (see
`SYSTEMS.md`, "Reactions tab").
