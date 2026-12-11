extends GutTest
## Modifier Categories tests. Run them with scripts/run-tests.sh, which copies the mod and this folder into a
## decompiled Sushiamo project (as res://mods-unpacked/ItsKaleb-ModifierCategories and res://modcat_tests) and runs GUT.

const Categories := preload("res://mods-unpacked/ItsKaleb-ModifierCategories/modifier_categories.gd")
const Enforcer := preload("res://mods-unpacked/ItsKaleb-ModifierCategories/category_enforcer.gd")
const CategoryText := preload("res://mods-unpacked/ItsKaleb-ModifierCategories/category_text.gd")
const SORTED := "DECK_SORTED_PANTRY"
const OVERLOADED := "MEAT_PANTRY"


func _start(deck_id: String) -> void:
	RunData.newRun(RunConfig.new(deck_id, ResourcesDB.allNotebooks[0].id, ResourcesDB.allDifficulties[0].id, "MODCAT", true))


var _fakes: Array[Modifier] = []


func after_each() -> void:
	RunData._data = null
	CategoryText.restore()
	for m in _fakes:
		ResourcesDB.allModifiers.erase(m)
		_forget(m.id)
	_fakes.clear()


func _forget(id: String) -> void:
	Categories._category_of.erase(id)
	Categories._explicit.erase(id)
	Categories._auto_done.erase(id)


## A modifier registered the way another mod would (in ResourcesDB.allModifiers), removed after the test.
func _fake(id: String, description: String) -> Modifier:
	var m := Modifier.new()
	m.id = id
	m.description = description
	ResourcesDB.allModifiers.append(m)
	_fakes.append(m)
	return m


func _mod(id: String) -> Modifier:
	var m := GetModifiers.getById(id)
	assert_not_null(m, "modifier " + id)
	return m


func _ids(ing: Ingredient) -> Array[String]:
	return ing.getModifierIds()


## A master-deck ingredient with the enforcer connected (what the mod's own node does every sweep).
func _watched_ingredient() -> Ingredient:
	var enforcer: Node = autofree(Enforcer.new())
	add_child(enforcer)
	enforcer.sweep()
	var ing: Ingredient = RunData.getMasterDeck()[0]
	ing.removeAllModifiers()
	return ing


# ---------------------------------------------------------------- pure rule

func test_resolve_newest_in_category_wins() -> void:
	var mods: Array[Modifier] = [_mod("SPICY"), _mod("SEASONED"), _mod("MODIFIER_AGED")]
	var ids: Array[String] = []
	for m in Categories.resolve(mods): ids.append(m.id)
	assert_eq(ids, ["SEASONED", "MODIFIER_AGED"] as Array[String])


func test_resolve_uncategorized_never_conflicts() -> void:
	var a := Modifier.new(); a.id = "TEST_UNCAT_A"
	var b := Modifier.new(); b.id = "TEST_UNCAT_B"
	var mods: Array[Modifier] = [a, _mod("SPICY"), b]
	assert_eq(Categories.resolve(mods).size(), 3)


func test_every_vanilla_modifier_is_categorized() -> void:
	for m: Modifier in ResourcesDB.allModifiers:
		var script: Script = m.get_script()
		if script and script.resource_path.begins_with("res://resources/"):
			assert_ne(Categories.category_of(m.id), "", m.id + " has a category")


# ---------------------------------------------------------------- automatic categories

func test_rules_reproduce_the_vanilla_table() -> void:
	var checked := 0
	for m: Modifier in ResourcesDB.allModifiers:
		var script: Script = m.get_script()
		if script == null or not script.resource_path.begins_with("res://resources/"):
			continue
		var auto := Categories.classify_text(Categories.tr_text(m.description))
		assert_eq(auto[0], Categories.category_of(m.id), "%s (rule: %s)" % [m.id, auto[1]])
		checked += 1
	assert_eq(checked, 10, "all ten vanilla modifiers checked")


func test_another_mods_hype_modifier_goes_to_heat() -> void:
	assert_eq(Categories.classify_text("{h}+5 hype{}")[0], "HEAT")   # a modded "+5 hype" modifier


func test_new_modifier_is_auto_categorised() -> void:
	_fake("TEST_AUTO_HYPE", "{h}+9 hype{}")
	assert_eq(Categories.category_of("TEST_AUTO_HYPE"), "HEAT")
	assert_has(Categories.modifiers_in("HEAT"), "TEST_AUTO_HYPE")
	var mods: Array[Modifier] = [_mod("SPICY"), _fakes[0]]
	assert_eq(Categories.resolve(mods), [_fakes[0]] as Array[Modifier], "conflicts with Spicy, newest wins")


