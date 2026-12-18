extends Node

const Harness = preload("res://scripts/runtime/headless_match.gd")
const SaveState = preload("res://scripts/runtime/match_snapshot.gd")

var harness := Harness.new()
var failures := 0
var checks := 0


## Runs the headless checkpoint fixture in its own scene. The runner uses the real
## deployment, trigger confirmation, target choice and phase continuation paths.
func _ready() -> void:
	_run.call_deferred()


## Checks that a checkpoint isolates mutable records and that the same decision
## suffix reconstructs a pending opponent-owned trigger on each branch.
## Compare optimized menus and geometry with direct queries before branching.
## Use legacy setup because this two-card fixture explicitly tests hero deployments.
func _run() -> void:
	var first := CardCatalogue.squirrel_king(1)
	var second := CardCatalogue.mole_artificer(2)
	var army: Array[UnitInfo] = [first, second]
	if not _check(harness.start(army, 1, 8, 1, true), "Start the headless fixture"):
		_finish()
		return
	var opening := harness.decision()
	_check_spatial_queries()
	var expected: Array[Dictionary] = []
	for tile in Match.map:
		if Match.can_deploy(first.iun, tile.hex_id):
			expected.append({"kind": "deploy", "unit": first.iun, "hex": tile.hex_id})
	_check(opening.options == expected, "Deployment menu matches authority in stable tile order")
	var enemies := QuerySelector.new()
	enemies.relative_owner = Enum.OPP
	var pattern := Effect.EventPhrase.observe(&"deploy", enemies, QuerySelector.new(TargetRef.Kind.HEX),
		TargetRef.Kind.UNIT, TargetRef.Kind.HEX)
	var consequence := Effect.ConsequencePhrase.new(Selectors.Self.new(), Verbs.change_counter(1),
		Selectors.PropertyOf.new(Selectors.Self.new(), UnitInfo.PHYSICAL_COUNTER))
	var trigger := Effect.new(null, pattern, consequence)
	trigger.policy = Effect.Policy.OPTIONAL
	first.trigger_effects.append(trigger)
	var initial := harness.checkpoint()
	var rng := RandomNumberGenerator.new()
	rng.seed = 712
	for draw in 8:
		_check(harness.sample_option(rng) in opening.options, "Rollout sampler returns a legal opening deployment")
	_check(harness.decision() == opening, "Sampling leaves the live picker and action allowances intact")
	if not _check(harness.submit(1, opening.options[0]), "Deploy the first hero"):
		_finish()
		return

	var worker := preload("res://tools/mcts_self_play.gd").new()
	worker.checkpoint = initial
	worker.suffix.append({"player": 1, "option": opening.options[0]})
	worker.settled_steps = 1
	var settled := harness.decision()
	_check(worker._prepare_search(settled) and worker.suffix.is_empty(), "Search captures only the new settled root")
	_check(worker._restore() == settled and worker._restore() == settled, "Live and restored search roots agree")
	worker.free()
	var physical := TargetRef.property(TargetRef.unit(0), UnitInfo.PHYSICAL_COUNTER)
	Match.get_property(physical).value = 3
	_add_counter(Match.players[1].props, "player_counter", Enum.p_target.PLAYER)
	_add_counter(Match.map[0].props, "hex_counter", Enum.p_target.HEX)
	_add_counter(Match.props, "match_counter", Enum.p_target.STATIC)
	var grant := TimedGrant.modifiers(Match.allocate_timed_grant_id(), TargetRef.unit(0), [2, -1], 1, 99)
	first.timed_grants.append(grant)
	var queued := FireAttack.new()
	queued.source_id = first.iun
	queued.owner = first.player
	queued.origin_hex = first.ihx
	queued.target_hex = first.ihx
	queued.amount = 2
	queued.pierce = true
	queued.declared_turn = Match.turn_number
	queued.outcome = {"preview": {"amount": 2}}
	Match.pending_attacks.append(queued)

	var checkpoint := harness.checkpoint()
	if not _check(checkpoint != null, "Capture the settled boundary"):
		_finish()
		return
	var baseline := first.printed_state
	var saved_state := JSON.stringify(SaveState._capture_state())
	var next_event := EffectEvent._next_occurrence_id
	var next_grant := Match._next_timed_grant_id
	var deploy := harness.decision()
	var suffix: Array[Dictionary] = [{"player": 2, "option": deploy.options[0]}]

	queued.outcome.preview.amount = 99
	grant.parameters[0] = 99
	Match.get_property(physical).value = 99
	Match.players[1].props[0].value = 99
	Match.map[0].props[0].value = 99
	Match.props[0].value = 99
	Match.turn_number = 99
	Match._next_timed_grant_id = 99
	EffectEvent._next_occurrence_id = 99
	var empty: Array[Dictionary] = []
	if not _check(harness.restore_snapshot(checkpoint, empty), "Restore the boundary after mutations"):
		_finish()
		return
	_check(is_same(first.printed_state, baseline), "Branches share the printed baseline")
	_check(JSON.stringify(SaveState._capture_state()) == saved_state, "Counters, grants, queued Fire and turn state round-trip")
	_check(Match.pending_attacks[0].outcome.preview.amount == 2, "Nested combat outcome is isolated from branch mutations")
	_check(EffectEvent._next_occurrence_id == next_event and Match._next_timed_grant_id == next_grant,
		"Both rules ID allocators rewind exactly")

	if not _check(harness.restore_snapshot(checkpoint, suffix), "Rebuild the optional trigger from the deployment choice"):
		_finish()
		return
	var confirm := harness.decision()
	if not _check(confirm.get("player") == 1 and Match.active_player == 2 and confirm.options.size() == 2,
			"The pending trigger belongs to the opponent of the active player"):
		_finish()
		return
	var pending_worker := preload("res://tools/mcts_self_play.gd").new()
	pending_worker.checkpoint = initial
	pending_worker.suffix.append({"player": 1, "option": opening.options[0]})
	pending_worker.suffix.append(suffix[0])
	pending_worker.settled_steps = 1
	_check(pending_worker._prepare_search(confirm) and pending_worker.suffix == suffix,
		"Pending search checkpoints the settled prefix and retains only the trigger command")
	_check(pending_worker._restore() == confirm and pending_worker._restore() == confirm,
		"Repeated searches rebuild the opponent-owned picker")
	pending_worker.free()
	if not _check(harness.restore_snapshot(checkpoint, suffix), "Restore the counter and combat fixture"):
		_finish()
		return
	_check(harness.checkpoint() == null, "A busy runner retains the previous checkpoint and suffix")
	_check(harness.sample_option(rng) in confirm.options and harness.decision() == confirm,
		"Rollout sampler can draw from an opponent-owned trigger without confirming it")
	_check(harness.submit(1, {"kind": "confirm_effect", "accepted": false}), "Decline the trigger")
	var declined := JSON.stringify(SaveState._capture_state())

	suffix.append({"player": 1, "option": {"kind": "confirm_effect", "accepted": true}})
	if not _check(harness.restore_snapshot(checkpoint, suffix), "Restore and accept the same trigger"):
		_finish()
		return
	var target := harness.decision()
	if not _check(target.get("player") == 1 and target.options.size() == 1, "Rebuild the exact property picker"):
		_finish()
		return
	_check(harness.submit(1, target.options[0]), "Apply the retained consequence")
	_check(Match.get_property(physical).value == 4, "Accepted effect changes the counter once")

	suffix.pop_back()
	_check(harness.restore_snapshot(checkpoint, suffix) and harness.decision() == confirm, "Restore the first branch again")
	_check(harness.submit(1, {"kind": "confirm_effect", "accepted": false}), "Decline after exploring the accepted branch")
	_check(JSON.stringify(SaveState._capture_state()) == declined, "Sibling branch produces the same result in either order")
	_finish()


