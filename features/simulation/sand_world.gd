class_name SandWorld
extends Node
## The falling-sand simulation: grid, chunks, command queue and the threaded tick loop.
## It knows nothing about rendering or UI. It emits frame_ready with the raw grid bytes (a shader
## turns them into colors), and other nodes send it commands (strokes, shapes, fill, undo,
## save/load) through queue_*() methods.
##
## Threading model (when use_threads is on):
##  * the whole tick runs on a dedicated SimThread, so it overlaps the main thread's
##    rendering and UI work (pipelining: you see the result one tick later)
##  * inside a tick, awake chunks are spread over WorkerThreadPool workers using a
##    4-phase checkerboard; same-phase chunks are a full chunk apart, so they never touch
##    (no reaction reaches further than 6 cells, a chunk is 16)
##  * the main thread only touches the grid while the sim thread is idle: commands are
##    queued and applied at the tick boundary

signal frame_ready(cells: PackedByteArray)         # raw grid, SW x SH bytes (decoded to colors by a shader)
signal sources_ready(sources: PackedByteArray)     # per cell: material a source there emits, SW x SH bytes
signal message(text: String)

const W: int = 480
const H: int = 320
const SW: int = W + 2    # padded width: a 1-cell border removes all bounds checks
const SH: int = H + 2

const CHUNK: int = 16
const CHUNKS_X: int = 30   # W / CHUNK
const CHUNKS_Y: int = 20   # H / CHUNK
const TOTAL_CHUNKS: int = CHUNKS_X * CHUNKS_Y

const EMPTY: int = MaterialData.Id.EMPTY
const SAND: int = MaterialData.Id.SAND
const GLASS: int = MaterialData.Id.GLASS
const SALT: int = MaterialData.Id.SALT
const WATER: int = MaterialData.Id.WATER
const STONE: int = MaterialData.Id.STONE
const FIRE: int = MaterialData.Id.FIRE
const STEAM: int = MaterialData.Id.STEAM
const LAVA: int = MaterialData.Id.LAVA
const PLANT: int = MaterialData.Id.PLANT
const ICE: int = MaterialData.Id.ICE
const DIRT: int = MaterialData.Id.DIRT
const MUD: int = MaterialData.Id.MUD
const METAL: int = MaterialData.Id.METAL
const CONCRETE: int = MaterialData.Id.CONCRETE
const SEED: int = MaterialData.Id.SEED
const SMOKE: int = MaterialData.Id.SMOKE
const NATGAS: int = MaterialData.Id.NATGAS
const C4: int = MaterialData.Id.C4
const RUST: int = MaterialData.Id.RUST
const VOID: int = MaterialData.Id.VOID
const BEDROCK: int = MaterialData.Id.BEDROCK
const BORDER: int = MaterialData.BORDER_ID
const ID_MASK: int = MaterialData.ID_MASK

const KIND_POWDER: int = MaterialData.Kind.POWDER
const KIND_LIQUID: int = MaterialData.Kind.LIQUID
const KIND_LAVA: int = MaterialData.Kind.LAVA
const KIND_FIRE: int = MaterialData.Kind.FIRE
const KIND_GAS: int = MaterialData.Kind.GAS
const KIND_ACID: int = MaterialData.Kind.ACID
const KIND_PLANT: int = MaterialData.Kind.PLANT
const KIND_VOID: int = MaterialData.Kind.VOID
const KIND_SPRING: int = MaterialData.Kind.SPRING

const BLAST_RADIUS: int = 5          # gunpowder: instant blast
const TNT: int = MaterialData.Id.TNT
const TNT_BLAST_RADIUS: int = 20     # TNT: final radius of the growing blast (cells)
const C4_BLAST_RADIUS: int = 28      # C4: a bigger blast than TNT (must stay <= TNT_MAX_BLAST_RADIUS)
const GAS_BLAST_RADIUS: int = 6      # a burning natural gas cell sometimes pops with a small blast
const GAS_BLAST_CHANCE: int = 4      # percent of ignited natural gas cells that pop
const BLAST_GROW: int = 2            # cells the TNT blast front advances per tick
const MAX_BLASTS: int = 40           # above this many live blasts, new ones stay small (keeps chains cheap)
const TNT_MAX_BLAST_RADIUS: int = 30 # piled-up TNT merges into one bigger blast, up to this radius
const MERGE_DIST: int = 6            # a new blast this close to a young one just grows it
const MERGE_GROWTH: int = 2          # radius added to the live blast per merged TNT
const MAX_UNDO: int = 24
const SAVE_MAGIC: int = 0x53414E34   # "SAN4": grid + sources (7-bit ids, 1 shade bit)
const SAVE_MAGIC_V3: int = 0x53414E33   # "SAN3": grid + sources (5-bit ids), converted on load
const SAVE_MAGIC_V2: int = 0x53414E32   # "SAN2": grid only (5-bit ids), converted on load
const SOURCE_FLAG: int = 0x100       # or-ed into the material of a drawing command: "draw sources"
const MAX_SOURCE_CELLS: int = 4096   # every source cell costs a little each tick, so the total is capped
const SOURCE_RATE: int = 50          # percent of ticks in which a source cell emits one new cell

enum Cmd { STROKE, RECT, FILL, CLEAR, SNAPSHOT, UNDO, REDO, SAVE, LOAD }
const CMD_SIZE: int = 7              # cmd + 6 parameters

@export var library: MaterialLibrary

var paused: bool = false
var use_threads: bool = true
var speed: float = 1.0            # ticks per physics frame (0.25 .. 4)
var workers: int = 1
var sim_ms: float = 0.0           # smoothed tick time
var active_chunks: int = 0

var _tables: SimTables
var _kind_of: PackedByteArray
var _rise: PackedByteArray
var _enter: PackedByteArray
var _ignite: PackedByteArray
var _boom: PackedByteArray
var _dissolvable: PackedByteArray
var _blast_proof: PackedByteArray
var _rnd: PackedInt32Array
var _offs4: PackedInt32Array = PackedInt32Array([-SW, SW, -1, 1])
var _max_id: int = 0

