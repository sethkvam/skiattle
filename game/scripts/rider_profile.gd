extends Resource
## Equipment profile defining the handling, friction, drag, and appearance of a plank.
##
## The rider body (mass, jumping, spinning, landings, and crashes) lives in rider.gd.
## Equipment-specific properties live in profile resources under game/riders/
## (ski.tres, snowboard.tres, splitboard.tres, snowskate.tres) plus touring variants
## (ski_skins.tres, splitboard_skins.tres).

## Equipment category used by rider_figure.gd to build the visual rig:
## "ski", "snowboard", "splitboard", "snowskate", or "skins".
@export var kind := "ski"
## Display name shown in menus and the HUD.
@export var name := "Skis"

@export_group("Stance")
## Facing direction: 0 for forward-facing skis, +1 for regular (left foot forward, chest
## toward the right edge), or -1 for goofy. A board's heelside edge is behind the heels.
@export var stance := 0
## Degrees the upper body opens from across the plank toward its nose.
@export var shoulder_open_deg := 0.0

@export_group("Snow")
## Base gliding friction coefficient on packed snow.
@export var mu_glide := 0.035
## Extra friction coefficient added during a skidded braking stop.
@export var mu_brake := 0.65
## Extra friction coefficient added when sliding fully sideways without braking.
@export var mu_skid := 0.35

@export_group("Grinds")
## Sliding friction coefficient on a steel rail.
@export var mu_steel := 0.2
## Sliding friction coefficient on a concrete ledge.
@export var mu_concrete := 0.3

@export_group("Air")
## Aerodynamic drag area (m²) when standing upright.
@export var cda_up := 0.5
## Aerodynamic drag area (m²) when tucked.
@export var cda_tuck := 0.22

@export_group("Edges")
## Lateral grip rate (1/s) for removing sideways velocity. Skis use grip on both edges,
## while boards use grip on the toeside edge and grip_heel on the heelside edge.
@export var grip := 10.0
## Lateral grip rate (1/s) for a board's heelside edge.
@export var grip_heel := 10.0
## Maximum lateral force the edges can hold as a multiple of normal load on the snow.
## Steel edges use a large value so they never break loose on normal slopes.
@export var edge_hold := 1.0e9
## Fraction of laterally removed kinetic energy redirected along the plank during a clean carve.
@export var carve := 0.75
## Turn rate (rad/s) at walking speed.
@export var turn_slow := 2.6
## Turn rate (rad/s) at rider.gd's TURN_V reference speed.
@export var turn_fast := 0.85
## Fraction of speed retained on a backward (switch) landing. Skis pivot back forward
## at a speed cost, whereas twin-tip boards ride away switch.
@export var switch_keep := 0.7
## If true, landing backward flips the rider into switch stance instead of pivoting forward.
@export var rides_switch := false

@export_group("Pushing")
## Forward push acceleration (m/s²) applied below skate_max.
@export var skate := 2.0
## Maximum speed (m/s) reached by pushing in runs and events.
@export var skate_max := 6.0
## Maximum pushing speed (m/s) in free-ride cross-country mode. Zero uses skate_max.
@export var xc_skate_max := 0.0

@export_group("Water")
## Minimum speed (m/s) required to plane across water without sinking.
@export var v_plane := 6.0
## Maximum planing trim angle (rad) at v_plane.
@export var trim_max := 0.21
## Wetted planing surface area (m²).
@export var wet_area := 0.2
## Hydrodynamic skin friction coefficient on the wetted base.
@export var cf_wet := 0.004

@export_group("Deck")
## If true, the deck has no bindings and spins independently during air flick tricks.
@export var deck_free := false

@export_group("Touring")
## Resource path to the matching climbing-skins profile, or empty if unsupported.
@export var skins_path := ""
## Resource path to the downhill riding profile when this resource is a skins profile.
@export var ride_path := ""
## Munter touring rate (km/h horizontal equivalent, with 100 m climb equal to 1 km).
@export var skin_rate := 4.0
## Maximum uphill pitch (degrees) the climbing-skin nap holds before slipping back.
@export var skin_hold_deg := 30.0
## Duration (seconds) required to transition between riding and skins.
@export var change_s := 2.0

@export_group("Look")
## Plank width and length (m) used by rider_figure.gd.
@export var plank_size := Vector2(0.09, 1.7)
## Primary plank color.
@export var plank_color := Color(0.96, 0.80, 0.10)
## Rider jacket color.
@export var jacket_color := Color(0.86, 0.22, 0.12)
## Grab trick name when grab is held together with tuck.
@export var grab_tuck := "Tip grab"
## Grab trick name when grab is held together with brake.
@export var grab_brake := "Tail grab"
## Default grab trick name when grab is held alone.
@export var grab_plain := "Safety"


## Returns true if this profile represents a touring setup with climbing skins attached.
func on_skins() -> bool:
	return ride_path != ""


## Returns the uphill touring speed (m/s along the plank) using the Munter method for a
## given sine of pitch. Negative (downhill) pitches use the level walking pace.
func skin_pace(rise: float) -> float:
	var up := maxf(rise, 0.0)
	return skin_rate / 3.6 / (sqrt(1.0 - up * up) + 10.0 * up)


## Formats a spin trick name for halves half-turns with spin direction sign (+1 clockwise
## from above) and chest orientation (+1 right edge, -1 left edge, 0 forward for skis).
## Board spins are frontside when the chest leads and backside when the back leads.
func spin_name(halves: int, sign: float, chest: int) -> String:
	var deg := str(halves * 180)
	if chest == 0:
		return deg
	return ("Frontside " if sign * chest < 0.0 else "Backside ") + deg


## Formats a wallride trick name for a wall on side (+1 right, -1 left) and chest
## orientation (+1 right, -1 left, 0 skis).
func wall_ride_name(side: int, chest: int) -> String:
	if chest == 0:
		return "Wallride"
	return "Frontside wallride" if side * chest > 0 else "Backside wallride"
