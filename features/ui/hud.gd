class_name Hud
extends CanvasLayer
## Toolbar and status bar. It only emits signals and shows what it is told:
## it does not know about the simulation.

signal material_selected(id: int)
signal tool_selected(tool: int)
signal source_mode_toggled(enabled: bool)
signal brush_changed(size: int)
signal speed_changed(speed: float)
signal pause_toggled(paused: bool)
signal step_requested
signal clear_requested
signal undo_requested
signal redo_requested
signal save_requested(slot: int)
signal load_requested(slot: int)
signal threads_toggled(enabled: bool)
signal reset_view_requested
signal fullscreen_requested

const TOOL_NAMES: Array[String] = ["Brush", "Line", "Box", "Fill"]
const TOOL_KEYS: Array[int] = [KEY_B, KEY_L, KEY_R, KEY_G]
const TOOL_TIPS: Array[String] = [
	"Brush (B): paint a circle",
	"Line (L): drag to draw a line",
	"Box (R): drag a rectangle, hold Shift for outline only",
	"Fill (G): flood-fill the connected region",
]
const SLOT_COUNT: int = 3
const SWATCH_SIZE: int = 20
const SWATCH_BORDER: int = 2
const GRABBER_SIZE: int = 18
const GRABBER_BORDER: int = 3
const SCROLL_GAP: int = 10
const CATEGORY_NAMES: Array[String] = ["POWDERS", "LIQUIDS", "GASES AND FIRE", "SOLIDS AND OTHER"]
const HELP_SHOW: String = "Show controls  (H)"
const HELP_HIDE: String = "Hide controls  (H)"

@export var library: MaterialLibrary

@onready var _material_sections: VBoxContainer = %MaterialSections
@onready var _tool_row: HBoxContainer = %ToolRow
@onready var _brush_label: Label = %BrushLabel
@onready var _brush_slider: HSlider = %BrushSlider
@onready var _speed_label: Label = %SpeedLabel
@onready var _speed_slider: HSlider = %SpeedSlider
@onready var _undo_button: Button = %UndoButton
@onready var _redo_button: Button = %RedoButton
@onready var _step_button: Button = %StepButton
@onready var _pause_button: Button = %PauseButton
@onready var _clear_button: Button = %ClearButton
@onready var _slot_option: OptionButton = %SlotOption
@onready var _save_button: Button = %SaveButton
@onready var _load_button: Button = %LoadButton
@onready var _threads_check: CheckBox = %ThreadsCheck
@onready var _stats_check: CheckBox = %StatsCheck
@onready var _fullscreen_button: Button = %FullscreenButton
@onready var _stats_bar: PanelContainer = %StatsBar
@onready var _stats_label: Label = %StatsLabel
@onready var _toast: PanelContainer = %Toast
@onready var _toast_label: Label = %ToastLabel
@onready var _paused_chip: Label = %PausedChip
@onready var _current_swatch: Panel = %CurrentSwatch
@onready var _current_name: Label = %CurrentName
@onready var _current_info: Label = %CurrentInfo
@onready var _help_toggle: Button = %HelpToggle
@onready var _help: RichTextLabel = %Help
@onready var _reaction_list: VBoxContainer = %ReactionList
@onready var _reaction_title: Label = %ReactionTitle
@onready var _reaction_picker: VBoxContainer = %ReactionMaterialSections
@onready var _scroll: ScrollContainer = $SidePanel/Margin/Scroll

var _material_group: ButtonGroup = ButtonGroup.new()
var _tool_group: ButtonGroup = ButtonGroup.new()
var _material_buttons: Array[Button] = []
var _material_ids: Array[int] = []
var _material_data: Dictionary[int, MaterialData] = {}
var _tool_buttons: Array[Button] = []
var _toast_tween: Tween
var _swatch_style: StyleBoxFlat = StyleBoxFlat.new()
var _chip_textures: Dictionary[int, ImageTexture] = {}
var _reaction_group: ButtonGroup = ButtonGroup.new()
var _by_id: Dictionary[int, MaterialData] = {}
var _reactions: Array[ReactionCatalog.Reaction] = []

var _cur_material: int = 0
var _cur_tool: int = 0
var _cur_brush: int = 4
var _source_mode: bool = false
var _source_button: Button


