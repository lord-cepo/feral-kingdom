## Object-authored Wild rodent rules; reusable definitions delegate choices and ordering to the managed runner.
class_name WildRules
extends RefCounted

## Mara observes the disabled card's ownership after it enters defeated, never a deployed-only target query or the disabling actor's owner.
## Each friendly Disable permanently raises Mara's own Cannon damage and range. enemy Disable raises its own current/maximum life instead.
static func grow_on_disable(friendly: bool) -> Effect:
	var disabled := QuerySelector.new()
	disabled.relative_owner = Enum.YOU if friendly else Enum.OPP
	var event := Effect.EventPhrase.observe(&"disable", QuerySelector.new(), disabled)
	var gain := Verbs.upgrade_cannon(1, 1) if friendly else Verbs.up_life(1, 1)
	return Effect.on_event(event, Effect.ConsequencePhrase.new(Selectors.Self.new(), gain,
		Selectors.Self.new(), Effect.Phrase.TargetMode.ALL))

## Wild Tamia pays self-Stun and disables one friendly nonhero for a deployment.
static func disable_for_deployment() -> Effect:
	var owner := QuerySelector.new(TargetRef.Kind.PLAYER)
	owner.relative_owner = Enum.YOU
	var cost := AdventurerRules.disable_cost()
	cost.target.excluded_type = Enum.type.HERO
	return SynergyRules.command(SynergyRules.phrase(Verbs.grant_deployments(1), owner, true), 1, false, cost)

## Grey Squirrel pays activity but no player action to give one adjacent friend +1 Bow damage and range through the current turn's End cleanup.
## Recipient-bound TimedGrant survives source departure, affects captured Bow values, and expires after End followups; it is not a permanent counter.
static func prepare_bow() -> Effect:
	var adjacent := Selectors.UnitsOn.new(DistanceSelector.new(1)).where(WoodlandRules.friends())
	return Collection.grant_action_values(&"bow", [1, 1], adjacent, false, true)

## Wild Marmot returns an adjacent friend with AS before choosing another deployed friend for protection.
static func return_friend() -> Effect:
	var verb := Verbs.return_to_hand()
	verb.atomic_cost = true
	var cost := Effect.CostPhrase.new(Selectors.Self.new(), verb, SynergyRules.friends_within(1, true))
	var effect := SynergyRules.command(SynergyRules.phrase(Verbs.mshield(2), FrontierCatalogue.other_friends()), 1, true, cost)
	effect.condition = SeparateReturnRecipient.new()
	return effect

## The adjacent friend leaves play during payment and cannot be the only available Mshield recipient.
class SeparateReturnRecipient extends Condition:
	## Command availability checks for two distinct other friends before committing either cost.
	func test(ctx: RuleContext) -> bool:
		return FrontierCatalogue.other_friends().resolve(ctx).size() >= 2

## Dormouse's Deploy trigger chooses exactly one adjacent unit of either owner; the event subject must be SELF.
## Exact distance one excludes the deploying card and every occupant on its own hex; no activity cost accompanies Deploy.
static func return_on_deploy() -> Effect:
	var deployed := Effect.EventPhrase.observe(&"deploy", Selectors.Self.new(), QuerySelector.new(TargetRef.Kind.HEX),
		TargetRef.Kind.UNIT, TargetRef.Kind.HEX)
	return Effect.on_event(deployed, Effect.ConsequencePhrase.new(Selectors.Self.new(), Verbs.return_to_hand(), DistanceSelector.new(1)))

## Jerboa observes only an enemy declaring Bash against SELF and returns that captured attacker, never a replacement occupant.
## Triggered Return requires no activity payment and the shared zone action cancels the abandoned encounter without Flee.
static func return_bash_attacker() -> Effect:
	var enemy := QuerySelector.new()
	enemy.relative_owner = Enum.OPP
	var attacked := Effect.EventPhrase.observe(&"bash", enemy, Selectors.Self.new(),
		TargetRef.Kind.UNIT, TargetRef.Kind.UNIT, &"target")
	var response := Effect.on_event(attacked, Effect.ConsequencePhrase.new(Selectors.Self.new(), Verbs.return_to_hand(),
		Selectors.Reference.new(Selectors.Anchor.EVENT_SUBJECT), Effect.Phrase.TargetMode.ALL))
	response.rule_text = "This unit defends: Return the attacker."
	return response

## Chinchilla's own Deploy grants one remaining deployment to its owner, never an action or automatic placement.
static func deployment_on_deploy() -> Effect:
	var deployed := Effect.EventPhrase.observe(&"deploy", Selectors.Self.new(), QuerySelector.new(TargetRef.Kind.HEX),
		TargetRef.Kind.UNIT, TargetRef.Kind.HEX)
	var owner := QuerySelector.new(TargetRef.Kind.PLAYER)
	owner.relative_owner = Enum.YOU
	return Effect.on_event(deployed, Effect.ConsequencePhrase.new(Selectors.Self.new(), Verbs.grant_deployments(1),
		owner, Effect.Phrase.TargetMode.ALL))

