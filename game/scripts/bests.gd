extends RefCounted
## Best-result storage partitioned by assist category.
##
## Every recorded run is either clean (no assists used) or assisted (any boost or web assist used).
## Each metric keeps one best entry per category so an assisted result never displaces a clean one,
## and a clean result never displaces an assisted one. Best times, trick scores, and career event
## records all store and read their results through these helpers.
##
## A book is a plain JSON-compatible Dictionary. Clean bests stay under their plain key so legacy
## saves from before assist categories load as clean. Assisted bests are stored alongside them under
## ASSISTED_PREFIX, with the list of assists used stored under HOW_PREFIX.

## Category identifier for runs completed without assists.
const CLEAN := "clean"
## Category identifier for runs completed with one or more assists.
const ASSISTED := "assisted"
## Ordered category list matching how menus and summaries present bests.
const CATEGORIES: Array[String] = [CLEAN, ASSISTED]
## Key prefix for assisted best values inside a result book.
const ASSISTED_PREFIX := "assisted: "
## Key prefix for the assist list recorded alongside an assisted best.
const HOW_PREFIX := "assisted how: "
## Assist tag recorded when speed boost was used.
const BOOST := "boost"
## Assist tag recorded when the web assist was used.
const WEB := "web"
## Legacy key prefix used in older saves to mark a single best that had been set with boost.
const OLD_BOOSTED_PREFIX := "boosted: "


## Returns the category name (CLEAN or ASSISTED) for a run with the given assists.
static func category(assists: Array) -> String:
	return ASSISTED if not assists.is_empty() else CLEAN


## Returns the dictionary key used to store `key`'s best value in category `cat`.
static func key_in(key: String, cat: String) -> String:
	return ASSISTED_PREFIX + key if cat == ASSISTED else key


## Reads `key`'s best value for category `cat` from `book`, returning `none` if absent.
static func read(book: Dictionary, key: String, cat: String, none: Variant = null) -> Variant:
	return book.get(key_in(key, cat), none)


## Returns the list of assist tags used to set the assisted best for `key`, or an empty array.
static func how(book: Dictionary, key: String) -> Array:
	return book.get(HOW_PREFIX + key, [])


## Records `value` as `key`'s best in the category implied by `assists` if it improves on the
## existing entry in that category (lower by default, or higher when `higher_better` is true).
## Never inspects or modifies the other category. Returns true if the book was updated.
static func keep(book: Dictionary, key: String, assists: Array, value: float, higher_better := false) -> bool:
	if is_inf(value) or is_nan(value):
		return false
	var at := key_in(key, category(assists))
	if book.has(at) and (value <= book[at] if higher_better else value >= book[at]):
		return false
	book[at] = value
	if not assists.is_empty():
		book[HOW_PREFIX + key] = assists.duplicate()
	return true


## Migrates legacy single-best boost markers in `book` into the assisted category.
## Each boosted entry moves under ASSISTED_PREFIX with a BOOST assist tag, leaving the clean entry
## unset until a clean run is completed. Unmarked entries remain clean.
static func migrate_boost_marks(book: Dictionary) -> void:
	for k: String in book.keys():
		if not k.begins_with(OLD_BOOSTED_PREFIX):
			continue
		var key := k.trim_prefix(OLD_BOOSTED_PREFIX)
		if book.has(key) and not book.has(ASSISTED_PREFIX + key):
			book[ASSISTED_PREFIX + key] = book[key]
			book[HOW_PREFIX + key] = [BOOST]
		book.erase(key)
		book.erase(k)


## Migrates a legacy career event record that stored `qualification_boosted` alongside
## `qualification_s` into the assisted category.
static func migrate_qualification(b: Dictionary) -> void:
	if b.get("qualification_boosted", false) and b.has("qualification_s"):
		b[ASSISTED_PREFIX + "qualification_s"] = b.qualification_s
		b[HOW_PREFIX + "qualification_s"] = [BOOST]
		b.erase("qualification_s")
	b.erase("qualification_boosted")


## Formats a run's category label with a leading space, such as " clean" or " assisted (boost, web)".
static func tag(assists: Array) -> String:
	return " clean" if assists.is_empty() else " assisted (%s)" % ", ".join(PackedStringArray(assists))


## Formats a run's assist label, returning "" for clean runs or the same text as tag() otherwise.
static func mark(assists: Array) -> String:
	return "" if assists.is_empty() else tag(assists)


## Formats all recorded category bests for `key` for display in menus and summaries, such as
## "   clean best 1:30.00   assisted best 1:25.00 (boost)".
## `shown` is called as `shown.call(value, category)` to format each value. `sep` is prepended
## before each present category entry (for example, a newline to stack entries vertically).
static func line(book: Dictionary, key: String, shown: Callable, sep := "   ") -> String:
	var out := ""
	for cat in CATEGORIES:
		var said := text(book, key, cat, shown)
		if said != "":
			out += sep + said
	return out


## Formats `key`'s best in a single category, such as "clean best 1:30.00" or
## "assisted best 1:25.00 (boost)", or returns "" if no best is recorded in that category.
static func text(book: Dictionary, key: String, cat: String, shown: Callable) -> String:
	var at := key_in(key, cat)
	if not book.has(at):
		return ""
	var said := "%s best %s" % [cat, shown.call(book[at], cat)]
	return said + " (%s)" % ", ".join(PackedStringArray(how(book, key))) if cat == ASSISTED else said
