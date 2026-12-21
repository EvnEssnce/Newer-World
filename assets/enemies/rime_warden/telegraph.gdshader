shader_type spatial;
render_mode unshaded,cull_disabled,blend_add,depth_draw_never;
uniform float sector=3.141593;
uniform float progress=0.;
uniform vec3 cold:source_color=vec3(.3,.78,1.);
uniform float fade=1.;
uniform float time=0.;
uniform bool bubble=false;
varying vec2 plane;
void vertex(){ plane=VERTEX.xz*2.; }
void fragment(){
 vec2 p=plane;
 float r=length(p);
 float a=atan(p.x,-p.y);
 float spoke=abs(sin(a*12.));
 float border=(1.-smoothstep(.005,.014,abs(r-.98)))+.56*(1.-smoothstep(.004,.008,abs(r-.926)));
 float diamond=abs((r-.846)*12.)+spoke;
 float runes=1.-smoothstep(.042,.128,abs(diamond-.68));
 float spark=pow(1.-spoke,9.)*smoothstep(.59,.9,r);
 float fill=(.14+.34*(1.-smoothstep(.006,.03,abs(r-progress))))*step(r,progress);
 float power=border+spark+runes+fill+.054;
 if(sector<3.){power+=1.-smoothstep(.004,.019,abs(abs(a)-sector));}
 if(!bubble && (abs(a)>sector || r>1.)){ discard;}
 if(bubble){
  float fres=pow(1.-abs(dot(VIEW,NORMAL)),3.);
  float lattice=pow(abs(cos(16.*UV.x*6.283185+time)+cos(12.*UV.y*6.283185))*.5,16.);
  power=.024+.69*fres+.3*lattice;
 }
 ALBEDO=cold*1.98;
 ALPHA=clamp(power*fade,0.,1.);
}

