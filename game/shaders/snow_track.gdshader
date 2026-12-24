// What a plank cuts in the snow (scripts/snow_contact.gd, task V19): a trench with crumbled lips, on one flat card laid at
// the height of the lips. Each pixel follows its line of sight down into the trench's cross-section and shades what it
// meets there with the snow's own light, so the cut has walls, a floor and the shadow of its own lip on it, and no ground
// has to move.
shader_type spatial;
render_mode cull_disabled;

const float FLOOR_M = 0.052;   // half the floor of a 9 cm ski's cut; INSTANCE_CUSTOM.x widens it
const float WALL_M = 0.022;    // the run of its wall
const float LIP_M = 0.055;     // from the top of the wall out to the snow
const float DEPTH_M = 0.068;   // from the lips down to the floor
const float BUILT_M = 0.09;    // how much nearer to the eye a card on something built is drawn
const float SNOW_M = 0.022;    // from the lips down to the snow round it

// One step of a track. INSTANCE_CUSTOM: x the metres its floor is widened a side, y and z the tangents of half the turn
// from the step before and to the step after, right positive, which mitre its ends to theirs, w 1 on something built.
varying flat vec3 ax;       // the card's own axes in the world: across to the right, up off the snow, and back along the track
varying flat vec3 ay;
varying flat vec3 az;
varying float across;       // metres right of the middle
varying flat float widened;
varying float deep;         // metres from the lips to the floor, less near the lens, where the trench fades out
varying float left_;         // how much of the cut is left that near to the lens, 0 to 1
varying vec3 hit;           // where the line of sight ends: across, and over the lips (negative)
varying vec3 card;          // where it meets the card, in the world
varying flat vec3 under;    // INSTANCE_COLOR: the ground's own colour there

#include "res://shaders/snow.gdshaderinc"
#include "res://shaders/dither.gdshaderinc"

void vertex() {
	mat3 m = mat3(MODEL_MATRIX);
	vec3 long_ = vec3(length(m[0]), length(m[1]), length(m[2]));
	ax = m[0] / long_.x;
	ay = m[1] / long_.y;
	az = m[2] / long_.z;
	widened = INSTANCE_CUSTOM.x;
	under = COLOR.rgb;
	VERTEX.x = sign(VERTEX.x) * (FLOOR_M + WALL_M + LIP_M + widened / long_.x);
	across = VERTEX.x * long_.x;
	VERTEX.z += across * (VERTEX.z > 0.0 ? -INSTANCE_CUSTOM.y : INSTANCE_CUSTOM.z) / long_.z;
	card = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Down a pitch of 22 degrees or more the chase camera skims the snow, and a card has no more to show than a flat card
	// can from a hand's height: the cut grows shallow and thins out into the snow before it reaches the lens.
	float away = distance(card, CAMERA_POSITION_WORLD);
	deep = DEPTH_M * long_.y * mix(0.15, 1.0, smoothstep(0.4, 1.8, away));
	left_ = smoothstep(0.35, 1.05, away);
	// It comes down onto the snow as it does: the contact shadows (shaders/contact_shadow.glsl) would fill the gap under it.
	VERTEX.y -= SNOW_M * (1.0 - smoothstep(0.7, 1.8, away)) / long_.y;
	if (INSTANCE_CUSTOM.w > 0.5) {
		// The facets of a built bank stand up to a hand over the line from step to step: the card is drawn that much nearer.
		vec3 seen = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec4 nearer = PROJECTION_MATRIX * vec4(seen * (1.0 - min(BUILT_M / length(seen), 0.5)), 1.0);
		POSITION = PROJECTION_MATRIX * vec4(seen, 1.0);
		POSITION.z = nearer.z / nearer.w * POSITION.w;
	} else {
		POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	}
}

// Two sizes of crumb at a place in the world, each -0.5 to 0.5. The larger come in clusters, with clean stretches between.
vec2 crumbs(vec2 at) {
	return vec2(surface_noise(at * 21.0) - 0.5, surface_noise(at * 68.0 + 3.0) - 0.5) * vec2(smoothstep(0.25, 0.75, surface_noise(at * 3.7 + 11.0)) * 1.3 + 0.2, 1.0);
}

// How high the cut stands over the card `x` metres out from the middle of an unwidened floor: 0 at the top of a
// lip and negative everywhere else.
float cut(float x, vec2 crumb, float to) {
	x += crumb.x * 0.010 + crumb.y * 0.005;
	float inside = mix(crumb.x * 0.004 + crumb.y * 0.0035 - to, -0.004, smoothstep(FLOOR_M - 0.004, FLOOR_M + WALL_M, x));
	float lip = 1.0 - smoothstep(FLOOR_M + WALL_M, FLOOR_M + WALL_M + LIP_M * 0.85, x);
	float outside = mix(-SNOW_M - 0.004, crumb.x * 0.016 + crumb.y * 0.010 - 0.004, lip);
	return min(mix(inside, outside, smoothstep(FLOOR_M + WALL_M * 0.6, FLOOR_M + WALL_M * 1.4, x)), 0.0);
}

