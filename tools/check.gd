extends SceneTree
## Headless project checks for the simulation. Exits with code 1 if any check fails.
##
## Run (use the Godot executable from CLAUDE.md):
##   <godot> --headless --path . --script res://tools/check.gd
##
## It builds a SandWorld without any UI, runs it single-threaded, and drives it by calling
## _physics_process() by hand (one call = one tick at speed 1.0). It uses save slot 99 and
## deletes that file afterwards, so real save slots are never touched.

const WORLD_SCRIPT: GDScript = preload("res://features/simulation/sand_world.gd")
const MD: GDScript = preload("res://resources/material_data.gd")
const LIBRARY: Resource = preload("res://resources/material_library.tres")
const TEST_SLOT: int = 99

var _failures: int = 0


func _initialize() -> void:
	_check_library_ids()
	_check_sand_falls()
	_check_lava_and_water()
	_check_save_load_roundtrip()
	_check_old_save_converts()
	_check_tnt_keeps_border()
	_check_concrete_sets()
	_check_seed_sprouts()
	_check_void_erases()
	_check_spring_flows()
	_check_rust_eats_metal()
	_check_source_emits()
	_check_source_survives_and_erases()
	_check_source_save_load()
	_check_new_materials()
	_check_bedrock_is_indestructible()
	if _failures == 0:
		print("check.gd: all checks passed")
	else:
		push_error("check.gd: %d check(s) failed" % _failures)
	quit(1 if _failures > 0 else 0)


func _new_world() -> SandWorld:
	var world: SandWorld = WORLD_SCRIPT.new()
	world.library = LIBRARY
	root.add_child(world)
	world.set_use_threads(false)   # deterministic and easy to step by hand
	return world


func _tick(world: SandWorld, count: int) -> void:
	for i in count:
		world._physics_process(0.0)


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		push_error("FAILED: " + label)


func _free_world(world: SandWorld) -> void:
	root.remove_child(world)
	world.free()


func _check_library_ids() -> void:
	print("every material id is unique, in range, and listed in the library")
	var lib: MaterialLibrary = LIBRARY
	var seen: Dictionary[int, bool] = {}
	var duplicates: int = 0
	var out_of_range: int = 0
	for data in lib.materials:
		if seen.has(data.id):
			duplicates += 1
		seen[data.id] = true
		if data.id < 0 or data.id >= MD.BORDER_ID:
			out_of_range += 1
	_expect(duplicates == 0, "no duplicate ids (%d found)" % duplicates)
	_expect(out_of_range == 0, "all ids are below the border id %d (%d outside)" % [MD.BORDER_ID, out_of_range])
	_expect(lib.materials.size() == MD.Id.size(), "library has one entry per Id enum value (%d / %d)" % [lib.materials.size(), MD.Id.size()])


func _check_sand_falls() -> void:
	print("sand falls to the floor")
	var world: SandWorld = _new_world()
	var start: Vector2i = Vector2i(100, 10)
	world.queue_rect(start, start, MD.Id.SAND, true)
	_tick(world, 1)
	_expect(world.get_material_at(start.x, start.y + 1) == MD.Id.SAND or world.get_material_at(start.x, start.y) == MD.Id.SAND, "sand exists after painting")
	_tick(world, SandWorld.H + 10)
	_expect(world.get_material_at(100, SandWorld.H - 1) == MD.Id.SAND, "sand rests on the bottom row")
	_expect(world.get_material_at(100, 10) == MD.Id.EMPTY, "the start cell is empty again")
	_free_world(world)


func _check_lava_and_water() -> void:
	print("lava and water make stone")
	var world: SandWorld = _new_world()
	# A closed stone box: water sits on top of lava, so they must touch.
	world.queue_rect(Vector2i(40, 290), Vector2i(80, SandWorld.H - 1), MD.Id.STONE, false)
	world.queue_rect(Vector2i(41, 316), Vector2i(79, 318), MD.Id.LAVA, true)
	world.queue_rect(Vector2i(41, 300), Vector2i(79, 315), MD.Id.WATER, true)
	_tick(world, 300)
	var stone_inside: int = 0
	for y in range(291, SandWorld.H - 1):
		for x in range(41, 80):
			if world.get_material_at(x, y) == MD.Id.STONE:
				stone_inside += 1
	_expect(stone_inside > 0, "stone formed inside the box (%d cells)" % stone_inside)
	_free_world(world)


