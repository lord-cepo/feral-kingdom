## Reuses the approved-roster fixture helpers; this scene runs only the three new hero regressions when explicitly requested with TEST.
extends "res://tests/synergy_units_test.gd"

## Dedicated entry point covers the crowned heroes, Red King's Fire cost and shared cost notation.
func _ready() -> void:
	Match.action_event.connect(record)
	test_red_king_fire()
	test_parchment_costs()
	test_mole_king_bomb()
	test_king_supply()
	test_king_shield()
	test_king_loaded_aura()
	test_jerboa_commands()
	test_jerboa_aura()
	test_continuous_cue_eligibility()
	test_queen_healing()
	test_queen_sacrifice()
	test_queen_aura()
	test_heroes_registered()
	test_hover_conventions_and_mshield()
	test_hex_effect_labels()
	test_additional_hover_conventions()
	test_compound_wording()
	test_final_trigger_wording()
	print("Crowned heroes: %d checks, %d failures" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)

## Every parchment fit pass hides only the default marker and retains written payments.
func test_parchment_costs() -> void:
	var buttons := preload("res://scripts/ui/parchment_actions.gd")
	check(buttons._single_line_caption("[lb]AS[rb] -1 Soul: Fire") == "[center]-1 Soul: Fire[/center]", "Keep additional costs")
	for marker in ["S", "A", "A2S", ""]:
		var prefix := "[lb]%s[rb]" % marker
		check(buttons._single_line_caption(prefix + " Walk").contains(prefix), "Keep nonstandard payment " + marker)

## Red King pays only self-Stun for his own Fire. Neither a rejected command nor another King's shot heals him.
func test_red_king_fire() -> void:
	fixture()
	var king := add(CardCatalogue.squirrel_king(1), 0)
	var rival := add(CardCatalogue.squirrel_king(2), 2)
	king.actual_life -= 1
	rival.actual_life -= 1
	var source := TargetRef.unit(king.iun)
	var fire := king.effects[0]
	check(not Match.rules_runner.submit(rival.effects[0], TargetRef.unit(rival.iun)), "Opponent cannot fire out of turn")
	check(Match.pending_attacks.is_empty() and rival.active and rival.actual_life == 3, "Rejected Fire neither pays nor heals")
	check(Match.rules_runner.submit(fire, source) and choose(source) and choose(TargetRef.hex(2)), "Owner pays activity and chooses a Fire hex")
	check(not king.active and king._counter_value(&"stun") == 1 and Match.players[1].actions_remaining == 20, "Fire pays S without spending A")
	check(king.actual_life == 3 and Match.pending_attacks.size() == 1, "Fire declaration does not heal")
	check(not Match.rules_runner.command_available(king.effects[1], source), "No growth before surviving contact")
	CombatResolver.resolve_fire(Match.pending_attacks.pop_back())
	check(king._counter_value(UnitInfo.EMBER_COUNTER) == 1 and rival._counter_value(UnitInfo.EMBER_COUNTER) == 0, "Kindle rewards only the user")
	check(not Match.rules_runner.submit(fire, source), "Inactive King cannot repeat Fire")
	check(EffectText.describe_effect(fire, king).begins_with("[lb]S[rb]:"), "Red King Fire shows S")
	for action in [Collection.movement(1), Collection.fire_DR(1, 3), Collection.bow_DR(1, 3)]:
		check(EffectText.describe_effect(action, king).begins_with("[lb]AS[rb]:"), "Default Walk, Fire and Bow show AS")
	king.active = true
	king._change_action_counter(UnitInfo.EMBER_COUNTER, 2)
	check(Match.rules_runner.submit(king.effects[1], source) and choose(source) and choose(TargetRef.property(source, UnitInfo.EMBER_COUNTER)), "King pays S and chooses Ember")
	check(Match.rules_runner.active.current.choose_amount(2), "Spend two of three Embers")
	check(king.max_life == 6 and king.actual_life == 3 and not king.active and king._counter_value(UnitInfo.EMBER_COUNTER) == 1, "Growth changes maximum only")

