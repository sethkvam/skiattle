// The stands of the three stadiums (pipeline/venues.py, task V19). Their shape is the lidar's, in facets metres wide; this gives them what
// it couldn't see, by height, so that it runs on from facet to facet: rows of seats up the rakes, with the snow lying on the
// treads, and decks with a parapet each on the walls behind and between them.
// painted.gdshaderinc includes this where STANDS is defined.
uniform vec3 seat : source_color = vec3(0.2, 0.25, 0.33);
uniform float lit_energy = 0.0;   // how brightly the concourses are lit (seattle.gd's set_facade_light())

const float ROW_M = 0.40;         // from one row up to the next: at the rakes' 20 to 29 degrees, 0.7 to 1.1 m of tread
const float DECK_M = 4.2;         // from one concourse up to the next
const float COLUMN_M = 6.4;

float band(float x, float from, float to, float w) {
	return smoothstep(from - w, from + w, x) - smoothstep(to - w, to + w, x);
}

// A wall of the bowl: open decks with a column every COLUMN_M, a concrete parapet with snow on it, and the lamps on their ceilings.
// `look` is the way the eye looks at it.
void concourse(vec3 n, vec3 look, inout vec3 base, inout vec3 bent, inout float rough, inout vec3 lamps) {
	if (n.y > 0.45 || n.y < -0.3 || base.r > base.b * 1.02 || base.b < 0.06) {
		return;  // the rakes, the soffits, and the facades and fascias by their colours
	}
	vec2 level = n.xz / max(length(n.xz), 1e-4);
	vec3 along = vec3(-level.y, 0.0, level.x);
	vec2 p = vec2(dot(at, along) / COLUMN_M, at.y / DECK_M);
	vec2 w = max(fwidth(p), 1e-4);
	float seen = 1.0 - smoothstep(0.25, 0.8, w.y);
	vec2 past = vec2(dot(look, along), look.y) / max(-dot(look, n), 0.12);
	float f = fract(p.y);
	float open = band(f, 0.29, 0.90, w.y) * (1.0 - band(fract(p.x + 0.5), 0.47, 0.53, w.x) * step(w.x, 0.5));
	// Three metres in there is a wall with doors in it, under a ceiling with lamps.
	vec2 in_ = p + past * 3.0 / vec2(COLUMN_M, DECK_M);
	float height = in_.y - floor(p.y);
	float bay = surface_hash(vec2(floor(in_.x * 2.0), floor(p.y)));
	float door = band(fract(in_.x * 2.0), 0.2, 0.75, 0.03) * band(height, 0.05, 0.62, 0.03) * step(0.45, bay);
	vec3 behind = mix(vec3(0.17, 0.17, 0.175), vec3(0.035, 0.040, 0.050), door) * mix(0.30, 0.75, clamp(height, 0.0, 1.0));
	float spread = surface_noise(vec2(p.x * 0.45, floor(p.y) * 7.3));  // some stretches of a deck are shut and dark
	float ceiling = smoothstep(0.92, 0.94, height);
	behind = mix(behind, vec3(0.10), ceiling);
	lamps = vec3(1.0, 0.80, 0.56) * lit_energy * open * mix(0.02, 0.20, smoothstep(0.35, 0.75, spread)) * mix(0.25, 1.0, clamp(height * height, 0.0, 1.0)) * (1.0 - door * 0.7) * seen;
	lamps = mix(lamps, vec3(1.0, 0.80, 0.56) * lit_energy * 0.035, 1.0 - seen);
	vec3 wall = mix(base, vec3(0.30, 0.30, 0.295), 0.6) * (1.0 - 0.35 * band(f, 0.90, 0.93, w.y));
	wall = mix(wall, vec3(0.78, 0.81, 0.86), band(f, 0.262, 0.29, w.y));
	base = mix(mix(wall, behind, 0.45), mix(wall, behind, open), seen);
	bent *= 1.0 - open * seen;
	rough = mix(rough, 0.9, open);
}

// A rake: a riser of seat backs and a tread by turns.
void rows(vec3 n, inout vec3 base, inout vec3 bent) {
	float rake = smoothstep(0.990, 0.972, n.y) * smoothstep(0.45, 0.52, n.y);
	if (rake <= 0.0) {
		return;
	}
	vec2 level = n.xz / max(length(n.xz), 1e-4);
	float p = at.y / ROW_M;
	float w = max(fwidth(p), 1e-4);
	float seen = 1.0 - smoothstep(0.3, 0.9, w);
	float f = fract(p);
	float riser = band(f, 0.03, 0.42, max(w, 0.03));
	float worn = surface_noise(at.xz * 1.1) * 0.6 + surface_noise(at.xz * 4.3) * 0.4;
	// The snow has buried the seats here and blown off them there.
	float bare = smoothstep(0.32, 0.62, worn) * 0.8;
	vec3 back = mix(base, seat * 0.8, bare);
	base = mix(base, mix(mix(base, back, 0.35), mix(base, back, riser), seen), rake);
	base *= 1.0 - 0.35 * band(f, 0.40, 0.52, max(w, 0.03)) * seen * rake;
	vec3 step_ = normalize(mix(vec3(0.0, 1.0, 0.0), vec3(level.x, 0.55, level.y), riser));
	bent = mix(bent, bent * 0.7 + (step_ - n) * 0.75, seen * rake);
}
