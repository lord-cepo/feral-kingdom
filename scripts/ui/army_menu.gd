extends Control

const Opening = preload("res://scripts/runtime/opening.gd")

## Selected cards keep ordinary Button clicks until Godot starts a native drag.
class DeckRow extends Button:
	signal moved(source: String, target: String, after: bool)
	var key := ""
	var pinned := false
	var dragging := false
	var edge := 0

	## Godot requests a matching copy of the row layout after the pointer crosses its drag threshold.
	## The row itself identifies this deck, so unrelated text drops cannot reorder it.
	func _get_drag_data(_point: Vector2) -> Variant:
		if pinned: return null
		var preview := Button.new()
		preview.size = size
		preview.add_child(get_child(0).duplicate())
		preview.modulate.a = 0.9
		set_drag_preview(preview)
		dragging = true
		self_modulate.a = 0.45
		set_process(true)
		return self

	## During a drag, scroll near the visible list edges to reach off-screen cards.
	func _process(delta: float) -> void:
		if not dragging:
			set_process(false)
			return
		var scroll := get_parent().get_parent() as ScrollContainer
		var point := scroll.get_local_mouse_position()
		if not Rect2(Vector2.ZERO, scroll.size).has_point(point): return
		var step := maxi(1, roundi(450.0 * delta))
		if point.y < 32: scroll.scroll_vertical -= step
		elif point.y > scroll.size.y - 32: scroll.scroll_vertical += step

	## Hovering a row previews the insertion edge. The hero only accepts drops below it.
	func _can_drop_data(point: Vector2, data: Variant) -> bool:
		if not data is DeckRow or data == self or data.pinned or data.get_parent() != get_parent(): return false
		edge = 1 if pinned or point.y >= size.y * 0.5 else -1
		queue_redraw()
		return true

	## A valid release asks the editor to move the stable card key exactly once.
	func _drop_data(point: Vector2, data: Variant) -> void:
		if _can_drop_data(point, data): moved.emit(data.key, key, edge == 1)

	## Show a gold line at the insertion edge while the pointer is over this row.
	func _draw() -> void:
		if edge == 0: return
		var y := 2.0 if edge < 0 else size.y - 2.0
		draw_line(Vector2(0, y), Vector2(size.x, y), Color("ffe198"), 3.0)

	## Leaving the row clears the cue. Release or cancellation restores the source.
	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT or what == NOTIFICATION_DRAG_END:
			edge = 0
			queue_redraw()
		if what == NOTIFICATION_DRAG_END and dragging:
			dragging = false
			set_process(false)
			create_tween().tween_property(self, "self_modulate:a", 1.0, 0.12)

var catalogue: Array[UnitInfo] = []
var selected: Array[String] = []
var checks: Dictionary = {}
var decks: Dictionary = {}
var opening := {}
var placing := ""
var formation: VBoxContainer
var map_delay: Timer
var pending_card := ""
const MapView = preload("res://scripts/ui/opening_map.gd")
var map_view: MapView
var map_title: Label
var offline_pickers: Array[OptionButton] = []
var army_size := 12
var army_rows: VBoxContainer
var army_heading: Label
var landing_space: Control
var menu_tween: Tween
var body: VBoxContainer
var builder: VBoxContainer
var count_label: Label
var message: Label
var deck_name: LineEdit
var saved: OptionButton
var save_button: Button
var search_texts: Dictionary = {}
var search_count: Label
var info_panel: PanelContainer
var info_scroll: ScrollContainer
var inspected_key := ""
var welcome: HBoxContainer
var navigation: HFlowContainer
var player_name: LineEdit
var network_lobby: VBoxContainer
const UnitChoice = preload("res://scripts/ui/army_unit_choice.gd")

