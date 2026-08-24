// procedural_clouds_sky.gdshader
// Cheap, stylized, semi-realistic procedural cloud skybox for Godot 4.x
//
// TYPE: shader_type sky -> runs ONLY in the sky pass (renders once per frame
// into the sky cubemap/panorama), NOT per-pixel over the whole screen.
// This is why it's cheap enough for a multiplayer FPS.
//
// SETUP:
// 1. Create a new ShaderMaterial.
// 2. Assign this file as its shader.
// 3. In your WorldEnvironment node -> Environment -> Sky -> New Sky ->
//    Sky Material -> drag this ShaderMaterial in.
// 4. Tweak uniforms in the Inspector to art-direct coverage/color/speed.
//
// NOTE: No day/night cycling included (as requested) — sun_direction is
// read from the scene's DirectionalLight3D automatically via LIGHT0_DIRECTION,
// so if you rotate your sun light, the cloud lighting will follow it, but
// there's no built-in time-of-day color ramp logic here.

shader_type sky;

// ---------------------------------------------------------
// UNIFORMS
// ---------------------------------------------------------

// Base sky colors (clear sky, no clouds).
uniform vec4 sky_horizon_color : source_color = vec4(0.65, 0.75, 0.85, 1.0);
uniform vec4 sky_zenith_color : source_color = vec4(0.25, 0.45, 0.75, 1.0);

// Cloud colors — lit side (facing sun) and shadowed underside.
uniform vec4 cloud_lit_color : source_color = vec4(1.0, 0.98, 0.95, 1.0);
uniform vec4 cloud_shadow_color : source_color = vec4(0.55, 0.58, 0.65, 1.0);

// Cloud shape controls.
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.45; // higher = more sky covered
uniform float cloud_softness : hint_range(0.01, 1.0) = 0.35; // edge falloff softness
uniform float cloud_scale : hint_range(1.0, 40.0) = 8.0; // noise frequency (smaller = bigger clouds). Retuned for direct EYEDIR sampling.

// Animation.
uniform float scroll_speed : hint_range(-2.0, 2.0) = 0.02;

// How high above the horizon clouds start fading in (0 = horizon, 1 = zenith).
uniform float cloud_altitude_fade : hint_range(0.0, 1.0) = 0.2;

// ---------------------------------------------------------
// CHEAP 3D NOISE (value noise) + FBM
// ---------------------------------------------------------
// UPGRADED: switched from a 2D hash to a 3D hash sampled directly on the
// EYEDIR sphere. This removes the EYEDIR.xz/EYEDIR.y flat-plane projection
// entirely, which was the root cause of BOTH earlier bugs:
//   1. The horizon divide-by-near-zero blowup (pyramid artifact).
//   2. The hard clamp() on that projection creating a flat plateau region,
//      which smoothstep then rendered as a hard-edged/blocky shape.
// Sampling noise directly on the direction vector has no divide, so there's
// nothing to blow up and nothing that needs clamping -- removes the bug
// class instead of covering it up.
//
// Still intentionally cheap: hash-based value noise, not Perlin/Simplex.

float hash3d(vec3 p) {
	// Cheap pseudo-random 3D hash, same "sin-dot" trick extended to 3D.
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453123);
}