func _check_save_load_roundtrip() -> void:
	print("save / load round trip")
	var world: SandWorld = _new_world()
	world.queue_rect(Vector2i(10, 10), Vector2i(10, 10), MD.Id.STONE, true)   # stone never moves
	world.queue_rect(Vector2i(12, 10), Vector2i(12, 10), MD.Id.DIAMOND, true) # an id above 31 must survive too
	_tick(world, 1)
	world.queue_save(TEST_SLOT)
	_tick(world, 1)
	world.queue_clear()
	_tick(world, 1)
	_expect(world.get_material_at(10, 10) == MD.Id.EMPTY, "map is empty after clear")
	world.queue_load(TEST_SLOT)
	_tick(world, 1)
	_expect(world.get_material_at(10, 10) == MD.Id.STONE, "stone is back after load")
	_expect(world.get_material_at(12, 10) == MD.Id.DIAMOND, "a material with an id above 31 is back after load")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://sandfall_slot%d.save" % TEST_SLOT))
	_free_world(world)


## Builds a SAN3 file by hand (5-bit ids, 3 shade bits, source marker = 31) and loads it.
func _check_old_save_converts() -> void:
	print("an old SAN3 save converts to the 7-bit cell layout")
	var world: SandWorld = _new_world()
	var raw: PackedByteArray = PackedByteArray()
	raw.resize(SandWorld.W * SandWorld.H)
	raw.fill(0)
	raw[10 * SandWorld.W + 10] = MD.Id.STONE | (5 << 5)   # stone with an old shade of 5
	raw[10 * SandWorld.W + 11] = 31                       # an old source marker: must be wiped
	raw[10 * SandWorld.W + 12] = MD.Id.WOOD | (2 << 5)
	var packed: PackedByteArray = raw.compress(FileAccess.COMPRESSION_ZSTD)
	var file: FileAccess = FileAccess.open("user://sandfall_slot%d.save" % TEST_SLOT, FileAccess.WRITE)
	_expect(file != null, "the test save file can be written")
	if file != null:
		file.store_32(SandWorld.SAVE_MAGIC_V3)
		file.store_32(SandWorld.W)
		file.store_32(SandWorld.H)
		file.store_32(raw.size())
		file.store_32(packed.size())
		file.store_buffer(packed)
		file.store_32(0)          # no sources
		file.close()
		world.queue_load(TEST_SLOT)
		_tick(world, 1)
		_expect(world.get_material_at(10, 10) == MD.Id.STONE, "old stone cell loads as stone")
		_expect(world.get_material_at(11, 10) == MD.Id.EMPTY, "old marker id 31 does not turn into a material")
		_expect(world.get_material_at(12, 10) == MD.Id.WOOD, "old wood cell loads as wood")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://sandfall_slot%d.save" % TEST_SLOT))
	_free_world(world)


func _check_tnt_keeps_border() -> void:
	print("TNT blast keeps the border")
	var world: SandWorld = _new_world()
	world.queue_rect(Vector2i(200, 280), Vector2i(229, SandWorld.H - 1), MD.Id.TNT, true)
	world.queue_rect(Vector2i(230, 300), Vector2i(230, 300), MD.Id.FIRE, true)
	_tick(world, 200)
	var border_ok: bool = true
	for x in SandWorld.SW:
		if (world._grid[x] & SandWorld.ID_MASK) != SandWorld.BORDER or (world._grid[(SandWorld.SH - 1) * SandWorld.SW + x] & SandWorld.ID_MASK) != SandWorld.BORDER:
			border_ok = false
	for y in SandWorld.SH:
		if (world._grid[y * SandWorld.SW] & SandWorld.ID_MASK) != SandWorld.BORDER or (world._grid[y * SandWorld.SW + SandWorld.SW - 1] & SandWorld.ID_MASK) != SandWorld.BORDER:
			border_ok = false
	_expect(border_ok, "all border cells are intact")
	print("  info  smoothed tick time: %.2f ms (headless, single thread)" % world.sim_ms)
	_free_world(world)


## Counts the cells of one material inside an interior rectangle (inclusive).
func _count(world: SandWorld, id: int, x0: int, y0: int, x1: int, y1: int) -> int:
	var total: int = 0
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if world.get_material_at(x, y) == id:
				total += 1
	return total


