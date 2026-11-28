class_name ReactionCatalog
extends RefCounted
## Readable list of every reaction in the simulation, shown in the Reactions tab of the HUD.
##
## Reactions that depend on material data (ignite_chance, explosive, dissolvable) are generated
## from the MaterialLibrary, so a new material with those fields shows up here by itself.
## Reactions that are hard-coded in SandWorld are listed by hand below: when you add or change
## one in SandWorld, update the matching entry here too.

const SAND: int = MaterialData.Id.SAND
const WATER: int = MaterialData.Id.WATER
const FIRE: int = MaterialData.Id.FIRE
const STEAM: int = MaterialData.Id.STEAM
const LAVA: int = MaterialData.Id.LAVA
const ACID: int = MaterialData.Id.ACID
const PLANT: int = MaterialData.Id.PLANT
const ICE: int = MaterialData.Id.ICE
const SALT: int = MaterialData.Id.SALT
const TNT: int = MaterialData.Id.TNT
const STONE: int = MaterialData.Id.STONE
const DIRT: int = MaterialData.Id.DIRT
const MUD: int = MaterialData.Id.MUD
const METAL: int = MaterialData.Id.METAL
const CONCRETE: int = MaterialData.Id.CONCRETE
const SEED: int = MaterialData.Id.SEED
const SMOKE: int = MaterialData.Id.SMOKE
const NATGAS: int = MaterialData.Id.NATGAS
const VOID: int = MaterialData.Id.VOID
const SPRING: int = MaterialData.Id.SPRING
const C4: int = MaterialData.Id.C4
const RUST: int = MaterialData.Id.RUST
const BEDROCK: int = MaterialData.Id.BEDROCK


## One row of the tab: "inputs_a + inputs_b -> result". inputs_b may be empty
## (a material that reacts on its own, like steam or an explosive).
class Reaction:
	var group: String = ""
	var inputs_a: Array[int] = []
	var inputs_b: Array[int] = []
	var result: String = ""
	var chance: String = ""

	func _init(p_group: String, a: Array, b: Array, p_result: String, p_chance: String = "") -> void:
		group = p_group
		inputs_a.assign(a)
		inputs_b.assign(b)
		result = p_result
		chance = p_chance


