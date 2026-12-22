class_name Data
extends RefCounted
## Static game data: building definitions and tuning constants.

const CELL := 6.3          # size of one grid cell in world units (roomy: buildings keep gaps)
const GRID_LIMIT := 4      # how far the city may expand from the centre
const DAY_LENGTH := 150.0  # seconds for one full day/night cycle

const BUILDINGS := {
	"dock": {"name": "توسيع", "cost": 40, "desc": "رصيف عائم جديد جنب أي مساحة موجودة"},
	"solar": {"name": "طاقة شمسية", "cost": 30, "desc": "+2.5 كهربا"},
	"desal": {"name": "تحلية مية", "cost": 60, "desc": "+3 مية، بياخد 2 كهربا"},
	"farm": {"name": "صوبة زراعة", "cost": 50, "desc": "+2 أكل، بتستهلك مية"},
	"coop": {"name": "دواجن", "cost": 40, "desc": "+1.5 أكل"},
	"fish": {"name": "مزرعة سمك", "cost": 45, "desc": "+2 أكل من أقفاص السمك"},
	"house": {"name": "سكن", "cost": 35, "desc": "+4 سكان"},
	"fuel": {"name": "محطة وقود", "cost": 90, "desc": "السفن بتشتري منك وقود ومية"},
	"rest": {"name": "مطعم واستراحة", "cost": 80, "desc": "البحارة بياكلوا عندك، بياخد أكل"},
	"hotel": {"name": "فندق", "cost": 150, "desc": "سياحة وفلوس، بس بيلفت أنظار الدول"},
	"guard": {"name": "حرس", "cost": 70, "desc": "بيحميك من المرتزقة. محتاج 2 على الأقل"},
	"bulldoze": {"name": "هدم", "cost": 0, "desc": "هدم مبنى واسترجاع نص التكلفة"},
}

## Seconds each building takes to go up (0 = instant). Speed-ups cost gems.
const BUILD_TIME := {
	"dock": 0, "bulldoze": 0,
	"solar": 15, "desal": 30, "farm": 45, "house": 60,
	"coop": 120, "fish": 180, "guard": 240,
	"fuel": 420, "rest": 600, "hotel": 1200,
}

## Gem packs for the shop (Google Play product ids, filled in when billing is set up).
const GEM_PACKS := [
	{"id": "gems_small", "gems": 30, "label": "حفنة جواهر"},
	{"id": "gems_medium", "gems": 100, "label": "شنطة جواهر"},
	{"id": "gems_large", "gems": 300, "label": "صندوق جواهر"},
]

const ORDER := [
	"dock", "solar", "desal", "farm", "coop", "fish",
	"house", "fuel", "rest", "hotel", "guard", "bulldoze",
]