func _ready() -> void:
	_pad_scroll_content()
	_swatch_style.set_corner_radius_all(0)
	_swatch_style.set_border_width_all(3)
	_current_swatch.add_theme_stylebox_override("panel", _swatch_style)

	_style_slider_grabber(_brush_slider)
	_style_slider_grabber(_speed_slider)
	_build_material_buttons()
	_build_tool_buttons()
	_build_reaction_data()
	_build_reaction_picker()
	for slot in SLOT_COUNT:
		_slot_option.add_item("Slot %d" % (slot + 1))

	_brush_slider.value_changed.connect(_on_brush_slider_value_changed)
	_speed_slider.value_changed.connect(_on_speed_slider_value_changed)
	_pause_button.toggled.connect(_on_pause_button_toggled)
	_step_button.pressed.connect(step_requested.emit)
	_clear_button.pressed.connect(clear_requested.emit)
	_undo_button.pressed.connect(undo_requested.emit)
	_redo_button.pressed.connect(redo_requested.emit)
	_save_button.pressed.connect(func() -> void: save_requested.emit(_slot()))
	_load_button.pressed.connect(func() -> void: load_requested.emit(_slot()))
	_threads_check.toggled.connect(threads_toggled.emit)
	_stats_check.toggled.connect(_stats_bar.set_visible)
	_fullscreen_button.pressed.connect(fullscreen_requested.emit)
	_help_toggle.pressed.connect(_toggle_help)


## Show the given state without emitting signals (used once at startup).
func sync_state(material_id: int, tool: int, brush: int, speed: float, paused: bool, threads: bool) -> void:
	_cur_material = material_id
	_cur_tool = tool
	_cur_brush = brush
	var index: int = _material_ids.find(material_id)
	if index >= 0:
		_material_buttons[index].set_pressed_no_signal(true)
	_tool_buttons[tool].set_pressed_no_signal(true)
	_brush_slider.set_value_no_signal(brush)
	_brush_label.text = "Brush size   %d" % brush
	_speed_slider.set_value_no_signal(speed)
	_speed_label.text = "Speed   %.2fx" % speed
	_pause_button.set_pressed_no_signal(paused)
	_pause_button.text = "Play" if paused else "Pause"
	_paused_chip.visible = paused
	_step_button.disabled = not paused
	_threads_check.set_pressed_no_signal(threads)
	_refresh_current()


## Called by the mouse wheel on the map: bigger on scroll up, smaller on scroll down.
## The slider clamps to its own min/max and emits value_changed, which updates the label and the brush.
func adjust_brush(direction: int) -> void:
	_brush_slider.value += float(direction) * maxf(_brush_slider.step, 1.0)


func set_stats_text(text: String) -> void:
	_stats_label.text = text


func show_message(text: String) -> void:
	_toast_label.text = text
	_toast.modulate.a = 0.0
	_toast.show()
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast, "modulate:a", 1.0, 0.12)
	_toast_tween.tween_interval(1.8)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.5)
	_toast_tween.tween_callback(_toast.hide)


func _slot() -> int:
	return _slot_option.selected + 1


func _category_of(kind: MaterialData.Kind) -> int:
	match kind:
		MaterialData.Kind.POWDER:
			return 0
		MaterialData.Kind.LIQUID, MaterialData.Kind.LAVA, MaterialData.Kind.ACID:
			return 1
		MaterialData.Kind.GAS, MaterialData.Kind.FIRE:
			return 2
		_:
			return 3


## Creates the four category sections (header + 2-column grid) under `parent`.
## Returns the grids, indexed like CATEGORY_NAMES. Used by the Draw tab and the Reactions tab.
func _build_category_grids(parent: VBoxContainer) -> Array[GridContainer]:
	var grids: Array[GridContainer] = []
	for category in CATEGORY_NAMES:
		var section := VBoxContainer.new()
		section.add_theme_constant_override("separation", 4)
		var header := Label.new()
		header.text = category
		header.theme_type_variation = &"HeaderLabel"
		section.add_child(header)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 5)
		grid.add_theme_constant_override("v_separation", 5)
		section.add_child(grid)
		parent.add_child(section)
		grids.append(grid)
	return grids


## Hides the sections that ended up with no material.
func _hide_empty_sections(grids: Array[GridContainer]) -> void:
	for grid in grids:
		grid.get_parent().visible = grid.get_child_count() > 0


## One material button (swatch + name), identical in the Draw and Reactions tabs.
func _make_material_button(data: MaterialData, group: ButtonGroup) -> Button:
	var button := Button.new()
	button.toggle_mode = true
	button.button_group = group
	button.focus_mode = Control.FOCUS_NONE
	button.icon = _swatch(data)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.custom_minimum_size = Vector2(120, 34)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 14)
	return button


