class_name SimTables
extends RefCounted
## Lookup tables derived from the MaterialLibrary. Built once and read-only afterwards,
## so simulation threads can share them freely. All tables are indexed by the full
## cell byte: (material id) | (shade << MaterialData.ID_BITS).

const RND_SIZE: int = 65536
const ID_COUNT: int = MaterialData.ID_MASK + 1   # number of possible material ids (128)

var col: PackedInt32Array = PackedInt32Array()          # cell byte -> RGBA8 packed into an int32
var kind_of: PackedByteArray = PackedByteArray()        # cell byte -> MaterialData.Kind
var rise: PackedByteArray = PackedByteArray()           # 1 if a gas may swap upward into this cell
var enter: PackedByteArray = PackedByteArray()          # [(my id << 8) | target byte] -> 1 if I may move into it
var solid_brush: PackedByteArray = PackedByteArray()    # material id -> 1 if the brush fills solid
var ignite: PackedByteArray = PackedByteArray()         # cell byte -> % chance fire/lava ignites it
var boom: PackedByteArray = PackedByteArray()           # cell byte -> 1 if it explodes when ignited
var dissolvable: PackedByteArray = PackedByteArray()    # cell byte -> 1 if acid eats it
var blast_proof: PackedByteArray = PackedByteArray()    # cell byte -> 1 if explosions leave it alone
var rnd: PackedInt32Array = PackedInt32Array()          # random numbers, replaces randi() in hot loops
var src_col: PackedInt32Array = PackedInt32Array()      # [(material id << 1) | checker parity] -> RGBA8 of a source marker cell


func _init(library: MaterialLibrary) -> void:
	col.resize(256)
	kind_of.resize(256)
	kind_of.fill(0)
	rise.resize(256)
	rise.fill(0)
	enter.resize(ID_COUNT * 256)
	enter.fill(0)
	solid_brush.resize(ID_COUNT)
	solid_brush.fill(0)
	ignite.resize(256)
	ignite.fill(0)
	boom.resize(256)
	boom.fill(0)
	dissolvable.resize(256)
	dissolvable.fill(0)
	blast_proof.resize(256)
	blast_proof.fill(0)
	rnd.resize(RND_SIZE)
	for i in RND_SIZE:
		rnd[i] = randi() & 0x3FFFFFFF
	src_col.resize(ID_COUNT * 2)
	src_col.fill(_pack(Color.MAGENTA))

	var by_id: Dictionary[int, MaterialData] = {}
	for data in library.materials:
		by_id[data.id] = data
		solid_brush[data.id] = 1 if data.solid_brush else 0
		# A source is drawn as a checkerboard of a light and a dark tone of its material.
		var sid: int = data.id
		var base: Color = data.color_for_shade(0.5)
		src_col[sid << 1] = _pack(base.lightened(0.45))
		src_col[(sid << 1) | 1] = _pack(base.darkened(0.3))

	for v in 256:
		if (v & MaterialData.ID_MASK) == MaterialData.BORDER_ID:
			col[v] = _pack(Color(0.3, 0.3, 0.34))
			continue
		var cell_data: MaterialData = by_id.get(v & MaterialData.ID_MASK)
		if cell_data == null:
			col[v] = _pack(Color.MAGENTA)
			continue
		col[v] = _pack(cell_data.color_for_shade(float(v >> MaterialData.ID_BITS) / float(MaterialData.SHADE_MAX)))
		kind_of[v] = cell_data.kind
		ignite[v] = cell_data.ignite_chance
		boom[v] = 1 if cell_data.explosive else 0
		dissolvable[v] = 1 if cell_data.dissolvable else 0
		blast_proof[v] = 1 if cell_data.blast_proof else 0
		if cell_data.movable and cell_data.kind != MaterialData.Kind.GAS:
			rise[v] = 1

	# Powders, liquids and lava move by density: they may enter any movable, lighter cell.
	for mover in library.materials:
		if mover.kind != MaterialData.Kind.POWDER and mover.kind != MaterialData.Kind.LIQUID \
				and mover.kind != MaterialData.Kind.LAVA and mover.kind != MaterialData.Kind.ACID:
			continue
		for v in 256:
			var target: MaterialData = by_id.get(v & MaterialData.ID_MASK)
			if target != null and target.movable and target.density < mover.density:
				enter[(mover.id << 8) | v] = 1


## RGBA bytes in memory order (R, G, B, A) as a little-endian signed int32.
static func _pack(c: Color) -> int:
	var val: int = int(c.r * 255.0) | (int(c.g * 255.0) << 8) | (int(c.b * 255.0) << 16) | (255 << 24)
	if val >= 0x80000000:
		val -= 0x100000000
	return val
