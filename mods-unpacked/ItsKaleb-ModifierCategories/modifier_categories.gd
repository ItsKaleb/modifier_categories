extends RefCounted

## Modifier categories: one modifier per category on each ingredient.
##
## The vanilla Overloaded Pantry turns on multi-modifier (DeckRes.supportsMultiModifier), so Ingredient.addModifier
## appends instead of replacing, with no limit. This adds a rule on top: modifiers are grouped into categories, and an
## ingredient keeps at most one modifier from each category. When a second one from the same category arrives, the
## NEWEST wins (the older one is removed), the same rule the vanilla single-modifier pantries use for all modifiers.
##
## How a modifier gets its category (first that applies):
##   1. Explicit: assign() / define_category(). Always wins, including over an earlier automatic result.
##      assign(id, "") explicitly leaves a modifier uncategorized.
##   2. Automatic: every modifier in ResourcesDB.allModifiers without an explicit category is matched against RULES,
##      using the formatting tags of its (translated) description. Tags such as {h} or {c:RETRIGGER} are the same in
##      every language, so this does not depend on the player's locale.
##   3. Fallback: no rule matches -> no category. An uncategorized modifier is in a category of its own, so it never
##      conflicts with anything (Overloaded rules). A wrong guess is therefore never worse than vanilla Overloaded.
## Every automatic decision, and every explicitly categorized id that no mod registers, is logged once.
##
## The rule is only enforced while the run's pantry opts in, by having a property
## `enforceModifierCategories == true` (see sorted_pantry_res.gd). Other pantries, the Overloaded Pantry included,
## behave exactly as in vanilla.
##
## No class_name: class_name lookup is unreliable for zipped mods, so other scripts preload this one by path.

const LOG_NAME := "ItsKaleb-ModifierCategories"

## Automatic rules, checked in order; the first whose tags appear in the description decides.
## [category id, tags (any of them), why]. Order matters: Salty and Aged also have {l}, Mutated has {f}+ and {l}.
const RULES: Array = [
	["SEASONING", ["{c:RETRIGGER}"], "retrigger tag"],
	["TEMPERATURE", ["{*f}"], "flavour multiplier tag"],
	["HEAT", ["{h}", "{*h}"], "hype tag"],
	["SPECIAL", ["¥"], "money symbol"],
	["GROWTH", ["{f}+"], "adds flavour"],
	["TEMPERATURE", ["{f}"], "changes flavour"],     # Mushy: "{f}flavour{} is always 1"
	["SPECIAL", ["{l}"], "chance tag"],              # Quantum: "another {l}random{} ingredient"
]

## category id -> display name (plain text; tr() returns it unchanged).
static var category_names: Dictionary[String, String] = {}
## modifier id -> category id ("" = explicitly uncategorized). Explicit and automatic results.
static var _category_of: Dictionary[String, String] = {}
## modifier id -> true when the entry in _category_of came from assign().
static var _explicit: Dictionary[String, bool] = {}
## modifier ids the rules have already been applied to (so each is evaluated and logged once).
static var _auto_done: Dictionary[String, bool] = {}


## Puts `modifier_id` in `category_id` ("" = no category), overriding any automatic result. The modifier does not
## need to exist yet, so another mod can categorize its own modifiers before or after registering them.
static func assign(modifier_id: String, category_id: String) -> void:
	_category_of[modifier_id] = category_id
	_explicit[modifier_id] = true


static func define_category(category_id: String, display_name: String, modifier_ids: Array[String]) -> void:
	category_names[category_id] = display_name
	for id in modifier_ids:
		assign(id, category_id)


## The category of a modifier id, or "" when it has none. Categorizes new modifiers first.
static func category_of(modifier_id: String) -> String:
	auto_categorize()
	return _category_of.get(modifier_id, "")


static func modifiers_in(category_id: String) -> Array[String]:
	auto_categorize()
	var ids: Array[String] = []
	for id: String in _category_of:
		if _category_of[id] == category_id:
			ids.append(id)
	return ids


## Pure rule matching: [category id, why] for a description text, or ["", ""] when no rule matches.
static func classify_text(text: String) -> Array[String]:
	for rule: Array in RULES:
		for tag: String in rule[1]:
			if text.contains(tag):
				return [rule[0], rule[2]] as Array[String]
	return ["", ""] as Array[String]


