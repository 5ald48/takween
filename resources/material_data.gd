class_name MaterialData
extends Resource
## One material of the sand simulation. Instances live in resources/materials/*.tres.
## The simulation reads everything about a material from here (behaviour, density, colors).

enum Id {
	EMPTY, SAND, WATER, STONE, WOOD, FIRE, OIL, STEAM, LAVA, ACID, PLANT, GUNPOWDER, ICE, SNOW, DIRT, SALT,
	COAL, ASH, MUD, METAL, GLASS, TNT, GASOLINE, CONCRETE, SEED, SMOKE, NATGAS, VOID, SPRING, C4, RUST,
	GRAVEL, CLAY, SUGAR, THERMITE, GOLD_DUST, SAWDUST, RED_SAND, BLACK_SAND, LEAVES, HAY,
	HONEY, MERCURY, SLIME, BLOOD, NAPALM, ALCOHOL, MILK,
	HYDROGEN, HELIUM, CHLORINE, CLOUD,
	BRICK, OBSIDIAN, WAX, COPPER, GOLD, DIAMOND, GRASS, PACKED_ICE, MOSS,
	BEDROCK,
}

## A cell is one byte: the low ID_BITS bits are the material id, the rest is a random shade.
const ID_BITS: int = 7
const ID_MASK: int = 127
## Shades are 0..SHADE_MAX (1 bit: two tones per material).
const SHADE_MAX: int = 1

## Id 127 is reserved for the indestructible border around the grid (usable ids: 0 - 126).
const BORDER_ID: int = 127

## Which behaviour the simulation runs for this material.
enum Kind { INERT, POWDER, LIQUID, LAVA, FIRE, GAS, ACID, PLANT, ICE, VOID, SPRING }

@export var id: Id = Id.EMPTY
@export var display_name: String = ""
@export var kind: Kind = Kind.INERT
## Heavier materials sink through lighter ones.
@export var density: int = 0
## Can this material be pushed aside by falling/rising cells?
@export var movable: bool = false
## Shown as a button in the toolbar.
@export var paintable: bool = true
## Brush fills every cell (true) or sprays randomly (false).
@export var solid_brush: bool = false

@export_group("Reactions")
## Chance (percent per tick) that fire/lava next to this material ignites it.
@export_range(0, 100) var ignite_chance: int = 0
## Explodes instead of burning when ignited.
@export var explosive: bool = false
## Eaten by acid.
@export var dissolvable: bool = false
## Survives explosions (gunpowder, TNT, C4, gas pops). The simulation reads this through
## SimTables.blast_proof, so no material id is hard-coded in the blast code.
@export var blast_proof: bool = false

@export_group("Color")
@export var color: Color = Color.WHITE
@export var use_gradient: bool = false
@export var color_alt: Color = Color.WHITE
@export_range(0.0, 1.0) var shade_strength: float = 0.15


## shade is 0..1 (each cell stores a random shade for variety).
func color_for_shade(shade: float) -> Color:
	if use_gradient:
		return color.lerp(color_alt, shade)
	return color.darkened(shade * shade_strength)