## Both owners can throw a damage-three bomb at range three, never at four or out of turn.
func test_mole_king_bomb() -> void:
	for owner in [1, 2]:
		fixture()
		var king := add(CardCatalogue.mole_artificer(owner), 0)
		var ref := TargetRef.unit(king.iun)
		Match.active_player = 3 - owner
		check(not Match.rules_runner.submit(king.effects[0], ref), "Opponent cannot throw the King's bomb")
		Match.active_player = owner
		check(Match.rules_runner.submit(king.effects[0], ref) and choose(ref) and not choose(TargetRef.hex(4)) and choose(TargetRef.hex(3)), "Bomb reaches exactly three")
		var bomb := Match.bomb_at(3)
		check(bomb != null and bomb.owner == owner and bomb.damage == 3 and Match.bomb_at(4) == null, "Bomb retains owner and damage")

## Supply creates ammunition on an adjacent friend of any unit type and pays action/activity once.
func test_king_supply() -> void:
	fixture()
	var king := add(HeroCatalogue.grey_squirrel_king(1), 1)
	var troop := plain(1, 2)
	var enemy := plain(2, 0)
	var distant := plain(1, 4)
	var temple := plain(1, 0)
	temple.type = Enum.type.TEMPLE
	check(Match.rules_runner.submit(king.effects[1], TargetRef.unit(king.iun)) and choose(TargetRef.unit(king.iun)), "King pays activity for Supply")
	check(not choose(TargetRef.unit(enemy.iun)) and not choose(TargetRef.unit(distant.iun)) and not choose(TargetRef.unit(king.iun)), "Supply excludes enemies, distance and SELF")
	check(choose(TargetRef.unit(troop.iun)) and troop._counter_value(UnitInfo.PROJECTILE_COUNTER) == 1, "Supply grants one Projectile, creating the counter when absent")
	check(not king.active and king._counter_value(&"stun") == 1 and Match.players[1].actions_remaining == 19, "Supply pays one action and self-Stun once")
	var resolved := TargetResolver.resolve(HeroCatalogue.other_friends(1, true), TargetRef.Kind.UNIT, RuleContext.new(TargetRef.unit(king.iun)))
	check(TargetResolver.contains(resolved.candidates, TargetRef.unit(temple.iun)), "Supply eligibility includes adjacent friendly temples")

## Fortify is separate from ammunition: select one friend within two, including SELF, and award only temporary physical protection.
func test_king_shield() -> void:
	fixture()
	var king := add(HeroCatalogue.grey_squirrel_king(1), 0)
	var friend := plain(1, 2)
	var enemy := plain(2, 1)
	var distant := plain(1, 4)
	check(Match.rules_runner.submit(king.effects[2], TargetRef.unit(king.iun)) and choose(TargetRef.unit(king.iun)), "Fortify pays ordinary activity")
	check(not choose(TargetRef.unit(enemy.iun)) and not choose(TargetRef.unit(distant.iun)), "Fortify rejects enemy and beyond-radius targets")
	check(choose(TargetRef.unit(friend.iun)) and friend._counter_value(&"temp_physical") == 2, "Fortify grants Shield 2 to the exact chosen friend")
	check(king._counter_value(&"temp_physical") == 0 and friend._counter_value(&"physical") == 0, "Fortify neither shields the source automatically nor writes permanent physical")

