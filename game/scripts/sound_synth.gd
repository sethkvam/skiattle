extends RefCounted
## Every sound in the game, made here in code (scripts/sound.gd plays them; no audio file is in the
## project). make_all() renders them once as AudioStreamWAV: looped filtered noise for the snow, the
## water, the wind and the grinds, and short envelopes for the hits, beeps and shots. Rendered ahead
## like this, a sound costs the mixer's C++ and no GDScript while it plays, and a slow frame can't
## starve it into a crackle, as it can an AudioStreamGenerator filled from a frame's script.
##
## The shapes (bands, decays, notes) are choices, not measurements, and were checked by their spectra,
## not by ear (README, Sound); the loudness each is played at comes from sound.gd's rules. The seed is
## fixed, so every run has the same sounds, and this generator is the script's own: the global one stays
## as the game left it.

const RATE := 22050         # everything here is under 11 kHz, and it renders in half the time of 44.1 kHz
const LOOP_S := 2.0         # fine noise doesn't show a loop this short ...
const RUSH_S := 4.0         # ... but slow swells and gusts would pulse with it
const WIND_S := 6.0
const FADE_S := 0.1         # s of a loop's tail crossfaded into its head, so the seam doesn't click
const LOOP_RMS := 0.2       # -14 dBFS, or as near as its peaks allow under HIT_PEAK
const HIT_PEAK := 0.9


## name -> AudioStreamWAV, every sound sound.gd plays.
static func make_all() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5a1d
	var out := {}
	out.hiss = _looped(_hiss(rng))
	out.scrape = _looped(_scrape(rng))
	out.rush = _looped(_rush(rng))
	out.wind = _looped(_wind(rng))
	out.steel = _looped(_steel(rng))
	out.concrete = _looped(_concrete(rng))
	out.engine = _looped(_engine(rng))
	out.thump = _hit(_thump(rng))
	out.crash = _hit(_crash(rng))
	out.wall_crash = _hit(_wall_crash(rng))
	out.wall = _hit(_wall(rng))
	out.manual = _hit(_manual(rng))
	out.steel_on = _hit(_steel_on(rng))
	out.concrete_on = _hit(_concrete_on(rng))
	out.beep = _hit(_notes([[660.0, 0.0, 0.16]], 0.2))
	out.go = _hit(_notes([[1320.0, 0.0, 0.55]], 0.6))
	out.gate = _hit(_gate(rng))
	out.gate_miss = _hit(_notes([[196.0, 0.0, 0.2]], 0.24))
	out.checkpoint = _hit(_notes([[880.0, 0.0, 0.12], [1175.0, 0.1, 0.2]], 0.32))
	out.finish = _hit(_notes([[659.0, 0.0, 0.14], [880.0, 0.14, 0.14], [1319.0, 0.28, 0.5]], 0.8))
	out.best = _hit(_notes([[659.0, 0.0, 0.11], [880.0, 0.11, 0.11], [1047.0, 0.22, 0.11],
			[1319.0, 0.33, 0.11], [1760.0, 0.44, 0.6]], 1.05))
	out.door = _hit(_door(rng))
	out.shot = _hit(_shot(rng))
	out.target = _hit(_target(rng))
	out.rifle = _hit(_rifle(rng))
	out.groan = _hit(_groan(rng))
	return out


## The carve: a fine hiss of the base and edge on packed snow, with a little grain in it.
static func _hiss(rng: RandomNumberGenerator) -> PackedFloat32Array:
	return _gated(_band(_white(rng, LOOP_S + FADE_S), 2500.0, 7500.0), _wander(rng, LOOP_S + FADE_S, 40.0), 0.3)


## The skid and the brake: lower and rougher, the edge chattering across the snow.
static func _scrape(rng: RandomNumberGenerator) -> PackedFloat32Array:
	return _gated(_band(_white(rng, LOOP_S + FADE_S), 500.0, 2600.0), _wander(rng, LOOP_S + FADE_S, 25.0), 0.7)


## Planing on water: a low rush with slower swells in it.
static func _rush(rng: RandomNumberGenerator) -> PackedFloat32Array:
	return _gated(_band(_white(rng, RUSH_S + FADE_S), 150.0, 1500.0), _wander(rng, RUSH_S + FADE_S, 3.0), 0.5)