var _grid: PackedByteArray = PackedByteArray()      # low 7 bits id, high 1 bit shade
var _moved: PackedByteArray = PackedByteArray()     # cell already moved this tick
var _changed: PackedByteArray = PackedByteArray()   # chunk flags: something happened here
var _active: PackedByteArray = PackedByteArray()    # chunk flags: simulate this tick

# Sources: a source cell is an indestructible marker (a BORDER cell) in _grid. _src remembers
# which material it emits. A source is active while the marker is there, so erasing the cell,
# undo, clear and load all work without extra bookkeeping. _source_cells is the work list
# (rebuilt from _src by _rebuild_sources whenever the grid is replaced).
var _src: PackedByteArray = PackedByteArray()          # per cell: material a source there emits (0 = none)
var _listed: PackedByteArray = PackedByteArray()       # per cell: 1 if it is in _source_cells
var _source_cells: PackedInt32Array = PackedInt32Array()
var _source_limit_hit: bool = false

var _order: PackedInt32Array = PackedInt32Array()   # work list, grouped by phase
var _offs: PackedInt32Array = PackedInt32Array()
var _phase_start: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0])
var _cur_base: int = 0
var _ltr: bool = true
var _frame: int = 0

var _cmds: PackedInt32Array = PackedInt32Array()
var _undo_stack: Array[PackedByteArray] = []
var _redo_stack: Array[PackedByteArray] = []
var _budget: float = 0.0
var _step_once: bool = false
var _ticks_to_run: int = 0
var _dirty: bool = true
var _src_dirty: bool = true         # _src changed: the source texture must be uploaded again
var _runner: SimThread = SimThread.new()

# Live TNT blasts, 3 ints each: grid index of the center, current radius, final radius.
var _blasts: PackedInt32Array = PackedInt32Array()
var _blast_mutex: Mutex = Mutex.new()   # workers may start blasts while chunks run in parallel


func _ready() -> void:
	assert(CHUNKS_X * CHUNK == W and CHUNKS_Y * CHUNK == H, "W and H must be multiples of CHUNK")
	assert(library != null, "SandWorld needs a MaterialLibrary")
	_tables = SimTables.new(library)

	_kind_of = _tables.kind_of
	_rise = _tables.rise
	_enter = _tables.enter
	_ignite = _tables.ignite
	_boom = _tables.boom
	_dissolvable = _tables.dissolvable
	_blast_proof = _tables.blast_proof
	_rnd = _tables.rnd
	for data in library.materials:
		_max_id = maxi(_max_id, data.id)

	_grid.resize(SW * SH)
	_grid.fill(0)
	_moved.resize(SW * SH)
	_src.resize(SW * SH)
	_src.fill(0)
	_listed.resize(SW * SH)
	_listed.fill(0)

	_changed.resize(TOTAL_CHUNKS)
	_active.resize(TOTAL_CHUNKS)
	_order.resize(TOTAL_CHUNKS)
	_offs.resize(TOTAL_CHUNKS)
	for x in SW:
		_put(x, BORDER)
		_put((SH - 1) * SW + x, BORDER)
	for y in SH:
		_put(y * SW, BORDER)
		_put(y * SW + SW - 1, BORDER)

	workers = clampi(OS.get_processor_count() - 1, 1, 32)
	set_use_threads(not OS.has_feature("web") and OS.get_processor_count() > 1)


func _exit_tree() -> void:
	_runner.stop()


# ---------------------------------------------------------------- public API

func set_paused(value: bool) -> void:
	paused = value


func set_speed(value: float) -> void:
	speed = clampf(value, 0.25, 4.0)


## Advance exactly one tick while paused.
func step_once() -> void:
	_step_once = true


func set_use_threads(value: bool) -> void:
	_runner.wait_idle()
	use_threads = value and not OS.has_feature("web")
	if use_threads:
		_runner.start(_run_ticks)


## Material id at interior coordinates (BORDER outside the map). Only call this while the
## simulation thread is idle (the main thread is, between ticks); used by tools/check.gd.
func get_material_at(x: int, y: int) -> int:
	if x < 0 or x >= W or y < 0 or y >= H:
		return BORDER
	return _grid[(y + 1) * SW + x + 1] & ID_MASK


## True if the interior cell is an active source. Same threading rule as get_material_at().
func is_source_at(x: int, y: int) -> bool:
	if x < 0 or x >= W or y < 0 or y >= H:
		return false
	var i: int = (y + 1) * SW + x + 1
	return (_grid[i] & ID_MASK) == BORDER and _src[i] != 0


## Cell byte -> RGBA8 color, 256 entries of 4 bytes (R, G, B, A). Static: built once from the library.
func get_cell_palette() -> PackedByteArray:
	return _tables.col.to_byte_array()


## [(material id << 1) | checker parity] -> RGBA8 color of a source marker cell, 256 entries.
func get_source_palette() -> PackedByteArray:
	return _tables.src_col.to_byte_array()


## Cell coordinates below are interior coordinates (0..W-1, 0..H-1).
## All of these are applied at the next tick boundary, in order. material_id 0 erases.
## With as_source the shape is made of sources: cells that endlessly emit material_id.
func queue_stroke(from: Vector2i, to: Vector2i, material_id: int, brush: int, as_source: bool = false) -> void:
	_queue(Cmd.STROKE, from.x, from.y, to.x, to.y, _with_source(material_id, as_source), brush)


func queue_rect(from: Vector2i, to: Vector2i, material_id: int, filled: bool, as_source: bool = false) -> void:
	_queue(Cmd.RECT, from.x, from.y, to.x, to.y, _with_source(material_id, as_source), 1 if filled else 0)


func queue_fill(cell: Vector2i, material_id: int, as_source: bool = false) -> void:
	_queue(Cmd.FILL, cell.x, cell.y, 0, 0, _with_source(material_id, as_source))


func queue_clear() -> void:
	_queue(Cmd.CLEAR)


## Remember the current grid so the next change can be undone.
func queue_snapshot() -> void:
	_queue(Cmd.SNAPSHOT)


func queue_undo() -> void:
	_queue(Cmd.UNDO)


func queue_redo() -> void:
	_queue(Cmd.REDO)