## Global protection follows ammunition for all friendly recipients, including the King.
func test_king_loaded_aura() -> void:
	fixture()
	var king := add(HeroCatalogue.grey_squirrel_king(1), 1)
	var friend := plain(1, 2)
	var enemy := plain(2, 0)
	var aura: ContinuousEffect = king.continuous_effects[0]
	check(aura.evaluate(king.iun, friend.iun) == Vector2i.ZERO, "Unloaded troop receives no protection")
	friend._change_action_counter(UnitInfo.PROJECTILE_COUNTER, 1)
	enemy._change_action_counter(UnitInfo.PROJECTILE_COUNTER, 1)
	check(aura.evaluate(king.iun, friend.iun) == Vector2i(1, 0) and aura.evaluate(king.iun, enemy.iun) == Vector2i.ZERO, "Loaded friendly troop receives exactly +1 physical")
	king._change_action_counter(UnitInfo.PROJECTILE_COUNTER, 1)
	check(aura.evaluate(king.iun, king.iun) == Vector2i(1, 0), "Loaded source counts as a friend")
	friend.type = Enum.type.TEMPLE
	check(aura.evaluate(king.iun, friend.iun) == Vector2i(1, 0), "Loaded friendly temple receives protection")
	friend.type = Enum.type.HERO
	check(aura.evaluate(king.iun, friend.iun) == Vector2i(1, 0), "Loaded friendly hero receives protection")
	friend.type = Enum.type.TROOP
	friend.ihx = 4
	check(aura.evaluate(king.iun, friend.iun) == Vector2i(1, 0), "Distance does not remove loaded protection")
	friend.ihx = 2
	friend._change_action_counter(UnitInfo.PROJECTILE_COUNTER, -1)
	check(aura.evaluate(king.iun, friend.iun) == Vector2i.ZERO and friend._counter_value(&"physical") == 0, "Spending last Projectile removes live bonus without counter mutation")
	friend._change_action_counter(UnitInfo.PROJECTILE_COUNTER, 1)
	king.t_state = Enum.t_state.UNDEPLOYED
	check(aura.evaluate(king.iun, friend.iun) == Vector2i.ZERO, "Off-board king cannot supply live loaded protection")

## The King's Push accepts either owner and rejects SELF and out-of-range targets; Stun remains hostile.
func test_jerboa_commands() -> void:
	fixture()
	var king := add(HeroCatalogue.jerboa_king(1), 0)
	var enemy := plain(2, 2)
	var friend := plain(1, 1)
	check(Match.rules_runner.submit(king.effects[1], TargetRef.unit(king.iun)) and choose(TargetRef.unit(king.iun)), "Khan pays for Push")
	check(not choose(TargetRef.unit(king.iun)) and choose(TargetRef.unit(enemy.iun)), "Push rejects SELF and accepts an enemy")
	check(enemy.ihx == 3 and enemy.last_displaced_turn == Match.turn_number, "Push displaces exactly one and records current-turn history")
	fixture()
	king = add(HeroCatalogue.jerboa_king(1), 0)
	friend = plain(1, 2)
	var distant_friend := plain(1, 4)
	check(Match.rules_runner.submit(king.effects[1], TargetRef.unit(king.iun)) and choose(TargetRef.unit(king.iun)), "King pays for friendly Push")
	check(not choose(TargetRef.unit(distant_friend.iun)) and choose(TargetRef.unit(friend.iun)), "Push accepts an in-range friend")
	check(friend.ihx == 3 and friend.timed_grants.size() == 1, "Friendly Push moves the friend one hex and triggers the King's support")
	fixture()
	king = add(HeroCatalogue.jerboa_king(1), 0)
	enemy = plain(2, 1)
	friend = plain(1, 1)
	var distant := plain(2, 3)
	check(Match.rules_runner.submit(king.effects[2], TargetRef.unit(king.iun)) and choose(TargetRef.unit(king.iun)), "Khan pays separately for Stun")
	check(not choose(TargetRef.unit(friend.iun)) and not choose(TargetRef.unit(distant.iun)), "Stun rejects friends and nonadjacent enemies")
	check(choose(TargetRef.unit(enemy.iun)) and enemy._counter_value(&"stun") == 1 and not enemy.active, "Pin down Stuns the exact enemy for one")

