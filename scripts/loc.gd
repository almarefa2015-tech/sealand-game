class_name Loc
extends RefCounted
## Picks the game language from the phone: Arabic phones keep the Arabic text,
## other supported languages use assets/i18n/strings.json, everything else English.
## Strings are keyed by their Arabic original, so Loc.t("...") works anywhere,
## even inside static variables.

const SUPPORTED := ["en", "es", "fr", "de", "pt", "ru", "tr", "id", "zh"]
static var _lang := ""
static var _table := {}


static func lang() -> String:
	if _lang == "":
		var l := OS.get_locale_language()
		_lang = l if (l == "ar" or SUPPORTED.has(l)) else "en"
		if _lang != "ar":
			var f := FileAccess.open("res://assets/i18n/strings.json", FileAccess.READ)
			if f:
				var d: Variant = JSON.parse_string(f.get_as_text())
				if typeof(d) == TYPE_DICTIONARY:
					_table = d.get(_lang, {})
	return _lang


static func t(s: String) -> String:
	if lang() == "ar":
		return s
	return str(_table.get(s, s))