func queue_save(slot: int) -> void:
	_queue(Cmd.SAVE, 0, 0, 0, 0, slot)


func queue_load(slot: int) -> void:
	_queue(Cmd.LOAD, 0, 0, 0, 0, slot)


func _queue(cmd: int, p0: int = 0, p1: int = 0, p2: int = 0, p3: int = 0, p4: int = 0, p5: int = 0) -> void:
	_cmds.append_array(PackedInt32Array([cmd, p0, p1, p2, p3, p4, p5]))


static func _with_source(material_id: int, as_source: bool) -> int:
	return (material_id | SOURCE_FLAG) if as_source else material_id


# ---------------------------------------------------------------- tick scheduling

func _physics_process(_delta: float) -> void:
	_runner.wait_idle()            # previous tick finished (no-op in single-thread mode)
	_apply_commands()
	# Undo snapshots (_grid.duplicate()) share their buffer with _grid until the first write.
	# That first write would copy the buffer, and worker threads must never trigger that
	# copy at the same time, so force it here on the main thread, before any tick starts.
	_grid[0] = BORDER

	var ticks: int = 0
	if paused:
		if _step_once:
			ticks = 1
	else:
		_budget += speed
		ticks = int(_budget)
		_budget -= float(ticks)
	_step_once = false
	_ticks_to_run = ticks

	if use_threads:
		_emit_frame()              # show the finished tick while the next one computes
		if ticks > 0:
			_runner.kick()
	else:
		_run_ticks()
		_emit_frame()


func _run_ticks() -> void:
	for t in _ticks_to_run:
		step()


## slice(0) hands the view a private copy, so the simulation threads never share (and copy-on-write)
## the live grid with the texture upload.
func _emit_frame() -> void:
	if _src_dirty:
		_src_dirty = false
		sources_ready.emit(_src.slice(0))
	if _dirty:
		_dirty = false
		frame_ready.emit(_grid.slice(0))


func _apply_commands() -> void:
	var i: int = 0
	var count: int = _cmds.size()
	while i < count:
		var cmd: int = _cmds[i]
		var a: Vector2i = Vector2i(_cmds[i + 1], _cmds[i + 2])
		var b: Vector2i = Vector2i(_cmds[i + 3], _cmds[i + 4])
		var mat: int = _cmds[i + 5]
		var extra: int = _cmds[i + 6]
		var as_source: bool = false
		if cmd <= Cmd.FILL:      # drawing commands may carry SOURCE_FLAG in the material
			as_source = (mat & SOURCE_FLAG) != 0
			mat &= SOURCE_FLAG - 1
			if mat == EMPTY or mat > _max_id:
				as_source = false   # erasing is never a source
		match cmd:
			Cmd.STROKE:
				_paint_line(a, b, mat, extra, as_source)
			Cmd.RECT:
				_paint_rect(a, b, mat, extra == 1, as_source)
			Cmd.FILL:
				_flood_fill(a.x, a.y, mat, as_source)
			Cmd.CLEAR:
				_push_undo()
				_clear_all()
			Cmd.SNAPSHOT:
				_push_undo()
			Cmd.UNDO:
				_undo()
			Cmd.REDO:
				_redo()
			Cmd.SAVE:
				_save_slot(mat)
			Cmd.LOAD:
				_load_slot(mat)
		i += CMD_SIZE
	_cmds.clear()
	if _source_limit_hit:
		_source_limit_hit = false
		message.emit("Source limit reached (%d cells)" % MAX_SOURCE_CELLS)


# ---------------------------------------------------------------- editing (main thread, sim idle)

func _paint_line(a: Vector2i, b: Vector2i, id: int, brush: int, as_source: bool = false) -> void:
	var steps: int = maxi(maxi(absi(b.x - a.x), absi(b.y - a.y)), 1)
	for s in steps + 1:
		var p: Vector2 = Vector2(a).lerp(Vector2(b), float(s) / float(steps))
		_paint_at(roundi(p.x), roundi(p.y), id, brush, as_source)


func _paint_at(cx: int, cy: int, id: int, brush: int, as_source: bool = false) -> void:
	var solid: bool = _tables.solid_brush[id] == 1
	var rr: int = brush * brush
	for dy in range(-brush, brush + 1):
		var y: int = cy + dy
		if y < 0 or y >= H:
			continue
		for dx in range(-brush, brush + 1):
			if dx * dx + dy * dy > rr:
				continue
			var x: int = cx + dx
			if x < 0 or x >= W:
				continue
			var i: int = (y + 1) * SW + x + 1
			if as_source:
				_place_source(i, id)      # sources replace whatever is there and are always solid
			elif id == EMPTY:
				if _grid[i] != 0:
					_set_cell(x, y, 0)
			elif _grid[i] == 0 and (solid or randi() % 3 == 0):
				_set_cell(x, y, _make(id, randi()))


func _paint_rect(a: Vector2i, b: Vector2i, id: int, filled: bool, as_source: bool = false) -> void:
	var ox0: int = mini(a.x, b.x)
	var ox1: int = maxi(a.x, b.x)
	var oy0: int = mini(a.y, b.y)
	var oy1: int = maxi(a.y, b.y)
	for y in range(maxi(oy0, 0), mini(oy1, H - 1) + 1):
		for x in range(maxi(ox0, 0), mini(ox1, W - 1) + 1):
			if not filled and x != ox0 and x != ox1 and y != oy0 and y != oy1:
				continue
			var i: int = (y + 1) * SW + x + 1
			if as_source:
				_place_source(i, id)
			elif id == EMPTY:
				if _grid[i] != 0:
					_set_cell(x, y, 0)
			elif _grid[i] == 0:
				_set_cell(x, y, _make(id, randi()))