## Shifted rewards the displaced friend, excludes voluntary movement/enemies, and lasts through the source enemy End.
func test_jerboa_aura() -> void:
	fixture()
	var king := add(HeroCatalogue.jerboa_king(1), 0)
	var friend := plain(1, 2)
	var enemy := plain(2, 4)
	Match.action_event.emit(EffectEvent.new(&"move", TargetRef.unit(friend.iun), TargetRef.hex(2)))
	Match.action_event.emit(EffectEvent.new(&"fly", TargetRef.unit(friend.iun), TargetRef.hex(2)))
	Match.action_event.emit(EffectEvent.new(&"shifted", TargetRef.unit(enemy.iun), TargetRef.hex(4)))
	Match.action_event.emit(EffectEvent.new(&"shifted", TargetRef.unit(friend.iun), TargetRef.hex(2), {"success": false}))
	check(friend.timed_grants.is_empty() and enemy.timed_grants.is_empty(), "Walk, Fly, failed shifts and enemy shifts never award support")
	check(CombatResolver.displace(TargetRef.unit(king.iun), TargetRef.unit(friend.iun), 1, 2, false, true), "Push changes a friend's actual hex")
	check(friend.ihx == 3 and friend.timed_grants.size() == 1, "Successful Push emits Shifted for its recipient")
	check(friend.timed_grants[0].parameters == [2, 0] and friend._counter_value(&"physical") == 0, "Shift gives derived +2/+0 without counters")
	check(friend.timed_grants[0].expires_player == 2 and friend.timed_grants[0].expires_turn == Match.turn_number + 1, "Own-turn shift captures the next enemy End")
	check(CombatResolver.displace(TargetRef.unit(king.iun), TargetRef.unit(friend.iun), 1, 3, true, true), "Pull shifts the same recipient back")
	check(friend.ihx == 2 and friend.timed_grants.size() == 1, "Repeated Push/Pull refreshes without stacking")
	var shifted_count := events.filter(func(event: EffectEvent) -> bool: return event.action == &"shifted").size()
	check(not CombatResolver.displace(TargetRef.unit(king.iun), TargetRef.unit(friend.iun), 0, 2, false, true), "Zero displacement is illegal")
	check(events.filter(func(event: EffectEvent) -> bool: return event.action == &"shifted").size() == shifted_count, "Failed displacement never emits Shifted")
	king.t_state = Enum.t_state.UNDEPLOYED
	check(friend.timed_grants.size() == 1, "Paid shifted support survives source departure")
	var snapshot := preload("res://scripts/runtime/match_snapshot.gd")
	var saved: Dictionary = snapshot._capture_state()
	friend.timed_grants.clear()
	snapshot._apply_state(saved)
	check(friend.timed_grants.size() == 1 and friend.timed_grants[0].kind == TimedGrant.Kind.MODIFIERS, "Snapshot retains shifted grant and enemy expiry")
	Match.expire_timed_grants(1, Match.turn_number)
	check(friend.timed_grants.size() == 1, "Own End preserves shifted support")
	Match.expire_timed_grants(2, Match.turn_number + 1)
	check(friend.timed_grants.is_empty(), "Enemy End cleanup expires shifted support")
	fixture()
	king = add(HeroCatalogue.jerboa_king(1), 0)
	friend = plain(1, 2)
	enemy = plain(2, 4)
	Match.active_player = 2
	check(CombatResolver.displace(TargetRef.unit(enemy.iun), TargetRef.unit(friend.iun), 1, 2, false, true), "Enemy Push still rewards the king's displaced friend")
	check(friend.timed_grants[0].expires_player == 2 and friend.timed_grants[0].expires_turn == Match.turn_number, "Enemy-turn shift expires at this enemy End")

## Continuous star eligibility shares source/recipient conditions, ownership and deployment without creating rule mutations.
func test_continuous_cue_eligibility() -> void:
	fixture()
	var observer := preload("res://scripts/board/continuous_cues.gd").new()
	var king := add(HeroCatalogue.grey_squirrel_king(1), 1)
	var friend := plain(1, 2)
	var enemy := plain(2, 0)
	check(observer.active_rules(king).is_empty(), "Continuous star absent without a loaded eligible friend")
	enemy._change_action_counter(UnitInfo.PROJECTILE_COUNTER, 1)
	check(observer.active_rules(king).is_empty(), "Loaded enemy does not light the source's aura star")
	friend._change_action_counter(UnitInfo.PROJECTILE_COUNTER, 1)
	check(observer.active_rules(king).size() == 1, "Eligible friend lights exactly the source's continuous rule")
	friend.ihx = 4
	check(observer.active_rules(king).size() == 1, "Distant loaded friends keep the star visible")
	friend.ihx = 2
	friend._change_action_counter(UnitInfo.PROJECTILE_COUNTER, -1)
	check(observer.active_rules(king).is_empty(), "Losing recipient condition removes continuous star eligibility")
	friend._change_action_counter(UnitInfo.PROJECTILE_COUNTER, 1)
	king.t_state = Enum.t_state.UNDEPLOYED
	check(observer.active_rules(king).is_empty(), "Off-board sources never retain live continuous stars")
	var queen := add(HeroCatalogue.marmot_queen(1), 1)
	check(observer.active_rules(queen).is_empty(), "Full-life source condition leaves star absent")
	queen.actual_life -= 1
	check(observer.active_rules(queen).size() == 1, "Wounded source lights continuous star")
	queen.actual_life = queen.max_life
	check(observer.active_rules(queen).is_empty(), "Healing source removes continuous star eligibility")
	observer.free()