## Wind round the rider: low noise with slow gusts.
static func _wind(rng: RandomNumberGenerator) -> PackedFloat32Array:
	return _gated(_band(_white(rng, WIND_S + FADE_S), 120.0, 900.0), _wander(rng, WIND_S + FADE_S, 0.8), 0.45)


## A rail's steel: inharmonic partials ringing under a shaking contact, with bright noise over them.
static func _steel(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var seconds := LOOP_S + FADE_S
	var x := _gated(_partials([1480.0, 2350.0, 3710.0, 5120.0], [1.0, 0.7, 0.5, 0.3], seconds),
			_wander(rng, seconds, 30.0), 0.6)
	var bright := _band(_white(rng, seconds), 3000.0, 9000.0)
	for i in x.size():
		x[i] += 0.25 * bright[i]
	return x


## A ledge's concrete: a coarse grinding, lower than the snow's scrape and grittier.
static func _concrete(rng: RandomNumberGenerator) -> PackedFloat32Array:
	return _gated(_band(_white(rng, LOOP_S + FADE_S), 250.0, 1400.0), _wander(rng, LOOP_S + FADE_S, 80.0), 0.9)


## The bus at idle: a six-cylinder diesel's firing pulses at 650 rpm (32.5 a second), a whole number of
## them in the loop, roughened by a little noise. Sharp pulses, so their harmonics reach a laptop's
## speakers, which can't play the 32.5 Hz itself.
static func _engine(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int((LOOP_S + FADE_S) * RATE)
	var noise := _white(rng, LOOP_S + FADE_S)
	var x := PackedFloat32Array()
	x.resize(n)
	var hz := 32.5
	for i in n:
		var phase := fposmod(i * hz / RATE, 1.0)
		x[i] = exp(-phase * 9.0) * (0.75 + 0.25 * noise[i])
	return _band(x, 40.0, 1400.0)


## A landing: the body's weight into the snow, and the snow's crunch on top of it. The crunch carries
## it on a laptop's speakers, which play little under about 200 Hz.
static func _thump(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.35)
	_tone(x, 180.0, 70.0, 0.08, 1.0)
	_burst(x, rng, 250.0, 2500.0, 0.05, 1.0)
	return x


## A crash: the impact, then the body tumbling to a stop.
static func _crash(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(1.1)
	_tone(x, 90.0, 35.0, 0.14, 1.0)
	_burst(x, rng, 150.0, 3000.0, 0.2, 0.8)
	var at := [[0.22, 0.45], [0.41, 0.35], [0.66, 0.25]]
	for t in at:
		_tone(x, 100.0, 50.0, 0.05, t[1], t[0])
		_burst(x, rng, 400.0, 2500.0, 0.03, t[1] * 0.6, t[0])
	return x


## Into a wall: sharper than the snow, with something hard in it.
static func _wall_crash(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.5)
	_tone(x, 160.0, 50.0, 0.08, 1.0)
	_burst(x, rng, 300.0, 6000.0, 0.06, 1.0)
	_burst(x, rng, 800.0, 3000.0, 0.12, 0.3, 0.05)
	return x


## Coming off a wall ride: the plank's scrape as it lets go.
static func _wall(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.35)
	_burst(x, rng, 700.0, 3800.0, 0.1, 1.0)
	return x


## A manual's end: the tail or nose coming down.
static func _manual(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.14)
	_tone(x, 240.0, 120.0, 0.02, 1.0)
	_burst(x, rng, 1000.0, 4500.0, 0.018, 0.6)
	return x


## Onto a rail: a short clank.
static func _steel_on(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.35)
	_ring(x, [1480.0, 2350.0, 3710.0], [1.0, 0.7, 0.4], 0.12)
	_burst(x, rng, 2000.0, 9000.0, 0.01, 0.5)
	return x


## Onto a ledge: a dull knock.
static func _concrete_on(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.2)
	_tone(x, 180.0, 90.0, 0.03, 1.0)
	_burst(x, rng, 500.0, 2500.0, 0.03, 0.7)
	return x


## Past a gate's poles: a light tick.
static func _gate(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.09)
	_tone(x, 1900.0, 1700.0, 0.018, 0.6)
	_burst(x, rng, 2000.0, 7000.0, 0.012, 1.0)
	return x


## A bus door: the clunk of the latch, the air, and the clunk at the end of its travel.
static func _door(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.85)
	_tone(x, 140.0, 70.0, 0.04, 1.0)
	_burst(x, rng, 1500.0, 7000.0, 0.22, 0.8, 0.06)
	_tone(x, 120.0, 60.0, 0.05, 0.8, 0.6)
	return x


## A biathlon rifle: .22 Long Rifle's small, sharp crack and a short tail off the range.
static func _shot(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.25)
	_burst(x, rng, 1200.0, 11000.0, 0.006, 1.0)
	_burst(x, rng, 300.0, 2500.0, 0.05, 0.25)
	return x


## A biathlon target coming down: the steel plate's clank.
static func _target(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.45)
	_ring(x, [940.0, 1710.0, 2890.0], [1.0, 0.7, 0.4], 0.14)
	_tone(x, 300.0, 180.0, 0.03, 0.6)
	_burst(x, rng, 1500.0, 6000.0, 0.01, 0.3)
	return x


## The survival's rifle: a bigger crack than the biathlon's, with a boom under it.
static func _rifle(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.45)
	_burst(x, rng, 600.0, 12000.0, 0.008, 1.0)
	_tone(x, 170.0, 60.0, 0.05, 0.7)
	_burst(x, rng, 200.0, 1800.0, 0.12, 0.3)
	return x


## A zombie's groan: a low buzz falling in pitch, through two vowel-like bands, with breath in it.
static func _groan(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var seconds := 1.3
	var n := int(seconds * RATE)
	var breath := _white(rng, seconds)
	var buzz := PackedFloat32Array()
	buzz.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var hz := lerpf(105.0, 72.0, t / seconds) * (1.0 + 0.04 * sin(TAU * 5.0 * t))
		phase = fposmod(phase + hz / RATE, 1.0)
		buzz[i] = 2.0 * phase - 1.0 + 0.3 * breath[i]
	var low := _band(buzz, 350.0, 800.0)
	var high := _band(buzz, 900.0, 1500.0)
	var x := PackedFloat32Array()
	x.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := minf(t / 0.2, 1.0) * minf((seconds - t) / 0.35, 1.0)
		x[i] = env * (low[i] + 0.5 * high[i])
	return x


## notes: [Hz, start s, length s] on a soft-edged tone with one harmonic.
static func _notes(notes: Array, seconds: float) -> PackedFloat32Array:
	var x := _blank(seconds)
	for note in notes:
		var hz: float = note[0]
		var from := int(note[1] * RATE)
		var n := int(note[2] * RATE)
		for i in range(from, mini(from + n, x.size())):
			var t := float(i - from) / RATE
			var env := minf(t / 0.004, 1.0) * minf((note[2] - t) / 0.02, 1.0)
			x[i] += env * (sin(TAU * hz * t) + 0.25 * sin(TAU * 2.0 * hz * t))
	return x


static func _blank(seconds: float) -> PackedFloat32Array:
	var x := PackedFloat32Array()
	x.resize(int(seconds * RATE))
	return x


static func _white(rng: RandomNumberGenerator, seconds: float) -> PackedFloat32Array:
	var x := _blank(seconds)
	for i in x.size():
		x[i] = rng.randf_range(-1.0, 1.0)
	return x


## Noise between lo and hi Hz: two one-pole lowpasses at hi, less a one-pole lowpass at lo.
static func _band(x: PackedFloat32Array, lo: float, hi: float) -> PackedFloat32Array:
	var a_lo := 1.0 - exp(-TAU * lo / RATE)
	var a_hi := 1.0 - exp(-TAU * hi / RATE)
	var y1 := 0.0
	var y2 := 0.0
	var below := 0.0
	var out := PackedFloat32Array()
	out.resize(x.size())
	for i in x.size():
		y1 += a_hi * (x[i] - y1)
		y2 += a_hi * (y1 - y2)
		below += a_lo * (y2 - below)
		out[i] = y2 - below
	return out


## A slowly wandering level, 0 to 1, with changes at about hz.
static func _wander(rng: RandomNumberGenerator, seconds: float, hz: float) -> PackedFloat32Array:
	var x := _white(rng, seconds)
	var a := 1.0 - exp(-TAU * hz / RATE)
	var y := 0.0
	var low := 0.0
	var high := 0.0
	for i in x.size():
		y += a * (x[i] - y)
		x[i] = y
		low = minf(low, y)
		high = maxf(high, y)
	for i in x.size():
		x[i] = (x[i] - low) / maxf(high - low, 1e-6)
	return x


## x with its level moved by wander: depth 0 leaves it, depth 1 follows wander all the way down.
static func _gated(x: PackedFloat32Array, wander: PackedFloat32Array, depth: float) -> PackedFloat32Array:
	for i in x.size():
		x[i] *= 1.0 - depth + depth * wander[i]
	return x


static func _partials(hz: Array, amp: Array, seconds: float) -> PackedFloat32Array:
	var x := _blank(seconds)
	for k in hz.size():
		var step: float = TAU * hz[k] / RATE
		var a: float = amp[k]
		for i in x.size():
			x[i] += a * sin(step * i)
	return x


## Adds a sine falling from f0 to f1 Hz, dying away with time constant tau (s), from start (s).
static func _tone(x: PackedFloat32Array, f0: float, f1: float, tau: float, amp: float, start := 0.0) -> void:
	var from := int(start * RATE)
	var phase := 0.0
	for i in range(from, x.size()):
		var t := float(i - from) / RATE
		var env := exp(-t / tau)
		if env < 0.001:
			break
		phase += TAU * (f1 + (f0 - f1) * exp(-t / (tau * 0.5))) / RATE
		x[i] += amp * minf(t / 0.002, 1.0) * env * sin(phase)


## Adds partials dying away with time constant tau, the higher ones sooner.
static func _ring(x: PackedFloat32Array, hz: Array, amp: Array, tau: float) -> void:
	for k in hz.size():
		var decay: float = tau / (1.0 + 0.5 * k)
		var step: float = TAU * hz[k] / RATE
		var a: float = amp[k]
		for i in x.size():
			x[i] += a * exp(-i / (RATE * decay)) * sin(step * i)


## Adds a burst of noise between lo and hi Hz, dying away with time constant tau, from start (s).
static func _burst(x: PackedFloat32Array, rng: RandomNumberGenerator, lo: float, hi: float, tau: float, amp: float, start := 0.0) -> void:
	var from := int(start * RATE)
	var noise := _band(_white(rng, float(x.size() - from) / RATE), lo, hi)
	var scale := amp * 4.0  # a band of white noise comes out at about a quarter of its level
	for i in noise.size():
		var t := float(i) / RATE
		x[from + i] += scale * minf(t / 0.001, 1.0) * exp(-t / tau) * noise[i]


## A seamless loop at LOOP_RMS: the FADE_S past its end crossfaded into its head, at equal power.
static func _looped(x: PackedFloat32Array) -> AudioStreamWAV:
	var n := x.size() - int(FADE_S * RATE)
	var fade := x.size() - n
	for i in fade:
		var a := float(i) / fade
		x[i] = x[i] * sqrt(a) + x[n + i] * sqrt(1.0 - a)
	x.resize(n)
	var power := 0.0
	var peak := 0.0
	for v in x:
		power += v * v
		peak = maxf(peak, absf(v))
	# A peaky loop (the engine's pulses) sits under LOOP_RMS rather than clip.
	var gain := minf(LOOP_RMS / maxf(sqrt(power / n), 1e-6), HIT_PEAK / maxf(peak, 1e-6))
	var wav := _wav(x, gain)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav


## A one-shot with its peak at HIT_PEAK.
static func _hit(x: PackedFloat32Array) -> AudioStreamWAV:
	var peak := 0.0
	for v in x:
		peak = maxf(peak, absf(v))
	return _wav(x, HIT_PEAK / maxf(peak, 1e-6))


static func _wav(x: PackedFloat32Array, gain: float) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(x.size() * 2)
	for i in x.size():
		bytes.encode_s16(i * 2, int(clampf(x[i] * gain, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	return wav
