extends "res://resources/decks/definition/meat_pantry_res.gd"

## Sorted Pantry: the Overloaded Pantry's ingredients and multi-modifier, but at most one modifier per
## category on each ingredient (modifier_categories.gd). Same contents as the Overloaded Pantry, so the two can be
## compared directly.

const Categories := preload("res://mods-unpacked/ItsKaleb-ModifierCategories/modifier_categories.gd")
const LOG_NAME := "ItsKaleb-ModifierCategories"
const ID := "DECK_SORTED_PANTRY"
const RES_PATH := "res://mods-unpacked/ItsKaleb-ModifierCategories/sorted_pantry_res.gd"
const ICON_PATH := "res://resources/decks/assets/fridge-red.png"   # the Overloaded Pantry's fridge, re-tinted

## Read by ModifierCategories.is_active(). Any pantry can opt in by declaring this property.
var enforceModifierCategories := true

# --- Playtest loadout (debug builds only) ---
## When true: some pantry ingredients start with a modifier, the run starts with one of each modifier sauce, and
## (like the vanilla Test Pantry) the run uses a manual seed, so no progress is recorded.
## Keep this line exactly `const TEST_LOADOUT := false`: `scripts/build.sh --debug` (and `dev-install.sh --debug`,
## `run-tests.sh --debug`) switch it to true in the copy they zip or test; the source never changes. A release build
## fails if this line is anything else.
const TEST_LOADOUT := false
## Extra pantry cards, added on top of the Overloaded Pantry's: [ingredient id, count, modifier id].
## One starting modifier per category, so each sauce can be tried against a card that already holds one.
const TEST_ITEMS: Array = [
	["RICE", 2, "SPICY"],           # Heat
	["NORI", 2, "SEASONED"],        # Seasoning
	["SALMON", 2, "FROZEN"],        # Temperature
	["BEEF", 2, "LAB_GROWN"],       # Growth
	["CUCUMBER", 2, "GOLD_PLATED"], # Special
]
## Sauces that add one modifier to one ingredient. One of each.
const TEST_SAUCES: Array[String] = [
	"SPICY_SAUCE", "AGED_SAUCE",
	"SEASONED_SAUCE", "SALTY_SAUCE",
	"FROZEN_SAUCE",
	"LAB_GROWN_SAUCE", "RADIOACTIVE_SAUCE",
	"GOLD_PLATED_SAUCE", "QUANTUM_SAUCE",
]


static func register() -> void:
	var deck: DeckRes = load(RES_PATH).new()
	deck.id = ID
	deck.name = "Sorted Pantry"             # plain text: tr() returns it unchanged
	deck.description = ""                   # built in getDescription()
	deck.position = 7                       # after the vanilla pantries (0-5), leaving 6 free for other mods
	deck.tintColor = Color(0.45, 0.62, 0.86, 1.0)
	deck.supportsMultiModifier = true
	deck.alreadyUnlocked = true
	deck.icon = load(ICON_PATH)
	SushiaModContent.registerDeck(deck)
	ModLoaderLog.info("Registered the %s pantry." % ID, LOG_NAME)


func _getItemsConfig() -> Array:
	var items: Array = super()
	if TEST_LOADOUT:
		for entry: Array in TEST_ITEMS:
			items.append([entry[0], ResourcesDB.standardQualityRes, entry[1], entry[2]])
	return items


func onRunCreated() -> void:
	super()
	if not TEST_LOADOUT:
		return
	var data := RunData.getData()
	data._config.useManualSeed = true
	data._config.manualSeed = SushiRand.newRunSeed().toReadableString()

	var sauces: Array[SauceRes] = []
	for id in TEST_SAUCES:
		var res: SauceRes = null
		for s: SauceRes in ResourcesDB.allSauces:
			if s.id == id:
				res = s
		if res == null:
			ModLoaderLog.warning("Test sauce not found: " + id, LOG_NAME)
		else:
			sauces.append(res)
	if sauces.size() > RunData.getMaxSauces():
		RunData.increaseMaxSauces(sauces.size() - RunData.getMaxSauces())
	for res in sauces:
		RunData._addSauce(res.createInstance(), true)
	ModLoaderLog.info("Sorted Pantry test run: %d sauces, %d pantry cards" % [sauces.size(), data._masterDeck.size()], LOG_NAME)


func getDescription() -> String:
	var lines: Array[String] = []
	if TEST_LOADOUT:
		lines.append("{rainbow}Test loadout{}: modified cards + modifier sauces. No progress is recorded")
	lines.append("Ingredients hold one modifier from each category; a new one replaces the old:")
	for category: String in Categories.category_names:
		var names: Array[String] = []
		for id in Categories.modifiers_in(category):
			var mod := GetModifiers.getById(id)
			if mod != null:
				names.append(tr(mod.name))
		lines.append("%s: %s" % [Categories.category_names[category], " / ".join(names)])
	return "\n".join(lines)
