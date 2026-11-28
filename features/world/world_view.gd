class_name WorldView
extends Control
## Draws the simulation (with zoom and pan) and turns mouse input into editing commands.
## It never touches the grid: it receives the raw grid bytes through SandWorld.frame_ready (a
## shader turns them into colors) and sends commands through SandWorld.queue_*.
##
## Mouse: LMB draws with the selected material, RMB erases, MMB drag pans,
## Ctrl+wheel zooms, wheel changes brush size (via the brush_wheel signal).

signal brush_wheel(direction: int)

enum Tool { BRUSH, LINE, BOX, FILL }

const ZOOM_STEPS: Array[int] = [1, 2, 3, 4, 6, 8, 12]
const DEFAULT_ZOOM: int = 2
const FRAME_WIDTH: float = 1.0   # thickness of the frame around the map, in pixels
const GRID_SHADER: Shader = preload("res://features/world/world_view.gdshader")
const PALETTE_SIZE: int = 256    # entries in the color lookup textures

@export var tool_material: int = MaterialData.Id.SAND
@export var brush_size: int = 4

var tool: Tool = Tool.BRUSH
var zoom: int = DEFAULT_ZOOM
var mouse_inside: bool = false
var mouse_cell: Vector2i = Vector2i.ZERO
var drag_start: Vector2i = Vector2i.ZERO
var drag_material: int = -1          # -1 = not drawing
var source_mode: bool = false        # draw sources (endless emitters) instead of plain material
var drag_source: bool = false        # source mode as it was when the current stroke began

@onready var _canvas: Sprite2D = %Canvas
@onready var _overlay: CursorOverlay = %Overlay

var _world: SandWorld
var _image: Image                 # R8: one grid byte per cell
var _texture: ImageTexture
var _source_image: Image          # R8: material each source cell emits
var _source_texture: ImageTexture
var _material: ShaderMaterial
var _pan: Vector2 = Vector2.ZERO
var _panning: bool = false
var _last_cell: Vector2i = Vector2i.ZERO


func _ready() -> void:
	_image = Image.create_empty(SandWorld.SW, SandWorld.SH, false, Image.FORMAT_R8)
	_texture = ImageTexture.create_from_image(_image)
	_source_image = Image.create_empty(SandWorld.SW, SandWorld.SH, false, Image.FORMAT_R8)
	_source_texture = ImageTexture.create_from_image(_source_image)
	_material = ShaderMaterial.new()
	_material.shader = GRID_SHADER
	_material.set_shader_parameter(&"source_map", _source_texture)
	_canvas.material = _material
	_canvas.texture = _texture
	_canvas.region_rect = Rect2(1, 1, SandWorld.W, SandWorld.H)   # hide the border
	_overlay.view = self
	mouse_entered.connect(func() -> void: mouse_inside = true)
	mouse_exited.connect(func() -> void: mouse_inside = false)
	resized.connect(_on_resized)
	reset_view()


func bind_world(world: SandWorld) -> void:
	_world = world
	_material.set_shader_parameter(&"palette", _make_palette(world.get_cell_palette()))
	_material.set_shader_parameter(&"source_palette", _make_palette(world.get_source_palette()))
	_world.frame_ready.connect(_on_frame_ready)
	_world.sources_ready.connect(_on_sources_ready)


func set_tool_material(id: int) -> void:
	tool_material = id


func set_brush_size(size: int) -> void:
	brush_size = size


func set_tool(value: int) -> void:
	tool = value as Tool


func set_source_mode(enabled: bool) -> void:
	source_mode = enabled


func reset_view() -> void:
	zoom = DEFAULT_ZOOM
	_pan = Vector2.ZERO
	_clamp_pan()
	_apply_view()


## A 256 x 1 RGBA8 lookup texture from packed RGBA bytes.
func _make_palette(rgba: PackedByteArray) -> ImageTexture:
	return ImageTexture.create_from_image(Image.create_from_data(PALETTE_SIZE, 1, false, Image.FORMAT_RGBA8, rgba))


func _on_frame_ready(cells: PackedByteArray) -> void:
	_image.set_data(SandWorld.SW, SandWorld.SH, false, Image.FORMAT_R8, cells)
	_texture.update(_image)