func _build_material_buttons() -> void:
	var grids: Array[GridContainer] = _build_category_grids(_material_sections)

	# Buttons are created in library order so the 1-9 hotkeys keep their meaning,
	# but each one is placed in the grid of its category.
	for data: MaterialData in library.materials:
		if not data.paintable:
			continue
		_material_data[data.id] = data
		var slot: int = _material_buttons.size()
		var button: Button = _make_material_button(data, _material_group)
		if slot < 9:
			button.text = "%d  %s" % [slot + 1, data.display_name]
			button.tooltip_text = "%s  (press %d)" % [data.display_name, slot + 1]
		else:
			button.text = data.display_name
			button.tooltip_text = data.display_name
		button.pressed.connect(_on_material_button_pressed.bind(data.id))
		grids[_category_of(data.kind)].add_child(button)
		_material_buttons.append(button)
		_material_ids.append(data.id)

	_hide_empty_sections(grids)


func _build_tool_buttons() -> void:
	for t in TOOL_NAMES.size():
		var button := Button.new()
		button.toggle_mode = true
		button.button_group = _tool_group
		button.focus_mode = Control.FOCUS_NONE
		button.text = TOOL_NAMES[t]
		button.tooltip_text = TOOL_TIPS[t]
		button.custom_minimum_size = Vector2(0, 34)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 14)
		button.pressed.connect(_on_tool_button_pressed.bind(t))
		_tool_row.add_child(button)
		_tool_buttons.append(button)

	# Source mode is not a tool of its own: it changes what every tool creates. Instead of
	# plain material, Brush, Line, Box and Fill then draw sources that emit it forever.
	_source_button = Button.new()
	_source_button.toggle_mode = true
	_source_button.focus_mode = Control.FOCUS_NONE
	_source_button.text = "Source mode"
	_source_button.tooltip_text = "Source mode (E): what you draw becomes an endless source of the selected material. Erase with the right mouse button."
	_source_button.custom_minimum_size = Vector2(0, 34)
	_source_button.theme_type_variation = &"AmberToggle"
	_source_button.add_theme_font_size_override("font_size", 14)
	_source_button.toggled.connect(_on_source_button_toggled)
	var tool_parent: Node = _tool_row.get_parent()
	tool_parent.add_child(_source_button)
	tool_parent.move_child(_source_button, _tool_row.get_index() + 1)


## ScrollContainer's own scrollbar separation has no effect, so the content gets a right margin instead.
## That leaves a gap between the content and the vertical scrollbar.
func _pad_scroll_content() -> void:
	var scroll: ScrollContainer = $SidePanel/Margin/Scroll
	var content: Control = scroll.get_node("VBox")
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", SCROLL_GAP)
	scroll.add_child(pad)
	content.reparent(pad, false)


## Replaces the default see-through round slider handle with a solid, square, opaque one.
func _style_slider_grabber(slider: HSlider) -> void:
	var normal: ImageTexture = _grabber_texture(Color(1.0, 1.0, 1.0, 1.0))
	var highlight: ImageTexture = _grabber_texture(Color(0.85, 1.0, 0.88, 1.0))
	var disabled: ImageTexture = _grabber_texture(Color(0.78, 0.72, 0.58, 1.0))
	slider.add_theme_icon_override("grabber", normal)
	slider.add_theme_icon_override("grabber_highlight", highlight)
	slider.add_theme_icon_override("grabber_disabled", disabled)


## A fully opaque square with a dark brown border, same palette as the swatches.
func _grabber_texture(fill: Color) -> ImageTexture:
	var img: Image = Image.create_empty(GRABBER_SIZE, GRABBER_SIZE, false, Image.FORMAT_RGBA8)
	var edge_color := Color(0.3, 0.19, 0.11, 1.0)
	for y in GRABBER_SIZE:
		for x in GRABBER_SIZE:
			var on_edge: bool = x < GRABBER_BORDER or y < GRABBER_BORDER \
					or x >= GRABBER_SIZE - GRABBER_BORDER or y >= GRABBER_SIZE - GRABBER_BORDER
			img.set_pixel(x, y, edge_color if on_edge else fill)
	return ImageTexture.create_from_image(img)