## Main-scene entry installs cursors and builds only the landing menu; catalogue/sprite loading waits for Build.
## Reads local deck records without changing Match; the fixed inspector starts hidden.
func _ready() -> void:
	preload("res://scripts/ui/game_cursors.gd").install()
	if FileAccess.file_exists("user://armies.json"):
		var data = JSON.parse_string(FileAccess.get_file_as_string("user://armies.json"))
		if data is Dictionary: decks = data
	var background := ColorRect.new()
	background.color = Color("202c29")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 28)
	add_child(margin)
	body = VBoxContainer.new()
	margin.add_child(body)
	landing_space = Control.new()
	landing_space.custom_minimum_size.y = size.y * 0.28
	body.add_child(landing_space)
	var title := Label.new()
	title.text = "Feral-Kingdom"
	title.add_theme_font_size_override("font_size", 40)
	body.add_child(title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	navigation = HFlowContainer.new()
	body.add_child(navigation)
	navigation.alignment = FlowContainer.ALIGNMENT_CENTER
	navigation.add_theme_constant_override("h_separation", 20)
	for caption in ["Local game", "Against AI", "Watch Games", "Host", "Find", "Build"]:
		var button := Button.new()
		button.text = caption
		button.custom_minimum_size = Vector2(170, 56)
		button.pressed.connect(_navigate.bind(caption))
		navigation.add_child(button)
	message = Label.new()
	message.text = "Build and save an army from the complete catalogue."
	body.add_child(message)
	_build_info_panel()
	_build_welcome()

## Navigation buttons start offline hot-seat or AI play, or reveal the animated builder or relay lobby.
## First Build entry constructs the catalogue/editor once; subsequent visits retain choices without reloading portraits.
func _navigate(destination: String) -> void:
	if destination == "Watch Games":
		if not NetworkSession.room.is_empty():
			message.text = "Leave your online lobby before watching a replay."
			return
		get_tree().change_scene_to_file("res://scenes/training_replays.tscn")
		return
	if destination in ["Local game", "Against AI"]:
		_start_local_game(destination == "Against AI")
		return
	if menu_tween != null: menu_tween.kill()
	menu_tween = create_tween()
	menu_tween.tween_property(landing_space, "custom_minimum_size:y", 0.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_close_map()
	info_panel.hide()
	inspected_key = ""
	var show_builder := destination == "Build"
	if show_builder and builder == null:
		catalogue = CardCatalogue.all_units(1)
		catalogue.sort_custom(_hero_first)
		_build_editor()
		info_panel.show()
	if builder != null: builder.visible = show_builder
	if network_lobby != null: network_lobby.visible = not show_builder
	if not show_builder:
		if network_lobby == null:
			network_lobby = preload("res://scripts/ui/network_lobby.gd").new()
			network_lobby.size_flags_vertical = Control.SIZE_EXPAND_FILL
			body.add_child(network_lobby)
			network_lobby.setup(decks)
		network_lobby.show_mode(destination == "Host", decks)
	message.text = "Click to place, drag to reorder, double-click to remove. Include your hero in the opening three." if show_builder else "Choose your army and create or join a room."
	if show_builder:
		builder.modulate.a = 0.0
		create_tween().tween_property(builder, "modulate:a", 1.0, 0.2)

## First Build entry creates one cancellable click timer shared by both card lists.
## It also wires both restore controls and creates fixed portrait slots in the catalogue.
func _build_editor() -> void:
	builder = VBoxContainer.new()
	map_delay = Timer.new()
	map_delay.one_shot = true
	map_delay.wait_time = 0.5
	map_delay.ignore_time_scale = true
	map_delay.timeout.connect(_open_pending_card)
	builder.add_child(map_delay)
	builder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(builder)
	var toolbar := HBoxContainer.new()
	builder.add_child(toolbar)
	var sizes := OptionButton.new()
	for size in [8, 12, 16]: sizes.add_item("%d units" % size, size)
	sizes.select(1)
	sizes.item_selected.connect(_resize_army.bind(sizes))
	toolbar.add_child(sizes)
	count_label = Label.new()
	toolbar.add_child(count_label)
	deck_name = LineEdit.new()
	deck_name.placeholder_text = "Army name"
	deck_name.custom_minimum_size.x = 240
	toolbar.add_child(deck_name)
	save_button = Button.new()
	save_button.text = "Save deck"
	save_button.pressed.connect(_save_deck)
	toolbar.add_child(save_button)
	saved = OptionButton.new()
	saved.custom_minimum_size.x = 220
	saved.allow_reselect = true
	saved.item_selected.connect(_on_saved_deck_selected.bind(sizes))
	toolbar.add_child(saved)
	var load_button := Button.new()
	load_button.text = "Load deck"
	load_button.pressed.connect(_load_deck.bind(sizes))
	toolbar.add_child(load_button)
	var seats := HBoxContainer.new()
	builder.add_child(seats)
	for caption in ["Offline P1", "P2 / AI"]:
		var label := Label.new()
		label.text = caption
		seats.add_child(label)
		var picker := OptionButton.new()
		picker.custom_minimum_size.x = 200
		seats.add_child(picker)
		offline_pickers.append(picker)
	var search := LineEdit.new()
	search.placeholder_text = "Search names or keywords (fire, walk, bow, reset…)"
	search.clear_button_enabled = true
	search.text_changed.connect(_filter_units)
	builder.add_child(search)
	search_count = Label.new()
	builder.add_child(search_count)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 18)
	builder.add_child(columns)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(scroll)
	var army_column := VBoxContainer.new()
	army_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(army_column)
	army_heading = Label.new()
	army_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	army_column.add_child(army_heading)
	var army_scroll := ScrollContainer.new()
	army_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	army_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	army_column.add_child(army_scroll)
	army_rows = VBoxContainer.new()
	army_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	army_scroll.add_child(army_rows)
	info_panel.get_parent().remove_child(info_panel)
	columns.add_child(info_panel)
	info_panel.custom_minimum_size.x = 340
	info_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	formation = VBoxContainer.new()
	map_view = MapView.new()
	map_title = Label.new()
	columns.add_child(formation)
	formation.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	formation.custom_minimum_size.x = 340
	formation.hide()
	map_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	formation.add_child(map_title)
	map_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_view.picked.connect(_place)
	formation.add_child(map_view)
	var close := Button.new()
	close.text = "Back to card details"
	close.pressed.connect(_close_map)
	formation.add_child(close)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	for unit in catalogue:
		var key := unit.uuid.trim_suffix("-p1")
		unit.ensure_implicit_walk()
		var lines := EffectText.unit_lines(unit)
		var check := UnitChoice.new()
		check.unit = unit
		var regions := PackedStringArray()
		for region in unit.deploy_regions:
			var color := "#cbd5e1"
			if region == Enum.region.STARTING: color = "#60a5fa" if unit.deployment_enemy_side else "#ef7770"
			if region == Enum.region.INTERMEDIATE: color = "#93c5fd" if unit.deployment_enemy_side else "#fca5a5"
			regions.append("[color=%s]%s[/color]" % [color, String(Enum.region.keys()[region]).capitalize()])
		check.info_text = "[b]%s[/b]\n%s · Life %d\nDeploy: %s\n\n%s" % [unit.name, String(Enum.type.keys()[unit.type]).capitalize(), unit.max_life, ", ".join(regions), "\n".join(lines)]
		check.mouse_entered.connect(_inspect_unit.bind(key))
		check.focus_entered.connect(_inspect_unit.bind(key))
		var portrait := BoardCharacter.portrait_path(unit)
		if not portrait.is_empty(): check.portrait = load(portrait)
		check.populate_row(check)
		search_texts[key] = _searchable_rules(unit, lines)
		check.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		check.gui_input.connect(_row_input.bind(key))
		check.toggled.connect(_toggle_unit.bind(key))
		rows.add_child(check)
		checks[key] = check
	_refresh_saved()
	_refresh_selection()
	_filter_units("")

## _ready creates one bottom-right inspector above the menu; bounded scrolling keeps long rules within the window.
## It retains the last hovered card so the user can move onto the panel and scroll its rules.
func _build_info_panel() -> void:
	info_panel = PanelContainer.new()
	info_panel.hide()
	add_child(info_panel)
	info_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	info_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	info_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	info_scroll = ScrollContainer.new()
	info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	info_panel.add_child(info_scroll)
	resized.connect(_layout_info_panel)
	_layout_info_panel()

## Resize and hover callers leave geometry to the builder column container.
func _layout_info_panel() -> void:
	pass

## Row mouse_entered/focus_entered immediately replaces the pinned card, with no tooltip timer or appearance fade.
func _inspect_unit(key: String) -> void:
	if not placing.is_empty(): return
	if key == inspected_key and info_panel.visible: return
	inspected_key = key
	for child in info_scroll.get_children():
		info_scroll.remove_child(child)
		child.queue_free()
	var card: Control = checks[key].make_info_card()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_scroll.add_child(card)
	info_scroll.scroll_vertical = 0
	_layout_info_panel()
	info_panel.show()

## Editor construction indexes shared descriptions and icon action names, including implicit Walk, without resolving targets.
## Decode literal cost brackets after stripping formatting. Append aliases without splitting displayed words.
func _searchable_rules(unit: UnitInfo, lines: PackedStringArray) -> String:
	var text := unit.name + " " + String(Enum.type.keys()[unit.type]) + " " + " ".join(lines)
	for effect in unit.effects:
		if effect != null and EffectText.hidden_walk(effect, unit):
			text += " Walk 1"
			break
	for action in RuleGuide.ENTRIES:
		var path := GameIcons.action_path(StringName(action))
		if not path.is_empty(): text = text.replace(path, " " + str(action) + " ")
	var tags := RegEx.new()
	tags.compile("\\[(?!lb\\]|rb\\])[^\\]]*\\]")
	text = tags.sub(text, "", true).replace("[lb]", "[").replace("[rb]", "]")
	var aliases := PackedStringArray()
	for action in EffectText.ACTIONS:
		if text.contains(EffectText.ACTIONS[action]):
			aliases.append(str(action))
	text = (text + " " + " ".join(aliases)).to_lower()
	return text + " walk" if text.contains("move") else text

## Search text_changed requires each space-separated term to match, ignoring case and preserving all selected identities.
## Clearing search restores every row; searching dismisses any stale inspected card and explains an empty list.
func _filter_units(query: String) -> void:
	_close_map()
	if info_panel != null:
		info_panel.hide()
		inspected_key = ""
	var terms := query.to_lower().replace("\t", " ").split(" ", false)
	var visible_count := 0
	for key in checks:
		var matches := true
		for term in terms:
			if not String(search_texts[key]).contains(term):
				matches = false
				break
		checks[key].visible = matches
		if matches: visible_count += 1
	search_count.text = "%d / %d units shown" % [visible_count, checks.size()]
	if visible_count == 0: search_count.text += " · No matching units"

## Size selector preserves current choices; an oversized army must be reduced before saving.
func _resize_army(index: int, sizes: OptionButton) -> void:
	army_size = sizes.get_item_id(index)
	_refresh_selection()

## Catalogue sorting groups heroes first and keeps names predictable within each group.
func _hero_first(a: UnitInfo, b: UnitInfo) -> bool:
	if (a.type == Enum.type.HERO) != (b.type == Enum.type.HERO): return a.type == Enum.type.HERO
	return a.name < b.name

## Checked catalogue cards defer placement so a double-click can remove them first.
func _toggle_unit(enabled: bool, key: String) -> void:
	if not enabled:
		checks[key].set_pressed_no_signal(true)
		_queue_map(key)
		return
	if selected.size() >= army_size:
		checks[key].set_pressed_no_signal(false)
		message.text = "Army full. Double-click a card to remove it."
		return
	if checks[key].unit.type == Enum.type.HERO:
		if _hero_count() > 0:
			checks[key].set_pressed_no_signal(false)
			message.text = "Remove the current hero first."
			return
		selected.push_front(key)
	else:
		selected.append(key)
	_refresh_selection()

## Both lists use native double-click detection. Closing cancels the first click before it can show the map.
func _row_input(event: InputEvent, key: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.double_click and event.button_index == MOUSE_BUTTON_LEFT and key in selected:
		selected.erase(key)
		opening.erase(key)
		checks[key].set_pressed_no_signal(false)
		_close_map()
		_refresh_selection()
		get_viewport().set_input_as_handled()

## Save and catalogue validation also count heroes in older imported decks.
func _hero_count() -> int:
	var count := 0
	for key in selected:
		if checks[key].unit.type == Enum.type.HERO: count += 1
	return count

## Preview and map captions reserve the final slot until a hero is placed.
func _reserved_for_hero(key: String) -> bool:
	if opening.size() != 2 or opening.has(key) or checks[key].unit.type == Enum.type.HERO: return false
	for placed in opening:
		if checks[placed].unit.type == Enum.type.HERO: return false
	return true

## Placement preview and click commit share empty-board eligibility and reserve a hero slot.
func _options(key: String) -> Array[int]:
	var options: Array[int] = []
	var card: UnitInfo = checks[key].unit
	if _reserved_for_hero(key) or (not opening.has(key) and opening.size() >= 3): return options
	for tile in map_view.tiles:
		if tile.hex_id in opening.values() and opening.get(key, -1) != tile.hex_id: continue
		if Opening.permits(card, tile, int(tile.side)): options.append(tile.hex_id)
	return options

## Selected rows and checked catalogue entries restart the delay for the latest card only.
func _queue_map(key: String) -> void:
	if key not in selected: return
	pending_card = key
	map_delay.start()

## Only an uninterrupted single click reaches this timeout while Build is visible.
func _open_pending_card() -> void:
	if builder.is_visible_in_tree() and not get_viewport().gui_is_dragging():
		_show_map(pending_card)

## A confirmed single click pins the board and uses the original catalogue portraits for placed cards.
func _show_map(key: String) -> void:
	if key not in selected: return
	placing = key
	info_panel.hide()
	formation.show()
	var portraits := {}
	for k in opening: portraits[opening[k]] = checks[k].portrait
	var options := _options(key)
	map_title.text = checks[key].unit.name + "  ·  " + str(opening.size()) + " / 3\n"
	if not opening.has(key) and opening.size() == 3:
		map_title.text += "Select a placed card and click its hex to free a slot."
	elif options.is_empty():
		map_title.text += "No legal starting hex for this card."
		if _reserved_for_hero(key):
			map_title.text += " The last slot is reserved for your hero."
	else:
		map_title.text += "Choose a gold hex. Click this card’s current hex to unplace it."
	map_view.preview(options, portraits)
	formation.modulate.a = 0.6
	create_tween().tween_property(formation, "modulate:a", 1.0, 0.15)

## Map clicks move the chosen card or clear its current tile without removing it from the deck.
func _place(id: int) -> void:
	if placing.is_empty() or id not in _options(placing): return
	if opening.get(placing, -1) == id: opening.erase(placing)
	else: opening[placing] = id
	_close_map()
	_refresh_selection()

## Removal, navigation, search and map completion cancel pending clicks and release the preview.
func _close_map() -> void:
	if formation == null: return
	map_delay.stop()
	formation.hide()
	var key := placing
	placing = ""
	inspected_key = ""
	if key in selected: _inspect_unit(key)

## Save and row updates require three legal, distinct placements and exactly one hero.
func _complete() -> bool:
	if selected.size() != army_size or _hero_count() != 1 or opening.size() != 3: return false
	var cards: Array[UnitInfo] = []
	for key in opening:
		if key not in selected: return false
		var card: UnitInfo = checks[key].unit
		card.opening_hex = opening[key]
		cards.append(card)
	return Opening.valid(cards, map_view.tiles, 1)

## DeckRow.moved updates saved order and the matching child without rebuilding the list.
## Positions and the pinned map stay bound to card keys, independent of order.
func _move_card(source: String, target: String, after: bool) -> void:
	if source == target or source not in selected or target not in selected: return
	if checks[source].unit.type == Enum.type.HERO: return
	var index := selected.find(source)
	var row := army_rows.get_child(index)
	selected.remove_at(index)
	var destination := selected.find(target)
	if after or checks[target].unit.type == Enum.type.HERO: destination += 1
	selected.insert(destination, source)
	army_rows.move_child(row, destination)

## Rebuilding the list cancels stale clicks and wires the new rows to delayed placement and native drag.
func _refresh_selection() -> void:
	map_delay.stop()
	if army_rows != null:
		for child in army_rows.get_children():
			army_rows.remove_child(child)
			child.queue_free()
		for key in selected:
			var row := DeckRow.new()
			row.key = key
			row.pinned = checks[key].unit.type == Enum.type.HERO
			row.moved.connect(_move_card)
			checks[key].populate_row(row, opening.has(key))
			row.mouse_entered.connect(_inspect_unit.bind(key))
			row.focus_entered.connect(_inspect_unit.bind(key))
			row.pressed.connect(_queue_map.bind(key))
			row.gui_input.connect(_row_input.bind(key))
			army_rows.add_child(row)
	count_label.text = "%d / %d selected" % [selected.size(), army_size]
	army_heading.text = "Army  ·  %s  ·  Opening %d / 3" % [count_label.text, opening.size()]
	save_button.disabled = not _complete()

## Save button persists a named, complete army; existing names intentionally update that deck.
func _save_deck() -> void:
	var title := deck_name.text.strip_edges()
	if title.is_empty():
		message.text = "Enter an army name first."
		return
	if not _complete(): return
	var previous := decks.duplicate(true)
	decks[title] = {"size": army_size, "units": selected.duplicate(), "opening": opening.duplicate()}
	var file := FileAccess.open("user://armies.json", FileAccess.WRITE)
	if file == null:
		decks = previous
		message.text = "Could not save this army."
		return
	file.store_string(JSON.stringify(decks, "\t"))
	file.close()
	_refresh_saved()
	message.text = "Saved army: " + title

## Build and Save refresh the editor and both offline pickers while retaining the selected names.
func _refresh_saved() -> void:
	var previous := saved.get_item_text(saved.selected) if saved.selected >= 0 else ""
	saved.clear()
	var names := decks.keys()
	names.sort()
	for picker in offline_pickers:
		var old := picker.get_item_text(picker.selected) if picker.selected > 0 else ""
		picker.clear()
		picker.add_item("Full catalogue")
		for title in names: picker.add_item(str(title))
		picker.select(names.find(old) + 1)
	for title in names: saved.add_item(str(title))
	saved.select(names.find(previous))

## Choosing a saved name immediately restores its centre rows, including when the same entry is selected again.
func _on_saved_deck_selected(_index: int, sizes: OptionButton) -> void:
	_load_deck(sizes)

## The picker and Load button restore known identities and legal positions, leaving old records intact.
func _load_deck(sizes: OptionButton) -> void:
	if saved.selected < 0: return
	var title := saved.get_item_text(saved.selected)
	var record: Variant = decks.get(title)
	if not record is Dictionary or not record.get("units") is Array:
		message.text = "This saved army is invalid."
		return
	var saved_size := str(record.get("size", ""))
	if not saved_size.is_valid_float() or float(saved_size) not in [8.0, 12.0, 16.0]:
		message.text = "This saved army has an unsupported size."
		return
	army_size = int(float(saved_size))
	sizes.select(sizes.get_item_index(army_size))
	_close_map()
	opening.clear()
	selected.clear()
	for stored_key in record["units"]:
		if not stored_key is String: continue
		var key: String = stored_key.trim_suffix("-p1").trim_suffix("-p2")
		if checks.has(key) and not selected.has(key): selected.append(key)
	for key in selected.duplicate():
		if checks[key].unit.type == Enum.type.HERO:
			selected.erase(key)
			selected.push_front(key)
	var positions: Variant = record.get("opening", {})
	if positions is Dictionary:
		for key in selected:
			var id: Variant = positions.get(key)
			if typeof(id) in [TYPE_INT, TYPE_FLOAT] and id == int(id) and int(id) in _options(key):
				opening[key] = int(id)
	for key in checks: checks[key].set_pressed_no_signal(selected.has(key))
	deck_name.text = title
	_refresh_selection()
	message.text = "Loaded army: " + title
	if selected.size() != record["units"].size():
		message.text += ". Some saved entries are unavailable or duplicated."


## Startup asks for a locally remembered display name before exposing navigation; Play persists it independently of build/session caches.
func _build_welcome() -> void:
	navigation.hide()
	welcome = HBoxContainer.new()
	welcome.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(welcome)
	player_name = LineEdit.new()
	player_name.placeholder_text = "Your name"
	player_name.max_length = 32
	player_name.custom_minimum_size.x = 260
	if FileAccess.file_exists("user://player_name.txt"):
		player_name.text = FileAccess.get_file_as_string("user://player_name.txt").strip_edges()
	welcome.add_child(player_name)
	var play := Button.new()
	play.text = "Play"
	play.pressed.connect(_play)
	player_name.text_submitted.connect(func(_text: String) -> void: _play())
	welcome.add_child(play)
	message.text = "Welcome. Choose the name other players will see."

## Play and name-field Enter accept a nonempty name, save it locally, and reveal the main menu.
func _play() -> void:
	var chosen := player_name.text.strip_edges()
	if chosen.is_empty():
		message.text = "Enter your name to play."
		return
	NetworkSession.nickname = chosen
	var file := FileAccess.open("user://player_name.txt", FileAccess.WRITE)
	if file != null: file.store_string(chosen)
	welcome.hide()
	navigation.show()
	message.text = "Play locally or against the AI, host or find a room, or build your army."

## Offline navigation launches the shared match controller with hot-seat or AI seat ownership.
## An occupied relay room must be left first so late room messages cannot interrupt the offline match.
func _start_local_game(against_ai: bool = false) -> void:
	if not NetworkSession.room.is_empty():
		message.text = "Leave your online lobby before starting a local game."
		return
	NetworkSession.offline_keys = [[], []]
	for i in offline_pickers.size():
		var picker := offline_pickers[i]
		if picker.selected > 0:
			NetworkSession.offline_keys[i] = Opening.encode(decks[picker.get_item_text(picker.selected)])
			if NetworkSession.offline_keys[i].is_empty():
				message.text = "Load the deck and save a legal opening trio first."
				return
	if NetworkSession.offline_army().is_empty():
		message.text = "Check both saved openings for missing cards, illegal positions or overlapping hexes."
		return
	NetworkSession.online = false
	get_tree().change_scene_to_file("res://scenes/ai_game.tscn" if against_ai else "res://scenes/game.tscn")
