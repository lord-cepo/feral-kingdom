class_name DistanceSelector
extends Selector

var direction := Enum.direction.FROM
var distance: int
var include_inside := false
var center: Selectors.Anchor
var reference: Selectors.Anchor

func _init(value: int = 0, anchor: Selectors.Anchor = Selectors.Anchor.SELF) -> void:
	distance = value
	center = anchor
	reference = Selectors.Anchor.SELF

static func within(radius: int, anchor: Selectors.Anchor = Selectors.Anchor.SELF) -> DistanceSelector:
	var result := DistanceSelector.new(radius, anchor)
	result.include_inside = true
	return result

## Declares the native reference domain for TargetResolver validation; reads bindings only.
func output_kind(_ctx: RuleContext = null) -> int:
	return TargetRef.Kind.HEX

## Checks this definition and domain constraints before selection/payment; returns an error or empty string.
func validate(_ctx: RuleContext = null) -> String:
	return "Distance must be nonnegative." if distance < 0 else ""

## Returns current matching hexes without mutation; phrase execution and availability previews both include live range grants.
func resolve(ctx: RuleContext) -> Array[TargetRef]:
	return _matching_hexes(ctx)

## TargetResolver calls this at commit for one selected hex (or the chosen unit's live hex).
## Uses the same current range, anchor and directional rules as the full picker.
func membership(candidate: TargetRef, ctx: RuleContext) -> Membership:
	if candidate.kind != TargetRef.Kind.HEX or Match.get_hex(candidate.id) == null:
		return Membership.EXCLUDED
	return Membership.EXCLUDED if _matching_hexes(ctx, candidate).is_empty() else Membership.INCLUDED

## Stops the same spatial query at the first candidate accepted by the current verb.
## RulesRunner uses this when it only needs to know whether a command can begin.
func any_native(ctx: RuleContext, accept: Callable) -> Membership:
	return Membership.EXCLUDED if _matching_hexes(ctx, null, accept).is_empty() else Membership.INCLUDED

## Resolves live range and geometry for a picker, a chosen cell, or an existence query.
## Fixed layouts supply ordered IDs. Custom boards fall back to live coordinates.
## When supplied, accept() is a read-only legality check and stops the scan on its first match.
func _matching_hexes(ctx: RuleContext, selected: TargetRef = null, accept: Callable = Callable()) -> Array[TargetRef]:
	var result: Array[TargetRef] = []
	var origin := Selectors.Reference.lookup(center, ctx)
	var origin_tile := Match.get_hex(origin.hex_id()) if origin != null else null
	if origin_tile == null: return result
	var start := origin_tile.coordinate
	var effective_distance := distance
	if ctx != null and ctx.subject != null and ctx.query_verb != null and ctx.subject.kind == TargetRef.Kind.UNIT:
		var actor := Match.get_unit(ctx.subject.id)
		if actor != null:
			var bonus := actor.ability_bonus(ctx.query_verb)
			var action_name: StringName = ctx.query_verb.name
			if action_name in [&"move", &"fly"]:
				effective_distance = actor.effective_action_values(action_name, [distance + bonus.x])[0]
			else:
				effective_distance += bonus.y
				if action_name in [&"fire", &"cannon"]:
					effective_distance = actor.effective_action_values(action_name, [0, effective_distance])[1]
	var directional := direction != Enum.direction.FROM
	var destination_coordinate := Vector2i.ZERO
	var baseline := 0
	var destination_id := -1
	if directional:
		var destination := Selectors.Reference.lookup(reference, ctx)
		var destination_tile := Match.get_hex(destination.hex_id()) if destination != null else null
		if destination_tile == null: return result
		destination_id = destination_tile.hex_id
		destination_coordinate = destination_tile.coordinate
	var geometry := origin_tile.geometry
	var cached := geometry.size() == Match.map.size() and geometry.has(origin_tile.hex_id)
	var ids: Array
	var distances := PackedInt32Array()
	var remaining_steps := PackedInt32Array()
	if effective_distance < 0: return result
	if cached:
		var row: Dictionary = geometry[origin_tile.hex_id]
		distances = row.distances
		if directional:
			remaining_steps = geometry[destination_id].distances
			baseline = distances[destination_id]
		if selected != null:
			ids = [selected.id]
		elif include_inside:
			ids = row.disks[mini(effective_distance, row.disks.size() - 1)]
		elif effective_distance < row.rings.size():
			ids = row.rings[effective_distance]
		else:
			return result
	else:
		if directional: baseline = hex_distance(start, destination_coordinate)
		ids = [selected.id] if selected != null else range(Match.map.size())
	var first_only := accept.is_valid()
	for hex_id: int in ids:
		if not cached or selected != null:
			var tile := Match.map[hex_id]
			if tile == null: continue
			var steps := distances[hex_id] if cached else hex_distance(start, tile.coordinate)
			if steps > effective_distance or (not include_inside and steps != effective_distance): continue
		if directional:
			var remaining := remaining_steps[hex_id] if cached else hex_distance(Match.map[hex_id].coordinate, destination_coordinate)
			if direction == Enum.direction.TOWARDS and remaining >= baseline: continue
			if direction == Enum.direction.AWAY and remaining <= baseline: continue
		var candidate := selected if selected != null else TargetRef.hex(hex_id)
		if first_only:
			if accept.call(candidate): return [candidate]
		else:
			result.append(candidate)
	return result

static func hex_distance(from: Vector2i, to: Vector2i) -> int:
	var delta := to - from
	return maxi(maxi(abs(delta.x), abs(delta.y)), abs(delta.x + delta.y))
