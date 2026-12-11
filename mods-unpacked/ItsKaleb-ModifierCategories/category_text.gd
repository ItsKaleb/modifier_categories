extends RefCounted

## Adds "Category: <name>" under the description of
##   - every categorized modifier (the modifier tags on an ingredient's hover tooltip), and
##   - every sauce that adds one categorized modifier (the sauce tooltip),
## only while the run's pantry enforces categories. Everywhere else the texts are exactly vanilla.
##
## How: the tooltips show Tr.tra(<resource>.description) (modifiers through Modifier.getDescription, which returns
## `description`, or tr(description) + extra lines for Mutated), and translating a text that is not a translation key
## returns it unchanged. So while active, each `description` (normally a key such as MODIFIER_SPICY_DESC) is replaced
## by its already-translated text plus the category line, and the key is put back when the rule turns off.
## No script extension: the tooltip providers and cards are class_name scripts, and taking over a class_name script's
## path breaks every later reference to that class ("Could not find class SauceCardV2").
##
## The resources are shared, so the text shows in every tooltip during the run (inventory, shop, rewards).
## Sauces and ingredients in a save file reference these resources by path, so the changed text is never saved.

const Categories := preload("res://mods-unpacked/ItsKaleb-ModifierCategories/modifier_categories.gd")

## resource (SauceRes or Modifier) -> its original description key, for every resource currently changed.
static var _original: Dictionary[Resource, String] = {}
## Locale the current texts were built in ("" = nothing applied).
static var _locale := ""


static func is_applied() -> bool:
	return not _locale.is_empty()


## Applies or restores to match `active`. Cheap when nothing changed; rebuilds when the language changed.
static func update(active: bool) -> void:
	var locale := TranslationServer.get_locale()
	if active and _locale == locale:
		return
	restore()
	if active:
		apply()


static func apply() -> void:
	for mod: Modifier in ResourcesDB.allModifiers:
		if mod != null:
			_add_line(mod, Categories.category_label(mod.id))
	for res: SauceRes in ResourcesDB.allSauces:
		if res != null:
			_add_line(res, Categories.category_label(Categories.sauce_modifier_id(res)))
	_locale = TranslationServer.get_locale()


static func restore() -> void:
	for res: Resource in _original:
		res.set("description", _original[res])
	_original.clear()
	_locale = ""


static func _add_line(res: Resource, line: String) -> void:
	if line.is_empty():
		return
	var key: String = res.get("description")
	_original[res] = key
	res.set("description", TranslationServer.translate(key) + "\n" + line)
