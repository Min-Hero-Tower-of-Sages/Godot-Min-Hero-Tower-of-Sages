class_name ShieldEffectExecutor
extends EffectExecutor

const ScalingRules = preload("res://src/domain/battle/effect_scaling.gd")

func execute(effect: EffectDefinition, context: Dictionary) -> void:
	var actor: CombatantState = context.actor
	var target: CombatantState = context.target
	var amount := int(ScalingRules.roll(effect, actor, context.content, context.combatants, context.rng))
	if amount > target.shield:
		target.shield = amount
		target.max_shield = amount
	context.emit.call(&"shield_set", actor.instance_id, target.instance_id, {"amount": target.shield, "max_shield": target.max_shield})