## _run compares fixed-board lookups with axial distance, including zero and oversized radii.
func _check_spatial_queries() -> void:
	var center := Match.map[0]
	var ctx := RuleContext.new(TargetRef.hex(center.hex_id))
	for radius in [0, 1, 3, 100]:
		for inside in [false, true]:
			var selector := DistanceSelector.new(radius)
			selector.include_inside = inside
			var expected: Array[int] = []
			for tile in Match.map:
				var steps := DistanceSelector.hex_distance(center.coordinate, tile.coordinate)
				if steps == radius or (inside and steps < radius): expected.append(tile.hex_id)
			var actual: Array[int] = []
			for ref in TargetResolver.resolve(selector, TargetRef.Kind.HEX, ctx).candidates:
				actual.append(ref.id)
			_check(actual == expected, "Cached distances preserve ordered rings and disks")


## Adds one runtime counter on a non-unit host for the checkpoint isolation fixture.
func _add_counter(properties: Array[Prop], key: String, host_kind: Enum.p_target) -> void:
	var counter := Prop.new()
	counter.name = key
	counter.increment = Enum.p_increment.COUNTER
	counter.target = host_kind
	counter.value = 7
	properties.append(counter)


## Records a fixture assertion and returns its result so setup can abort safely.
func _check(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
	return condition


## Reports the fixture result to the repository's headless test runner.
func _finish() -> void:
	print("Simulation snapshot: %d checks, %d failures" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)
