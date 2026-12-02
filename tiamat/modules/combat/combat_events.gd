class_name CombatEventBus
extends Node

## What happened in the combat module, for higher modules and the game to
## react to (quests, collections, skill experience, sounds). Only the combat
## module emits these. An argument named `<kind>_id` (or ending in
## `_<kind>_id`) is the id of an entry of that kind of content (`GameEvent`);
## `position` is where in the world it happened (global), where a sound of it
## plays (`GameAudio`).

## A hostile creature was defeated at `position`; `combat_xp` is its
## `EnemyData.combat_xp` (an elite form's share of it, `EliteData.xp_scale`).
signal enemy_defeated(enemy_id: StringName, combat_xp: int, position: Vector2)
## An enemy in an elite form (`EliteData`) was defeated, after `enemy_defeated`.
signal elite_defeated(elite_id: StringName, enemy_id: StringName, position: Vector2)

## The player swung the weapon `weapon_item_id`, hitting or not.
signal attack_swung(weapon_item_id: StringName)
## The player rolled out of the way (`DodgeRoll`).
signal player_dodged
## The player's roll slipped a hit that would have hurt them (`DodgeRoll`,
## `Hurtbox.evaded`); with the roll's `riposte_seconds`, their next attack
## lands critical.
signal player_evaded
## A hostile creature noticed the player at `position` and began to hunt them
## (`FightState.hunter_alerted`), or their hit woke it.
signal enemy_alerted(enemy_id: StringName, position: Vector2)
## A hostile creature was hurt for `amount` at `position`; `critical` when a
## critical hit of the player's hurt it (`WeaponUse.rolls_critical()`).
signal enemy_hurt(enemy_id: StringName, amount: int, position: Vector2, critical: bool)
## A hit left a hostile creature at its kind's `EnemyData.enrage_below` share
## of its health, at `position`, and it began to rage (`CreatureRage`).
signal enemy_enraged(enemy_id: StringName, position: Vector2)
## The player was hurt for `amount`.
signal player_hurt(amount: int)
## The afflictions on the player changed (`PlayerHurtbox`): one took hold,
## one wore off, or they were lifted.
signal player_afflictions_changed
## The player lost all their health and woke up again; `money_lost` is what
## the defeat cost (`CombatSettings.defeat_money_loss_percent`).
signal player_defeated(money_lost: int)
## A creature began hunting the player, who was in no fight (`FightState`).
signal fight_started
## No creature has hunted the player for `CombatSettings.fight_calm_seconds`,
## or the player left them behind.
signal fight_ended
