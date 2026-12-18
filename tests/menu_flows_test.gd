## Regression scene for saved army restoration and the match result presentation.
extends Node

const Opening = preload("res://scripts/runtime/opening.gd")

var failures := 0

## Records each failed assertion while allowing both UI paths to be exercised.
func check(condition: bool, message: String) -> void:
	if condition: return
	failures += 1
	push_error(message)

## Runs menu, AI seat and result fixtures without saving a deck or match.
func _ready() -> void:
	_check_opening()
	_check_deck_picker()
	await _check_ai_game()
	await _check_result()
	print("Menu flows: %d failures" % failures)
	get_tree().quit(0 if failures == 0 else 1)

## Check the free setup boundary, legal sides, uniqueness, initiative and both tie outcomes.
func _check_opening() -> void:
	Match.map.assign(RegionMap.layout())
	var units: Array[UnitInfo] = []
	for seat in [1, 2]:
		units.append(CardCatalogue.squirrel_king(seat))
		units.append(CardCatalogue.reed_archer(seat))
		units.append(CardCatalogue.walnut_crab(seat))
	var coords := [Vector2i(-4, 1), Vector2i(-2, 0), Vector2i(-3, 0),
		Vector2i(4, -1), Vector2i(1, 0), Vector2i(3, 0)]
	for tile in Match.map:
		var index := coords.find(tile.coordinate)
		if index >= 0: units[index].opening_hex = tile.hex_id
	var events := []
	var observe := func(event: EffectEvent) -> void: events.append(event.action)
	Match.action_event.connect(observe)
	check(Match.start_local_match(units, 2, 8, 2), "Six legal cards start the game")
	Match.action_event.disconnect(observe)
	check(Match.active_player == 1 and &"deploy" not in events, "Distance two beats one without Deploy")
	for unit in units:
		var seat: Player = Match.players[unit.player]
		check(unit.active and unit.ihx == unit.opening_hex and unit._counter_value(UnitInfo.STUN_COUNTER) == 0, "Opening card is ready")
		check(seat.actions_remaining == 2 and seat.deployments_remaining == 8, "Opening is free")
		if unit.type == Enum.type.HERO: check(seat.selected_hero_id == unit.iun, "Owner locks the placed hero")
	units[4].opening_hex = Opening.board_id(units[1].opening_hex, 2, Match.map)
	for draw in [1, 2]: check(Opening.first(units, Match.map, draw) == draw, "Equal minima use the draw")
	units[1].opening_hex = units[2].opening_hex
	check(not Opening.valid(units, Match.map), "Shared opening tile rejected")
	units[1].opening_hex = Opening.board_id(units[4].opening_hex, 2, Match.map)
	units[1].deployment_enemy_side = true
	check(not Opening.valid(units, Match.map), "Enemy-only unit cannot open at home")
	units[1].deployment_enemy_side = false
	units[0].opening_hex = -1
	check(not Opening.valid(units, Match.map), "Missing hero rejected")

