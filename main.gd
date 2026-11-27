extends Node
## Wires the pieces together. All game logic lives in the child nodes:
## SandWorld (simulation), WorldView (drawing + input), Hud (UI).

@onready var _world: SandWorld = $SandWorld
@onready var _view: WorldView = $WorldView
@onready var _hud: Hud = $Hud

var _stats_timer: float = 0.0


func _ready() -> void:
	get_window().title = "Takween"
	_view.bind_world(_world)

	_hud.material_selected.connect(_view.set_tool_material)
	_hud.tool_selected.connect(_view.set_tool)
	_hud.source_mode_toggled.connect(_view.set_source_mode)
	_hud.brush_changed.connect(_view.set_brush_size)
	_hud.reset_view_requested.connect(_view.reset_view)
	_hud.fullscreen_requested.connect(_toggle_fullscreen)
	_view.brush_wheel.connect(_hud.adjust_brush)

	_hud.speed_changed.connect(_world.set_speed)
	_hud.pause_toggled.connect(_world.set_paused)
	_hud.step_requested.connect(_world.step_once)
	_hud.clear_requested.connect(_world.queue_clear)
	_hud.undo_requested.connect(_world.queue_undo)
	_hud.redo_requested.connect(_world.queue_redo)
	_hud.save_requested.connect(_world.queue_save)
	_hud.load_requested.connect(_world.queue_load)
	_hud.threads_toggled.connect(_world.set_use_threads)
	_world.message.connect(_hud.show_message)

	_hud.sync_state(_view.tool_material, _view.tool, _view.brush_size, _world.speed, _world.paused, _world.use_threads)


func _toggle_fullscreen() -> void:
	var window: Window = get_window()
	if window.mode == Window.MODE_FULLSCREEN or window.mode == Window.MODE_EXCLUSIVE_FULLSCREEN:
		window.mode = Window.MODE_WINDOWED
	else:
		window.mode = Window.MODE_FULLSCREEN


func _process(delta: float) -> void:
	_stats_timer += delta
	if _stats_timer < 0.25:
		return
	_stats_timer = 0.0
	var threads: String = "ON (%d workers)" % _world.workers if _world.use_threads else "OFF"
	_hud.set_stats_text("FPS %d     sim %.1f ms     chunks %d / %d     zoom x%d     threads %s" % [
		Engine.get_frames_per_second(), _world.sim_ms, _world.active_chunks, SandWorld.TOTAL_CHUNKS,
		_view.zoom, threads])
