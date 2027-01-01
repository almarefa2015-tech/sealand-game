class_name Ads
extends RefCounted
## Thin wrapper for ads. With the AdMob plugin installed on Android it shows a real
## rewarded video; everywhere else (editor, desktop, CI) it grants the reward at once
## so the flow can be tested. Put the real unit ids in Data.AD_UNITS before release.

const REWARD_SECONDS := 1800.0   # one rewarded ad takes 30 minutes off a build

static func available() -> bool:
	return true


## Calls on_reward once the player has watched the ad to the end.
static func show_rewarded(main: Node, on_reward: Callable) -> void:
	if Engine.has_singleton("AdMob"):
		var ad = Engine.get_singleton("AdMob")
		if ad.has_method("show_rewarded"):
			ad.call("show_rewarded", on_reward)
			return
	main._toast(Loc.t("(تجربة) الإعلان اتشاف"))
	on_reward.call()
