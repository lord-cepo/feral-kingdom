## Build preview. The editor owns card choices and rechecks every click.
extends Control

signal picked(id: int)
var tiles := RegionMap.layout()
var legal: Array[int] = []
var markers := {}
var hovered := -1

## ArmyMenu supplies a fresh preview for the selected card without touching Match.
func preview(options: Array[int], portraits: Dictionary) -> void:
	legal = options
	markers = portraits
	hovered = -1
	queue_redraw()

## Resize the flat-top axial grid to the available inspector width and height.
func _radius() -> float:
	return minf(size.x / 14.5, size.y / 12.5)

## Rendering and hit testing use the same centers, including the missing central hex.
func _center(tile: HexInfo) -> Vector2:
	var p := tile.coordinate
	return size * 0.5 + _radius() * Vector2(1.5 * p.x, sqrt(3.0) * (p.y + p.x * 0.5))

## Draw printed sides, gold legal outlines and the three selected portraits.
func _draw() -> void:
	for tile in tiles:
		var id := tile.hex_id
		var center := _center(tile)
		var r := _radius() * 0.93
		var points := PackedVector2Array()
		for i in 6: points.append(center + Vector2.RIGHT.rotated(i * TAU / 6) * r)
		var color := Color("555f67")
		if tile.side == Enum.side.P1: color = Color("983e38") if tile.region == Enum.region.STARTING else Color("be6557")
		if tile.side == Enum.side.P2: color = Color("244276") if tile.region == Enum.region.STARTING else Color("4878ab")
		if id not in legal and not markers.has(id): color = color.darkened(0.52)
		draw_colored_polygon(points, color.lightened(0.3) if hovered == id else color)
		if id in legal or markers.has(id):
			points.append(points[0])
			draw_polyline(points, Color("ffe198") if id in legal else Color.WHITE, 2.0, true)
		if markers.has(id):
			draw_circle(center, r * 0.77, Color("f6e4bf"))
			if markers[id] != null:
				draw_texture_rect(markers[id], Rect2(center - Vector2.ONE * r * 0.7, Vector2.ONE * r * 1.4), false)

## Pointer movement previews a legal tile. Only a left press submits its identity.
func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse: return
	hovered = -1
	for id in legal:
		var delta: Vector2 = (event.position - _center(tiles[id])).abs()
		var r := _radius() * 0.93
		if delta.y <= r * sqrt(3.0) / 2 and delta.x + delta.y / sqrt(3.0) <= r:
			hovered = id
			break
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if hovered >= 0 else CURSOR_ARROW
	queue_redraw()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and hovered >= 0:
		picked.emit(hovered)