## Queen heals another wounded friend within two, clamps actual life and rejects SELF/enemy/distant targets.
func test_queen_healing() -> void:
	fixture()
	var queen := add(HeroCatalogue.marmot_queen(1), 0)
	var friend := plain(1, 2, 4)
	friend.actual_life = 3
	var enemy := plain(2, 1)
	enemy.actual_life = 1
	var distant := plain(1, 4)
	distant.actual_life = 1
	queen.actual_life = 2
	check(Match.rules_runner.submit(queen.effects[1], TargetRef.unit(queen.iun)) and choose(TargetRef.unit(queen.iun)), "Queen pays for healing")
	check(not choose(TargetRef.unit(queen.iun)) and not choose(TargetRef.unit(enemy.iun)) and not choose(TargetRef.unit(distant.iun)), "Mend excludes SELF, enemy and distant friend")
	check(choose(TargetRef.unit(friend.iun)) and friend.actual_life == 4 and friend.max_life == 4, "Mend 2 clamps to existing maximum without increasing it")

## Sacrifice protection captures the victim's departure hex and grants both consumed counters without activity or action payment.
func test_queen_sacrifice() -> void:
	fixture()
	var queen := add(HeroCatalogue.marmot_queen(1), 0)
	var friend := plain(1, 2)
	var enemy := plain(2, 1)
	var distant := plain(1, 4)
	for ref in [TargetRef.unit(enemy.iun), TargetRef.unit(distant.iun), TargetRef.unit(queen.iun)]:
		Match.action_event.emit(EffectEvent.new(&"sacrifice", TargetRef.unit(queen.iun), ref, {"last_hex": Match.get_unit(ref.id).ihx}))
	Match.action_event.emit(EffectEvent.new(&"die", TargetRef.unit(friend.iun), TargetRef.hex(2)))
	check(queen._counter_value(&"temp_physical") == 0 and queen._counter_value(&"temp_magical") == 0, "Enemy, distant, SELF Sacrifice and ordinary Die do not reward Queen")
	check(SynergyActions.sacrifice(TargetRef.unit(queen.iun), TargetRef.unit(friend.iun)), "Real nearby friendly sacrifice commits")
	check(friend.ihx < 0 and queen._counter_value(&"temp_physical") == 1 and queen._counter_value(&"temp_magical") == 1, "Captured departure within two grants Shield 1 and Mshield 1 after removal")
	check(queen.active and queen._counter_value(&"stun") == 0 and Match.players[1].actions_remaining == 20, "Sacrifice reward is mandatory and costs no action or activity")

## Wounded-source aura includes all friendly types and the Queen and disappears on healing or source departure.
func test_queen_aura() -> void:
	fixture()
	var queen := add(HeroCatalogue.marmot_queen(1), 0)
	var friend := plain(1, 1)
	var enemy := plain(2, 1)
	var aura: ContinuousEffect = queen.continuous_effects[0]
	check(aura.evaluate(queen.iun, friend.iun) == Vector2i.ZERO, "Full-life Queen grants no magical support")
	queen.actual_life = 5
	check(aura.evaluate(queen.iun, friend.iun) == Vector2i(0, 1), "Wounded Queen grants +1 magical to adjacent troop")
	check(aura.evaluate(queen.iun, enemy.iun) == Vector2i.ZERO and aura.evaluate(queen.iun, queen.iun) == Vector2i(0, 1), "Wounded aura excludes enemies but includes SELF")
	friend.type = Enum.type.TEMPLE
	check(aura.evaluate(queen.iun, friend.iun) == Vector2i(0, 1), "Wounded aura includes friendly temples")
	friend.type = Enum.type.HERO
	check(aura.evaluate(queen.iun, friend.iun) == Vector2i(0, 1), "Wounded aura includes friendly heroes")
	friend.type = Enum.type.TROOP
	friend.ihx = 2
	check(aura.evaluate(queen.iun, friend.iun) == Vector2i(0, 1), "Wounded aura reaches distant friends")
	friend.ihx = 1
	queen.actual_life = 6
	check(aura.evaluate(queen.iun, friend.iun) == Vector2i.ZERO, "Healing Queen to full removes support")
	queen.actual_life = 5
	queen.t_state = Enum.t_state.UNDEPLOYED
	check(aura.evaluate(queen.iun, friend.iun) == Vector2i.ZERO and friend._counter_value(&"magical") == 0, "Off-board source contributes nothing and never writes permanent counters")