## Applies RULES to every registered modifier that has neither an explicit category nor an automatic result yet.
## Cheap after the first call (a dictionary lookup per modifier; only new ids are matched), so it is called lazily
## wherever categories are read:
## that way modifiers registered by mods that load after this one are still picked up.
static func auto_categorize() -> void:
	for mod: Modifier in ResourcesDB.allModifiers:
		if mod == null or _auto_done.has(mod.id):
			continue
		if _explicit.has(mod.id):
			_auto_done[mod.id] = true
			continue
		var text := tr_text(mod.description)
		if text == mod.description and not mod.description.contains("{"):
			# Looks like an untranslated key: its mod has not registered its strings yet. Try again later.
			continue
		_auto_done[mod.id] = true
		var result := classify_text(text)
		if result[0].is_empty():
			_category_of[mod.id] = ""
			ModLoaderLog.info("Modifier %s matches no category rule: it has no category and stacks with everything." % mod.id, LOG_NAME)
		else:
			_category_of[mod.id] = result[0]
			ModLoaderLog.info("Auto-categorised %s -> %s (rule: %s)." % [mod.id, result[0], result[1]], LOG_NAME)


static func tr_text(key: String) -> String:
	return TranslationServer.translate(key)


## Explicitly categorized ids that no registered modifier has (typos, or a mod that is not installed).
## They are harmless; this only reports them.
static func phantom_ids() -> Array[String]:
	var known: Dictionary[String, bool] = {}
	for mod: Modifier in ResourcesDB.allModifiers:
		if mod != null:
			known[mod.id] = true
	var phantoms: Array[String] = []
	for id: String in _explicit:
		if not known.has(id):
			phantoms.append(id)
	return phantoms


## Run once after every mod has loaded: categorizes what it can and logs the phantoms.
static func report() -> void:
	auto_categorize()
	for id in phantom_ids():
		ModLoaderLog.info("%s is categorised as %s but no mod registers it (ignored)." % [id, _category_of[id]], LOG_NAME)


## Sauces whose modifier is not in an exported `modifier` property: sauce id -> modifier id.
const SAUCE_MODIFIERS: Dictionary[String, String] = {
	"CRYO_PONZU": "FROZEN",
	"REFREEZE_SAUCE": "FROZEN",
}


## The id of the single modifier a sauce adds, or "" (XO adds a random one, Rayu copies, most add none).
static func sauce_modifier_id(sauce_res: SauceRes) -> String:
	if sauce_res == null:
		return ""
	var mod: Variant = sauce_res.get("modifier")
	if mod is Modifier:
		return (mod as Modifier).id
	return SAUCE_MODIFIERS.get(sauce_res.id, "")


## The tooltip line for a modifier id, "Category: Heat", or "" when it has no category. Display only.
static func category_label(modifier_id: String) -> String:
	var category := category_of(modifier_id) if not modifier_id.is_empty() else ""
	if category.is_empty():
		return ""
	return "Category: %s" % category_names.get(category, category.capitalize())


## The key two modifiers must share to conflict. Uncategorized modifiers get a key of their own.
static func _conflict_key(modifier_id: String) -> String:
	var category := category_of(modifier_id)
	return category if not category.is_empty() else "#" + modifier_id


## True while a run is active and its pantry opts in.
static func is_active() -> bool:
	if not RunData.isRunActive():
		return false
	var deck: DeckRes = RunData.getDeck()
	return deck != null and deck.get("enforceModifierCategories") == true


## Returns `modifiers` with category conflicts removed: walking from the newest (last) to the oldest, the first
## modifier seen in each category is kept. Order of the kept modifiers is preserved.
static func resolve(modifiers: Array[Modifier]) -> Array[Modifier]:
	var seen: Dictionary[String, bool] = {}
	var kept: Array[Modifier] = []
	for i in range(modifiers.size() - 1, -1, -1):
		var mod := modifiers[i]
		if mod == null:
			continue
		var key := _conflict_key(mod.id)
		if seen.has(key):
			continue
		seen[key] = true
		kept.push_front(mod)
	return kept


## Applies the rule to one ingredient. Safe to call at any time; does nothing when the rule is off or there is no
## conflict. Assigning `modifiers` emits `updated` again, which re-enters here and finds nothing to do.
static func enforce(ingredient: Ingredient) -> void:
	if ingredient == null or ingredient.modifiers.size() < 2 or not is_active():
		return
	var kept := resolve(ingredient.modifiers)
	if kept.size() != ingredient.modifiers.size():
		ingredient.modifiers = kept


## The vanilla modifiers, grouped by what they do. Explicit, so a future change to a vanilla description cannot
## move them. RULES reproduce this table exactly (tests/test_modifier_categories.gd checks it).
static func register_vanilla() -> void:
	# Frozen turns into Mushy after scoring, and vanilla already makes Frozen remove Mushy.
	define_category("TEMPERATURE", "Temperature", ["FROZEN", "MUSHY"])
	define_category("SEASONING", "Seasoning", ["SEASONED", "SALTY"])        # both retrigger
	define_category("HEAT", "Heat", ["SPICY", "MODIFIER_AGED"])              # both hype: +3 / x2
	define_category("GROWTH", "Growth", ["LAB_GROWN", "RADIOACTIVE"])        # flavour that grows over the run
	define_category("SPECIAL", "Special", ["GOLD_PLATED", "QUANTUM"])        # money / transformation
