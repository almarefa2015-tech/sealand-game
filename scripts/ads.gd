class_name Ads
extends RefCounted
## Rewarded ads through the RoyalAds AdMob plugin (Android). Without the plugin
## (editor, desktop, CI) the reward is granted at once so the flow can be tested.
## Debug builds and empty IDs in ads_config.gd use Google's test ads.

const Cfg = preload("res://scripts/ads_config.gd")
const REWARD_SECONDS := 1800.0   # one rewarded ad takes 30 minutes off a build

static var _plugin: Object = null
static var _ready := false
static var _cb: Callable
static var _earned := false


static func _id() -> String:
	return Cfg.REWARDED if (Cfg.REWARDED != "" and not OS.is_debug_build()) else Cfg.TEST_REWARDED


## Call once at startup.
static func setup() -> void:
	if _plugin != null or not Engine.has_singleton("RoyalAds"):
		return
	_plugin = Engine.get_singleton("RoyalAds")
	_plugin.connect("initialized", func(): _plugin.loadRewarded(_id()))
	_plugin.connect("rewarded_loaded", func(): _ready = true)
	_plugin.connect("rewarded_earned", func(): _earned = true)
	_plugin.connect("rewarded_closed", _closed)
	_plugin.connect("ad_failed", func(kind, msg): print("ad failed ", kind, " ", msg))
	_plugin.init()


static func _closed() -> void:
	_ready = false
	_plugin.loadRewarded(_id())
	if _earned and _cb.is_valid():
		_cb.call()
	_earned = false


static func show_rewarded(main: Node, on_reward: Callable) -> void:
	if _plugin == null:
		main._toast(Loc.t("(تجربة) الإعلان اتشاف"))
		on_reward.call()
		return
	if not _ready or not _plugin.isRewardedReady():
		main._toast(Loc.t("مفيش إعلان جاهز دلوقتي، جرّب بعد شوية"))
		return
	_earned = false
	_cb = on_reward
	_plugin.showRewarded()
