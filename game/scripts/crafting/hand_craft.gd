class_name HandCraft
extends RefCounted

# Regras de fabricação do jogador (mesmas do CraftingSystem offline).

const SKILL_WEIGHT := 0.6
const LEVEL_TO_QUALITY := 1.0
const VARIANCE := 5.0


static func quality(skill_level: float, ingredient_quality: float) -> float:
	var skill_q := skill_level * LEVEL_TO_QUALITY
	var base := skill_q if ingredient_quality < 0.0 else lerpf(ingredient_quality, skill_q, SKILL_WEIGHT)
	return clampf(base + randf_range(-VARIANCE, VARIANCE), ItemInstance.MIN_QUALITY, ItemInstance.MAX_QUALITY)