## A square pixel-art color chip with a dark brown 2px edge, so light materials stay visible on the parchment panel.
func _swatch(data: MaterialData) -> ImageTexture:
	var img: Image = Image.create_empty(SWATCH_SIZE, SWATCH_SIZE, false, Image.FORMAT_RGBA8)
	var last: float = float(SWATCH_SIZE - 1)
	var edge_color := Color(0.3, 0.19, 0.11, 1.0)
	for y in SWATCH_SIZE:
		for x in SWATCH_SIZE:
			var c: Color = data.color_for_shade(float(x) / last)
			var on_edge: bool = x < SWATCH_BORDER or y < SWATCH_BORDER \
					or x >= SWATCH_SIZE - SWATCH_BORDER or y >= SWATCH_SIZE - SWATCH_BORDER
			if on_edge:
				c = c.lerp(edge_color, 0.7)
			c.a = 1.0
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


## Reactions tab, data: every reaction from ReactionCatalog, plus a lookup of all materials by id.
func _build_reaction_data() -> void:
	for data: MaterialData in library.materials:
		_by_id[data.id] = data
	_reactions = ReactionCatalog.build(library)
	_reaction_title.text = "PICK A MATERIAL BELOW"


## Reactions tab, picker: the same material grid as the Draw tab. Clicking one lists its reactions.
func _build_reaction_picker() -> void:
	var grids: Array[GridContainer] = _build_category_grids(_reaction_picker)
	for data: MaterialData in library.materials:
		if not data.paintable:
			continue
		var button: Button = _make_material_button(data, _reaction_group)
		button.text = data.display_name
		button.tooltip_text = "Show the reactions of %s" % data.display_name
		button.pressed.connect(_show_reactions_for.bind(data.id))
		grids[_category_of(data.kind)].add_child(button)
	_hide_empty_sections(grids)


## Lists every reaction where the material takes part (on either side), grouped under headers.
func _show_reactions_for(id: int) -> void:
	var data: MaterialData = _by_id.get(id)
	if data == null:
		return
	_reaction_title.text = "%s  -  REACTIONS" % data.display_name.to_upper()
	for child in _reaction_list.get_children():
		_reaction_list.remove_child(child)
		child.queue_free()

	var current_group: String = ""
	var found: int = 0
	for reaction: ReactionCatalog.Reaction in _reactions:
		if not (reaction.inputs_a.has(id) or reaction.inputs_b.has(id)):
			continue
		if reaction.group != current_group:
			current_group = reaction.group
			var header := Label.new()
			header.text = current_group
			header.theme_type_variation = &"HeaderLabel"
			_reaction_list.add_child(header)
		_reaction_list.add_child(_make_reaction_card(_narrowed_to(reaction, id), _by_id))
		found += 1

	if found == 0:
		var empty := Label.new()
		empty.text = "No reactions: it only moves around and does not react with other materials."
		empty.theme_type_variation = &"MutedLabel"
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_reaction_list.add_child(empty)

	# The picker is long, so bring the result back into view after the layout updates.
	_scroll_to_reactions.call_deferred()


## Some catalog rows list many materials on one side (acid + every dissolvable material).
## For the selected material, keep only it on the side where it appears; the other side stays as is.
func _narrowed_to(reaction: ReactionCatalog.Reaction, id: int) -> ReactionCatalog.Reaction:
	var a: Array[int] = reaction.inputs_a
	var b: Array[int] = reaction.inputs_b
	if a.has(id):
		a = [id]
	if b.has(id):
		b = [id]
	return ReactionCatalog.Reaction.new(reaction.group, a, b, reaction.result, reaction.chance)


func _scroll_to_reactions() -> void:
	await get_tree().process_frame
	_scroll.ensure_control_visible(_reaction_title)


func _make_reaction_card(reaction: ReactionCatalog.Reaction, by_id: Dictionary[int, MaterialData]) -> PanelContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = &"CardPanel"
	card.mouse_filter = Control.MOUSE_FILTER_PASS   # let the mouse wheel scroll the panel
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)

	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 4)
	box.add_child(flow)
	_add_chips(flow, reaction.inputs_a, by_id)
	if not reaction.inputs_b.is_empty():
		var plus := Label.new()
		plus.text = "+"
		flow.add_child(plus)
		_add_chips(flow, reaction.inputs_b, by_id)

	var result := Label.new()
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.add_theme_font_size_override("font_size", 13)
	result.text = reaction.result
	if not reaction.chance.is_empty():
		result.text += "  (%s)" % reaction.chance
	box.add_child(result)
	return card


