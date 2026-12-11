extends Node

## Connects ModifierCategories.enforce to the `updated` signal of every ingredient in the pantry.
##
## Why a signal and not a script extension: Ingredient (and RunData, whose static isMultiModifierEnabled gates
## addModifier) are class_name scripts, and taking over a class_name script's path with ModLoader makes later
## scripts fail with "Could not find class ...". GML hooks need script source, which the game does not ship.
## Every way a modifier gets onto an ingredient (addModifier, or assigning `modifiers`) emits `updated`
## synchronously, so a handler there runs before anything reads the modifiers.
##
## The round deck, hand and discard pile hold the same Ingredient objects as the master deck, so watching the
## master deck covers them. Known gap: during scoring the game works on clones (ScoringCalculator.calculate);
## a modifier added to a clone mid-make (e.g. Mutated spreading) is resolved on the real ingredient right away,
## but the clone may keep both until that make ends.

const Categories := preload("res://mods-unpacked/ItsKaleb-ModifierCategories/modifier_categories.gd")
const CategoryText := preload("res://mods-unpacked/ItsKaleb-ModifierCategories/category_text.gd")

## Fallback sweep interval: catches ingredients whose deck was replaced without onMasterDeckChanged.
const SWEEP_SECONDS := 0.5

var _run_data: RunData = null
var _connected: Dictionary[int, bool] = {}   # ingredient instance id -> connected
var _since_sweep := 0.0


func _process(delta: float) -> void:
	# Category lines on modifier and sauce tooltips follow the rule: on in a categorized run, vanilla everywhere else. Cheap when nothing changed.
	CategoryText.update(Categories.is_active())

	var data := RunData.getData()
	if data != _run_data:
		_run_data = data
		_connected.clear()
		if data != null:
			data.onMasterDeckChanged.connect(sweep)
			sweep()
	_since_sweep += delta
	if _since_sweep >= SWEEP_SECONDS:
		_since_sweep = 0.0
		sweep()


## Connects new ingredients and resolves any conflict already present (e.g. from a loaded save).
func sweep() -> void:
	if not Categories.is_active():
		return
	for ing: Ingredient in RunData.getMasterDeck():
		var key := ing.get_instance_id()
		if not _connected.has(key):
			# A WeakRef, not the ingredient: binding the ingredient to its own signal would be a reference cycle
			# and the ingredient (a RefCounted Resource) would never be freed.
			ing.updated.connect(_on_ingredient_updated.bind(weakref(ing)))
			_connected[key] = true
		Categories.enforce(ing)


func _on_ingredient_updated(ref: WeakRef) -> void:
	Categories.enforce(ref.get_ref() as Ingredient)
