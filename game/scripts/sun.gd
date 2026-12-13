extends RefCounted
## Solar position calculator using NOAA's solar equations (derived from Meeus, *Astronomical
## Algorithms*, with NOAA's atmospheric refraction correction) and Transverse Mercator grid
## convergence for UTM zone 10N.
##
## Every map is lit at DATE and HOUR (local Pacific Standard Time) for its real-world coordinates in
## PLACES. Verified against NOAA's published spreadsheet and the US Naval Observatory in
## `tools/test_settings.gd`.

## In-game date as `[year, month, day]` (a winter Saturday before daylight saving time).
const DATE := [2027, 2, 20]
## Local clock hour in 24-hour time (14:00).
const HOUR := 14.0
## Time zone offset from UTC in hours (Pacific Standard Time).
const UTC_OFFSET := -8.0
## Human-readable timestamp displayed in the settings screen.
const LABEL := "20 Feb 2027, 14:00 PST"
## Central meridian in degrees longitude for UTM zone 10N, whose grid north aligns with Godot `-Z`.
const CENTRAL_MERIDIAN := -123.0
## Map reference coordinates as `[latitude, longitude]` in degrees: the Space Needle for Seattle
## and each ski area's base lodge arrival point.
const PLACES := {
	"seattle": [47.6205016, -122.3492842],
	"baker": [48.8619384, -121.6789619],
	"stevens": [47.7445855, -121.0902488],
	"crystal": [46.9375311, -121.4725806],
}


## Returns the Julian Day for a Gregorian calendar date at `ut_hours` Universal Time (Meeus, ch. 7).
static func julian_day(year: int, month: int, day: int, ut_hours: float) -> float:
	if month <= 2:
		year -= 1
		month += 12
	var a := floori(year / 100.0)
	var b := 2 - a + floori(a / 4.0)
	return floorf(365.25 * (year + 4716)) + floorf(30.6001 * (month + 1)) + day + b - 1524.5 + ut_hours / 24.0


## Computes solar coordinates at `lat`, `lon` (degrees north and east) at local clock `hours` on
## `year`-`month`-`day` in time zone `utc_offset`.
## Returns `{elevation, elevation_geometric, azimuth, declination, equation_of_time}` matching the
## NOAA day spreadsheet: apparent elevation with refraction, geometric elevation, azimuth in degrees
## clockwise from true north, declination in degrees, and equation of time in minutes.
static func position(lat: float, lon: float, year: int, month: int, day: int, hours: float, utc_offset: float) -> Dictionary:
	var jc := (julian_day(year, month, day, hours - utc_offset) - 2451545.0) / 36525.0
	var mean_long := fposmod(280.46646 + jc * (36000.76983 + jc * 0.0003032), 360.0)
	var mean_anom := 357.52911 + jc * (35999.05029 - 0.0001537 * jc)
	var ecc := 0.016708634 - jc * (0.000042037 + 0.0000001267 * jc)
	var m := deg_to_rad(mean_anom)
	var centre := sin(m) * (1.914602 - jc * (0.004817 + 0.000014 * jc)) + sin(2.0 * m) * (0.019993 - 0.000101 * jc) \
			+ sin(3.0 * m) * 0.000289
	var omega := deg_to_rad(125.04 - 1934.136 * jc)
	var app_long := deg_to_rad(mean_long + centre - 0.00569 - 0.00478 * sin(omega))
	var mean_obliq := 23.0 + (26.0 + (21.448 - jc * (46.815 + jc * (0.00059 - jc * 0.001813))) / 60.0) / 60.0
	var obliq := deg_to_rad(mean_obliq + 0.00256 * cos(omega))
	var decl := asin(sin(obliq) * sin(app_long))
	var y := pow(tan(obliq / 2.0), 2)
	var l0 := deg_to_rad(mean_long)
	var eq_time := 4.0 * rad_to_deg(y * sin(2.0 * l0) - 2.0 * ecc * sin(m) + 4.0 * ecc * y * sin(m) * cos(2.0 * l0)
			- 0.5 * y * y * sin(4.0 * l0) - 1.25 * ecc * ecc * sin(2.0 * m))
	var true_solar := fposmod(hours * 60.0 + eq_time + 4.0 * lon - 60.0 * utc_offset, 1440.0)
	var hour_angle := deg_to_rad(true_solar / 4.0 - 180.0)
	var phi := deg_to_rad(lat)
	var zenith := acos(clampf(sin(phi) * sin(decl) + cos(phi) * cos(decl) * cos(hour_angle), -1.0, 1.0))
	var elev := 90.0 - rad_to_deg(zenith)
	var az_from_south := rad_to_deg(acos(clampf((sin(phi) * cos(zenith) - sin(decl)) / (cos(phi) * sin(zenith)), -1.0, 1.0)))
	var azimuth := fposmod(az_from_south + 180.0, 360.0) if hour_angle > 0.0 else fposmod(540.0 - az_from_south, 360.0)
	return {"elevation": elev + refraction(elev), "elevation_geometric": elev, "azimuth": azimuth,
			"declination": rad_to_deg(decl), "equation_of_time": eq_time}


## Returns NOAA's approximate atmospheric refraction correction in degrees at geometric elevation `elev`.
static func refraction(elev: float) -> float:
	if elev > 85.0:
		return 0.0
	var t := tan(deg_to_rad(elev))
	var arcsec: float
	if elev > 5.0:
		arcsec = 58.1 / t - 0.07 / pow(t, 3) + 0.000086 / pow(t, 5)
	elif elev > -0.575:
		arcsec = 1735.0 + elev * (-518.2 + elev * (103.4 + elev * (-12.79 + elev * 0.711)))
	else:
		arcsec = -20.772 / t
	return arcsec / 3600.0


## Returns spherical Transverse Mercator grid convergence in degrees at `lat`, `lon` (Snyder, 1987,
## p. 61). Positive east of CENTRAL_MERIDIAN where true north lies west of grid north. Ellipsoidal
## terms contribute under 0.001 degrees at these latitudes.
static func grid_convergence(lat: float, lon: float) -> float:
	return rad_to_deg(atan(tan(deg_to_rad(lon - CENTRAL_MERIDIAN)) * sin(deg_to_rad(lat))))


## Returns the solar position dictionary for `map_key` at DATE and HOUR, augmented with `grid_azimuth`
## (degrees clockwise from Godot grid north `-Z`) and `lat_lon`. Falls back to Seattle for unknown keys.
static func for_map(map_key: String) -> Dictionary:
	var p: Array = PLACES.get(map_key, PLACES.seattle)
	var s := position(p[0], p[1], DATE[0], DATE[1], DATE[2], HOUR, UTC_OFFSET)
	s["grid_azimuth"] = s.azimuth - grid_convergence(p[0], p[1])
	s["lat_lon"] = p
	return s


## Converts solar position dictionary `s` into `DirectionalLight3D.rotation_degrees` so its `-Z`
## light axis points downward from `s.grid_azimuth` at elevation `s.elevation`.
static func light_rotation_degrees(s: Dictionary) -> Vector3:
	return Vector3(-s.elevation, 180.0 - s.grid_azimuth, 0.0)


## Returns the unit vector pointing from the ground toward the sun in Godot coordinates (`+X` east,
## `+Y` up, `+Z` south).
static func toward(s: Dictionary) -> Vector3:
	var el := deg_to_rad(s.elevation)
	var az := deg_to_rad(s.grid_azimuth)
	return Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))