## A closed glass box (glass is static and survives everything these checks do).
func _glass_box(world: SandWorld, x0: int, y0: int, x1: int, y1: int) -> void:
	world.queue_rect(Vector2i(x0, y0), Vector2i(x1, y1), MD.Id.GLASS, false)


func _check_concrete_sets() -> void:
	print("concrete sets into stone next to water")
	var world: SandWorld = _new_world()
	_glass_box(world, 40, 280, 80, SandWorld.H - 1)
	world.queue_rect(Vector2i(41, 310), Vector2i(60, 318), MD.Id.CONCRETE, true)
	world.queue_rect(Vector2i(61, 310), Vector2i(79, 318), MD.Id.WATER, true)
	_tick(world, 300)
	var stone: int = _count(world, MD.Id.STONE, 41, 281, 79, SandWorld.H - 2)
	_expect(stone > 0, "concrete turned into stone (%d cells)" % stone)
	_free_world(world)


func _check_seed_sprouts() -> void:
	print("a seed on dirt next to water sprouts")
	var world: SandWorld = _new_world()
	_glass_box(world, 40, 280, 80, SandWorld.H - 1)
	world.queue_rect(Vector2i(41, 316), Vector2i(79, 318), MD.Id.DIRT, true)
	world.queue_rect(Vector2i(50, 315), Vector2i(50, 315), MD.Id.SEED, true)
	world.queue_rect(Vector2i(51, 310), Vector2i(60, 315), MD.Id.WATER, true)
	_tick(world, 300)
	var plants: int = _count(world, MD.Id.PLANT, 41, 281, 79, SandWorld.H - 2)
	_expect(plants > 0, "the seed became a plant (%d plant cells)" % plants)
	_free_world(world)


func _check_void_erases() -> void:
	print("void erases its neighbours but not the border")
	var world: SandWorld = _new_world()
	world.queue_rect(Vector2i(100, 100), Vector2i(100, 100), MD.Id.STONE, true)
	world.queue_rect(Vector2i(101, 100), Vector2i(101, 100), MD.Id.VOID, true)
	world.queue_rect(Vector2i(0, 0), Vector2i(0, 0), MD.Id.VOID, true)   # touches the border
	_tick(world, 40)
	_expect(world.get_material_at(100, 100) == MD.Id.EMPTY, "the stone next to the void is gone")
	_expect(world.get_material_at(101, 100) == MD.Id.VOID, "the void itself stays")
	var border_ok: bool = true
	for x in SandWorld.SW:
		if (world._grid[x] & SandWorld.ID_MASK) != SandWorld.BORDER:
			border_ok = false
	_expect(border_ok, "the top border row is intact")
	_free_world(world)


func _check_spring_flows() -> void:
	print("a spring pours water")
	var world: SandWorld = _new_world()
	_glass_box(world, 40, 280, 80, SandWorld.H - 1)
	world.queue_rect(Vector2i(60, 285), Vector2i(60, 285), MD.Id.SPRING, true)
	_tick(world, 200)
	var water: int = _count(world, MD.Id.WATER, 41, 281, 79, SandWorld.H - 2)
	_expect(water > 10, "the spring made water (%d cells)" % water)
	_free_world(world)


func _check_source_emits() -> void:
	print("a water source pours forever")
	var world: SandWorld = _new_world()
	_glass_box(world, 40, 280, 80, SandWorld.H - 1)
	world.queue_rect(Vector2i(60, 285), Vector2i(60, 285), MD.Id.WATER, true, true)
	_tick(world, 1)
	_expect(world.is_source_at(60, 285), "the source marker is placed")
	_tick(world, 200)
	var water: int = _count(world, MD.Id.WATER, 41, 281, 79, SandWorld.H - 2)
	_expect(water > 10, "the source made water (%d cells)" % water)
	_expect(world.is_source_at(60, 285), "the source is still there")
	_free_world(world)


