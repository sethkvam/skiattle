extends Resource
## What the rider stands on: the numbers that tell a pair of skis from a snowboard.
##
## rider.gd keeps the body (its mass, how it jumps, spins, falls and gets up) and reads the
## plank's part from its `profile`: gliding and braking friction, drag areas, how fast the edges
## take out sideways speed, how much of that a carve hands back, the turn rates, the push when
## slow, how it planes on water, how a switch landing is taken, and the stance, which tells a
## board's heelside from its toeside and names its spins frontside or backside. The profiles are
## riders/ski.tres, riders/snowboard.tres, riders/splitboard.tres and riders/snowskate.tres; the
## README ("Rider profiles") gives each number's source. Skis and the splitboard each have a second
## profile for the walk up, riders/ski_skins.tres and riders/splitboard_skins.tres ("Skins and the
## splitboard").

## "ski", "snowboard", "splitboard", "snowskate" or "skins": which figure rider_figure.gd builds.
@export var kind := "ski"
@export var name := "Skis"

@export_group("Stance")
## 0: facing forward, both feet side by side (skis). +1: regular, left foot forward, the chest
## towards the right edge; -1: goofy. The board's heelside edge is the one behind the heels.
@export var stance := 0
## How far the body turns from across the plank towards its nose, degrees: a boarder rides with
## the shoulders open, not square across the board.
@export var shoulder_open_deg := 0.0

@export_group("Snow")
## Gliding friction of the base on packed snow.
@export var mu_glide := 0.035
## Added by a skidded stop with the edge across the travel.
@export var mu_brake := 0.65
## Added when the plank travels fully sideways without braking.
@export var mu_skid := 0.35

@export_group("Grinds")
## Sliding friction of the base on a steel rail, and on a concrete ledge.
@export var mu_steel := 0.2
@export var mu_concrete := 0.3

@export_group("Air")
## Drag area (m²) standing, and tucked.
@export var cda_up := 0.5
@export var cda_tuck := 0.22

@export_group("Edges")
## 1/s: the rate the edges take out sideways speed. Skis use `grip` on both sides; a board's
## toeside edge has `grip` and its heelside `grip_heel`.
@export var grip := 10.0
@export var grip_heel := 10.0
## The most the edges hold, as a share of the load on the snow: the friction of the base across the
## plank. Past it a side slope or a turn slides the plank out. Steel edges bite into anything this
## game calls a floor, so skis and the board never reach it.
@export var edge_hold := 1.0e9
## Share of the energy the edges take out that a clean carve turns along the plank.
@export var carve := 0.75
## rad/s the plank turns at walking pace, and at rider.gd's TURN_V.
@export var turn_slow := 2.6
@export var turn_fast := 0.85
## The share of the speed kept when a landing comes down backwards: skis are brought round at a
## cost; a twin-tip board rides on switch.
@export var switch_keep := 0.7
## Whether landing backwards leaves the rider riding switch (tail first) instead of turning round.
@export var rides_switch := false

@export_group("Pushing")
## m/s² of push (skating, or a skateboard push) below `skate_max`.
@export var skate := 2.0
@export var skate_max := 6.0
## What skate_max is in a free-ride, at a cross-country pace (README, Free-ride and cross-country). 0: no
## such pace, and skate_max stands.
@export var xc_skate_max := 0.0

@export_group("Water")
## m/s: the slowest speed the plank planes at, trimmed at `trim_max` (rad); the wetted area (m²)
## and its skin friction coefficient.
@export var v_plane := 6.0
@export var trim_max := 0.21
@export var wet_area := 0.2
@export var cf_wet := 0.004

@export_group("Deck")
## No bindings: the deck turns apart from the rider in the air and has to be caught (rider.gd).
@export var deck_free := false

@export_group("Touring")
## The same plank with skins on: a profile's path, or "" for a plank nobody can walk up on.
@export var skins_path := ""
## On a skins profile, the plank it rides on with them off. Being set is what makes this one a skins profile.
@export var ride_path := ""
## On skins: Munter's rate, km/h of level ground an hour, with each 100 m of height counting as 1 km.
@export var skin_rate := 4.0
## On skins: the pitch (degrees) the nap holds a plank on, and past which it slips back.
@export var skin_hold_deg := 30.0
## On skins: seconds of play that changing over takes, either way.
@export var change_s := 2.0

@export_group("Look")
## Two planks' width and length (m), for the figure.
@export var plank_size := Vector2(0.09, 1.7)
@export var plank_color := Color(0.96, 0.80, 0.10)
@export var jacket_color := Color(0.86, 0.22, 0.12)
## The grabs: held with tuck, with brake, and plain.
@export var grab_tuck := "Tip grab"
@export var grab_brake := "Tail grab"
@export var grab_plain := "Safety"


func on_skins() -> bool:
	return ride_path != ""


## The pace on skins (m/s along the plank) by the Munter method, for a plank with this sine of its
## pitch. Over a metre along the plank, cos pitch m of level ground count (cos pitch) / 1000 and sin
## pitch m of height (sin pitch) / 100, and skin_rate of those go by in an hour. Pitched down, the
## level part alone counts: the walk's own pace, and gravity may add to it.
func skin_pace(rise: float) -> float:
	var up := maxf(rise, 0.0)
	return skin_rate / 3.6 / (sqrt(1.0 - up * up) + 10.0 * up)


## The name of a spin of `halves` half turns, `sign` + to the right (clockwise from above), taken
## with the chest towards `chest` (+1 the right edge, -1 the left, 0 forward: skis). A board's spin
## is frontside when the chest leads it round (a regular rider spinning left) and backside when the
## back does.
func spin_name(halves: int, sign: float, chest: int) -> String:
	var deg := str(halves * 180)
	if chest == 0:
		return deg
	return ("Frontside " if sign * chest < 0.0 else "Backside ") + deg


## A wall ride's name, with the wall on side (+1 the right) and the chest towards `chest`: on a board,
## frontside with the chest to the wall and backside with the back to it.
func wall_ride_name(side: int, chest: int) -> String:
	if chest == 0:
		return "Wallride"
	return "Frontside wallride" if side * chest > 0 else "Backside wallride"