## Reactions of the same group are added next to each other, because the HUD starts a new
## header whenever the group changes.
static func build(library: MaterialLibrary) -> Array[Reaction]:
	var ignitable: Array[MaterialData] = []
	var ignitable_ids: Array[int] = []
	var explosive_ids: Array[int] = []
	var tnt_ids: Array[int] = []
	var c4_ids: Array[int] = []
	var dissolvable_ids: Array[int] = []
	var proof_names: PackedStringArray = PackedStringArray()
	for data: MaterialData in library.materials:
		if data.ignite_chance > 0:
			ignitable.append(data)
			ignitable_ids.append(data.id)
		if data.explosive:
			if data.id == TNT:
				tnt_ids.append(data.id)
			elif data.id == C4:
				c4_ids.append(data.id)
			else:
				explosive_ids.append(data.id)
		if data.dissolvable:
			dissolvable_ids.append(data.id)
		if data.blast_proof:
			proof_names.append(data.display_name.to_lower())
	var proof_text: String = ", ".join(proof_names)

	var list: Array[Reaction] = []

	# --- Fire: ignites by the material's own chance, boils water
	for data: MaterialData in ignitable:
		var outcome: String = "Explodes" if data.explosive else "Catches fire"
		list.append(Reaction.new("FIRE", [FIRE], [data.id], outcome, "%d%% per tick" % data.ignite_chance))
	list.append(Reaction.new("FIRE", [FIRE], [WATER], "The water turns into steam and the fire goes out"))
	list.append(Reaction.new("FIRE", [FIRE], [], "A dying flame sometimes leaves a puff of smoke", "1% per tick"))

	# --- Lava: ignites everything flammable at once
	list.append(Reaction.new("LAVA", [LAVA], [WATER], "The water turns into steam and the lava cools into stone"))
	list.append(Reaction.new("LAVA", [LAVA], [SAND], "The sand melts into glass", "8% per tick"))
	if not ignitable_ids.is_empty():
		list.append(Reaction.new("LAVA", [LAVA], ignitable_ids, "Sets it on fire at once (explosives detonate)"))

	# --- Acid
	if not dissolvable_ids.is_empty():
		list.append(Reaction.new("ACID", [ACID], dissolvable_ids,
				"Eats the material. The acid is used up about half the time.", "20% per tick"))

	# --- Water, ice and plants
	list.append(Reaction.new("WATER", [SALT], [WATER], "The salt dissolves into water", "15% per tick"))
	list.append(Reaction.new("WATER", [PLANT], [WATER], "The plant spreads into the water and sprouts upward", "2% per tick"))
	list.append(Reaction.new("WATER", [ICE], [WATER], "The water freezes into ice", "2% per tick"))
	list.append(Reaction.new("WATER", [ICE], [FIRE, LAVA], "The ice melts into water", "25% per tick"))
	list.append(Reaction.new("WATER", [STEAM], [], "Condenses back into water (0.3% per tick) or fades away (0.2% per tick)"))

	# --- Gases
	list.append(Reaction.new("GASES", [SMOKE], [], "Fades away", "1.5% per tick"))
	list.append(Reaction.new("GASES", [NATGAS], [], "Thins out very slowly, so it can be trapped and pooled", "0.1% per tick"))
	list.append(Reaction.new("GASES", [NATGAS], [FIRE, LAVA], "Burns away at once. A burning gas cell sometimes pops with a small blast (radius %d), and a big cloud can chain into a large one." % SandWorld.GAS_BLAST_RADIUS, "%d%% per burning cell" % SandWorld.GAS_BLAST_CHANCE))

	# --- Building and other materials
	list.append(Reaction.new("OTHER", [CONCRETE], [WATER], "The concrete sets into stone", "8% per tick"))
	list.append(Reaction.new("OTHER", [SEED], [DIRT, MUD, WATER], "A seed resting on dirt or mud and touching water sprouts into a plant", "10% per tick"))
	list.append(Reaction.new("OTHER", [RUST], [METAL, WATER], "While water touches the rust, the metal next to it crumbles into more rust", "4% per tick"))
	list.append(Reaction.new("OTHER", [VOID], [], "Erases one neighbouring cell every tick (everything except the map border and bedrock). Survives explosions."))
	list.append(Reaction.new("OTHER", [BEDROCK], [], "Cannot be destroyed by explosions, void, acid, fire, lava or rust. Only the eraser, Clear map and undo remove it."))
	list.append(Reaction.new("OTHER", [SPRING], [], "Pours water into the empty cell below it, or beside it when blocked", "40% per tick"))

	# --- Explosions
	if not tnt_ids.is_empty():
		var tnt_blast: String = "When ignited: a fireball that grows to radius %d over a few ticks (more TNT piled together makes it bigger, up to %d). Destroys everything except %s, throws sand and water outward, and sets off other explosives in range." % [SandWorld.TNT_BLAST_RADIUS, SandWorld.TNT_MAX_BLAST_RADIUS, proof_text]
		list.append(Reaction.new("EXPLOSIVES", tnt_ids, [], tnt_blast))
	if not c4_ids.is_empty():
		var c4_blast: String = "When ignited: like TNT but bigger, a growing fireball with final radius %d (merging piles reach up to %d). Survivors: %s. Harder to ignite than TNT." % [SandWorld.C4_BLAST_RADIUS, SandWorld.TNT_MAX_BLAST_RADIUS, proof_text]
		list.append(Reaction.new("EXPLOSIVES", c4_ids, [], c4_blast))
	if not explosive_ids.is_empty():
		var blast: String = "When ignited: blast of radius %d. Stone and %s survive, everything else in range is destroyed or turns into fire." % [SandWorld.BLAST_RADIUS, proof_text]
		list.append(Reaction.new("EXPLOSIVES", explosive_ids, [], blast))

	return list
