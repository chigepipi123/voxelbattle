class_name Fonts
extends RefCounted
## 字体缓存：中文用系统 Noto Sans CJK，英文/数字用 ChakraPetch / Rajdhani。

const CJK_FONT_NAMES: Array[String] = [
	"Noto Sans CJK SC", "Noto Sans SC", "Noto Sans CJK", "Droid Sans Fallback", "sans-serif",
]
const LATIN_PATHS := {
	"label": {
		400: "res://assets/fonts/ChakraPetch-Regular.ttf",
		500: "res://assets/fonts/ChakraPetch-Medium.ttf",
		600: "res://assets/fonts/ChakraPetch-SemiBold.ttf",
		700: "res://assets/fonts/ChakraPetch-Bold.ttf",
	},
	"num": {
		400: "res://assets/fonts/Rajdhani-Medium.ttf",
		500: "res://assets/fonts/Rajdhani-Medium.ttf",
		600: "res://assets/fonts/Rajdhani-SemiBold.ttf",
		700: "res://assets/fonts/Rajdhani-Bold.ttf",
	},
}
static var _cache: Dictionary = {}

static func cjk(weight: int = 600) -> Font:
	var key := "cjk:%d" % weight
	if _cache.has(key):
		return _cache[key]
	var f := SystemFont.new()
	f.font_names = PackedStringArray(CJK_FONT_NAMES)
	f.font_weight = weight
	f.allow_system_fallback = true
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	_cache[key] = f
	return f

static func latin(kind: String = "label", weight: int = 600) -> Font:
	var w := 600
	if weight <= 400:
		w = 400
	elif weight <= 500:
		w = 500
	elif weight <= 600:
		w = 600
	else:
		w = 700
	var key := "%s:%d" % [kind, w]
	if _cache.has(key):
		return _cache[key]
	var p: String = str((LATIN_PATHS[kind] as Dictionary).get(w, ""))
	var f: Font = null
	if p != "" and ResourceLoader.exists(p):
		f = load(p) as Font
	if f == null:
		f = cjk(w)
	_cache[key] = f
	return f