## All three are named, sprite-backed Starting heroes with agreed life totals, available to either owner after older IDs.
func test_heroes_registered() -> void:
	var cards := HeroCatalogue.all_units(1)
	for index in cards.size():
		var unit := cards[index]
		check(unit.type == Enum.type.HERO and unit.max_life == [5, 6, 6][index], "Approved hero types and life totals")
		check(unit.effects[0].consequence.verb.user_params[0] == [1, 2, 1][index], "Heroes retain their approved Move 1/2/1 actions")
		check(unit.deploy_regions == [Enum.region.STARTING] and BoardCharacter.supports(unit), "Each hero deploys Starting and has mapped animation art")
		var text := " ".join(EffectText.unit_lines(unit))
		check(not text.contains("Unrecognized"), "Hero hover text recognizes every authored condition")
		if index == 0: check(text.to_lower().contains("projectile") and text.contains("adjacent friend"), "King text uses concise ammunition/friend wording")
		if index == 1: check(text.contains("friend is moved: it gets") and text.contains("until enemy End"), "Khan text exposes forced movement and expiry")
		if index == 2: check(text.contains("sacrificed within 2"), "Queen text exposes sacrifice range without duplicate guards")
	var roster := CardCatalogue.starter_army()
	check(roster.size() == 212 and CardCatalogue.all_units(2).size() == 106, "Both players receive the three hero alternatives in the expanded roster")
	check(roster[0].uuid == "squirrel-king-p1" and roster[3].uuid == "mole-artificer-p2", "Appending heroes preserves old IDs")

## Board summaries cover the playable roster and preserve the examples that distinguish hex text from full hover text.
func test_hex_effect_labels() -> void:
	var formatter := preload("res://scripts/ui/hex_effect_text.gd")
	var grey := HeroCatalogue.grey_squirrel_king(1)
	var grey_rows := formatter.rows(grey, 3)
	check(grey.effects[0].implicit and grey_rows.has("[lb]AS[rb] +2" + GameIcons.bb(&"shield", 1, 30) + "2"), "Grey King hides default Walk and shows Shield cost, strength and range")
	var red := CardCatalogue.squirrel_king(1)
	var heart := GameIcons.bb(&"heart", 1, 30)
	check(formatter.effect_label(red.effects[0], red).contains("Kindle"), "Fire names Kindle")
	var explorer := CardCatalogue.red_squirrel_explorer(1)
	var growth := formatter.effect_label(explorer.trigger_effects[0], explorer)
	check(growth.contains("+X") and not growth.contains("+Y"), "Explorer shows only maximum growth")
	var doctor := CardCatalogue.red_squirrel_doctor(1)
	check(formatter.rows(doctor, 3).has("[lb]AS[rb] +1/+1 " + heart), "Doctor names its life effect and action cost")
	var merchant := AdventurerCatalogue.guinea_pig_merchant(1)
	var merchant_rows := formatter.rows(merchant, 3)
	check(merchant_rows.has(GameIcons.bb(&"die", 1, 30) + ":+1 Soul") and merchant_rows.has("[lb]AS[rb] -1 Soul: Pierce") \
		and merchant_rows.has("[lb]AS[rb] -1 Soul: Instant"), "Merchant shows the Soul source and both spends")
	check(formatter.rows(merchant, 2, [merchant.trigger_effects[0]])[0].begins_with("[color=#ffd84a]"), "A fired rule remains visible even when the hex runs out of rows")
	for unit in CardCatalogue.all_units(1):
		for effect in unit.effects + unit.trigger_effects:
			var label := formatter.effect_label(effect, unit)
			check(not label.is_empty() and not label.contains("Special ability") and not label.contains("Linked effects"),
				"%s has a specific hex label for %s" % [unit.name, label])

