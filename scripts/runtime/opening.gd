extends RefCounted

## Shared by Match.can_deploy and Build. Opening placements use empty-board control.
static func permits(unit: UnitInfo, tile: HexInfo, controller: int) -> bool:
	if tile.region not in unit.deploy_regions: return false
	if unit.deployment_enemy_side and int(tile.side) != 3 - unit.player: return false
	return controller == unit.player or (controller == 3 - unit.player and unit.has_flag(&"enemy_control_deploy"))

## The menu stores player-one hex IDs. Rotate the symmetric board for the second seat.
static func board_id(id: int, owner: int, tiles: Array[HexInfo]) -> int:
	if id < 0 or id >= tiles.size(): return -1
	return id if owner == 1 else tiles.size() - 1 - id

## Menu, lobby and Match preflight simultaneous placement before changing any live state.
## Pass one owner for a standalone deck or zero for both armies, including cross-seat collisions.
static func valid(units: Array[UnitInfo], tiles: Array[HexInfo], owner := 0) -> bool:
	var occupied := {}
	var heroes := [0, 0, 0]
	for unit in units:
		if unit.opening_hex == -1: continue
		if unit.player not in [1, 2] or (owner != 0 and unit.player != owner): return false
		var id := unit.opening_hex
		if id < 0 or id >= tiles.size() or occupied.has(id): return false
		var tile := tiles[id]
		if not permits(unit, tile, int(tile.side)): return false
		occupied[id] = unit.player
		if unit.type == Enum.type.HERO: heroes[unit.player] += 1
	for seat in [1, 2]:
		if owner != 0 and owner != seat: continue
		if heroes[seat] != 1 or occupied.values().count(seat) != 3: return false
	return true

## Fresh full-catalogue games pick the first eligible hero and two companions per automatic seat.
## Prefer depth two so neither default roster wins initiative just from its region mix.
## Existing deck positions take priority. Both seats use the same relative order.
static func fill(units: Array[UnitInfo], tiles: Array[HexInfo]) -> bool:
	var occupied := {}
	var order: Array[int] = []
	for depth in [2, 3, 4, 1]:
		for tile in tiles:
			if tile.coordinate.x == -depth: order.append(tile.hex_id)
	for unit in units:
		if unit.opening_hex >= 0: occupied[unit.opening_hex] = unit.player
	for seat in [1, 2]:
		if seat in occupied.values(): continue
		for hero in [true, false]:
			for unit in units:
				if unit.player != seat or (unit.type == Enum.type.HERO) != hero: continue
				for index in order:
					var id := board_id(index, seat, tiles)
					var tile := tiles[id]
					if int(tile.side) != seat or occupied.has(id) or not permits(unit, tile, seat): continue
					occupied[id] = seat
					unit.opening_hex = id
					break
				if hero and unit.opening_hex >= 0: break
				if occupied.values().count(seat) == 3: break
	return valid(units, tiles)

## Match compares each side's nearest perpendicular distance to the x = 0 Front.
## Online peers use the same room draw, offline callers supply a fresh coin toss.
static func first(units: Array[UnitInfo], tiles: Array[HexInfo], tie: int) -> int:
	var nearest := [0, 999, 999]
	for unit in units:
		if unit.opening_hex < 0: continue
		var distance := absi(tiles[unit.opening_hex].coordinate.x)
		nearest[unit.player] = mini(nearest[unit.player], distance)
	if nearest[1] == nearest[2]: return tie
	return 1 if nearest[1] > nearest[2] else 2

## Lobby encodes the three relative positions in relay-compatible card strings.
static func encode(deck: Dictionary) -> Array:
	var result := []
	if not deck.get("opening") is Dictionary or not deck.get("units") is Array: return []
	for key in deck.units:
		if not key is String: return []
		var suffix := ""
		if deck.opening.has(key):
			var id: Variant = deck.opening[key]
			if typeof(id) not in [TYPE_INT, TYPE_FLOAT] or id != int(id) or id < 0: return []
			suffix = "--at-%d" % int(id)
		result.append(key + suffix)
	return result

## Offline pickers and network readers rebuild fresh owner-bound cards and reject stale or partial decks.
static func decode(keys: Array, owner: int, tiles: Array[HexInfo]) -> Array[UnitInfo]:
	if keys.size() not in [8, 12, 16]: return []
	var available := {}
	for unit in CardCatalogue.all_units(owner): available[unit.uuid.trim_suffix("-p%d" % owner)] = unit
	var result: Array[UnitInfo] = []
	var heroes := 0
	for entry in keys:
		if not entry is String: return []
		var parts: PackedStringArray = entry.split("--at-")
		if parts.size() > 2 or not available.has(parts[0]): return []
		var unit: UnitInfo = available[parts[0]]
		available.erase(parts[0])
		if parts.size() == 2:
			if not parts[1].is_valid_int(): return []
			unit.opening_hex = board_id(int(parts[1]), owner, tiles)
			if unit.opening_hex < 0: return []
		if unit.type == Enum.type.HERO: heroes += 1
		result.append(unit)
	if heroes != 1 or not valid(result, tiles, owner): return []
	return result