## Builds the actual editor and emits the saved picker signal used by a mouse or keyboard selection.
func _check_deck_picker() -> void:
	var menu: Variant = preload("res://scenes/army_menu.tscn").instantiate()
	add_child(menu)
	check(menu.navigation.get_children().any(func(button: Button) -> bool: return button.text == "Against AI"),
		"The landing menu offers Against AI")
	var keys: Array[String] = []
	for unit in CardCatalogue.all_units(1).slice(0, 12):
		keys.append(unit.uuid)
	menu.decks = {"Previous army": {"size": 12.0, "units": keys}}
	menu._navigate("Build")
	menu._filter_units("Jerboa MOVED")
	check(menu.checks["jerboa-king"].visible, "Walk aliases preserve Jerboa King's moved trigger")
	var king: UnitInfo = menu.catalogue[0]
	var markers: String = menu._searchable_rules(king, PackedStringArray(["[b][lb]S[rb][/b]"]))
	check(markers.contains("[s]") and not markers.contains("[b]"), "Only literal brackets survive formatting")
	menu._filter_units("[S]")
	check(menu.checks.values().any(func(row: Control) -> bool: return row.visible),
		"Standalone S costs are searchable")
	check(not menu._searchable_rules(king, PackedStringArray(["[lb]AS[rb]"])).contains("[s]"),
		"Combined AS costs do not match standalone S")
	menu._filter_units("")
	menu.saved.select(0)
	menu.saved.item_selected.emit(0)
	check(menu.army_rows.get_child_count() == 12 and menu.selected.size() == 12, "Selecting a legacy deck fills all 12 centre rows")
	check(menu.army_heading.text.contains("12 / 12") and menu.deck_name.text == "Previous army", "Restore updates the army heading and name")
	check(menu.save_button.disabled and menu.checks[keys[0].trim_suffix("-p1")].button_pressed,
		"Legacy decks need a trio before saving")
	var deck: Array[String] = ["reed-archer", "walnut-crab", "squirrel-king"]
	for card in menu.catalogue:
		var key: String = card.uuid.trim_suffix("-p1")
		if card.type == Enum.type.TROOP and key not in deck: deck.append(key)
		if deck.size() == 8: break
	menu.decks["Previous army"] = {"size": 8, "units": deck}
	menu.saved.item_selected.emit(0)
	check(menu.selected[0] == "squirrel-king", "Hero appears first after loading")
	for key in ["squirrel-king", "reed-archer", "walnut-crab"]:
		menu._show_map(key)
		check(menu.formation.visible and not menu.map_view.legal.is_empty(), "Map offers legal placements")
		if not menu.map_view.legal.is_empty(): menu.map_view.picked.emit(menu.map_view.legal[0])
	check(not menu.save_button.disabled and menu.opening.size() == 3, "Full deck with trio can save")
	var positions: Dictionary = menu.opening.duplicate()
	menu.army_rows.get_child(0).moved.emit("walnut-crab", "squirrel-king", false)
	check(menu.selected[1] == "walnut-crab" and menu.army_rows.get_child(1).key == "walnut-crab", "A drop on the hero inserts second")
	menu._move_card("squirrel-king", "reed-archer", true)
	check(menu.selected[0] == "squirrel-king", "The hero stays pinned")
	menu._move_card("walnut-crab", "reed-archer", true)
	check(menu.selected[2] == "walnut-crab" and menu.opening == positions and not menu.save_button.disabled, "Moving down preserves all placements")
	menu.army_rows.get_child(1).pressed.emit()
	check(not menu.formation.visible and not menu.map_delay.is_stopped(), "First click waits before showing the map")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.double_click = true
	menu._row_input(click, "reed-archer")
	check(menu.map_delay.is_stopped() and not menu.formation.visible, "Double click cancels the map before it appears")
	check(menu.selected.size() == 7 and menu.opening.size() == 2 and menu.save_button.disabled, "Double click clears the slot and the card")
	menu.free()

## The AI scene permits either tie winner and starts with both seats already deployed.
func _check_ai_game() -> void:
	var game := preload("res://scenes/ai_game.tscn").instantiate()
	add_child(game)
	var controller := game.get_node("MatchSession") as LocalMatchController
	check(controller.against_ai and not controller.save_snapshot_button.visible, "AI starts fresh")
	check(Match.players[1].has_deployed and Match.players[2].has_deployed, "Both openings are present")
	if Match.active_player == 1:
		var human := controller._ai_choices.decision()
		if not human.is_empty():
			check(controller._ai_choices.submit(1, human.options[0]), "Player 1 can act through the authority")
	await get_tree().create_timer(8.0).timeout
	check(Match.active_player == 1, "AI gives control to the human")
	game.free()

## Defeats the real local hero and checks that finite presentation leads to the visible result.
func _check_result() -> void:
	var game := preload("res://scenes/game.tscn").instantiate()
	add_child(game)
	var controller := game.get_node("MatchSession") as LocalMatchController
	var hero := Match.get_unit(0)
	check(hero != null and hero.type == Enum.type.HERO, "Fixture has Player 1's hero")
	if hero == null:
		game.free()
		return
	hero.t_state = Enum.t_state.DEPLOYED
	hero.ihx = Match.map[0].hex_id
	Match.players[1].selected_hero_id = hero.iun
	controller.board.refresh_board()
	Match.defeat(TargetRef.unit(0), 2)
	check(Match.winner == 2 and not controller.result_screen.visible, "The winner is immediate and presentation waits")
	await get_tree().create_timer(5.0).timeout
	check(controller.result_screen.visible and controller.result_detail.text == "Player 2 wins.", "The final animation gives way to a visible winner")
	game.free()