func test_no_matching_rule_means_no_conflicts() -> void:
	var a := _fake("TEST_AUTO_PLAIN_A", "Does {u}something{} odd")
	var b := _fake("TEST_AUTO_PLAIN_B", "Does {u}something{} else")
	assert_eq(Categories.category_of(a.id), "")
	var mods: Array[Modifier] = [a, _mod("SPICY"), b]
	assert_eq(Categories.resolve(mods).size(), 3)


func test_explicit_beats_auto_before_and_after() -> void:
	var before := _fake("TEST_EXPLICIT_FIRST", "{h}+1 hype{}")
	Categories.assign(before.id, "SPECIAL")
	assert_eq(Categories.category_of(before.id), "SPECIAL", "assigned before the scan")
	var after := _fake("TEST_EXPLICIT_LATER", "{h}+1 hype{}")
	assert_eq(Categories.category_of(after.id), "HEAT", "auto first")
	Categories.assign(after.id, "")
	assert_eq(Categories.category_of(after.id), "", "explicitly uncategorised afterwards")


func test_untranslated_key_is_retried_later() -> void:
	var m := _fake("TEST_AUTO_NO_STRINGS", "TEST_AUTO_NO_STRINGS_DESC")
	assert_eq(Categories.category_of(m.id), "")
	assert_false(Categories._auto_done.has(m.id), "not settled while its strings are missing")
	m.description = "{c:RETRIGGER}Retrigger{} twice"   # as if its translation had now been registered
	assert_eq(Categories.category_of(m.id), "SEASONING")


func test_phantom_ids_are_reported_and_harmless() -> void:
	Categories.assign("MODIFIER_EXTRA_EXTRA_SPICY", "HEAT")
	assert_has(Categories.phantom_ids(), "MODIFIER_EXTRA_EXTRA_SPICY")
	assert_does_not_have(Categories.phantom_ids(), "SPICY")
	var mods: Array[Modifier] = [_mod("SEASONED"), _mod("SPICY")]
	assert_eq(Categories.resolve(mods).size(), 2)
	_forget("MODIFIER_EXTRA_EXTRA_SPICY")


# ---------------------------------------------------------------- sauce tooltips

func _sauce(id: String) -> SauceRes:
	for s: SauceRes in ResourcesDB.allSauces:
		if s.id == id:
			return s
	fail_test("sauce " + id)
	return null


func _sauce_label(id: String) -> String:
	return Categories.category_label(Categories.sauce_modifier_id(_sauce(id)))


func test_category_labels() -> void:
	assert_eq(Categories.category_label("SPICY"), "Category: Heat")
	assert_eq(Categories.category_label("MUSHY"), "Category: Temperature")
	assert_eq(Categories.category_label("NOT_A_MODIFIER"), "", "uncategorized: no line")
	assert_eq(_sauce_label("SPICY_SAUCE"), "Category: Heat")
	assert_eq(_sauce_label("SALTY_SAUCE"), "Category: Seasoning")
	assert_eq(_sauce_label("CRYO_PONZU"), "Category: Temperature", "no exported modifier")
	assert_eq(_sauce_label("XO_SAUCE"), "", "random modifier: no line")
	assert_eq(_sauce_label("RAYU"), "", "copies modifiers: no line")


func test_every_modifier_sauce_gets_a_line() -> void:
	for id in ["SPICY_SAUCE", "AGED_SAUCE", "SEASONED_SAUCE", "SALTY_SAUCE", "FROZEN_SAUCE", "LAB_GROWN_SAUCE",
			"RADIOACTIVE_SAUCE", "GOLD_PLATED_SAUCE", "QUANTUM_SAUCE", "REFREEZE_SAUCE"]:
		assert_ne(_sauce_label(id), "", id)


func test_tooltip_text_only_while_active() -> void:
	var spicy_sauce := _sauce("SPICY_SAUCE")
	var xo := _sauce("XO_SAUCE")
	var spicy := _mod("SPICY")
	var sauce_key := spicy_sauce.description
	var mod_key := spicy.description
	var xo_key := xo.description

	_start(OVERLOADED)
	CategoryText.update(Categories.is_active())
	assert_eq(spicy_sauce.description, sauce_key, "Overloaded Pantry: vanilla sauce")
	assert_eq(spicy.description, mod_key, "Overloaded Pantry: vanilla modifier")

	_start(SORTED)
	CategoryText.update(Categories.is_active())
	var sauce_text := TranslationServer.translate(sauce_key) + "\nCategory: Heat"
	assert_eq(spicy_sauce.description, sauce_text)
	assert_eq(spicy.description, TranslationServer.translate(mod_key) + "\nCategory: Heat")
	# What the ingredient tooltip shows for the modifier tag: Tr.tra(mod.getDescription(ingredient)).
	var ing: Ingredient = RunData.getMasterDeck()[0]
	assert_eq(TranslationServer.translate(spicy.getDescription(ing)), spicy.description, "ingredient tooltip shows it")
	assert_eq(xo.description, xo_key, "sauces without a single modifier untouched")
	CategoryText.update(true)
	assert_eq(spicy_sauce.description, sauce_text, "applying twice does not add a second line")

	RunData._data = null
	CategoryText.update(Categories.is_active())
	assert_eq(spicy_sauce.description, sauce_key, "sauce restored when the run ends")
	assert_eq(spicy.description, mod_key, "modifier restored when the run ends")


