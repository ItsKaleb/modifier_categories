extends Node

# Modifier Categories: one modifier per category on each ingredient. See modifier_categories.gd.
# No script extensions: the rule is enforced through each ingredient's `updated` signal (category_enforcer.gd), and
# the "Category: <name>" tooltip lines are swapped into the modifier and sauce descriptions (category_text.gd).

const MOD_ROOT := "res://mods-unpacked/ItsKaleb-ModifierCategories/"


func _ready() -> void:
	var categories: GDScript = load(MOD_ROOT + "modifier_categories.gd")
	categories.register_vanilla()
	load(MOD_ROOT + "sorted_pantry_res.gd").register()

	var enforcer: Node = load(MOD_ROOT + "category_enforcer.gd").new()
	enforcer.name = "ModifierCategoryEnforcer"
	add_child(enforcer)

	# Deferred: runs after every mod's _ready, so their modifiers and strings are registered by then.
	# Categories are also resolved lazily later, so a modifier registered even later is still picked up.
	Callable(categories, "report").call_deferred()