## Flood fill: replaces the connected region of the clicked material with id.
func _flood_fill(x: int, y: int, id: int, as_source: bool = false) -> void:
	if x < 0 or x >= W or y < 0 or y >= H:
		return
	var start: int = (y + 1) * SW + x + 1
	var target: int = _grid[start] & ID_MASK
	if target == BORDER or (target == id and not as_source):
		return      # never flood a source marker: it touches the map border cells
	var stack: PackedInt32Array = PackedInt32Array([start])
	while not stack.is_empty():
		var i: int = stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		if (_grid[i] & ID_MASK) != target:
			continue
		if as_source:
			if not _place_source(i, id):
				break       # source limit reached
		else:
			var v: int = 0 if id == EMPTY else _make(id, _rnd[i & 0xFFFF])
			_grid[i] = v
		stack.append(i - 1)
		stack.append(i + 1)
		stack.append(i - SW)
		stack.append(i + SW)
	_changed.fill(1)
	_dirty = true


## Turns grid cell i into a source of material id: the cell becomes an indestructible marker
## (a BORDER cell, so void, acid and blasts leave it alone) and _src remembers what it emits.
## Returns false when MAX_SOURCE_CELLS is reached.
@warning_ignore("integer_division")
func _place_source(i: int, id: int) -> bool:
	if _listed[i] == 0:
		if _source_cells.size() >= MAX_SOURCE_CELLS:
			_source_limit_hit = true
			return false
		_source_cells.append(i)
		_listed[i] = 1
	var x: int = i % SW - 1
	var y: int = i / SW - 1
	_grid[i] = BORDER
	_src[i] = id
	_src_dirty = true
	_changed[(y >> 4) * CHUNKS_X + (x >> 4)] = 1
	_dirty = true
	return true


## Rebuilds the source work list from _src and the markers in _grid, and flags the source
## texture for upload. Called after the whole grid was replaced (undo, redo, load).
func _rebuild_sources() -> void:
	_src_dirty = true
	_source_cells.clear()
	_listed.fill(0)
	for y in H:
		var row: int = (y + 1) * SW + 1
		for x in W:
			var i: int = row + x
			var id: int = _src[i]
			if id != 0 and (_grid[i] & ID_MASK) == BORDER and _source_cells.size() < MAX_SOURCE_CELLS:
				_source_cells.append(i)
				_listed[i] = 1


## Write a cell by interior coordinates and wake its chunk.
func _set_cell(x: int, y: int, v: int) -> void:
	var i: int = (y + 1) * SW + x + 1
	_grid[i] = v
	_changed[(y >> 4) * CHUNKS_X + (x >> 4)] = 1
	_dirty = true


func _clear_all() -> void:
	_blasts.clear()
	_source_cells.clear()     # _src is kept on purpose: undoing the clear brings the markers back
	_listed.fill(0)
	for y in H:
		var row: int = (y + 1) * SW + 1
		for x in W:
			_grid[row + x] = 0
	_changed.fill(1)
	_dirty = true


## The whole grid was replaced (undo, redo, load): refresh everything derived from it.
func _after_grid_replaced() -> void:
	_blasts.clear()
	_rebuild_sources()
	_changed.fill(1)
	_dirty = true


# ---------------------------------------------------------------- undo / redo

func _push_undo() -> void:
	_undo_stack.append(_grid.duplicate())
	if _undo_stack.size() > MAX_UNDO:
		_undo_stack.pop_front()
	_redo_stack.clear()


func _undo() -> void:
	if _undo_stack.is_empty():
		message.emit("Nothing to undo")
		return
	_redo_stack.append(_grid.duplicate())
	_grid = _undo_stack.pop_back()
	_after_grid_replaced()


func _redo() -> void:
	if _redo_stack.is_empty():
		message.emit("Nothing to redo")
		return
	_undo_stack.append(_grid.duplicate())
	_grid = _redo_stack.pop_back()
	_after_grid_replaced()


# ---------------------------------------------------------------- save / load

func _slot_path(slot: int) -> String:
	return "user://sandfall_slot%d.save" % slot


