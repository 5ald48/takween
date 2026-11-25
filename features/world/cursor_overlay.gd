class_name CursorOverlay
extends Node2D
## Draws the brush outline and the line/box preview on top of the map.
## It is a child of the (scaled) map sprite, so everything is drawn in cell coordinates.

var view: WorldView

## Per-material brush outline colors (RGB only; alpha from constants above).
const BRUSH_COLORS: Array[Color] = [
	Color(0.06, 0.06, 0.09),   # EMPTY
	Color(0.86, 0.74, 0.42),   # SAND
	Color(0.20, 0.45, 0.90),   # WATER
	Color(0.45, 0.45, 0.50),   # STONE
	Color(0.45, 0.28, 0.12),   # WOOD
	Color(1.00, 0.20, 0.05),   # FIRE
	Color(0.28, 0.20, 0.10),   # OIL
	Color(0.80, 0.85, 0.90),   # STEAM
	Color(0.90, 0.25, 0.00),   # LAVA
]

const OUTLINE: Color = Color(1, 1, 1, 0.9)
const PREVIEW: Color = Color(1, 1, 1, 0.25)


func _draw() -> void:
	if view == null or not (view.mouse_inside or view.drag_material >= 0):
		return
	var center: Vector2 = Vector2(view.mouse_cell) + Vector2(0.5, 0.5)
	var drawing: bool = view.drag_material >= 0
	match view.tool:
		WorldView.Tool.BRUSH:
			var material_id: int = maxi(mini(view.tool_material, 8), 1)
			var c: Color = BRUSH_COLORS[material_id]
			draw_arc(center, float(view.brush_size) + 0.5, 0.0, TAU, 48, c, -1.0)
		WorldView.Tool.LINE:
			if drawing:
				var start: Vector2 = Vector2(view.drag_start) + Vector2(0.5, 0.5)
				draw_line(start, center, PREVIEW, float(view.brush_size) * 2.0 + 1.0)
				draw_line(start, center, OUTLINE, -1.0)
			draw_arc(center, float(view.brush_size) + 0.5, 0.0, TAU, 48, OUTLINE, -1.0)
		WorldView.Tool.BOX:
			if drawing:
				var top_left: Vector2 = Vector2(mini(view.drag_start.x, view.mouse_cell.x), mini(view.drag_start.y, view.mouse_cell.y))
				var bottom_right: Vector2 = Vector2(maxi(view.drag_start.x, view.mouse_cell.x), maxi(view.drag_start.y, view.mouse_cell.y)) + Vector2.ONE
				draw_rect(Rect2(top_left, bottom_right - top_left), OUTLINE, false, -1.0)
			else:
				draw_rect(Rect2(Vector2(view.mouse_cell), Vector2.ONE), OUTLINE, false, -1.0)
		WorldView.Tool.FILL:
			draw_rect(Rect2(Vector2(view.mouse_cell), Vector2.ONE), OUTLINE, false, -1.0)
