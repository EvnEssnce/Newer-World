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
   var end:=Vector3(side*(.183-.019*j),1.751+j*.046,-.098+j*.026)
   var ridge:=start.lerp(end,.42)+Vector3(side*.02,0,.03)
   var width:=Vector3(0,.019,-.009)
   var edge:=[start,start.lerp(end,.35)+width,end,start.lerp(end,.46)-width]
   for k in 4:
    st.set_color(Color("ffbd54" if k==0 or k==3 else ("d6f4ff" if j%2 else "3976be")).srgb_to_linear())
    for v in [edge[k],edge[(k+1)%4],ridge]:st.add_vertex(v)
  # Sit just over the recut hairline, tucking behind the two temple locks.
  var band:=[Vector3(0,1.757,.166),Vector3(.014,1.755,.165),Vector3(.032,1.752,.162),Vector3(.051,1.747,.154),Vector3(.068,1.742,.143),Vector3(.081,1.737,.129),Vector3(.093,1.734,.112),Vector3(.099,1.732,.092),Vector3(.102,1.731,.067),Vector3(.103,1.730,.045)]
  for j in band.size()-1:
   var p:Vector3=band[j]*Vector3(side,1,1)
   var q:Vector3=band[j+1]*Vector3(side,1,1)
   var u:=p+Vector3.UP*(.010+.013*exp(-j*.8))
   var v:=q+Vector3.UP*(.010+.013*exp(-(j+1)*.8))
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
