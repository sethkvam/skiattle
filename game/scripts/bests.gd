extends RefCounted
## Best results by category, the owner's decision of 2026-11-03: a run either used no assist (clean) or used one
## (assisted: any boost, any web). Each result keeps one best in each category. An assisted time can never displace
## a clean one, or the reverse. Best times, Trick scores and everything the career file keeps of an event use this.
##
## A book is a plain Dictionary, the JSON's own: a clean best stays under its plain key, so a save from before the
## categories reads as clean, and an assisted one sits beside it under ASSISTED_PREFIX, with the assists it used
## under HOW_PREFIX. Another category would add a prefix here, and every reader goes through these functions.

const CLEAN := "clean"
const ASSISTED := "assisted"
const CATEGORIES: Array[String] = [CLEAN, ASSISTED]  # in the order a menu shows them: line(), Career.medal_line(), the picker
const ASSISTED_PREFIX := "assisted: "
const HOW_PREFIX := "assisted how: "
const BOOST := "boost"
const WEB := "web"
## S4's mark on a best time, in saves from before this: that best was set with boost, so it loads as assisted.
const OLD_BOOSTED_PREFIX := "boosted: "


## The category of a run that used these assists.
static func category(assists: Array) -> String:
	return ASSISTED if not assists.is_empty() else CLEAN


## Where a book keeps key's best in a category.
static func key_in(key: String, cat: String) -> String:
	return ASSISTED_PREFIX + key if cat == ASSISTED else key


static func read(book: Dictionary, key: String, cat: String, none: Variant = null) -> Variant:
	return book.get(key_in(key, cat), none)


## The assists the assisted best of key used.
static func how(book: Dictionary, key: String) -> Array:
	return book.get(HOW_PREFIX + key, [])


## Keeps value as key's best in the category these assists make it, if it beats that category's: lower, or higher
## if higher_better. Never looks at the other category. Returns whether it kept it.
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


## A save's S4 marks, each on a best set with boost: that best moves to assisted, and the run has no clean best
## until one is ridden, since S4 kept only the faster of the two. Unmarked bests stay clean.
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


## A career's best on an event from before this: qualification_boosted said which a qualification time was.
static func migrate_qualification(b: Dictionary) -> void:
	if b.get("qualification_boosted", false) and b.has("qualification_s"):
		b[ASSISTED_PREFIX + "qualification_s"] = b.qualification_s
		b[HOW_PREFIX + "qualification_s"] = [BOOST]
		b.erase("qualification_s")
	b.erase("qualification_boosted")


## A result's category, as shown: " clean" or " assisted (boost, web)".
static func tag(assists: Array) -> String:
	return " clean" if assists.is_empty() else " assisted (%s)" % ", ".join(PackedStringArray(assists))


## The same, for a line where a clean result needs no word: "" or " assisted (web)".
static func mark(assists: Array) -> String:
	return "" if assists.is_empty() else tag(assists)


## Both bests of key, labelled, for a menu: "   clean best 1:30.00   assisted best 1:25.00 (boost)", with only those
## that exist. shown takes the value and the category, and gives the text for it. sep goes before each best: the run
## picker passes a line break, to show each on a line of its own (task U2).
static func line(book: Dictionary, key: String, shown: Callable, sep := "   ") -> String:
	var out := ""
	for cat in CATEGORIES:
		var said := text(book, key, cat, shown)
		if said != "":
			out += sep + said
	return out


## Key's best in one category, labelled as line() labels it: "clean best 1:30.00", "assisted best 1:25.00 (boost)", or
## "" if there is none.
static func text(book: Dictionary, key: String, cat: String, shown: Callable) -> String:
	if not book.has(key_in(key, cat)):
		return ""
	var said := "%s best %s" % [cat, shown.call(book[key_in(key, cat)], cat)]
	return said + " (%s)" % ", ".join(PackedStringArray(how(book, key))) if cat == ASSISTED else said
