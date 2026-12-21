shader_type spatial;
render_mode unshaded,cull_disabled,blend_mix,depth_draw_never;
uniform float phase = 0.0;
uniform float center_z = 2.24;
varying vec2 p;
void vertex() {
 p = vec2(VERTEX.x,-VERTEX.z+2.2);
}
float h(vec2 v){
 return fract(sin(dot(v,vec2(28.125,19.471)))*4375.237);
}
float grain(vec2 v){
 vec2 a=floor(v);
 vec2 b=smoothstep(vec2(0.),vec2(1.),fract(v));
 return mix(mix(h(a),h(a+vec2(1,0)),b.x),mix(h(a+vec2(0,1)),h(a+vec2(1)),b.x),b.y);
}
float band(float d,float w){
 return 1.-smoothstep(w*.4,w+fwidth(d),abs(d));
}
void fragment(){
 float r=length(p);
 float edge=min(4.4-r,0.819152*p.y-.573576*abs(p.x));
 if(edge<0.) discard;
 float angle=atan(p.x,max(p.y,.0001));
 float n=grain(p*5.)*.75+grain(p*26.)*.25;
 float t=phase-1.433333;
 vec3 c;
 float opacity;
 if(t<0.){
  float charge=smoothstep(0.,1.3,phase);
  float fill=1.-smoothstep(4.4*charge,4.4*charge+.04,r);
  float line=band(edge-.024,.027);
  float ticks=band(fract(angle*11.459+.5)-.5,.065)*band(r-3.02,.13);
  float track=band(edge-.153,.012);
  float run=band(r-charge*4.4,.074);
  float intensity=1.7*line+ticks+track*.7+run+.38*exp(-edge*6.);
  c=vec3(.62,.012,.002)+vec3(1.35,.135,.012)*intensity*(.7+.5*charge);
  opacity=smoothstep(0.,.08,phase)*clamp((.07+.15*charge+.14*fill)*(.66+n*.6)+intensity,0.,1.);
 }else{
  vec2 q=vec2(abs(p.x)-1.4252,p.y-center_z);
  float d=length(q);
  float a=atan(q.y,q.x);
  float warp=(grain(p*7.)-.5)*.32+(grain(p*34.)-.5)*.105;
  float cut=abs(sin(7.*a+warp*7.+sin(d*5.)*.57))*d*.17;
  float pulse=1.-smoothstep(.0,.28,t);
  float split=band(cut,.023)*smoothstep(0.,.11,t);
  float crust=exp(-cut*19.);
  float reach=(1.-smoothstep(1.21,1.79,d))*(1.-smoothstep(t*9.,t*9.+.2,d));
  float wave=band(d-t*6.7+warp,.108)*pulse;
  float flash=exp(-d*3.)*pulse;
  float energy=(split+crust*.65)*reach*(1.-smoothstep(.12,.59,t))+wave+flash;
  c=vec3(.062,.025,.009)+vec3(3.6,.57,.019)*energy+vec3(2.,1.2,.44)*pow(energy,4.);
  opacity=clamp(energy*1.55+reach*(.28+.48*crust),0.,1.)*smoothstep(0.,.05,edge)*(1.-smoothstep(.52,.96,t));
 }
 ALBEDO=c;
 ALPHA=opacity;
}
