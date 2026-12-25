class_name Quests
extends RefCounted
## Guided quest chain. Each quest asks for a number of buildings (or a stat),
## pays coins and unlocks new buildings, so the player always knows what to do next.

# type: a building id, "dock" (expansion cells), "pop" or "day".
static var LIST := [
	{"type": "cabin", "n": 1, "reward": 30, "unlock": ["solar"], "tool": "cabin",
		"text": Loc.t("ابنِ العشة اللي هتقعد فيها"), "tip": Loc.t("دوس على أي مكان فاضي في المنصة")},
	{"type": "solar", "n": 1, "reward": 30, "unlock": ["desal"], "tool": "solar",
		"text": Loc.t("ابنِ لوح طاقة شمسية"), "tip": Loc.t("دوس على أي مكان فاضي في المنصة")},
	{"type": "desal", "n": 1, "reward": 40, "unlock": ["farm"], "tool": "desal",
		"text": Loc.t("ابنِ محطة تحلية مية"), "tip": Loc.t("المية أهم حاجة للسكان")},
	{"type": "farm", "n": 1, "reward": 40, "unlock": ["dock", "house"], "tool": "farm",
		"text": Loc.t("ابنِ صوبة زراعة"), "tip": Loc.t("الصوبة بتستهلك مية، وبتدّيك أكل")},
	{"type": "dock", "n": 2, "reward": 60, "unlock": ["coop", "fish", "bulldoze"], "tool": "dock",
		"text": Loc.t("وسّع المنصة برصيفين عائمين"), "tip": Loc.t("دوس جنب المنصة على المية")},
	{"type": "house", "n": 1, "reward": 50, "unlock": ["guard"], "tool": "house",
		"text": Loc.t("ابنِ بيت للسكان"), "tip": Loc.t("كل بيت بيزوّد السكان")},
	{"type": "fish", "n": 1, "reward": 50, "unlock": [], "tool": "fish",
		"text": Loc.t("اعمل مزرعة سمك"), "tip": Loc.t("على رصيف عائم فاضي")},
	{"type": "coop", "n": 1, "reward": 50, "unlock": ["fuel"], "tool": "coop",
		"text": Loc.t("اعمل مزرعة دواجن"), "tip": Loc.t("أكل زيادة للمدينة")},
	{"type": "guard", "n": 2, "reward": 70, "unlock": ["rest"], "tool": "guard",
		"text": Loc.t("ابنِ حارسين للحماية"), "tip": Loc.t("المرتزقة جايين، لازم اتنين على الأقل")},
	{"type": "fuel", "n": 1, "reward": 100, "unlock": [], "tool": "fuel",
		"text": Loc.t("افتح محطة وقود للسفن"), "tip": Loc.t("السفن العابرة بتشتري منك")},
	{"type": "rest", "n": 1, "reward": 100, "unlock": ["hotel"], "tool": "rest",
		"text": Loc.t("افتح مطعم واستراحة"), "tip": Loc.t("البحارة بيصرفوا فلوس عندك")},
	{"type": "hotel", "n": 1, "reward": 200, "unlock": [], "tool": "hotel",
		"text": Loc.t("ابنِ فندق للسياحة"), "tip": Loc.t("فلوس كتير، بس بيلفت أنظار الدول")},
	{"type": "pop", "n": 16, "reward": 250, "unlock": [], "tool": "",
		"text": Loc.t("وصّل عدد السكان لـ 16"), "tip": Loc.t("ابنِ بيوت وخلّي الأكل والمية كفاية")},
	{"type": "day", "n": 5, "reward": 300, "unlock": [], "tool": "",
		"text": Loc.t("اصمد 5 أيام"), "tip": Loc.t("وخد بالك من العواصف والمرتزقة")},
]

var index := 0
var unlocked := {"cabin": true}


func done() -> bool:
	return index >= LIST.size()


func current() -> Dictionary:
	return LIST[index] if index < LIST.size() else {}


func value(q: Dictionary, stats: Dictionary) -> int:
	return mini(int(stats.get(q["type"], 0)), int(q["n"]))


func is_unlocked(id: String) -> bool:
	return unlocked.has(id)


func unlock_all() -> void:
	for id in Data.ORDER:
		unlocked[id] = true
	index = LIST.size()


## Completes the current quest when its goal is met. Returns the finished quest or {}.
func try_complete(stats: Dictionary) -> Dictionary:
	if done():
		return {}
	var q: Dictionary = LIST[index]
	if int(stats.get(q["type"], 0)) < int(q["n"]):
		return {}
	for id in q["unlock"]:
		unlocked[str(id)] = true
	index += 1
	return q


func to_dict() -> Dictionary:
	return {"index": index, "unlocked": unlocked.keys()}


func from_dict(d: Dictionary) -> void:
	if not d.has("index"):
		unlock_all()  # old save from before quests existed
		return
	index = int(d["index"])
	unlocked.clear()
	for id in d.get("unlocked", []):
		unlocked[str(id)] = true
