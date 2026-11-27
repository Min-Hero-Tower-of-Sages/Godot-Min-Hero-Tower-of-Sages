class_name EffectScaling
extends RefCounted

## Resolves an effect's "Scales with" choice into its base amount, before STAB,
## type matchups, criticals, armor and reflection. Every amount-producing kind
## (damage, heal, shield, over-time ticks, recoil) honours the chosen source,
## so a mod can scale a heal with Attack or base damage on the user's Health.
## NONE is a flat amount: no stat is added. Recovered content always names its
## source explicitly, so it never takes the flat path.

const LegacyMath = preload("res://src/domain/battle/legacy_combat_math.gd")
const LegacyModifiers = preload("res://src/domain/battle/legacy_combat_modifiers.gd")

## Rolls the base amount, drawing exactly what the recovered code draws: one
## unit roll for a stat or percentage source, and for a flat amount an integer
## bonus roll only when the effect has a random bonus.
static func roll(effect: EffectDefinition, actor: CombatantState, content: ContentCatalog, combatants: Dictionary, rng: BattleRng) -> float:
	if effect.scaling == EffectDefinition.Scaling.NONE:
		return float(effect.amount + (rng.next_int(effect.random_bonus + 1) if effect.random_bonus > 0 else 0))
	return amount(effect, actor, content, combatants, rng.next_unit())

## The average base amount (power + bonus / 2) the legacy AI plans with.
## A 0.5 roll reproduces the source's average power exactly.
static func expected(effect: EffectDefinition, actor: CombatantState, content: ContentCatalog, combatants: Dictionary) -> float:
	if effect.scaling == EffectDefinition.Scaling.NONE:
		return effect.amount + effect.random_bonus / 2.0
	return amount(effect, actor, content, combatants, 0.5)

## Base amount for the effect's source with a given roll in [0, 1).
## Attack/Healing use the recovered formula with the user's effective stat.
## Percent options take amount (+ rolled bonus) percent of the user's maximum
## Health or Energy, truncated like the recovered percentage effects.
static func amount(effect: EffectDefinition, actor: CombatantState, content: ContentCatalog, combatants: Dictionary, random_unit: float) -> float:
	match effect.scaling:
		EffectDefinition.Scaling.ATTACK:
			return float(LegacyMath.calculate_scaled_amount(effect.amount, effect.random_bonus, LegacyModifiers.effective_attack(actor, content, combatants), actor.level, random_unit))
		EffectDefinition.Scaling.HEALING:
			return float(LegacyMath.calculate_scaled_amount(effect.amount, effect.random_bonus, LegacyModifiers.effective_healing(actor, content, combatants), actor.level, random_unit))
		EffectDefinition.Scaling.HEALTH_STAT_PERCENT:
			return _percent_of(actor.max_health, effect, random_unit)
		EffectDefinition.Scaling.ENERGY_STAT_PERCENT:
			return _percent_of(actor.max_energy, effect, random_unit)
	return float(effect.amount) + float(effect.random_bonus) * clampf(random_unit, 0.0, 0.999999)

static func _percent_of(maximum: int, effect: EffectDefinition, random_unit: float) -> float:
	var percent := float(effect.amount) + float(effect.random_bonus) * clampf(random_unit, 0.0, 0.999999)
	return float(int(float(maximum) * percent / 100.0))
