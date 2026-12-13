extends RefCounted
## Procedural audio synthesizer generating every sound clip used by `scripts/sound.gd`.
##
## `make_all()` pre-renders all loops and one-shots once into 16-bit mono `AudioStreamWAV` assets:
## band-limited modulated noise for snow, water, wind, and grinds, plus enveloped tones and noise
## bursts for impacts, UI cues, rifles, and zombies. Pre-rendering avoids per-frame GDScript DSP
## overhead and buffer underrun crackles during slow frames.
##
## Synthesis uses a fixed private `RandomNumberGenerator` seed so generated clips are deterministic
## without perturbing the engine's global RNG. Playback loudness is governed separately by `sound.gd`.

## Sample rate in Hz for all synthesized clips (sufficient for all bands under 11 kHz).
const RATE := 22050
## Loop duration in seconds for fine-textured continuous sounds (snow, grinds, engine).
const LOOP_S := 2.0
## Loop duration in seconds for water planing rush so slow swells do not repeat noticeably.
const RUSH_S := 4.0
## Loop duration in seconds for wind gusts so modulation feels natural.
const WIND_S := 6.0
## Equal-power tail crossfade length in seconds folded into each loop's head for seamless seams.
const FADE_S := 0.1
## Target RMS level for continuous loops (about -14 dBFS, capped by HIT_PEAK on peaky signals).
const LOOP_RMS := 0.2
## Normalized peak amplitude for one-shot clips and peak ceiling for loops.
const HIT_PEAK := 0.9


## Synthesizes and returns the complete dictionary mapping sound names to `AudioStreamWAV` assets.
static func make_all() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5a1d
	var out := {}
	out.hiss = _looped(_noise_loop(rng, LOOP_S, 2500.0, 7500.0, 40.0, 0.3))
	out.scrape = _looped(_noise_loop(rng, LOOP_S, 500.0, 2600.0, 25.0, 0.7))
	out.rush = _looped(_noise_loop(rng, RUSH_S, 150.0, 1500.0, 3.0, 0.5))
	out.wind = _looped(_noise_loop(rng, WIND_S, 120.0, 900.0, 0.8, 0.45))
	out.steel = _looped(_steel(rng))
	out.concrete = _looped(_noise_loop(rng, LOOP_S, 250.0, 1400.0, 80.0, 0.9))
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


# Generates band-limited noise modulated by a slowly wandering envelope for seamless looping.
static func _noise_loop(rng: RandomNumberGenerator, length_s: float, lo: float, hi: float,
		wander_hz: float, depth: float) -> PackedFloat32Array:
	var dur := length_s + FADE_S
	return _gated(_band(_white(rng, dur), lo, hi), _wander(rng, dur, wander_hz), depth)