func test_mutated_keeps_its_bonus_line() -> void:
	_start(SORTED)
	CategoryText.update(true)
	var mutated := _mod("RADIOACTIVE")
	var shown := String(TranslationServer.translate(mutated.getDescription(RunData.getMasterDeck()[0])))
	assert_string_contains(shown, "Category: Growth")
	assert_true(shown.find("Category: Growth") < shown.length() - "Category: Growth".length(), "the current-bonus line still follows")


# ---------------------------------------------------------------- in a run

func test_sorted_pantry_is_registered_and_multi_modifier() -> void:
	_start(SORTED)
	assert_eq(RunData.getDeck().id, SORTED)
	assert_true(RunData.isMultiModifierEnabled())
	assert_true(Categories.is_active())


func test_sorted_pantry_keeps_one_per_category() -> void:
	_start(SORTED)
	var ing := _watched_ingredient()
	ing.addModifier(_mod("SPICY"))
	ing.addModifier(_mod("SEASONED"))
	ing.addModifier(_mod("GOLD_PLATED"))
	assert_eq(_ids(ing), ["SPICY", "SEASONED", "GOLD_PLATED"] as Array[String], "different categories stack")
	ing.addModifier(_mod("MODIFIER_AGED"))    # Heat: replaces Spicy
	ing.addModifier(_mod("SALTY"))            # Seasoning: replaces Seasoned
	assert_eq(_ids(ing), ["GOLD_PLATED", "MODIFIER_AGED", "SALTY"] as Array[String])


func test_direct_assignment_is_resolved_too() -> void:
	_start(SORTED)
	var ing := _watched_ingredient()
	ing.modifiers = [_mod("LAB_GROWN"), _mod("RADIOACTIVE")] as Array[Modifier]
	assert_eq(_ids(ing), ["RADIOACTIVE"] as Array[String])


func test_mushy_replaces_frozen() -> void:
	_start(SORTED)
	var ing := _watched_ingredient()
	ing.addModifier(_mod("FROZEN"))
	ing.addModifier(_mod("MUSHY"))
	assert_eq(_ids(ing), ["MUSHY"] as Array[String])


func test_sweep_fixes_existing_conflicts() -> void:
	_start(SORTED)
	var ing: Ingredient = RunData.getMasterDeck()[1]
	ing.modifiers = [_mod("SPICY"), _mod("MODIFIER_AGED")] as Array[Modifier]   # before any enforcer saw it
	var enforcer: Node = autofree(Enforcer.new())
	add_child(enforcer)
	enforcer.sweep()
	assert_eq(_ids(ing), ["MODIFIER_AGED"] as Array[String])


func test_test_loadout() -> void:
	_start(SORTED)
	var pantry_script: GDScript = load("res://mods-unpacked/ItsKaleb-ModifierCategories/sorted_pantry_res.gd")
	if not pantry_script.TEST_LOADOUT:
		pass_test("loadout off")
		return
	var sauce_ids: Array[String] = []
	for s: Sauce in RunData.getSauces(): sauce_ids.append(s.data.id)
	for id in pantry_script.TEST_SAUCES:
		assert_has(sauce_ids, id)
	var modified := RunData.getMasterDeck().filter(func(i: Ingredient) -> bool: return i.hasModifier())
	assert_gte(modified.size(), 10, "modified starting cards")
	assert_true(RunData.getData()._config.useManualSeed, "manual seed: no progress recorded")


func test_overloaded_pantry_is_unchanged() -> void:
	_start(OVERLOADED)
	assert_false(Categories.is_active())
	var ing := _watched_ingredient()
	ing.addModifier(_mod("SPICY"))
	ing.addModifier(_mod("MODIFIER_AGED"))
	assert_eq(_ids(ing), ["SPICY", "MODIFIER_AGED"] as Array[String])
