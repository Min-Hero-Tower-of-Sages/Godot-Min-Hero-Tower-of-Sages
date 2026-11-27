class_name SelfDamageEffectExecutor
extends EffectExecutor

const ScalingRules = preload("res://src/domain/battle/effect_scaling.gd")

func execute(effect: EffectDefinition, context: Dictionary) -> void:
	var actor: CombatantState = context.actor
	var amount: int
	if effect.kind == EffectDefinition.Kind.HEALTH_PERCENT_DAMAGE:
		amount = int(float(actor.max_health) * float(effect.amount) / 100.0)
	else:
		var shared: Dictionary = context.shared_amounts
		var key := "%s:self_damage" % effect.id
		if shared.has(key):
			amount = int(shared[key])
		else:
			amount = int(ScalingRules.roll(effect, actor, context.content, context.combatants, context.rng))
			shared[key] = amount
	var requested := amount
	var absorbed := 0
	if not actor.battle_mod_shield_active:
		absorbed = mini(actor.shield, requested)
		actor.shield -= absorbed
		actor.health = maxi(0, actor.health - (requested - absorbed))
	context.emit.call(&"self_damage", actor.instance_id, actor.instance_id, {"amount": requested - absorbed if not actor.battle_mod_shield_active else 0, "absorbed": absorbed, "health": actor.health})
	if actor.health <= 0 and not actor.defeated:
		actor.defeated = true
		context.emit.call(&"defeated", actor.instance_id, actor.instance_id, {})