## Shared formatting retains compact numeric rules/costs and the distinct native Mshield asset without altering effects.
func test_hover_conventions_and_mshield() -> void:
	var king := HeroCatalogue.grey_squirrel_king(1)
	check(not "\n".join(EffectText.unit_lines(king)).contains(GameIcons.action_path(&"move")), "Ordinary Walk 1 is implicit")
	var rogue := AdventurerCatalogue.dormouse_rogue(1)
	check(EffectText.unit_lines(rogue)[2].begins_with("[lb]S[rb]:") and EffectText.unit_lines(rogue)[2].contains(GameIcons.action_path(&"move")), "Special Walk 1 remains visible")
	var supply := EffectText.describe_effect(king.effects[1], king)
	check(supply.begins_with("[lb]AS[rb]:") and supply.contains("adjacent friend"), "Written consequences show explicit default AS before the colon")
	var shield := EffectText.describe_effect(king.effects[2], king)
	check(shield.contains(GameIcons.action_path(&"shield")) and not shield.contains("units on") and shield.begins_with("[lb]AS[rb]:"), "Numeric Shield includes AS before amount/icon/range")
	var red := CardCatalogue.squirrel_king(1)
	var trigger := EffectText.describe_effect(red.effects[0], red)
	check(trigger.ends_with("\nKindle"), "Kindle occupies its own line")
	var tamia := CardCatalogue.wild_tamia(1)
	var conversion := EffectText.describe_effect(tamia.effects[1], tamia)
	check(conversion.begins_with("[lb]S[rb] disable ") and conversion.ends_with(": +1 deploy"), "Disable conversion shares cost-before-colon notation")
	check(GameIcons.action_path(&"mshield") != GameIcons.action_path(&"shield"), "Magical protection uses a distinct purple icon")
	var cue := preload("res://scripts/board/board_trigger.gd").new()
	cue.setup(null, king, 0, "mshield", 1.5)
	check(cue.sprite_frames.get_frame_count(&"default") == 9 and not cue.sprite_frames.get_animation_loop(&"default"), "Mshield loads all nine native frames as finite recipient feedback")
	check(is_equal_approx(cue.lifetime, 1.5), "Mshield retains existing finite fade duration")
	cue.free()

## Additional user examples exercise shared contact, projected Fire, Return costs, Upgrade arity and global threshold wording.
func test_additional_hover_conventions() -> void:
	var guinea := CardCatalogue.wild_guinea_pig(1)
	var contact_text := EffectText.describe_effect(guinea.trigger_effects[0], guinea)
	check(contact_text.contains("hits:") and not contact_text.contains("any unit"), "Wild contact trigger omits an unrestricted victim")
	var marmot := CardCatalogue.wild_marmot(1)
	var return_text := EffectText.describe_effect(marmot.effects[1], marmot)
	check(return_text.begins_with("[lb]AS[rb] return ") and return_text.contains("+2"), "Marmot pays AS and Return for +2 Mshield")
	var lemming := CardCatalogue.wild_lemming(1)
	var fire_text := EffectText.describe_effect(lemming.effects[0], lemming)
	check(fire_text.contains("1F") and fire_text.contains("enemy") and not fire_text.contains("hexes occupied"), "Instant Fire keeps enemy ownership without exposing projection terminology")
	var archer := SynergyCatalogue.grey_squirrel_archer(1)
	check(EffectText.describe_effect(archer.trigger_effects[0], archer).begins_with("this unit wounds:"), "Own Wound trigger drops only the unrestricted victim")
	var warrior := SynergyCatalogue.grey_squirrel_warrior(1)
	check(EffectText.describe_effect(warrior.effects[1], warrior).contains("1/0 " + GameIcons.bb(&"upgrade") + " 2"), "Upgrade distinguishes its damage/range pair from recipient reach")
	var soul_text := EffectText.describe_effect(warrior.trigger_effects[0], warrior)
	check(soul_text.contains("friend") and soul_text.contains(" hits:"), "Warrior has no family or damage restriction")
	var guard := SynergyCatalogue.grey_squirrel_guardian(1)
	var guard_text := " ".join(EffectText.unit_lines(guard))
	check(guard_text.contains("with 3+ physical have") and not guard_text.contains("adjacent"), "Guardian wording exposes the global physical threshold")
	var beaver := SynergyCatalogue.beaver_warrior(1)
	check(" ".join(EffectText.unit_lines(beaver)).contains("over bombs have"), "Bomb-support aura uses a concise recipient clause")

