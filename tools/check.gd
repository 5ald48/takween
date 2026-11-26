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
	_check_sand_falls()
	_check_lava_and_water()
	_check_save_load_roundtrip()
	_check_tnt_keeps_border()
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
	_tick(world, 1)
	world.queue_save(TEST_SLOT)
	_tick(world, 1)
	world.queue_clear()
	_tick(world, 1)
	_expect(world.get_material_at(10, 10) == MD.Id.EMPTY, "map is empty after clear")
	world.queue_load(TEST_SLOT)
	_tick(world, 1)
	_expect(world.get_material_at(10, 10) == MD.Id.STONE, "stone is back after load")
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
