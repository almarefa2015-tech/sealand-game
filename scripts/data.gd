class_name Data
extends RefCounted
## Static game data: building definitions and tuning constants.

const CELL := 6.3          # size of one grid cell in world units (roomy: buildings keep gaps)
const GRID_LIMIT := 4      # how far the city may expand from the centre
const DAY_LENGTH := 150.0  # seconds for one full day/night cycle

static var BUILDINGS := {
	"cabin": {"name": Loc.t("العشة"), "cost": 0, "desc": Loc.t("بيت المهندس، أول حاجة تتبني")},
	"dock": {"name": Loc.t("توسيع"), "cost": 40, "desc": Loc.t("رصيف عائم جديد جنب أي مساحة موجودة")},
	"solar": {"name": Loc.t("طاقة شمسية"), "cost": 30, "desc": Loc.t("+2.5 كهربا")},
	"desal": {"name": Loc.t("تحلية مية"), "cost": 60, "desc": Loc.t("+3 مية، بياخد 2 كهربا")},
	"farm": {"name": Loc.t("صوبة زراعة"), "cost": 50, "desc": Loc.t("+2 أكل، بتستهلك مية")},
	"coop": {"name": Loc.t("دواجن"), "cost": 40, "desc": Loc.t("+1.5 أكل")},
	"fish": {"name": Loc.t("مزرعة سمك"), "cost": 45, "desc": Loc.t("+2 أكل من أقفاص السمك")},
	"house": {"name": Loc.t("سكن"), "cost": 35, "desc": Loc.t("+4 سكان")},
	"fuel": {"name": Loc.t("محطة وقود"), "cost": 90, "desc": Loc.t("السفن بتشتري منك وقود ومية")},
	"rest": {"name": Loc.t("مطعم واستراحة"), "cost": 80, "desc": Loc.t("البحارة بياكلوا عندك، بياخد أكل")},
	"hotel": {"name": Loc.t("فندق"), "cost": 150, "desc": Loc.t("سياحة وفلوس، بس بيلفت أنظار الدول")},
	"guard": {"name": Loc.t("حرس"), "cost": 70, "desc": Loc.t("بيحميك من المرتزقة. محتاج 2 على الأقل")},
	"bulldoze": {"name": Loc.t("هدم"), "cost": 0, "desc": Loc.t("هدم مبنى واسترجاع نص التكلفة")},
}

## Buildings shown locked in the build bar until the expansion update (about a month after launch).
static var COMING_SOON := {
	"platform2": Loc.t("منصة تانية"),
	"casino": Loc.t("كازينو"),
	"dive": Loc.t("مدرسة غطس"),
	"school": Loc.t("مدرسة"),
	"hospital": Loc.t("مستشفى"),
	"gym": Loc.t("صالة رياضية"),
}
const SOON_ORDER := ["platform2", "casino", "dive", "school", "hospital", "gym"]

## Seconds each building takes to go up (0 = instant). Speed-ups cost gems.
const BUILD_TIME := {
	# rising ladder: 15 s for the first build, up to 24 h for the hotel
	"dock": 0, "bulldoze": 0,
	"cabin": 15, "solar": 120, "desal": 600, "farm": 1800, "house": 3600,
	"coop": 7200, "fish": 14400, "guard": 21600,
	"fuel": 28800, "rest": 43200, "hotel": 86400,
}

## Gem packs for the shop (Google Play product ids, filled in when billing is set up).
static var GEM_PACKS := [
	{"id": "gems_small", "gems": 30, "label": Loc.t("حفنة جواهر")},
	{"id": "gems_medium", "gems": 100, "label": Loc.t("شنطة جواهر")},
	{"id": "gems_large", "gems": 300, "label": Loc.t("صندوق جواهر")},
]

const ORDER := [
	"cabin", "dock", "solar", "desal", "farm", "coop", "fish",
	"house", "fuel", "rest", "hotel", "guard", "bulldoze",
]
