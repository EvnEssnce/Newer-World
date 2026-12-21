// Astra's Ashvale wilderness material (WildsMeshes: trees and rocks, client
// only). Vertex RGB is the model's linear colour (times the MultiMesh
// instance colour: MapDecor's shade and the region's trunk/rock tint); UV.x
// how much a vertex bends in the breeze, UV.y the surface kind (below 0.15
// granite, to 0.38 bark, to 0.56 spruce spray, to 0.75 leaf cluster, above
// that grass and flowers, lighter at the tips), UV2 the
// spray's place in its mask (leaf.res / spruce.res; texels under 0.28 alpha
// are cut out). Leaves are multiplied by the instance's custom data
// (MapDecor.leaf_extra: the region's leaf tint over its trunk tint).
// From Astra's kit (Ashvale wilderness 04); only the leaf tint is ours.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float breeze : hint_range(0.,2.) = 0.72;
varying vec3 local;
varying vec3 world;
varying vec3 leaf_tint;
uniform sampler2D spruce_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D leaf_map : filter_linear_mipmap, repeat_disable;
#include "res://game/maps/see_through.gdshaderinc"
void vertex(){
    local=VERTEX;
    leaf_tint=INSTANCE_CUSTOM.rgb;
    vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    world=p;
    float shade=0.5+0.29*sin(MODEL_MATRIX[3].x*0.87+MODEL_MATRIX[3].z*0.94)+0.21*sin(dot(MODEL_MATRIX[3].xz,vec2(4.2,5.3)));
    if (UV.y>0.38){
        COLOR.rgb*=mix(vec3(0.66,0.83,0.89),vec3(1.22,1.12,0.92),shade);
    }
    float wave=sin(dot(p.xz,vec2(0.56,0.24))+TIME*1.55)+0.36*sin(TIME*3.3+p.y+p.z);
    VERTEX.xz += vec2(0.105,0.036)*wave*UV.x*breeze*(UV.y>.75 ? .69 : 1.);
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
    // Trees (bark, spruce, leaves) between the camera and the player; ours.
    if(kind>0.15 && kind<0.75 && see_through(world,CAMERA_POSITION_WORLD,PROJECTION_MATRIX,FRAGCOORD.xy)){discard;}
    if(kind>0.38 && kind<0.75){
        vec4 leaf=kind<0.56 ? texture(spruce_map,UV2) : texture(leaf_map,UV2);
        if(leaf.a<0.28){discard;}
        c*=0.26+leaf.r*1.08;
        c*=mix(vec3(0.65,0.73,0.88),vec3(1.15,1.10,0.99),smoothstep(1.2,6.8,local.y));
        c*=mix(vec3(0.78,0.89,1.0),vec3(1.13,1.03,0.89),UV2.y);
        c*=leaf_tint;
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
            c+=vec3(0.08,0.072,0.064)*(1.-smoothstep(0.004,0.026,vein));
        }
    }
    if(kind>0.75){
        // Broad drifts of straw among olive grass. Preserve the flower heads.
        float patch_tint=smoothstep(-.62,.73,sin(world.x*.73+world.z*.31)+.62*cos(world.z*1.21-world.x*.43));
        float tips=smoothstep(.08,.47,local.y);
        if(c.g>c.r*0.91 && c.b<c.g*.63){
            c=mix(c,c*vec3(1.47,1.09,.86),patch_tint*(.44+.54*tips));
        }
        c*=.81+.25*tips;
    }
    ALBEDO=c;
    ROUGHNESS=0.86;
    SPECULAR=0.22;
    if(kind>0.38){EMISSION=c*0.089;}
}