## Compound resource/participant choices share concise text without changing their costs, ownership or retained selection stages.
func test_compound_wording() -> void:
	var courier := SynergyCatalogue.jerboa_courier(1)
	check(EffectText.describe_effect(courier.effects[1], courier).contains("transfer up to 2 counters between two units within 2 from this unit"), "Courier text names both range-bound participants")
	var sentinel := SynergyCatalogue.chinchilla_sentinel(1)
	check(" ".join(EffectText.unit_lines(sentinel)).contains("adjacent unit deployment does not trigger any ability"), "Sentinel text describes whole-event suppression")
	var rogue := AdventurerCatalogue.dormouse_rogue(1)
	check(EffectText.describe_effect(rogue.effects[0], rogue).contains("[lb]S[rb] -1 counter from adjacent "), "Rogue theft is described as a transfer")
	check(EffectText.describe_effect(rogue.effects[1], rogue).contains("-1 counter: defeat an enemy"), "Rogue defeat retains its counter payment")
	var hunter := AdventurerCatalogue.tamia_hunter(1)
	check(EffectText.describe_effect(hunter.effects[0], hunter).contains("-1 counter from adjacent ") and EffectText.describe_effect(hunter.effects[0], hunter).ends_with("Reset within 2"), "Hunter exposes counter-host and Reset radius")
	var shaman := AdventurerCatalogue.porcupine_shaman(1)
	check(EffectText.describe_effect(shaman.effects[1], shaman).ends_with("return two bashing units"), "Shaman hides duplicate choices without omitting its two participants")
	var summoner := AdventurerCatalogue.mouse_summoner(1)
	check(EffectText.describe_effect(summoner.effects[1], summoner).ends_with("deploy a friend there"), "Summoner retains target-hex deployment wording")
	var cleric := AdventurerCatalogue.guinea_pig_cleric(1)
	check(EffectText.describe_effect(cleric.effects[0], cleric).contains("+1 existing counter on adjacent "), "Cleric text preserves existing-counter eligibility")
	var bard := AdventurerCatalogue.tamia_bard(1)
	check(" ".join(EffectText.unit_lines(bard)).contains("adjacent units have"), "Bard aura preserves recipients of either owner")
	var scout := AdventurerCatalogue.jerboa_scout(1)
	check(EffectText.describe_effect(scout.effects[0], scout).begins_with("[lb]S[rb]:") and not RuleGuide.STICKERS.has("T"), "Scout uses S cost notation without a visible Tireless sticker")

## History guards describe the two clarified trigger anchors once, retaining the Jester's piercing Bow and Blue Mage target identity.
func test_final_trigger_wording() -> void:
	var blue := SynergyCatalogue.tamia_blue_mage(1)
	var blue_text := EffectText.describe_effect(blue.trigger_effects[0], blue)
	check(blue_text.begins_with("another friend Stuns any stunned unit:") and blue_text.contains("to that unit"), "Blue Mage text preserves another actor and exact captured target")
	var jester := AdventurerCatalogue.jerboa_jester(1)
	var jester_text := EffectText.describe_effect(jester.trigger_effects[0], jester)
	check(jester_text.contains("enters this unit's region and gains control of it: 3P") and jester_text.ends_with("to it"), "Jester identifies the entering enemy and shows Pierce")
