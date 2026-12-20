shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Fighter GLB convention: UV.x runs across a feather. UV.y is 0 at its tip.
uniform sampler2D plume : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D plume_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform int tier : hint_range(1,5) = 1;
uniform float extension : hint_range(0.0,1.0) = 0.0;
uniform float intensity : hint_range(0.0,2.0) = 1.0;
uniform bool animate = true;
uniform bool distant = false;
uniform vec3 flame : source_color = vec3(0.12,0.52,1.0);

uniform float body_alpha : hint_range(0.0,1.0) = 1.0;
uniform vec4 body_tint : source_color = vec4(1.0);
uniform float hit_flash : hint_range(0.0,1.0) = 0.0;

void fragment() {
    // Same coverage mask across every feather. Hidden pixels cannot emit.
    if (body_alpha < 1.0) {
        float threshold = fract(52.9829189*fract(dot(floor(FRAGCOORD.xy),vec2(0.06711056,0.00583715))));
        if (threshold >= body_alpha) { discard; }
    }
    vec3 tint = COLOR.rgb;
    vec3 base = texture(plume, UV).rgb * tint;
    // Distinguish actual metal, silver coverts and dark flight feathers by the
    // authored tint. No view-dependent or world-space masks that slide in motion.
    float metal = smoothstep(0.13,0.29,tint.r-tint.b);
    float silver = smoothstep(0.22,0.39,tint.r)*(1.0-metal);
    float outer = (1.0-silver)*(1.0-metal);
    float x = abs(UV.x*2.0-1.0);
    float v = UV.y;
    float edge = smoothstep(0.83,0.995,x);
    float tip = 1.0-smoothstep(0.0,0.19,v);
    float inner = 1.0-smoothstep(0.35,0.85,v);
    float rim = max(tip,edge*inner)*outer;
    float hot = smoothstep(0.05,1.0,extension);
    vec3 glow = flame * (0.14+hot*0.65)*rim;
    float polish = metal;
    if (tier >= 2) {
        // Chevron trim on the light-coloured feathers adjacent to the roots.
        float band = silver*(1.0-smoothstep(0.018,0.055,abs(v-0.31-0.13*x)));
        polish = max(polish,band);
        base = mix(base,vec3(0.72,0.78,0.86),band*0.88);
        glow += flame*rim*(0.12+0.44*hot);
    }
    if (tier >= 3) {
        float shaft = (1.0-smoothstep(0.01,0.075,x))*inner*outer;
        glow += flame*(0.13+1.32*hot)*(rim+shaft*0.82);
    }
    if (tier >= 4) {
        // Sapphire enamel and silver borders follow the existing fitted accents.
        float inlay = metal*(1.0-smoothstep(0.45,0.64,x+abs(v-0.5)*1.25));
        base = mix(base,vec3(0.40,0.52,0.66),metal);
        base = mix(base,flame*0.42,inlay);
        glow += flame*(inlay+silver*tip*0.45)*(0.22+1.3*hot);
        glow += vec3(0.13,0.28,0.5)*hot*rim;
    }
    if (tier >= 5) {
        float wave = 0.5;
        if (animate && !distant && hot>0.0) {
            // Three cycles per second divided by four. Periodic across default TIME rollover.
            wave += 0.5*sin(6.2831853*(TIME*0.75+v*1.8+x*0.31));
        }
        float fire = max(tip*0.65,edge*inner)*outer;
        glow += (flame+vec3(0.08,0.17,0.2))*(0.14+hot*(0.94+1.32*wave))*fire;
    }
    ALBEDO = mix(base*body_tint.rgb,body_tint.rgb,0.75*hit_flash);
    NORMAL_MAP = texture(plume_normal,UV).rgb;
    NORMAL_MAP_DEPTH = 0.68;
    METALLIC = mix(0.24,0.75,polish);
    ROUGHNESS = mix(0.57,0.32,polish);
    EMISSION = mix(glow*intensity*body_tint.rgb,body_tint.rgb*1.25,hit_flash);
}