func _on_sources_ready(sources: PackedByteArray) -> void:
	_source_image.set_data(SandWorld.SW, SandWorld.SH, false, Image.FORMAT_R8, sources)
	_source_texture.update(_source_image)


func _process(_delta: float) -> void:
	mouse_cell = _mouse_cell()
	if mouse_inside or drag_material >= 0:
		_overlay.queue_redraw()


# ---------------------------------------------------------------- view

func _apply_view() -> void:
	_canvas.scale = Vector2(zoom, zoom)
	_canvas.position = _pan
	queue_redraw()


## When the map is smaller than the view it is centered, otherwise it can be panned within its edges.
func _clamp_pan() -> void:
	var free: Vector2 = size - Vector2(SandWorld.W, SandWorld.H) * float(zoom)
	_pan.x = free.x * 0.5 if free.x >= 0.0 else clampf(_pan.x, free.x, 0.0)
	_pan.y = free.y * 0.5 if free.y >= 0.0 else clampf(_pan.y, free.y, 0.0)


func _on_resized() -> void:
	_clamp_pan()
	_apply_view()


## Thin frame around the map so its edge is visible against the dark background.
func _draw() -> void:
	var map_rect := Rect2(_pan, Vector2(SandWorld.W, SandWorld.H) * float(zoom))
	draw_rect(map_rect.grow(FRAME_WIDTH * 0.5), Color(0.46, 0.31, 0.18, 1.0), false, FRAME_WIDTH)


func _zoom_step(direction: int) -> void:
	var index: int = ZOOM_STEPS.find(zoom)
	var new_index: int = clampi(index + direction, 0, ZOOM_STEPS.size() - 1)
	if new_index == index:
		return
	var cell_under_mouse: Vector2 = _canvas.get_local_mouse_position()
	zoom = ZOOM_STEPS[new_index]
	_pan = get_local_mouse_position() - cell_under_mouse * float(zoom)   # zoom around the cursor
	_clamp_pan()
	_apply_view()


func _mouse_cell() -> Vector2i:
	return Vector2i(_canvas.get_local_mouse_position().floor())


# ---------------------------------------------------------------- input

# Only presses on the map arrive here: the HUD panels sit on top and take their own clicks.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed:
			match event.button_index:
				MOUSE_BUTTON_LEFT:
					_begin_draw(tool_material)
				MOUSE_BUTTON_RIGHT:
					_begin_draw(MaterialData.Id.EMPTY)
				MOUSE_BUTTON_MIDDLE:
					_panning = true
				MOUSE_BUTTON_WHEEL_UP:
					_wheel(1, event.ctrl_pressed)
				MOUSE_BUTTON_WHEEL_DOWN:
					_wheel(-1, event.ctrl_pressed)
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = false
	elif event is InputEventMouseMotion and _panning:
		_pan += event.relative
		_clamp_pan()
		_apply_view()


# Releases are read globally so letting go outside the map still finishes the stroke.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed and drag_material >= 0:
		if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
			_finish_draw()


func _wheel(direction: int, ctrl: bool) -> void:
	if ctrl:
		_zoom_step(direction)
	else:
		brush_wheel.emit(direction)


func _physics_process(_delta: float) -> void:
	if drag_material >= 0 and tool == Tool.BRUSH:
		var cell: Vector2i = _mouse_cell()
		_world.queue_stroke(_last_cell, cell, drag_material, brush_size, drag_source)
		_last_cell = cell


func _begin_draw(material_id: int) -> void:
	_world.queue_snapshot()          # one undo step per gesture
	var cell: Vector2i = _mouse_cell()
	drag_source = source_mode and material_id != MaterialData.Id.EMPTY   # RMB always erases
	match tool:
		Tool.BRUSH:
			drag_material = material_id
			_last_cell = cell
			_world.queue_stroke(cell, cell, material_id, brush_size, drag_source)
		Tool.LINE, Tool.BOX:
			drag_material = material_id
			drag_start = cell
		Tool.FILL:
			_world.queue_fill(cell, material_id, drag_source)


func _finish_draw() -> void:
	var cell: Vector2i = _mouse_cell()
	match tool:
		Tool.LINE:
			_world.queue_stroke(drag_start, cell, drag_material, brush_size, drag_source)
		Tool.BOX:
			_world.queue_rect(drag_start, cell, drag_material, not Input.is_key_pressed(KEY_SHIFT), drag_source)
	drag_material = -1
