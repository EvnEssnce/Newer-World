extends RefCounted
## Optional female build study. Rest-space geometry follows the Mixamo head.
static func attach(rig:Skeleton3D) -> BoneAttachment3D:
 var bone:=rig.find_bone("mixamorig_Head")
 assert(bone>=0)
 var holder:=BoneAttachment3D.new()
 holder.name="DawnCrest"
 rig.add_child(holder)
 holder.bone_name=rig.get_bone_name(bone)
 var item:=MeshInstance3D.new()
 holder.add_child(item)
 item.transform=rig.get_bone_global_rest(bone).affine_inverse()
 var st:=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 for side in [-1.0,1.0]:
  for j in 4:
   var start:=Vector3(side*.096,1.717+j*.008,.074-j*.018)
   var end:=Vector3(side*(.24-.028*j),1.79+j*.065,-.098+j*.026)
   var ridge:=start.lerp(end,.42)+Vector3(side*.02,0,.03)
   var width:=Vector3(0,.031,-.012)
   var edge:=[start,start.lerp(end,.35)+width,end,start.lerp(end,.46)-width]
   for k in 4:
    st.set_color(Color("ffbd54" if k==0 or k==3 else ("d6f4ff" if j%2 else "3976be")).srgb_to_linear())
    for v in [edge[k],edge[(k+1)%4],ridge]:st.add_vertex(v)
  for j in 8:
   var a:=j*PI/16
   var b:=(j+1)*PI/16
   var p:=Vector3(side*.115*sin(a),1.761-.03*sin(a),.168*cos(a)+.024)
   var q:=Vector3(side*.115*sin(b),1.761-.03*sin(b),.168*cos(b)+.024)
   var u:=p+Vector3.UP*(.016+.045*exp(-j*.8))
   var v:=q+Vector3.UP*(.016+.045*exp(-(j+1)*.8))
   st.set_color(Color("ffd075").srgb_to_linear())
   for point in [p,u,v,p,v,q]:st.add_vertex(point)
 st.generate_normals()
 item.mesh=st.commit()
 var mat:=StandardMaterial3D.new()
 mat.cull_mode=BaseMaterial3D.CULL_DISABLED
 mat.vertex_color_use_as_albedo=true
 mat.metallic=.55
 mat.roughness=.32
 item.material_override=mat
 return holder
