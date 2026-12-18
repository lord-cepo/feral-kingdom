class_name RegionMap
extends Node

static var _geometry: Dictionary = {}

const BOARD_X := 4
const BOARD_Y := 3 

## Rebuilds the axial board and assigns every tile its type, home side, and region ID.
## Called by GuerraBoard when Match has no map; type, side, and region ID define control regions.
func _generate_hex_grid() -> void:
	Match.map.assign(layout())

## Build and match setup share this detached board so editing never changes live control.
## All identical layouts reuse the same integer geometry, never live cells or occupants.
static func layout() -> Array[HexInfo]:
	var tiles: Array[HexInfo] = []
	var i: int = 0
	for x in range(-BOARD_X, BOARD_X+1):
		for y in range(-BOARD_Y, BOARD_Y+1):
			if abs(x+y) > 3 or (x==0 and y==0):
				continue
			var kind := _region_kind_for(Vector2i(x, y))
			tiles.append(HexInfo.new(
				i, Vector2i(x, y), 
				kind[0], kind[1], kind[2]
			))
			i += 1
	if _geometry.is_empty():
		_geometry = _build_geometry(tiles)
	for tile in tiles: tile.geometry = _geometry
	return tiles

## layout() builds ID-ordered rings and disks once for the fixed board. Distances
## also serve directional comparisons and single-target membership checks.
static func _build_geometry(tiles: Array[HexInfo]) -> Dictionary:
	var rows := {}
	for origin in tiles:
		var distances := PackedInt32Array()
		var rings: Array = []
		var disks: Array = []
		for tile in tiles:
			var steps := DistanceSelector.hex_distance(origin.coordinate, tile.coordinate)
			distances.append(steps)
			while rings.size() <= steps:
				rings.append([])
				disks.append([])
			rings[steps].append(tile.hex_id)
		for tile in tiles:
			for radius in range(distances[tile.hex_id], disks.size()):
				disks[radius].append(tile.hex_id)
		rows[origin.hex_id] = {"distances": distances, "rings": rings, "disks": disks}
	return rows

## Maps one coordinate to its geographical region metadata; the generator calls this per tile without changing hex IDs.
## After excluding the left starting triangle, all remaining negative-x/positive-y cells form the same six-hex intermediate region.
## Do not restrict that region to x+y <= 0: that splits its triangle into three hexes and misassigns the other three to its neighbor.
static func _region_kind_for(coordinate: Vector2i) -> Array:
	var x := coordinate.x
	var y := coordinate.y
	if x + y < 0 and y > 0: return [Enum.region.STARTING, Enum.side.P1, 0]
	if x < 0 and y > 0: return [Enum.region.INTERMEDIATE, Enum.side.P1, 1]
	if x > 0 and y >= 0: return [Enum.region.INTERMEDIATE, Enum.side.P2, 1]
	if x == 0: return [Enum.region.FRONT, Enum.side.NONE, 0]
	if x > 0 and x + y > 0: return [Enum.region.STARTING, Enum.side.P2, 0]
	if x > 0 and x + y <= 0: return [Enum.region.INTERMEDIATE, Enum.side.P2, 0]
	return [Enum.region.INTERMEDIATE, Enum.side.P1, 0]

func hexes_at_distance(origin: Vector2i, distance: int) -> Array[HexInfo]:
	if distance < 0:
		return []

	return Match.map.filter(
		func(hex: HexInfo) -> bool:
			return hex_distance(origin, hex.coordinate) == distance
	)

func hex_distance(from: Vector2i, to: Vector2i) -> int:
	var delta := to - from
	return maxi(
		maxi(abs(delta.x), abs(delta.y)),
		abs(delta.x + delta.y)
	)
	

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	_generate_hex_grid()


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