## A color swatch plus the material name.
func _add_chips(parent: Container, ids: Array[int], by_id: Dictionary[int, MaterialData]) -> void:
	for id in ids:
		var data: MaterialData = by_id.get(id)
		if data == null:
			continue
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 4)
		var icon := TextureRect.new()
		icon.texture = _chip_texture(data)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(icon)
		var name_label := Label.new()
		name_label.text = data.display_name
		name_label.add_theme_font_size_override("font_size", 14)
		chip.add_child(name_label)
		parent.add_child(chip)


func _chip_texture(data: MaterialData) -> ImageTexture:
	if not _chip_textures.has(data.id):
		_chip_textures[data.id] = _swatch(data)
	return _chip_textures[data.id]


func _refresh_current() -> void:
	var data: MaterialData = _material_data.get(_cur_material)
	if data == null:
		return
	var base: Color = data.color_for_shade(0.5)
	_swatch_style.bg_color = base
	_swatch_style.border_color = Color(0.3, 0.19, 0.11, 1.0)
	_current_name.text = data.display_name
	var info: String = TOOL_NAMES[_cur_tool]
	if _cur_tool <= 1:
		info += "  -  size %d" % _cur_brush
	if _source_mode:
		info += "  -  SOURCE"
	_current_info.text = info


func _select_material(id: int) -> void:
	var index: int = _material_ids.find(id)
	if index >= 0:
		_material_buttons[index].set_pressed_no_signal(true)
	_cur_material = id
	_refresh_current()
	material_selected.emit(id)


func _select_tool(tool: int) -> void:
	_tool_buttons[tool].set_pressed_no_signal(true)
	_cur_tool = tool
	_refresh_current()
	tool_selected.emit(tool)


func _toggle_help() -> void:
	_help.visible = not _help.visible
	_help_toggle.text = HELP_HIDE if _help.visible else HELP_SHOW


func _on_material_button_pressed(id: int) -> void:
	_select_material(id)


func _on_tool_button_pressed(tool: int) -> void:
	_select_tool(tool)


func _on_source_button_toggled(pressed: bool) -> void:
	_source_mode = pressed
	_refresh_current()
	source_mode_toggled.emit(pressed)
	show_message("Source mode ON: what you draw flows forever" if pressed else "Source mode OFF")


func _on_brush_slider_value_changed(value: float) -> void:
	_cur_brush = int(value)
	_brush_label.text = "Brush size   %d" % _cur_brush
	_refresh_current()
	brush_changed.emit(_cur_brush)


func _on_speed_slider_value_changed(value: float) -> void:
	_speed_label.text = "Speed   %.2fx" % value
	speed_changed.emit(value)


func _on_pause_button_toggled(pressed: bool) -> void:
	_pause_button.text = "Play" if pressed else "Pause"
	_paused_chip.visible = pressed
	_step_button.disabled = not pressed
	pause_toggled.emit(pressed)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key: int = event.keycode
	if event.ctrl_pressed:
		if key == KEY_Z:
			if event.shift_pressed:
				redo_requested.emit()
			else:
				undo_requested.emit()
		elif key == KEY_Y:
			redo_requested.emit()
		elif key == KEY_S:
			save_requested.emit(_slot())
		elif key == KEY_L:
			load_requested.emit(_slot())
		return

	var index: int = key - KEY_1
	if index >= 0 and index < mini(_material_buttons.size(), 9):
		_select_material(_material_ids[index])
		return
	var tool_index: int = TOOL_KEYS.find(key)
	if tool_index >= 0:
		_select_tool(tool_index)
		return
	match key:
		KEY_SPACE:
			_pause_button.button_pressed = not _pause_button.button_pressed
		KEY_N:
			step_requested.emit()
		KEY_E:
			_source_button.button_pressed = not _source_button.button_pressed
		KEY_C:
			clear_requested.emit()
		KEY_F:
			_stats_check.button_pressed = not _stats_check.button_pressed
		KEY_T:
			_threads_check.button_pressed = not _threads_check.button_pressed
		KEY_H:
			_toggle_help()
		KEY_HOME:
			reset_view_requested.emit()
		KEY_F11:
			fullscreen_requested.emit()
		KEY_BRACKETRIGHT:
			_brush_slider.value += 1.0
		KEY_BRACKETLEFT:
			_brush_slider.value -= 1.0
