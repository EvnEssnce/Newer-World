extends Node3D
# Local +Z is flight. Geometry is built once for each equipped caster.
var mesh_data=SurfaceTool.new()
var ash=[]
var plume=MeshInstance3D.new()


func shaft(u):
	return Vector3(.009*sin(PI*u),.052*sin(PI*(u-.13))-.021*u,(u-.48)*.53)


func vertex(p,c):
	mesh_data.set_color(Color(c).srgb_to_linear())
	mesh_data.add_vertex(p)


func band(a,b,c,d,tone,tip):
	vertex(a,tone)
	vertex(b,tone)
	vertex(c,tip)
	vertex(c,tip)
	vertex(d,tip)
	vertex(a,tone)


func _init(mesh_only=false):
	mesh_data.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.,1.]:
		for j in 32:
			var u=.014+j*.03
			var gap=j in [4,10,11,18,25] if side>0 else j in [5,6,15,22,26]
			var part=.45 if gap else 1.
			var width=pow(sin(PI*u),.76)*(.099 if side>0 else .079)*(1.03+.095*sin(j*4.39+side))
			var back=(.154-.108*u)*sin(pow(u,.74)*PI)
			var inner=shaft(u)
			var start=shaft(u+.032)
			var edge=Vector3(.019+.005*sin(j*.5),side*width,-back)*part
			var col="ffb12c" if j%3 else "ffdd68"
			var rim=["e84910","fa6611","ff8811","ed4c13"][j%4]
			var p=inner
			var q=start
			var mid=inner.lerp(start,.55)
			for step in 4:
				var t=(step+1)/4.
				var center=mid+edge*t+Vector3(-.013,.005*side,.022)*sin(t*PI)
				var delta=(start-inner)*.55*(1.-.94*t*t*t)
				var tones=["fff5a3",col,"ff911c",rim,"fd3e0c"]
				band(p,q,center+delta,center-delta,tones[step],tones[step+1])
				p=center-delta
				q=center+delta
		for j in 6:
			var base=shaft(.035*j+.07)
			var d=Vector3(.0,.025*side,-.13+.019*j)
			band(base,base+Vector3(0,.012*side,.003),base+d,base+d,"ffb928","ec4210")
	for s in [-1.,1.]:
		band(shaft(.939),shaft(.938)+Vector3(.009,s*.024,0),shaft(1.045),shaft(1.045),"ffc535","fff6b2")
	for i in 32:
		var u=i/32.
		for j in 8:
			var p=Vector3(cos(TAU*j/8.),sin(TAU*j/8.),0.)
			var q=Vector3(cos(TAU*(j+1)/8.),sin(TAU*(j+1)/8.),0.)
			var a=.009*(1.-u)+.002
			var b=.009*(1.-u-1./32.)+.002
			band(shaft(u)+p*a,shaft(u)+q*a,shaft(u+1./32.)+q*b,shaft(u+1./32.)+p*b,"fffed0","fffceb")
	plume.mesh=mesh_data.commit()
	var mat=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	plume.mesh.surface_set_material(0,mat)
	if mesh_only: return
	plume.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plume)
	for k in 20:
		var spark=MeshInstance3D.new()
		spark.mesh=SphereMesh.new()
		spark.mesh.radius=1.
		spark.mesh.height=2.
		spark.mesh.radial_segments=8
		spark.mesh.rings=4
		var light=StandardMaterial3D.new()
		light.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		light.albedo_color=Color(["ffec87","ff8229","ec530e"][k%3])
		spark.material_override=light
		spark.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(spark)
		ash.append(spark)


func pose(t,origin):
	visible=true
	var strength=smoothstep(.462,.536,t)*(1.-smoothstep(.845,.92,t))
	var unfurl=smoothstep(.462,.54,t)
	var heading=Basis(Vector3.BACK,-.16+.35*sin(phase_angle(t)))
	plume.basis=heading.scaled(Vector3.ONE*maxf(.001,strength*(.54+.49*unfurl)))
	plume.position=origin+Vector3(0.,.076,.18+.16*unfurl)
	for i in ash.size():
		var f=fmod(t*3.3+i*.472,1.)
		var a=i*2.4+t*9.
		var radius=(.043+.093*f)*strength
		var delta=Vector3(cos(a)*radius,sin(a)*radius,-.12-f*(.1+.32*unfurl))
		var size=maxf(.0001,.006*(1.-f)*strength)
		ash[i].position=plume.position+heading*delta
		ash[i].scale=Vector3(1.,1.,1.+2.7*unfurl)*size


func phase_angle(t):
	return t*17.


static func flight_mesh() -> Mesh:
	var fx=load("res://assets/characters/ranger_v19/plume.gd").new(true)
	var result=fx.plume.mesh
	fx.plume.free()
	fx.free()
	return result
