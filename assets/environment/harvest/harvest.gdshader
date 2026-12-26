shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float breeze : hint_range(0.,2.) = 0.72;
// Ours: 0 on trees, whose resin is darker and doesn't glow (Evan, 2026-12-21); ore and plants 1.
uniform float glint : hint_range(0.,1.) = 1.0;
varying vec3 local;
varying vec3 world;
uniform sampler2D spruce_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D leaf_map : filter_linear_mipmap, repeat_disable;
// Ours: trees between the camera and the player fade (CameraPass).
#include "res://game/maps/see_through.gdshaderinc"
void vertex(){
    local=VERTEX;
    vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    world=p;
    float shade=0.5+0.29*sin(MODEL_MATRIX[3].x*0.87+MODEL_MATRIX[3].z*0.94)+0.21*sin(dot(MODEL_MATRIX[3].xz,vec2(4.2,5.3)));
    if (UV.y>0.38){
        COLOR.rgb*=mix(vec3(0.66,0.83,0.89),vec3(1.22,1.12,0.92),shade);
    }
    float wave=sin(dot(p.xz,vec2(0.56,0.24))+TIME*1.55)+0.36*sin(TIME*3.3+p.y+p.z);
    VERTEX.xz += vec2(0.105,0.036)*wave*UV.x*breeze;
}
float hash3(vec3 p){
    p=fract(p*vec3(0.1031,0.11369,0.13787));
    p+=dot(p,p.yzx+19.19);
    return fract((p.x+p.y)*p.z);
}
float stone(vec3 p){
    vec3 i=floor(p);
    vec3 f=fract(p);
    f=f*f*(3.0-2.0*f);
    vec2 t=vec2(0.,1.);
    return mix(mix(mix(hash3(i),hash3(i+t.yxx),f.x),mix(hash3(i+t.xyx),hash3(i+t.yyx),f.x),f.y),mix(mix(hash3(i+t.xxy),hash3(i+t.yxy),f.x),mix(hash3(i+t.xyy),hash3(i+t.yyy),f.x),f.y),f.z);
}
void fragment(){
    vec3 c=COLOR.rgb;
    float kind=UV.y;
    if(kind>0.15 && see_through(world,CAMERA_POSITION_WORLD,PROJECTION_MATRIX,FRAGCOORD.xy)){discard;}
    if(kind>0.38 && kind<0.75){
        vec4 leaf=kind<0.56 ? texture(spruce_map,UV2) : texture(leaf_map,UV2);
        if(leaf.a<0.28){discard;}
        c*=0.26+leaf.r*1.08;
        c*=mix(vec3(0.65,0.73,0.88),vec3(1.15,1.10,0.99),smoothstep(1.2,6.8,local.y));
        c*=mix(vec3(0.78,0.89,1.0),vec3(1.13,1.03,0.89),UV2.y);
    }
    if(kind>0.75){
        c*=mix(vec3(0.68,0.74,0.75),vec3(1.18,1.07,0.91),smoothstep(0.0,0.39,local.y));
    }
    if(kind<0.38){
        vec3 p=local;
        if(kind>0.15){p+=0.033*stone(p*4.0);p*=vec3(6.0,0.65,6.0);}
        float pattern=stone(p*3.4)*0.62+stone(p*13.0)*0.27+stone(p*51.0)*0.11;
        c*=0.62+pattern*0.8;
        if(kind>0.15){
            c*=0.50+smoothstep(0.29,0.69,pattern);
            c=mix(c,vec3(0.076,0.086,0.026),0.63*(1.0-smoothstep(0.0,1.6,local.y))*stone(local*6.));
        }
        if(kind<0.15){
            float vein=abs(pattern-0.51+0.11*sin(p.y*18.0+p.x*3.0));
            vec3 ore=kind<.04 ? vec3(.75,.28,.058) : kind<.092 ? vec3(.24,.55,.83) : vec3(.91,.068,.012);
            float seam=kind<.015 ? 0. : (1.-smoothstep(.002,.028,vein))*smoothstep(.15,.45,local.y);
            c+=ore*seam*.57;
            c*=.63+.72*stone(p*67.);
            EMISSION=ore*seam*.21;
        }
    }
    ALBEDO=c;
    ROUGHNESS=0.86;
    SPECULAR=0.22;
    if(kind>0.38){EMISSION=c*0.089;}
    if(kind>0.9){
        float t=TIME*1.65+MODEL_MATRIX[3].x+local.y*2.5+local.x*4.;
        EMISSION=glint*c*(0.37+1.34*pow(max(0.,sin(t)),10.));
        ALBEDO=c*mix(.55,1.,glint);
        ROUGHNESS=.33;
        METALLIC=.46;
    }
}