// How much of a light toward `to_light` (in the world) reaches `from`, a point in the cut, past the cut's own lips.
float passes(vec3 to_light, vec3 from, vec3 x_axis, vec3 y_axis, float wide, float to, vec2 crumb) {
	vec2 way = vec2(dot(to_light, x_axis), dot(to_light, y_axis));
	if (way.y <= 0.02) {
		return 0.0;
	}
	float far = -from.y / way.y;
	float light = 1.0;
	for (int i = 1; i <= 6; i++) {
		float t = far * float(i) / 6.5;
		float clear = from.y + way.y * t - cut(abs(from.x + way.x * t) - wide, crumb, to);
		light = min(light, 0.5 + clear / (0.004 + t * 0.10));
	}
	return clamp(light, 0.0, 1.0);
}

// Whether the snow at p is thin enough for the ground to show through, on brick paving or under crowns.
bool worn_through(vec2 p) {
	float brick = pr_paving(under);
	float crowns = pr_under_crowns(under);
	if (max(brick, crowns) < 0.12) {
		return false;
	}
	float height = pr_snow_form(p).z;
	vec2 lean;
	return brick >= 0.12 ? pr_brick(p, under, brick, height, lean).w > 0.4 : pr_litter(p, height).x * crowns > 0.5;
}

void fragment() {
	if (left_ < dither_at(FRAGCOORD.xy, 0) || worn_through(card.xz)) {
		discard;
	}
	vec3 world_view = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	vec3 down = -vec3(dot(world_view, ax), dot(world_view, ay), dot(world_view, az));
	down /= max(abs(down.y), 0.06);  // a metre down for each metre of it
	// Down the line of sight to the first thing under it.
	const int STEPS = 12;
	vec2 crumb = crumbs(card.xz);
	float t = 0.0;
	float dt = (deep + 0.01) / float(STEPS);
	float over = 0.0;
	float was = 0.0;
	for (int i = 0; i < STEPS; i++) {
		over = -t - cut(abs(across + down.x * t) - widened, crumb, deep);
		if (over <= 0.0) {
			break;
		}
		was = over;
		t += dt;
	}
	t = max(t - dt * (over / min(over - was, -1e-4)), 0.0);
	pr_wpos = card + (ax * down.x + ay * down.y + az * down.z) * t;
	crumb = crumbs(pr_wpos.xz);
	float x = across + down.x * t;
	float h = cut(abs(x) - widened, crumb, deep);
	hit = vec3(x, h, 0.0);
	if (abs(x) - widened > FLOOR_M + WALL_M + LIP_M * (0.62 + crumb.x * 0.7)) {
		discard;  // past the lip the snow itself is there
	}
	const float BESIDE = 0.004;
	vec2 slope = vec2(cut(abs(x + BESIDE) - widened, crumbs(pr_wpos.xz + ax.xz * BESIDE), deep), cut(abs(x) - widened, crumbs(pr_wpos.xz + az.xz * BESIDE), deep)) - h;
	slope *= 1.0 / (BESIDE * (1.0 + length(VERTEX) * 0.03));
	vec3 n = normalize(ay - ax * slope.x - az * slope.y);

	pr_footprint = sqrt(length(dFdx(card)) * length(dFdy(card)));
	pr_snow = 1.0;
	pr_specular = 0.3;
	// The floor of a cut sees `SKY` of the sky. The rest of what it sees is the cut's own snow, which hands on most of the light
	// that falls on it, so the floor is darker by far less than the sky it misses: a cavity of white a, open by f, gives
	// back f / (1 - a (1 - f)) of what flat snow does. Red, which ice absorbs (Warren 1982), dies out soonest.
	const float SKY = 0.55;
	float sunk = clamp(-h / DEPTH_M, 0.0, 1.0);
	vec3 cavity = SKY / (1.0 - PR_SNOW * (1.0 - SKY));
	vec3 open = mix(vec3(1.0), cavity, sunk);
	ALBEDO = PR_PHOTO * mix(PR_SNOW, under * pr_fresh(under), pr_snow_mask(under)) * open;
	AO = 1.0;
	AO_LIGHT_AFFECT = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	pr_crisp = vec3(0.0);
	ROUGHNESS = 0.7;
	SPECULAR = 0.3;
}

// The sunlit wall across the cut, and the light that comes through its lip, keep its shadow from being black.
#define SNOW_OWN_SHADOW(to) mix(0.24, 1.0, passes(mat3(INV_VIEW_MATRIX) * to, hit, ax, ay, widened, deep, vec2(0.0)))
#include "res://shaders/snow_light.gdshaderinc"
