class_name Economy
extends RefCounted
## Resource simulation. One call to tick() equals one second of play.

var coins := 150.0
var gems := 10
var food := 40.0
var water := 40.0
var energy := 20.0
var pop := 3
var attention := 0.0   # international attention, 0..100
var ticks := 0

var starve := 0
var grow := 0

var rate_food := 0.0
var rate_water := 0.0
var rate_energy := 0.0


func _n(c: Dictionary, k: String) -> int:
	return int(c.get(k, 0))


func capacity(c: Dictionary) -> int:
	return 6 + 4 * (_n(c, "house") + _n(c, "hotel"))


## Advances the simulation by one second. Returns messages to show the player.
func tick(c: Dictionary) -> Array[String]:
	var ev: Array[String] = []
	var solar := _n(c, "solar")
	var desal := _n(c, "desal")
	var farm := _n(c, "farm")
	var coop := _n(c, "coop")
	var fish := _n(c, "fish")
	var fuel := _n(c, "fuel")
	var rest := _n(c, "rest")
	var hotel := _n(c, "hotel")
	var guard := _n(c, "guard")

	var prod := 1.0 + 2.5 * solar
	var dem := 2.0 * desal + fuel + rest + hotel + 0.5 * farm + 0.5 * guard
	var power_ok := 1.0 if (energy > 0.0 or prod >= dem) else 0.4
	var water_ok := 1.0 if water > 0.0 else 0.3

	rate_energy = prod - dem
	rate_water = desal * 3.0 * power_ok - (pop * 0.15 + farm + coop * 0.5)
	rate_food = 0.4 + fish * 2.0 + farm * 2.0 * water_ok + coop * 1.5 - (pop * 0.15 + rest * 0.3)

	energy = clampf(energy + rate_energy, 0.0, 200.0)
	water = clampf(water + rate_water, 0.0, 200.0)
	food = clampf(food + rate_food, 0.0, 200.0)

	if food <= 0.0 or water <= 0.0:
		starve += 1
		if starve >= 10:
			starve = 0
			pop -= 1
			ev.append(Loc.t("حد من السكان مشي بسبب الجوع أو العطش"))
	else:
		starve = 0
		if pop < capacity(c) and food > 20.0 and water > 20.0:
			grow += 1
			if grow >= 8:
				grow = 0
				pop += 1
				ev.append(Loc.t("ساكن جديد وصل"))

	attention = maxf(0.0, attention - 0.15)
	ticks += 1
	return ev


## A trade ship docked. Returns {"earned": int, "fine": int}.
func ship_pay(c: Dictionary) -> Dictionary:
	var fuel := _n(c, "fuel")
	var rest := _n(c, "rest")
	var hotel := _n(c, "hotel")
	var power_ok := 1.0 if energy > 0.0 else 0.4

	var e := 4.0 + fuel * 10.0 * power_ok
	if rest > 0 and food >= 3.0 * rest:
		e += rest * 14.0
		food -= 3.0 * rest
	e += hotel * 8.0

	var earned := roundi(e)
	coins += earned
	attention += 1.0 + hotel * 6.0 + rest * 1.5

	var fine := 0
	if attention >= 100.0:
		fine = roundi(coins * 0.4)
		coins -= fine
		attention = 30.0
	return {"earned": earned, "fine": fine}


func to_dict() -> Dictionary:
	return {
		"coins": coins, "gems": gems, "food": food, "water": water, "energy": energy,
		"pop": pop, "attention": attention, "ticks": ticks,
		"starve": starve, "grow": grow,
	}


func from_dict(d: Dictionary) -> void:
	coins = float(d.get("coins", 150.0))
	gems = int(d.get("gems", 10))
	food = float(d.get("food", 40.0))
	water = float(d.get("water", 40.0))
	energy = float(d.get("energy", 20.0))
	pop = int(d.get("pop", 3))
	attention = float(d.get("attention", 0.0))
	ticks = int(d.get("ticks", 0))
	starve = int(d.get("starve", 0))
	grow = int(d.get("grow", 0))