# Steel rail grind: inharmonic metallic partials modulated by contact chatter, layered with hiss.
static func _steel(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var seconds := LOOP_S + FADE_S
	var x := _blank(seconds)
	var hz := [1480.0, 2350.0, 3710.0, 5120.0]
	var amp := [1.0, 0.7, 0.5, 0.3]
	for k in hz.size():
		var step: float = TAU * hz[k] / RATE
		var a: float = amp[k]
		for i in x.size():
			x[i] += a * sin(step * i)
	x = _gated(x, _wander(rng, seconds, 30.0), 0.6)
	var bright := _band(_white(rng, seconds), 3000.0, 9000.0)
	for i in x.size():
		x[i] += 0.25 * bright[i]
	return x


# Idle six-cylinder diesel bus engine: 32.5 Hz firing pulses (650 rpm, integer cycles per loop) with
# sharp decay so harmonics remain audible on small laptop speakers.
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


# Landing thump: low body impact layered with mid-band snow crunch for small-speaker clarity.
static func _thump(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.35)
	_tone(x, 180.0, 70.0, 0.08, 1.0)
	_burst(x, rng, 250.0, 2500.0, 0.05, 1.0)
	return x


# Snow crash: heavy primary impact followed by three diminishing tumble impacts.
static func _crash(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(1.1)
	_tone(x, 90.0, 35.0, 0.14, 1.0)
	_burst(x, rng, 150.0, 3000.0, 0.2, 0.8)
	var at := [[0.22, 0.45], [0.41, 0.35], [0.66, 0.25]]
	for t in at:
		_tone(x, 100.0, 50.0, 0.05, t[1], t[0])
		_burst(x, rng, 400.0, 2500.0, 0.03, t[1] * 0.6, t[0])
	return x


# Hard wall impact: sharper high-frequency transient than a snow crash.
static func _wall_crash(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.5)
	_tone(x, 160.0, 50.0, 0.08, 1.0)
	_burst(x, rng, 300.0, 6000.0, 0.06, 1.0)
	_burst(x, rng, 800.0, 3000.0, 0.12, 0.3, 0.05)
	return x


# Wall-ride exit scrape.
static func _wall(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.35)
	_burst(x, rng, 700.0, 3800.0, 0.1, 1.0)
	return x


# Manual landing slap as the tail or nose drops back onto snow.
static func _manual(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.14)
	_tone(x, 240.0, 120.0, 0.02, 1.0)
	_burst(x, rng, 1000.0, 4500.0, 0.018, 0.6)
	return x


# Rail lock-on metallic clank.
static func _steel_on(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.35)
	_ring(x, [1480.0, 2350.0, 3710.0], [1.0, 0.7, 0.4], 0.12)
	_burst(x, rng, 2000.0, 9000.0, 0.01, 0.5)
	return x


# Concrete ledge lock-on knock.
static func _concrete_on(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.2)
	_tone(x, 180.0, 90.0, 0.03, 1.0)
	_burst(x, rng, 500.0, 2500.0, 0.03, 0.7)
	return x


# Light tick when passing between course gate poles.
static func _gate(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.09)
	_tone(x, 1900.0, 1700.0, 0.018, 0.6)
	_burst(x, rng, 2000.0, 7000.0, 0.012, 1.0)
	return x


# Pneumatic bus door: initial latch clunk, air hiss, and closing clunk.
static func _door(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.85)
	_tone(x, 140.0, 70.0, 0.04, 1.0)
	_burst(x, rng, 1500.0, 7000.0, 0.22, 0.8, 0.06)
	_tone(x, 120.0, 60.0, 0.05, 0.8, 0.6)
	return x


# Biathlon .22 LR rifle crack with short range echo.
static func _shot(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.25)
	_burst(x, rng, 1200.0, 11000.0, 0.006, 1.0)
	_burst(x, rng, 300.0, 2500.0, 0.05, 0.25)
	return x


# Biathlon steel target drop clank.
static func _target(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.45)
	_ring(x, [940.0, 1710.0, 2890.0], [1.0, 0.7, 0.4], 0.14)
	_tone(x, 300.0, 180.0, 0.03, 0.6)
	_burst(x, rng, 1500.0, 6000.0, 0.01, 0.3)
	return x


# Survival rifle report: wider crack and heavier low-end boom than the biathlon rifle.
static func _rifle(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var x := _blank(0.45)
	_burst(x, rng, 600.0, 12000.0, 0.008, 1.0)
	_tone(x, 170.0, 60.0, 0.05, 0.7)
	_burst(x, rng, 200.0, 1800.0, 0.12, 0.3)
	return x


# Zombie groan: falling sawtooth buzz plus breath noise routed through two vowel-like formant bands.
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


# Renders a sequence of `[hz, start_s, length_s]` notes using a soft-enveloped fundamental plus 2nd harmonic.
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


# Simple bandpass filter between `lo` and `hi` Hz: two cascaded one-pole lowpasses at `hi` minus a
# one-pole lowpass at `lo`.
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


# Generates a normalized `[0.0, 1.0]` random walk low-passed at `hz` for organic amplitude modulation.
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


# Modulates `x` by `wander` with modulation `depth` in `[0.0, 1.0]`.
static func _gated(x: PackedFloat32Array, wander: PackedFloat32Array, depth: float) -> PackedFloat32Array:
	for i in x.size():
		x[i] *= 1.0 - depth + depth * wander[i]
	return x


# Adds an exponentially decaying sine sweeping from `f0` to `f1` Hz with time constant `tau`.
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


# Adds exponentially decaying metallic partials, with higher partials damping faster.
static func _ring(x: PackedFloat32Array, hz: Array, amp: Array, tau: float) -> void:
	for k in hz.size():
		var decay: float = tau / (1.0 + 0.5 * k)
		var step: float = TAU * hz[k] / RATE
		var a: float = amp[k]
		for i in x.size():
			x[i] += a * exp(-i / (RATE * decay)) * sin(step * i)


# Adds an exponentially decaying bandpass noise burst starting at `start` seconds.
static func _burst(x: PackedFloat32Array, rng: RandomNumberGenerator, lo: float, hi: float, tau: float, amp: float, start := 0.0) -> void:
	var from := int(start * RATE)
	var noise := _band(_white(rng, float(x.size() - from) / RATE), lo, hi)
	var scale := amp * 4.0  # compensates for bandpass attenuation of white noise
	for i in noise.size():
		var t := float(i) / RATE
		x[from + i] += scale * minf(t / 0.001, 1.0) * exp(-t / tau) * noise[i]


# Crossfades the trailing FADE_S tail into the head at equal power and normalizes to LOOP_RMS.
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
	# Cap gain by HIT_PEAK so impulsive loops such as the engine never clip.
	var gain := minf(LOOP_RMS / maxf(sqrt(power / n), 1e-6), HIT_PEAK / maxf(peak, 1e-6))
	var wav := _wav(x, gain)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav


# Peak-normalizes a one-shot buffer to HIT_PEAK and encodes it as WAV.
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