func _check_source_survives_and_erases() -> void:
	print("void does not eat a source, erasing does")
	var world: SandWorld = _new_world()
	_glass_box(world, 40, 280, 80, SandWorld.H - 1)
	world.queue_rect(Vector2i(60, 285), Vector2i(60, 285), MD.Id.SAND, true, true)
	world.queue_rect(Vector2i(61, 285), Vector2i(61, 285), MD.Id.VOID, true)
	_tick(world, 60)
	_expect(world.is_source_at(60, 285), "the void next to it did not erase the source")
	world.queue_rect(Vector2i(60, 285), Vector2i(60, 285), MD.Id.EMPTY, true)
	_tick(world, 2)
	_expect(not world.is_source_at(60, 285), "erasing removed the source")
	var before: int = _count(world, MD.Id.SAND, 41, 281, 79, SandWorld.H - 2)
	_tick(world, 60)
	var after: int = _count(world, MD.Id.SAND, 41, 281, 79, SandWorld.H - 2)
	_expect(after <= before, "no new sand after the source was erased (%d -> %d)" % [before, after])
	_free_world(world)


func _check_source_save_load() -> void:
	print("sources survive save / load and undo")
	var world: SandWorld = _new_world()
	_glass_box(world, 40, 280, 80, SandWorld.H - 1)
	world.queue_rect(Vector2i(60, 285), Vector2i(60, 285), MD.Id.WATER, true, true)
	_tick(world, 1)
	world.queue_save(TEST_SLOT)
	_tick(world, 1)
	world.queue_clear()
	_tick(world, 1)
	_expect(not world.is_source_at(60, 285), "the source is gone after clear")
	world.queue_undo()
	_tick(world, 1)
	_expect(world.is_source_at(60, 285), "undo of the clear brings the source back")
	world.queue_clear()
	_tick(world, 1)
	world.queue_load(TEST_SLOT)
	_tick(world, 200)
	_expect(world.is_source_at(60, 285), "the source is back after load")
	var water: int = _count(world, MD.Id.WATER, 41, 281, 79, SandWorld.H - 2)
	_expect(water > 10, "the loaded source pours water (%d cells)" % water)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://sandfall_slot%d.save" % TEST_SLOT))
	_free_world(world)


func _check_rust_eats_metal() -> void:
	print("rust spreads into metal when wet")
	var world: SandWorld = _new_world()
	_glass_box(world, 40, 280, 80, SandWorld.H - 1)
	world.queue_rect(Vector2i(41, 316), Vector2i(79, 318), MD.Id.METAL, true)
	world.queue_rect(Vector2i(50, 315), Vector2i(50, 315), MD.Id.RUST, true)
	world.queue_rect(Vector2i(51, 310), Vector2i(60, 315), MD.Id.WATER, true)
	_tick(world, 400)
	var metal: int = _count(world, MD.Id.METAL, 41, 316, 79, SandWorld.H - 2)
	_expect(metal < 39 * 3, "some metal turned into rust (%d of %d metal cells left)" % [metal, 39 * 3])
	_free_world(world)


## Blast-proof materials (bedrock, diamond, obsidian, void) survive TNT; bedrock also survives the void.
func _check_bedrock_is_indestructible() -> void:
	print("bedrock survives void and a TNT blast")
	var world: SandWorld = _new_world()
	world.queue_rect(Vector2i(100, 100), Vector2i(104, 104), MD.Id.BEDROCK, true)
	world.queue_rect(Vector2i(105, 102), Vector2i(105, 102), MD.Id.VOID, true)
	_tick(world, 80)
	_expect(_count(world, MD.Id.BEDROCK, 100, 100, 104, 104) == 25, "the void did not erase any bedrock")
	_expect(world.get_material_at(105, 102) == MD.Id.VOID, "the void itself is still there")
	_free_world(world)

	world = _new_world()
	world.queue_rect(Vector2i(200, 280), Vector2i(204, 284), MD.Id.BEDROCK, true)
	world.queue_rect(Vector2i(207, 280), Vector2i(209, 282), MD.Id.METAL, true)   # control: a blast destroys metal
	world.queue_rect(Vector2i(215, 280), Vector2i(219, 284), MD.Id.TNT, true)
	world.queue_rect(Vector2i(200, 288), Vector2i(204, 288), MD.Id.DIAMOND, true)    # blast-proof too
	world.queue_rect(Vector2i(200, 290), Vector2i(204, 290), MD.Id.OBSIDIAN, true)  # blast-proof too
	world.queue_rect(Vector2i(206, 292), Vector2i(210, 292), MD.Id.STONE, true)     # not blast-proof against TNT
	world.queue_rect(Vector2i(212, 290), Vector2i(212, 290), MD.Id.VOID, true)      # blast-proof too (no neighbours to erase)
	world.queue_rect(Vector2i(220, 282), Vector2i(220, 282), MD.Id.FIRE, true)
	_tick(world, 300)
	_expect(_count(world, MD.Id.METAL, 207, 280, 209, 282) < 9, "the blast happened (the metal control block was damaged)")
	_expect(_count(world, MD.Id.BEDROCK, 200, 280, 204, 284) == 25, "all bedrock cells survived the TNT blast")
	_expect(_count(world, MD.Id.DIAMOND, 200, 288, 204, 288) == 5, "all diamond cells survived the TNT blast")
	_expect(_count(world, MD.Id.OBSIDIAN, 200, 290, 204, 290) == 5, "all obsidian cells survived the TNT blast")
	_expect(world.get_material_at(212, 290) == MD.Id.VOID, "the void cell survived the TNT blast")
	_expect(_count(world, MD.Id.STONE, 206, 292, 210, 292) < 5, "stone does not survive a TNT blast")
	_free_world(world)


