---
name: feral-card-wording
description: Use when writing, interpreting, editing or reviewing Feral Kingdom card effects, costs, trigger text, tooltips, catalogue lists and rules examples.
---

# Feral Kingdom card wording

Write rules, documentation, code and comments in English. Compare the edited card with its catalogue factory. Preserve unedited timing, reach, eligibility and costs. Read docs/GENERAL_RULES.md and docs/RULINGS.md for interaction rules. Update scripts/ui/rule_guide.gd and the shared EffectText and HexEffectText formatters when terminology changes. Use object definitions for behavior. Never parse prose into executable rules.

## Participants

- This unit means the effect source (SELF), including a unit using a copied effect. Use it explicitly when the actor changes.
- Subject in author notes means the triggering actor (EVENT_SUBJECT). The triggering recipient is EVENT_TARGET. Neither changes after a subsequent step. The current phrase has its own subject and choices.
- In printed text prefer concrete nouns such as the attacker, the defender, the wounded unit, or that enemy. Use it only with one clear antecedent. Itself refers to the current actor. Its indicates possession. Repeat the noun if two units could qualify.
- An omitted action actor or counter recipient defaults to this unit. State any different actor or recipient. A friend includes this unit when eligible. Another friend excludes it. Another unit excludes only this unit. An enemy belongs to the opposing player. Specify hand, defeated or another zone when relevant.
- Here means this unit's hex. Use there only after naming exactly one hex. A former hex is the recorded location before departure. Use the returned unit's former hex for Return. Never replace a departed unit with a new occupant unless a hex was explicitly chosen.
- Adjacent means exactly one hex away. Within N includes distance zero unless the rule excludes it. Give one choice for a singular noun and apply to every eligible recipient for each or all.

## Events and ongoing states

| Role | At entry | While unresolved |
| --- | --- | --- |
| Either participant | Bashes | Bashing |
| Attacker | Charges | Charging |
| Defender | Defends | Defending |

Charge and Endure describe opposite roles in one Bash. Keep the entering unit as event subject and the defender as event recipient. Use the role of the unit named in the sentence. Example: This unit Endures: Return the attacker. For an aura use Adjacent Bashing friends have +2/+0.

Name the attack at declaration. Write This unit uses Fire even for an empty hex. For Cannon specify each friend on its line. Avoid generic targets as a verb. Attacks includes Charge, Bow, Fire and Cannon. Hit means contact including zero damage. Wound requires positive life loss. Count each affected unit separately. Death, Disable, Sacrifice, Return and Reset are distinct. A unit moves voluntarily when it Walks or Flies. It is moved when another unit displaces it.

For an enemy entering and taking control, name that enemy. Control changes alone have no unit subject. Example: An enemy enters this unit's region and gains control of it: 3P Bow to that enemy.

## Compact notation

- Put costs before a colon. [AS] spends an action and pays self-Stun 1. [A] spends only an action. [S] pays only self-Stun. [3S] pays three self-Stun. [A2S] pays an action and two self-Stun. [] pays only the written cost. Self-Stun makes the unit inactive. Give no command marker to automatic triggers.
- Print gains with + and payments or removals with -. Identify the donor. Use positive X for a chosen payment and retain its paid value. Define calculated X and the capture time, such as current life immediately before Sacrifice.
- Omit ordinary [AS] Walk 1 from descriptions while keeping it playable. Show every exception. Use amount, stickers, action, reach in that order. F means Instant, P means Pierce and Kindle appears on its own line. When Fire hits a survivor, Kindle gives its user +1 Ember. A miss, immunity or defeat grants none.
- Use action icons in the game, including Shield and Mshield. Use words in editable lists. Life shows signed current/maximum before the heart. Omit “to itself” for implicit gains. Only parchment action buttons suppress the standard [AS] prefix. Physical precedes magical in +X/+Y. Bow, Cannon and Upgrade pairs give damage then range. Keep a separate recipient radius.
- Use then for sequential steps and you may for an optional decision. State duration, once-per-turn limits and conditions explicitly. Verify each printed line against the live deckbuilder, the compact label and payment behavior.