## Hedgehog gains persistent physical and magical counters on actual received Hit, including zero damage and magical attacks.
## Own attacks, misses and immunity-prevented contact do not qualify; the captured victim identity survives lethal contact.
static func grow_on_received_hit() -> Effect:
	var hit := Effect.EventPhrase.observe(&"hit", QuerySelector.new(), Selectors.Self.new())
	var physical := Effect.ConsequencePhrase.new(Selectors.Self.new(), Verbs.change_counter(1),
		Selectors.PropertyOf.new(Selectors.Self.new(), UnitInfo.PHYSICAL_COUNTER), Effect.Phrase.TargetMode.ALL)
	var magical := Effect.ConsequencePhrase.new(Selectors.Self.new(), Verbs.change_counter(1),
		Selectors.PropertyOf.new(Selectors.Self.new(), UnitInfo.MAGICAL_COUNTER), Effect.Phrase.TargetMode.ALL)
	return Effect.on_event(hit, Effect.ConsequenceSequence.new([physical, magical]))

## Chinchilla's captured own-death trigger chooses another deployed friend for the shared Return-and-effect-deploy mutation.
## Choices remain UNIT identities across acknowledgements; a source already recovered by an earlier activation is ineligible.
static func replace_on_death() -> Effect:
	var death := Effect.EventPhrase.observe(&"die", Selectors.Self.new(), QuerySelector.new(TargetRef.Kind.HEX),
		TargetRef.Kind.UNIT, TargetRef.Kind.HEX)
	var effect := Effect.on_event(death, Effect.ConsequencePhrase.new(Selectors.Self.new(), Verbs.return_and_deploy(), WoodlandRules.friends()))
	effect.policy = Effect.Policy.OPTIONAL
	effect.rule_text = "This unit dies: you may Return a friend, then deploy this unit on that friend's former hex."
	return effect



## Porcupine collects one friendly UNIT, a positive stored counter PROPERTY on that unit, then X, and ordinary activity before committing atomically.
## The paid counter amount at cost_1 grants exactly X Soul; definitions retain neither the chosen host nor amount.
static func harvest_counters(friendly: Selector) -> Effect:
	var choose_host := Effect.CostPhrase.new(Selectors.Self.new(), Verbs.choose_counter_unit(), friendly)
	var counters := Selectors.CountersOf.new(Selectors.Completed.new(&"cost_choice_0", &"targets", TargetRef.Kind.UNIT))
	var remove := Effect.CostPhrase.new(Selectors.Self.new(), Verbs.decrement_choice(), counters)
	var cost := Effect.CostBundle.new([choose_host, remove, Collection.action_cost()])
	var gain := Effect.Verb.new(&"change_counter", Action.change_counter, Action.can_change_counter,
		TargetRef.Kind.UNIT, TargetRef.Kind.PROPERTY, [RuleNumber.paid_amount(1)])
	var effect := Effect.new(cost, null, Effect.ConsequencePhrase.new(Selectors.Self.new(), gain,
		Selectors.PropertyOf.new(Selectors.Self.new(), &"Soul"), Effect.Phrase.TargetMode.ALL))
	effect.cost_label = &"AC"
	return effect

## Porcupine chooses a positive Soul payment, pays ordinary activity, then Stuns one chosen enemy with that frozen X duration.
## Omitted range is unlimited (-1); the deployed-enemy query and shared hostile-Stun resolver own eligibility and counter-preserving mutation.
static func stun_with_souls() -> Effect:
	var souls := Effect.CostPhrase.new(Selectors.Self.new(), Verbs.decrement_choice(),
		Selectors.PropertyOf.new(Selectors.Self.new(), &"Soul"))
	var cost := Effect.CostBundle.new([souls, Collection.action_cost()])
	var enemy := QuerySelector.new()
	enemy.relative_owner = Enum.OPP
	enemy.state = Enum.t_state.DEPLOYED
	var stun := Effect.Verb.new(&"stun", Action.stun, Action.can_stun,
		TargetRef.Kind.UNIT, TargetRef.Kind.UNIT, [RuleNumber.paid_amount(0), -1, false])
	var effect := Effect.new(cost, null, Effect.ConsequencePhrase.new(Selectors.Self.new(), stun,
		enemy))
	effect.cost_label = &"AC"
	return effect

## Flying Squirrel's [A2S] replaces ordinary one-Stun payment with two self-Stun, then chooses a normal Fly-3 destination.
## The payer must be active; ordinary route/landing checks apply and the enclosing command still spends one player action.
static func tiring_fly() -> Effect:
	var cost := Effect.CostPhrase.new(Selectors.Self.new(), Verbs.pay_activity(false, 2), Selectors.Self.new())
	var effect := Collection.with_action_policy(Effect.ConsequencePhrase.new(Selectors.Self.new(),
		Verbs.movement(3, true), DistanceSelector.within(3)), false, false, cost)
	effect.cost_label = &"A2S"
	return effect