## The materials added together with the 7-bit cell layout (ids above 31).
func _check_new_materials() -> void:
	print("new materials (ids above 31) behave")
	var world: SandWorld = _new_world()
	# Gravel falls like sand.
	world.queue_rect(Vector2i(100, 10), Vector2i(100, 10), MD.Id.GRAVEL, true)
	_tick(world, SandWorld.H + 10)
	_expect(world.get_material_at(100, SandWorld.H - 1) == MD.Id.GRAVEL, "gravel rests on the bottom row")
	_free_world(world)

	# Mercury is heavier than water: poured on top of it, it ends up underneath.
	world = _new_world()
	_glass_box(world, 40, 280, 80, SandWorld.H - 1)
	world.queue_rect(Vector2i(41, 312), Vector2i(79, 318), MD.Id.WATER, true)
	world.queue_rect(Vector2i(41, 300), Vector2i(79, 303), MD.Id.MERCURY, true)
	_tick(world, 400)
	var mercury_low: int = _count(world, MD.Id.MERCURY, 41, 316, 79, SandWorld.H - 2)
	var mercury_high: int = _count(world, MD.Id.MERCURY, 41, 281, 79, 310)
	_expect(mercury_low > mercury_high, "mercury sank below the water (%d low, %d high)" % [mercury_low, mercury_high])
	_free_world(world)

	# Helium rises to the top of a closed box.
	world = _new_world()
	_glass_box(world, 40, 280, 80, SandWorld.H - 1)
	world.queue_rect(Vector2i(60, 316), Vector2i(60, 316), MD.Id.HELIUM, true)
	_tick(world, 120)
	_expect(_count(world, MD.Id.HELIUM, 41, 281, 79, 295) > 0, "helium rose to the top of the box")
	_free_world(world)

	# Napalm catches fire from fire next to it.
	world = _new_world()
	_glass_box(world, 40, 280, 80, SandWorld.H - 1)
	world.queue_rect(Vector2i(41, 312), Vector2i(79, 318), MD.Id.NAPALM, true)
	world.queue_rect(Vector2i(60, 311), Vector2i(60, 311), MD.Id.FIRE, true)
	_tick(world, 120)
	var napalm_left: int = _count(world, MD.Id.NAPALM, 41, 281, 79, SandWorld.H - 2)
	_expect(napalm_left < 39 * 7, "napalm burned (%d of %d cells left)" % [napalm_left, 39 * 7])
	_free_world(world)

	# Moss is a plant: it grows through water like plants do.
	world = _new_world()
	_glass_box(world, 40, 280, 80, SandWorld.H - 1)
	world.queue_rect(Vector2i(41, 312), Vector2i(79, 318), MD.Id.WATER, true)
	world.queue_rect(Vector2i(60, 311), Vector2i(60, 311), MD.Id.MOSS, true)
	_tick(world, 400)
	_expect(_count(world, MD.Id.PLANT, 41, 281, 79, SandWorld.H - 2) + _count(world, MD.Id.MOSS, 41, 281, 79, SandWorld.H - 2) > 1, "moss kept growing through the water")
	_free_world(world)
