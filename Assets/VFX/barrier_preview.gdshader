// barrier_preview.gdshader
// Animated diagonal hazard-stripe "building preview" shader for Godot 4.x
// Mimics BuildNow GG / Fortnite-style ghost placement material.
//
// USAGE:
// 1. Create a new ShaderMaterial on your MeshInstance3D.
// 2. Assign this file as the shader.
// 3. Tweak the exported uniforms in the Inspector (stripe color, speed, scale, etc).
// 4. For invalid placement (can't build here), swap stripe_color to red;
//    for valid placement, swap to green/blue — just change the uniform at runtime.

shader_type spatial;
// blend_mix = normal alpha blending (see-through), unshaded = ignores scene lighting
// so the stripes stay a flat, readable color regardless of time of day/lighting.
render_mode blend_mix, cull_disabled, unshaded, depth_draw_always;

// ---------------------------------------------------------
// UNIFORMS (exposed to the Inspector so designers can tweak
// without touching shader code)
// ---------------------------------------------------------

// Base stripe colors — red/white hazard look by default.
uniform vec4 stripe_color_a : source_color = vec4(0.85, 0.05, 0.05, 0.55);
uniform vec4 stripe_color_b : source_color = vec4(1.0, 1.0, 1.0, 0.15);

// How many stripes fit across the UV space. Higher = thinner stripes.
uniform float stripe_density : hint_range(1.0, 60.0) = 18.0;

// Diagonal angle of the stripes in degrees (45 = classic caution-tape look).
uniform float stripe_angle_degrees : hint_range(0.0, 90.0) = 45.0;

// Scroll speed of the animated stripes (units/second along the stripe direction).
uniform float scroll_speed : hint_range(-5.0, 5.0) = 0.6;

// Overall opacity multiplier so you can fade the whole barrier in/out from code.
uniform float overall_alpha : hint_range(0.0, 1.0) = 1.0;

// Edge highlight (rim) to sell the "wireframe outline" look on the border struts.
uniform vec4 edge_color : source_color = vec4(1.0, 0.2, 0.2, 1.0);
uniform float edge_power : hint_range(0.1, 8.0) = 3.0;
uniform float edge_strength : hint_range(0.0, 4.0) = 1.5;

// Pulse: subtle brightness "breathing" so the barrier reads as active/animated
// even when the camera and stripes aren't moving much.
uniform float pulse_speed : hint_range(0.0, 10.0) = 2.0;
uniform float pulse_amount : hint_range(0.0, 1.0) = 0.15;

void vertex() {
	// Nothing fancy needed on the vertex stage — pass world position through
	// for the fragment stage's rim/fresnel calculation.
	VERTEX = VERTEX;
}

void fragment() {
	// --- 1. Build the diagonal scrolling stripe pattern ---
	float angle_rad = radians(stripe_angle_degrees);
	vec2 dir = vec2(cos(angle_rad), sin(angle_rad));

	// Project UV onto the stripe direction, then offset by TIME for scrolling.
	float stripe_coord = dot(UV, dir) * stripe_density + TIME * scroll_speed;

	// fract() gives us a repeating 0-1 ramp; step() turns it into hard-edged bands.
	float band = step(0.5, fract(stripe_coord));

	// Mix between the two stripe colors based on which band we're in.
	vec4 stripe_col = mix(stripe_color_a, stripe_color_b, band);

	// --- 2. Fresnel-style edge glow (brightens mesh silhouette edges) ---
	vec3 view_dir = normalize(VIEW);
	vec3 world_normal = normalize(NORMAL);
	float fresnel = pow(1.0 - clamp(dot(world_normal, view_dir), 0.0, 1.0), edge_power);
	vec3 rim = edge_color.rgb * fresnel * edge_strength;

	// --- 3. Pulse brightness over time ---
	float pulse = 1.0 + sin(TIME * pulse_speed) * pulse_amount;

	// --- 4. Combine everything ---
	vec3 final_rgb = (stripe_col.rgb * pulse) + rim;
	float final_alpha = stripe_col.a * overall_alpha;

	ALBEDO = final_rgb;
	ALPHA = clamp(final_alpha, 0.0, 1.0);

	// DEBUG: uncomment to visualize raw stripe coordinate as grayscale,
	// useful if stripes look wrong (wrong angle/density/scale).
	// ALBEDO = vec3(fract(stripe_coord));
}