float value_noise3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);

	// Quintic smoothing (6t^5 - 15t^4 + 10t^3) instead of the cheaper cubic
	// smoothstep curve. This is the actual fix for the "blocky/faceted" look:
	// cubic smoothstep has visible second-derivative discontinuities at cell
	// boundaries, which read as faint facet edges once thresholded. Quintic
	// costs a couple extra ALU ops but removes that faceting almost entirely.
	vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);

	// Trilinear interpolation across the 8 corners of the noise cell.
	float c000 = hash3d(i + vec3(0.0, 0.0, 0.0));
	float c100 = hash3d(i + vec3(1.0, 0.0, 0.0));
	float c010 = hash3d(i + vec3(0.0, 1.0, 0.0));
	float c110 = hash3d(i + vec3(1.0, 1.0, 0.0));
	float c001 = hash3d(i + vec3(0.0, 0.0, 1.0));
	float c101 = hash3d(i + vec3(1.0, 0.0, 1.0));
	float c011 = hash3d(i + vec3(0.0, 1.0, 1.0));
	float c111 = hash3d(i + vec3(1.0, 1.0, 1.0));

	float x00 = mix(c000, c100, u.x);
	float x10 = mix(c010, c110, u.x);
	float x01 = mix(c001, c101, u.x);
	float x11 = mix(c011, c111, u.x);

	float y0 = mix(x00, x10, u.y);
	float y1 = mix(x01, x11, u.y);

	return mix(y0, y1, u.z);
}

float fbm(vec3 p) {
	// 4 octaves now (was 3) -- the extra small-scale octave breaks up
	// remaining large flat patches without materially changing cost,
	// since sky-pass resolution is low to begin with.
	float total = 0.0;
	float amplitude = 0.5;
	float frequency = 1.0;

	for (int i = 0; i < 4; i++) {
		total += value_noise3d(p * frequency) * amplitude;
		frequency *= 2.0;
		amplitude *= 0.5;
	}

	return total;
}

void sky() {
	// --- 1. Base sky gradient (horizon -> zenith) ---
	// EYEDIR.y ranges roughly -1 (down) to 1 (straight up); clamp to horizon-up.
	float horizon_mix = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 base_sky = mix(sky_horizon_color.rgb, sky_zenith_color.rgb, pow(horizon_mix, 0.5));

	// --- 2. Sample cloud noise directly on the view direction sphere ---
	// UPGRADED: no more EYEDIR.xz / EYEDIR.y flat-plane projection. That
	// division was the root cause of two separate bugs (horizon blowup,
	// then a clamp-plateau causing hard/blocky edges once thresholded).
	// Sampling fbm() directly on EYEDIR has no division at all, so neither
	// bug class can happen here, no matter the viewing angle.
	vec3 cloud_uv = EYEDIR * cloud_scale;
	cloud_uv.x += TIME * scroll_speed;
	cloud_uv.z += TIME * scroll_speed * 0.5;

	// --- 3. Sample FBM noise for cloud density ---
	float density = fbm(cloud_uv);

	// Apply coverage: shifts the noise threshold so higher coverage = more
	// of the noise field crosses into "visible cloud" territory.
	density = smoothstep(1.0 - cloud_coverage - cloud_softness, 1.0 - cloud_coverage + cloud_softness, density);

	// --- 4. Fade clouds out near the horizon/below so they don't smear ---
	float altitude_mask = smoothstep(0.0, cloud_altitude_fade, EYEDIR.y);
	density *= altitude_mask;

	// --- 5. Fake sun-facing lighting on the clouds ---
	// LIGHT0_DIRECTION points FROM the light source; dot with eye/noise-based
	// pseudo-normal approximation gives a cheap "lit vs shadowed" split
	// without a real volumetric light march.
	float sun_facing = clamp(dot(normalize(EYEDIR), normalize(LIGHT0_DIRECTION)), 0.0, 1.0);
	vec3 cloud_color = mix(cloud_shadow_color.rgb, cloud_lit_color.rgb, sun_facing);

	// --- 6. Composite clouds over the base sky ---
	vec3 final_color = mix(base_sky, cloud_color, density);

	COLOR = final_color;

	// DEBUG: uncomment ONE of these at a time to diagnose issues.
	// COLOR = vec3(density); // visualize raw cloud mask (should look like blotchy grayscale clouds)
	// COLOR = vec3(fbm(cloud_uv)); // visualize raw noise before coverage/softness applied (cloud_uv is now vec3)
	// COLOR = vec3(sun_facing); // visualize the lit/shadow split independent of clouds
}