func _save_slot(slot: int) -> void:
	var raw: PackedByteArray = PackedByteArray()
	for y in H:
		var start: int = (y + 1) * SW + 1
		raw.append_array(_grid.slice(start, start + W))
	var packed: PackedByteArray = raw.compress(FileAccess.COMPRESSION_ZSTD)
	var file: FileAccess = FileAccess.open(_slot_path(slot), FileAccess.WRITE)
	if file == null:
		message.emit("Save failed: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_32(SAVE_MAGIC)
	file.store_32(W)
	file.store_32(H)
	file.store_32(raw.size())
	file.store_32(packed.size())
	file.store_buffer(packed)
	# Sources: the grid only holds markers, so the material of each one is stored here.
	var active: PackedInt32Array = PackedInt32Array()
	for k in _source_cells.size():
		var cell: int = _source_cells[k]
		if (_grid[cell] & ID_MASK) == BORDER and _src[cell] != 0:
			active.append(cell)
	file.store_32(active.size())
	for cell in active:
		file.store_32(cell)
		file.store_8(_src[cell])
	file.close()
	message.emit("Saved slot %d  (%d KB)" % [slot, int(packed.size() / 1024.0)])


@warning_ignore("integer_division")
func _load_slot(slot: int) -> void:
	var path: String = _slot_path(slot)
	if not FileAccess.file_exists(path):
		message.emit("Slot %d is empty" % slot)
		return
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		message.emit("Load failed: %s" % error_string(FileAccess.get_open_error()))
		return
	var magic: int = file.get_32()
	var w: int = file.get_32()
	var h: int = file.get_32()
	var raw_size: int = file.get_32()
	var has_sources: bool = magic == SAVE_MAGIC or magic == SAVE_MAGIC_V3
	var old_cells: bool = magic != SAVE_MAGIC     # SAN2 / SAN3 cells use 5-bit ids and 3 shade bits
	if (not has_sources and magic != SAVE_MAGIC_V2) or w != W or h != H or raw_size != W * H:
		file.close()
		message.emit("Slot %d is not compatible with this map" % slot)
		return
	var packed_size: int = file.get_32() if has_sources else file.get_length() - file.get_position()
	packed_size = clampi(packed_size, 0, file.get_length() - file.get_position())
	var packed: PackedByteArray = file.get_buffer(packed_size)
	var saved_sources: PackedInt32Array = PackedInt32Array()   # pairs: grid index, material id
	if has_sources:
		var count: int = mini(file.get_32(), MAX_SOURCE_CELLS)
		for k in count:
			var cell: int = file.get_32()
			saved_sources.append(cell)
			saved_sources.append(file.get_8())
	file.close()
	var raw: PackedByteArray = packed.decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != raw_size:
		message.emit("Slot %d is corrupted" % slot)
		return
	_push_undo()
	for y in H:
		var row: int = (y + 1) * SW + 1
		for x in W:
			var v: int = raw[y * W + x]
			if old_cells:
				# Old layout: id in bits 0-4 (31 = a source marker), shade in bits 5-7.
				# New layout: id in bits 0-6, one shade bit in bit 7 (the old top shade bit).
				var old_id: int = v & 31
				v = 0 if old_id == 31 else (old_id | (v & 128))
			if (v & ID_MASK) > _max_id:
				v = 0              # never trust unknown ids from a file
			_grid[row + x] = v
	# Markers in the file were wiped above (the id is not a material); put the sources back.
	_src.fill(0)
	for k in range(0, saved_sources.size(), 2):
		var cell: int = saved_sources[k]
		var sid: int = saved_sources[k + 1]
		var sx: int = cell % SW
		var sy: int = cell / SW
		if sx >= 1 and sx <= W and sy >= 1 and sy <= H and sid >= 1 and sid <= _max_id:
			_grid[cell] = BORDER
			_src[cell] = sid
	_after_grid_replaced()
	message.emit("Loaded slot %d" % slot)


# ---------------------------------------------------------------- cell helpers

func _make(id: int, r: int) -> int:
	return id | (((r >> 12) & MaterialData.SHADE_MAX) << MaterialData.ID_BITS)


func _put(i: int, v: int) -> void:
	_grid[i] = v


func _swap(a: int, b: int) -> void:
	var va: int = _grid[a]
	var vb: int = _grid[b]
	_grid[a] = vb
	_grid[b] = va
	_moved[b] = 1


# ---------------------------------------------------------------- one simulation tick

## Runs one tick. Called on the SimThread (or on the main thread in single-thread mode).
func step() -> void:
	var t0: int = Time.get_ticks_usec()
	_moved.fill(0)

	# Wake every chunk that changed, plus its 8 neighbours.
	_active.fill(0)
	var any_changed: bool = false
	for cy in CHUNKS_Y:
		for cx in CHUNKS_X:
			if _changed[cy * CHUNKS_X + cx] == 0:
				continue
			any_changed = true
			for ay in range(maxi(cy - 1, 0), mini(cy + 2, CHUNKS_Y)):
				for ax in range(maxi(cx - 1, 0), mini(cx + 2, CHUNKS_X)):
					_active[ay * CHUNKS_X + ax] = 1
	_changed.fill(0)
	if any_changed:
		_dirty = true

	# Group awake chunks by checkerboard phase (parity of cx, cy).
	var n: int = 0
	for ph in 4:
		_phase_start[ph] = n
		for cy in range(ph >> 1, CHUNKS_Y, 2):
			for cx in range(ph & 1, CHUNKS_X, 2):
				if _active[cy * CHUNKS_X + cx] == 1:
					_order[n] = (cy << 8) | cx
					_offs[n] = randi() & 0xFFFF
					n += 1
	_phase_start[4] = n
	active_chunks = n

	_ltr = (_frame & 1) == 0
	for pi in 4:
		var ph: int = (pi + _frame) & 3    # rotate the phase order to avoid bias
		var start: int = _phase_start[ph]
		var count: int = _phase_start[ph + 1] - start
		if count == 0:
			continue
		_cur_base = start
		if use_threads and count >= 4:
			var gid: int = WorkerThreadPool.add_group_task(_job, count, workers, true, "sand")
			WorkerThreadPool.wait_for_group_task_completion(gid)
		else:
			for k in count:
				_job(k)

	_run_sources()
	_advance_blasts()

	_frame += 1
	sim_ms = lerpf(sim_ms, float(Time.get_ticks_usec() - t0) / 1000.0, 0.1)


func _job(k: int) -> void:
	var n: int = _cur_base + k
	var e: int = _order[n]
	_simulate_chunk(e & 255, e >> 8, _offs[n])


## Simulates one chunk. Safe to run in parallel with other chunks of the same phase.
func _simulate_chunk(cx: int, cy: int, off: int) -> void:
	var step_x: int = 1 if _ltr else -1
	var first: int = 0 if _ltr else CHUNK - 1
	var row0: int = (cy * CHUNK + 1) * SW + cx * CHUNK + 1 + first
	var any: bool = false

	for ry in range(CHUNK - 1, -1, -1):
		var rowbase: int = row0 + ry * SW
		for k in CHUNK:
			var i: int = rowbase + k * step_x
			var v: int = _grid[i]
			var kind: int = _kind_of[v]
			if kind == 0 or _moved[i] == 1:
				continue
			var r: int = _rnd[(off + i) & 0xFFFF]

			if kind >= KIND_LAVA:
				if kind == KIND_LAVA:
					any = true      # lava, fire and gas keep their chunk awake
					if _lava_react(i, r) or (r >> 8) % 100 < 70:
						continue
				elif kind == KIND_FIRE:
					any = true
					_fire(i, r)
					continue
				elif kind == KIND_GAS:
					any = true
					_gas(i, r)
					continue
				elif kind == KIND_ACID:
					var res: int = _acid_react(i, r)
					if res > 0:
						any = true  # something to dissolve nearby: stay awake
						if res == 2:
							continue
				elif kind == KIND_PLANT:
					if _plant(i, r):
						any = true
					continue
				elif kind == KIND_VOID:
					if _void(i, r):
						any = true
					continue
				elif kind == KIND_SPRING:
					any = true      # a spring keeps its chunk awake while it flows
					_spring(i, r)
					continue
				else:               # ice
					if _ice(i, r):
						any = true
					continue

			# powders that react while they rest: salt (id 15) and the ids CONCRETE..RUST (23 - 30).
			# One cheap compare for every other powder and liquid, including all ids above RUST.
			# A new material with a resting reaction must be added to this range check.
			var mid: int = v & ID_MASK
			if mid == SALT or (mid >= CONCRETE and mid <= RUST):
				if mid == SALT:
					if _salt_react(i, r):
						any = true
						continue
				elif mid == CONCRETE:
					var cres: int = _concrete_react(i, r)
					if cres > 0:
						any = true
					if cres == 2:
						continue
				elif mid == SEED:
					var sres: int = _seed_react(i, r)
					if sres > 0:
						any = true
					if sres == 2:
						continue
				elif mid == RUST:
					if _rust_react(i, r):
						any = true

			# powder, liquid, lava and acid: fall, slide diagonally, liquids spread sideways
			var e: int = (v & ID_MASK) << 8
			var tgt: int = -1
			var below: int = i + SW
			if _enter[e + _grid[below]] == 1:
				tgt = below
			else:
				var d: int = ((r & 1) << 1) - 1
				if _enter[e + _grid[below + d]] == 1 and _enter[e + _grid[i + d]] == 1:
					tgt = below + d
				elif _enter[e + _grid[below - d]] == 1 and _enter[e + _grid[i - d]] == 1:
					tgt = below - d
				elif kind != KIND_POWDER:
					d = ((r >> 1) & 1) * 2 - 1
					var j: int = i + d
					if _enter[e + _grid[j]] == 1:
						tgt = j
						j += d
						if _enter[e + _grid[j]] == 1:
							tgt = j
							j += d
							if _enter[e + _grid[j]] == 1:
								tgt = j
					else:
						j = i - d
						if _enter[e + _grid[j]] == 1:
							tgt = j
							j -= d
							if _enter[e + _grid[j]] == 1:
								tgt = j
								j -= d
								if _enter[e + _grid[j]] == 1:
									tgt = j

			if tgt >= 0:
				var vt: int = _grid[tgt]
				_grid[tgt] = v
				_grid[i] = vt
				_moved[tgt] = 1
				any = true

	if any:
		_changed[cy * CHUNKS_X + cx] = 1


# ---------------------------------------------------------------- reactions
# Reactions only look at the 4 neighbours (and explosions reach BLAST_RADIUS + 1 cells),
# well inside the 16-cell gap between chunks that run in parallel.

## Sets a cell on fire, or detonates it if it is explosive.
func _ignite_cell(n: int, r: int) -> void:
	if _boom[_grid[n]] == 1:
		_explode(n, r)
	else:
		var was_gas: bool = (_grid[n] & ID_MASK) == NATGAS
		_put(n, _make(FIRE, r))
		if was_gas and (r >> 12) % 100 < GAS_BLAST_CHANCE:
			_spawn_blast(n, GAS_BLAST_RADIUS)   # gas flash: a small pop now and then
	_moved[n] = 1


@warning_ignore("integer_division")
func _explode(center: int, r: int) -> void:
	var cid: int = _grid[center] & ID_MASK
	if cid == TNT:
		_put(center, _make(FIRE, r))
		_spawn_blast(center, TNT_BLAST_RADIUS)
		return
	if cid == C4:
		_put(center, _make(FIRE, r))
		_spawn_blast(center, C4_BLAST_RADIUS)
		return
	var cx: int = center % SW
	var cy: int = center / SW
	for dy in range(-BLAST_RADIUS, BLAST_RADIUS + 1):
		var y: int = cy + dy
		if y < 0 or y >= SH:
			continue
		for dx in range(-BLAST_RADIUS, BLAST_RADIUS + 1):
			if dx * dx + dy * dy > BLAST_RADIUS * BLAST_RADIUS:
				continue
			var x: int = cx + dx
			if x < 0 or x >= SW:
				continue
			var j: int = y * SW + x
			var t: int = _grid[j] & ID_MASK
			if t == BORDER or t == STONE or _blast_proof[_grid[j]] == 1:
				continue            # gunpowder spares stone and every blast-proof material
			var rr: int = _rnd[(center + j) & 0xFFFF]
			if t == EMPTY:
				if rr % 100 < 35:
					_put(j, _make(FIRE, rr))
			elif (rr >> 8) % 100 < 60:
				_put(j, _make(FIRE, rr))
			else:
				_put(j, 0)
			_moved[j] = 1


## TNT blast. Instead of wiping a small circle in one tick, the blast is a ring that grows
## BLAST_GROW cells per tick, so a fireball visibly expands, digs a crater and throws sand and
## water outward. Rings are advanced at the end of step() on one thread (after all chunks
## finished), so the radius is not limited by the 16-cell gap between parallel chunks.
@warning_ignore("integer_division")
func _spawn_blast(center: int, max_r: int) -> void:
	_blast_mutex.lock()
	# Merge with a young blast that is close by: the live blast just grows instead of a second,
	# overlapping blast redoing the same cells. This keeps big TNT piles cheap (and bigger).
	var cx: int = center % SW
	var cy: int = center / SW
	for k in range(0, _blasts.size(), 3):
		var c: int = _blasts[k]
		var ddx: int = c % SW - cx
		var ddy: int = c / SW - cy
		if ddx * ddx + ddy * ddy <= MERGE_DIST * MERGE_DIST and _blasts[k + 1] * 2 < _blasts[k + 2]:
			_blasts[k + 2] = mini(_blasts[k + 2] + MERGE_GROWTH, TNT_MAX_BLAST_RADIUS)
			_blast_mutex.unlock()
			return
	if _blasts.size() >= MAX_BLASTS * 3:
		max_r = mini(max_r, 8)
	_blasts.append_array(PackedInt32Array([center, 0, max_r]))
	_blast_mutex.unlock()


func _advance_blasts() -> void:
	if _blasts.is_empty():
		return
	# Blasts are updated in place. Chain blasts started while a ring runs are appended after
	# index n and wait for the next tick; merges may raise a live blast's final radius.
	var n: int = _blasts.size()
	var i: int = 0
	while i < n:
		var center: int = _blasts[i]
		var r_in: int = _blasts[i + 1]
		var max_r: int = _blasts[i + 2]
		if r_in < max_r:
			var r_out: int = mini(r_in + BLAST_GROW, max_r)
			_blasts[i + 1] = r_out
			_blast_ring(center, r_in, r_out, max_r)
		i += 3
	# drop the finished blasts
	var w: int = 0
	for k in range(0, _blasts.size(), 3):
		if _blasts[k + 1] < _blasts[k + 2]:
			if w != k:
				_blasts[w] = _blasts[k]
				_blasts[w + 1] = _blasts[k + 1]
				_blasts[w + 2] = _blasts[k + 2]
			w += 3
	_blasts.resize(w)
	_dirty = true


## Applies the blast to the cells with r_in < distance <= r_out. The per-cell work is inlined
## and uses integer math only (no sqrt) because this is the hottest part of a TNT chain.
@warning_ignore("integer_division")
func _blast_ring(center: int, r_in: int, r_out: int, max_r: int) -> void:
	var cx: int = center % SW
	var cy: int = center / SW
	var ri2: int = r_in * r_in
	var ro2: int = r_out * r_out
	var mr2: int = max_r * max_r
	for dy in range(maxi(-r_out, 1 - cy), mini(r_out, SH - 2 - cy) + 1):
		var y: int = cy + dy
		var rowbase: int = y * SW + cx
		var dy2: int = dy * dy
		var ho: int = int(sqrt(float(ro2 - dy2)))                       # half width of the outer circle
		var hi: int = int(sqrt(float(ri2 - dy2))) if dy2 <= ri2 else -1  # half width of the hole (done earlier)
		for seg in 2:
			var a: int = -ho
			var b: int = ho
			if hi >= 0:
				if seg == 0:
					b = -hi - 1
				else:
					a = hi + 1
			elif seg == 1:
				break
			a = maxi(a, 1 - cx)
			b = mini(b, SW - 2 - cx)
			for dx in range(a, b + 1):
				var j: int = rowbase + dx
				var v: int = _grid[j]
				var t: int = v & ID_MASK
				if t == BORDER or _blast_proof[v] == 1:
					continue                    # TNT / C4 / gas pops: only blast-proof materials survive
				var rr: int = _rnd[(center + j) & 0xFFFF]
				var d2: int = dx * dx + dy2
				if t == EMPTY:
					if (rr >> 8) % 100 < 60 - 40 * d2 / mr2:
						_put(j, _make(FIRE, rr))    # fireball: dense in the core, thin at the rim
					continue
				if _boom[v] == 1:
					_ignite_cell(j, rr)         # other explosives go off (TNT merges or starts a blast)
					continue
				if (rr >> 8) % 100 < 95 - 50 * d2 / mr2:
					# destroyed: the closer to the core, the more of it is gone
					if (rr >> 16) % 100 < 45:
						_put(j, _make(FIRE, rr))
					else:
						_put(j, 0)
					continue
				# survivors that are loose (sand, water, lava...) are thrown outward
				var kind: int = _kind_of[v]
				if kind == KIND_POWDER or kind == KIND_LIQUID or kind == KIND_LAVA:
					var k: float = float(2 + (rr >> 20) % 7) / maxf(sqrt(float(d2)), 1.0)
					var tx: int = cx + dx + roundi(float(dx) * k)
					var ty: int = y + roundi(float(dy) * k)
					if tx >= 1 and tx <= SW - 2 and ty >= 1 and ty <= SH - 2:
						var tj: int = ty * SW + tx
						if _grid[tj] == 0:
							_swap(j, tj)

	# wake every chunk the blast (and the debris it throws) can have touched
	var x0: int = maxi(cx - r_out - 8, 1) - 1
	var x1: int = mini(cx + r_out + 8, SW - 2) - 1
	var y0: int = maxi(cy - r_out - 8, 1) - 1
	var y1: int = mini(cy + r_out + 8, SH - 2) - 1
	for chy in range(y0 >> 4, (y1 >> 4) + 1):
		for chx in range(x0 >> 4, (x1 >> 4) + 1):
			_changed[chy * CHUNKS_X + chx] = 1


## Lava reacts with one random neighbour. Returns true if the lava cell turned to stone.
func _lava_react(i: int, r: int) -> bool:
	var n: int = i + _offs4[(r >> 4) & 3]
	var nv: int = _grid[n]
	if (nv & ID_MASK) == WATER:
		_put(n, _make(STEAM, r))
		_put(i, _make(STONE, r))
		_moved[n] = 1
		return true
	elif (nv & ID_MASK) == SAND:
		if (r >> 8) % 100 < 8:
			_put(n, _make(GLASS, r))      # lava melts sand into glass
			_moved[n] = 1
	elif _ignite[nv] > 0:
		_ignite_cell(n, r)
	return false


## Salt next to water dissolves (the salt cell becomes water). True = the cell changed.
func _salt_react(i: int, r: int) -> bool:
	var n: int = i + _offs4[(r >> 4) & 3]
	if (_grid[n] & ID_MASK) != WATER:
		return false
	if (r >> 8) % 100 >= 15:
		return false
	_put(i, _make(WATER, r))
	_moved[i] = 1
	return true


## Concrete next to water slowly sets into stone.
## 0: no water nearby, 1: water nearby but it has not set yet, 2: it set (the cell became stone).
func _concrete_react(i: int, r: int) -> int:
	var wet: bool = false
	for k in 4:
		if (_grid[i + _offs4[k]] & ID_MASK) == WATER:
			wet = true
			break
	if not wet:
		return 0
	if (r >> 8) % 100 >= 8:
		return 1
	_put(i, _make(STONE, r))
	_moved[i] = 1
	return 2


## A seed that rests on dirt or mud and touches water sprouts into a plant.
## 0: not planted or no water yet, 1: planted and wet but not sprouted yet, 2: it sprouted.
func _seed_react(i: int, r: int) -> int:
	var ground: int = _grid[i + SW] & ID_MASK
	if ground != DIRT and ground != MUD:
		return 0
	var wet: bool = false
	for k in 4:
		if (_grid[i + _offs4[k]] & ID_MASK) == WATER:
			wet = true
			break
	if not wet:
		return 0
	if (r >> 8) % 100 >= 10:
		return 1
	_put(i, _make(PLANT, r))
	_moved[i] = 1
	return 2


## Rust spreads into adjacent metal while it is touching water. True = keep awake.
func _rust_react(i: int, r: int) -> bool:
	var wet: bool = false
	var metal: int = -1
	for k in 4:
		var n: int = i + _offs4[k]
		var t: int = _grid[n] & ID_MASK
		if t == WATER:
			wet = true
		elif t == METAL:
			metal = n
	if not wet or metal < 0:
		return false
	if (r >> 8) % 100 < 4:
		_put(metal, _make(RUST, r))   # the metal crumbles into rust powder
		_moved[metal] = 1
	return true


## Void erases one random neighbour per tick (everything except the map border and bedrock).
## True = it erased something, so the chunk stays awake.
func _void(i: int, r: int) -> bool:
	var n: int = i + _offs4[(r >> 4) & 3]
	var t: int = _grid[n] & ID_MASK
	if t == EMPTY or t == BORDER or t == VOID or t == BEDROCK:
		return false
	_put(n, 0)
	_moved[n] = 1
	return true


## A spring slowly pours water into the empty cell below it (or beside it when blocked).
func _spring(i: int, r: int) -> void:
	if (r >> 8) % 100 >= 40:
		return
	var below: int = i + SW
	if _grid[below] == 0:
		_put(below, _make(WATER, r))
		_moved[below] = 1
		return
	var side: int = i + (((r >> 1) & 1) * 2 - 1)
	if _grid[side] == 0:
		_put(side, _make(WATER, r))
		_moved[side] = 1


## Every source cell pushes one new cell of its material into an empty neighbour in
## SOURCE_RATE percent of the ticks. Runs on one thread after all chunks finished (like the
## blasts), so it may touch any cell. Markers that are gone are dropped from the work list.
@warning_ignore("integer_division")
func _run_sources() -> void:
	var count: int = _source_cells.size()
	if count == 0:
		return
	var off: int = randi() & 0xFFFF
	var keep: int = 0
	for k in count:
		var i: int = _source_cells[k]
		if (_grid[i] & ID_MASK) != BORDER or _src[i] == 0:
			_listed[i] = 0       # erased; undo brings it back through _rebuild_sources
			continue
		_source_cells[keep] = i
		keep += 1
		var r: int = _rnd[(off + i) & 0xFFFF]
		if (r >> 8) % 100 >= SOURCE_RATE:
			continue
		var first: int = (r >> 4) & 3
		for d in 4:
			var n: int = i + _offs4[(first + d) & 3]
			if _grid[n] == 0:
				_put(n, _make(_src[i], r))
				var nx: int = n % SW - 1
				var ny: int = n / SW - 1
				_changed[(ny >> 4) * CHUNKS_X + (nx >> 4)] = 1
				_dirty = true
				break
	_source_cells.resize(keep)


func _fire(i: int, r: int) -> void:
	var chance: int = (r >> 8) % 100
	var n: int = i + _offs4[(r >> 4) & 3]
	var nv: int = _grid[n]
	var ic: int = _ignite[nv]
	if ic > 0:
		if chance < ic:
			_ignite_cell(n, r)
	elif (nv & ID_MASK) == WATER:
		_put(n, _make(STEAM, r))
		_put(i, 0)
		_moved[n] = 1
		return
	var life: int = (r >> 16) % 100
	if life < 5:
		if (r >> 20) % 5 == 0:
			_put(i, _make(SMOKE, r))   # some dying flames leave a puff of smoke
		else:
			_put(i, 0)
		return
	if life < 30:
		_put(i, _make(FIRE, r))   # flicker: new shade
	var up: int = i - SW
	if _grid[up] == 0 and chance < 10:
		_swap(i, up)


func _gas(i: int, r: int) -> void:
	var chance: int = (r >> 8) % 1000
	var gid: int = _grid[i] & ID_MASK
	if gid == STEAM:
		if chance < 3:
			_put(i, _make(WATER, r))   # condenses
			return
		if chance < 5:
			_put(i, 0)                 # dissipates
			return
	elif gid == SMOKE:
		if chance < 15:
			_put(i, 0)                 # smoke fades quickly
			return
	elif chance < 1:
		_put(i, 0)                     # every other gas thins out very slowly
		return
	var up: int = i - SW
	if _rise[_grid[up]] == 1 and chance > 150:
		_swap(i, up)
		return
	var d: int = ((r >> 1) & 1) * 2 - 1
	if _grid[i + d] == 0:
		_swap(i, i + d)
	elif _grid[i - d] == 0:
		_swap(i, i - d)


## 0: nothing to dissolve nearby, 1: something is nearby but nothing happened,
## 2: the acid dissolved its neighbour and was used up.
func _acid_react(i: int, r: int) -> int:
	var n: int = i + _offs4[(r >> 4) & 3]
	if _dissolvable[_grid[n]] == 0:
		return 0
	if (r >> 8) % 100 >= 20:
		return 1
	_put(n, 0)
	_moved[n] = 1
	if (r >> 16) % 100 < 50:
		_put(i, 0)
		return 2
	return 1


## Plants spread through adjacent water (and sprout upward from it). True = keep awake.
func _plant(i: int, r: int) -> bool:
	var awake: bool = false
	for k in 4:
		var n: int = i + _offs4[k]
		if (_grid[n] & ID_MASK) == WATER:
			awake = true
			if (r >> (8 + k * 4)) % 100 < 2:
				_put(n, _make(PLANT, r))
				_moved[n] = 1
				break
	if awake:
		var up: int = i - SW
		if _grid[up] == 0 and (r >> 16) % 1000 < 3:
			_put(up, _make(PLANT, r))
			_moved[up] = 1
	return awake


## Ice melts next to fire/lava and slowly freezes adjacent water. True = keep awake.
func _ice(i: int, r: int) -> bool:
	var awake: bool = false
	for k in 4:
		var n: int = i + _offs4[k]
		var nt: int = _grid[n] & ID_MASK
		if nt == FIRE or nt == LAVA:
			if (r >> 8) % 100 < 25:
				_put(i, _make(WATER, r))
				return true
			awake = true
		elif nt == WATER:
			awake = true
			if (r >> (8 + k * 3)) % 100 < 2:
				_put(n, _make(ICE, r))
				_moved[n] = 1
	return awake
