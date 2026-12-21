import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { execFileSync } from 'node:child_process'
const here=path.dirname(fileURLToPath(import.meta.url))
const source = 'assets/characters/fighter_v4'
function load(file) {
  const b=fs.readFileSync(file), end=20+b.readUInt32LE(12)
  const doc=JSON.parse(b.subarray(20,end)), bin=b.subarray(end+8)
  function read(i) {
    const a=doc.accessors[i], v=doc.bufferViews[a.bufferView]
    const Type=({5126:Float32Array,5125:Uint32Array,5123:Uint16Array,5121:Uint8Array})[a.componentType]
    if(v.byteStride || a.byteOffset) throw Error('Expected tightly packed views')
    return new Type(bin.buffer,bin.byteOffset+(v.byteOffset||0),v.byteLength/Type.BYTES_PER_ELEMENT)
  }
  return {doc,read,bin}
}
// Build a standalone review project, never the runtime GLBs.
if(!process.argv[2]) throw Error('Provide a new preview directory outside the game checkout')
const root=path.resolve(process.argv[2])
const relative=path.relative(process.cwd(),root)
if(!relative.startsWith('..'+path.sep) && !path.isAbsolute(relative)) throw Error('Choose an output outside the game')
const out=path.join(root,'After')
fs.mkdirSync(root,{recursive:true})
for(const folder of ['After','Before','frames']) fs.mkdirSync(path.join(root,folder))
fs.writeFileSync(path.join(root,'project.godot'),'config_version=5\n')
fs.copyFileSync(path.join(here,'review.gd.txt'),path.join(root,'review.gd'))
// The checkout now contains v4.3. Never feed it through the v4.2 recut again.
const before=path.join(root,'Before')
for(const name of ['crest.gd','Fighter_Female.glb','Fighter_Female_LOD1.glb']){
 const data=execFileSync('git',['show','634e6b3:'+source+'/'+name],{maxBuffer:16*1024*1024})
 fs.writeFileSync(path.join(before,name),data)
}
fs.copyFileSync(path.join(source,'crest.gd'),path.join(out,'crest.gd'))
for(const folder of ['Before','After']){
 const dest=path.join(root,folder,'Textures')
 fs.mkdirSync(dest)
 for(const name of fs.readdirSync(path.join(source,'Textures'))){
   if(name.endsWith('.png'))fs.copyFileSync(path.join(source,'Textures',name),path.join(dest,name))
 }
}
for (const far of [false,true]) {
 const file='Fighter_Female'+(far?'_LOD1':'')+'.glb'
 const {doc,read}=load(path.join(before,file))
 const parts=doc.meshes[0].primitives
 const {PI,sin,cos,exp}=Math
 const hair=parts[5], attrs=hair.attributes, changes=new Map()
 const head=doc.skins[0].joints.findIndex(i=>doc.nodes[i].name==='mixamorig:Head')
 if(head!==32 || doc.materials[hair.material].name!=='Hair') throw Error('Unexpected model')
 // Only omit the baked temple ornament. No head triangles share body vertices.
 for(const p of parts.slice(6,8)){
   const joints=read(p.attributes.JOINTS_0), original=read(p.indices)
   const ids=[]
   for(let i=0;i<original.length;i+=3){
     const t=original.slice(i,i+3), n=t.filter(k=>joints[k*4]===head).length
     if(n===0) ids.push(...t)
     else if(n!==3) throw Error('Mixed rigid attachment')
   }
   changes.set(p.indices,new original.constructor(ids))
 }
 // v4.2 ends in a closed, twisted bun. Preserve its mesh, UVs and skinning.
 const bunCount=far?20*17+2:64*24+2
 const first=doc.accessors[attrs.POSITION].count-bunCount
 const data={}
 for(const [k,i] of Object.entries(attrs)){
   const width=read(i).length/(first+bunCount)
   data[k]=Array.from(read(i).slice(first*width))
 }
 const faces=Array.from(read(hair.indices).slice(-6*(bunCount-2)),i=>i-first)
 if(Math.min(...faces)!==0 || Math.max(...faces)!==bunCount-1)throw Error('Missing bun')
 const sub=(a,b)=>a.map((x,i)=>x-b[i])
 const cross=([x,y,z],[a,b,c])=>[y*c-z*b,z*a-x*c,x*b-y*a]
 const unit=a=>a.map(x=>x/(Math.hypot(...a)||1))
 const clamp=x=>Math.min(1,Math.max(0,x))
 function spline(points,t){
   const u=clamp(t)*(points.length-1), i=Math.min(points.length-2,Math.floor(u)), f=u-i
   const [a,b,c,d]=[-1,0,1,2].map(j=>points[Math.max(0,Math.min(points.length-1,i+j))])
   return b.map((x,k)=>x+.5*f*(c[k]-a[k]+f*(2*a[k]-5*x+4*c[k]-d[k]+f*(3*(x-c[k])+d[k]-a[k]))))
 }
 // Sections in mm, from the centre part around the temple to the hidden return.
 // Each successive section sweeps toward the nape. The first curls under the hairline.
 const rows=[
 [[0,1751,137],[23,1754,133],[44,1746,122],[59,1730,108],[65,1713,91],[57,1712,81],[0,1717,83]],
 [[0,1764,159],[30,1771,155],[54,1760,142],[72,1739,123],[79,1707,98],[68,1703,88],[0,1718,89]],
 [[0,1786,163],[34,1795,159],[62,1782,143],[81,1748,125],[84,1701,96],[74,1694,85],[0,1711,85]],
 [[0,1819,146],[40,1822,140],[73,1800,123],[91,1762,104],[90,1707,78],[78,1697,70],[0,1706,67]],
 [[0,1843,111],[46,1841,104],[81,1816,88],[97,1773,73],[95,1721,54],[79,1704,47],[0,1690,48]],
 [[0,1855,65],[48,1850,60],[85,1821,44],[104,1774,30],[99,1716,17],[79,1683,18],[0,1677,19]],
 [[0,1850,13],[47,1845,11],[85,1814,-2],[106,1758,-12],[99,1695,-12],[74,1650,-2],[0,1640,8]],
 [[0,1823,-39],[47,1819,-40],[83,1791,-49],[101,1736,-54],[91,1679,-48],[68,1635,-31],[0,1617,-18]],
 [[0,1771,-86],[37,1767,-86],[68,1748,-86],[77,1710,-89],[70,1665,-85],[50,1636,-70],[0,1623,-63]],
 [[0,1720,-109],[21,1717,-110],[41,1709,-111],[49,1685,-111],[41,1661,-108],[27,1643,-99],[0,1639,-94]]
 ]
 function cap(u,v){
   const side=u<.5?-1:1, s=Math.abs(2*u-1)
   const p=spline(rows.map(r=>spline(r,s)),v)
   const t=s+.038*sin(4*v+s*4+side*.6)*sin(s*PI)+side*.008*sin(PI*v)*sin(PI*s)
   const rib=.65*cos(53*t+v*2)+.28*cos(91*t-v*3)+.14*cos(139*t)
   const f=sin(PI*v)**.42*clamp((.91-s)*6)
   const lift=(2.8*rib-4*exp(-((s/.045)**2))*clamp((.68-v)*4))*f
   p[0]=side*(p[0]+lift*sin(s*PI)) + 3*sin(PI*v)*cos(PI*s)
   p[1]+=lift*cos(s*PI)
   p[2]+=lift*clamp((.5-v)*3)
   return [p,.95+.32*rib*f-.24*exp(-((s/.03)**2))]
 }
 function surface(fn,n,m){
   const base=data.POSITION.length/3
   for(let j=0;j<=m;j++)for(let i=0;i<=n;i++){
     const u=i/n,v=j/m,e=.0001
     const [p,shade]=fn(u,v)
     const du=unit(sub(fn(clamp(u+e),v)[0],fn(clamp(u-e),v)[0]))
     const dv=unit(sub(fn(u,clamp(v+e))[0],fn(u,clamp(v-e))[0]))
     const normal=unit(cross(du,dv))
     data.POSITION.push(...p.map(x=>x*.001))
     data.NORMAL.push(...normal)
     data.TANGENT.push(...du,1)
     data.TEXCOORD_0.push(u,v)
     data.JOINTS_0.push(head,0,0,0)
     data.WEIGHTS_0.push(1,0,0,0)
     data.COLOR_0.push(...[.062,.031,.021].map(x=>x*shade))
     const a=base+j*(n+1)+i,b=a+n+1
     if(i<n&&j<m)faces.push(a,a+1,b,b,a+1,b+1)
   }
 }
 surface(cap,far?64:136,far?21:46)
 for(const side of [-1,1]){
   const locks=[[59,1772,125,2],[76,1750,132,8],[79,1724,128,7],[77,1702,122,5],[73,1685,111,3],[72,1670+side*4,103,.45]]
   surface((u,v)=>{
     const [x,y,z,r]=spline(locks,v),a=u*2*PI
     return [[x*side+r*.72*cos(a),y,z+r*sin(a)],1+.19*cos(4*a+v*3)]
   },far?8:16,far?10:20)
 }
 for(const [k,i] of Object.entries(attrs))changes.set(i,new (read(i).constructor)(data[k]))
 changes.set(hair.indices,new (read(hair.indices).constructor)(faces))
 const chunks=[]
 let size=0
 for(const [i,a] of doc.accessors.entries()){
   const arr=changes.get(i)??read(i)
   const view=doc.bufferViews[a.bufferView]
   if(a.bufferView!==i || !arr.every(Number.isFinite))throw Error('Unexpected data')
   const pad=(-size)&3
   chunks.push(Buffer.alloc(pad),Buffer.from(arr.buffer,arr.byteOffset,arr.byteLength))
   size+=pad
   view.byteOffset=size;view.byteLength=arr.byteLength;size+=arr.byteLength
   if(changes.has(i)){
     const stride=({SCALAR:1,VEC2:2,VEC3:3,VEC4:4})[a.type]
     a.count=arr.length/stride
     a.min=Array(stride).fill(Infinity);a.max=Array(stride).fill(-Infinity)
     arr.forEach((x,k)=>{const d=k%stride;a.min[d]=Math.min(x,a.min[d]);a.max[d]=Math.max(x,a.max[d])})
   }
 }
 chunks.push(Buffer.alloc((-size)&3))
 const raw=Buffer.concat(chunks)
 doc.buffers[0].byteLength=raw.length
 const json=Buffer.from(JSON.stringify(doc))
 const meta=Buffer.concat([json,Buffer.alloc((-json.length)&3,32)])
 const header=Buffer.alloc(20),tail=Buffer.alloc(8)
 header.write('glTF');header.writeUInt32LE(2,4);header.writeUInt32LE(28+meta.length+raw.length,8)
 header.writeUInt32LE(meta.length,12);header.write('JSON',16)
 tail.writeUInt32LE(raw.length);tail.write('BIN',4)
 const dest=path.join(out,file)
 fs.writeFileSync(dest,Buffer.concat([header,meta,tail,raw]))
 const check=load(dest),original=load(path.join(before,file))
 const bytes=a=>Buffer.from(a.buffer,a.byteOffset,a.byteLength)
 for(let i=0;i<doc.accessors.length;i++){
   if(!changes.has(i)&&!bytes(check.read(i)).equals(bytes(original.read(i))))throw Error('Changed payload')
 }
 if(Math.max(...faces)>=data.POSITION.length/3)throw Error('Invalid hair indices')
 for(const key of ['skins','nodes','animations','materials','textures']){
   if(JSON.stringify(check.doc[key])!==JSON.stringify(original.doc[key]))throw Error('Changed '+key)
 }
 console.log(file,'hair triangles',faces.length/3,'height above scalp (mm)',1000*(doc.accessors[attrs.POSITION].max[1]-doc.accessors[parts[3].attributes.POSITION].max[1]))
}
