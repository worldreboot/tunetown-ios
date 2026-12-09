// Basic switch-hold spline mesh construction.
// Shares the source mesh pool, seams and SectionBuildInfo with the GPU builder,
// but computes local deformation/normal rotation on the CPU. The original
// Basic.UpdateSplineMesh leaves consumption to shader690/709.
import {buildSwitchGPUGeometry} from './native-switch-gpu.mjs';
import {switchMaterialForRole} from './native-switch-overlap.mjs';

const f=Math.fround;
const clamp=v=>Math.max(0,Math.min(1,f(v)));
const lerp=(a,b,t)=>f(f(a)+f(f(f(b)-f(a))*t));
const cache=new WeakMap();

/** Deform a factory mesh with native Basic float32 operations.
 * UV2 initially indexes SectionBuildInfo. It is replaced with LOCAL spline
 * time, using ConvertDistanceToTime (deformed local Z / world speed).
 * Root transform and track bend still run in the bundled Basic vertex shader.
 */
export function deformSwitchBasicBatch(batch,worldSpeed){
  if(!(worldSpeed>0))throw new RangeError('A positive switch world speed is required.');
  const vertices=new Float32Array(batch.vertices.length),normals=new Float32Array(batch.normals.length),uv2=new Float32Array(batch.uv2.length);
  const speed=f(worldSpeed),vectors=batch.vectors;
  for(let i=0;i<batch.vertices.length/3;i++){
    const section=Math.round(batch.uv2[i*2]),offset=section*12,u=clamp(batch.uv3[i*2]),v=clamp(batch.uv3[i*2+1]);
    if(section<0||offset+12>vectors.length)throw new RangeError('Invalid native switch section index.');
    const x=lerp(lerp(vectors[offset+4],vectors[offset+6],u),lerp(vectors[offset+8],vectors[offset+10],u),v);
    const z=lerp(lerp(vectors[offset+5],vectors[offset+7],u),lerp(vectors[offset+9],vectors[offset+11],u),v);
    vertices[i*3]=x;vertices[i*3+1]=batch.vertices[i*3+1];vertices[i*3+2]=z;
    // Use cosine magnitude and select sign(angle).
    // This is intentionally different from the GPU shader's sin(angle).
    const angle=lerp(vectors[offset],vectors[offset+1],v),cosine=f(Math.cos(angle)),sign=angle<0?-1:1;
    const nx=f(batch.normals[i*3]),nz=f(batch.normals[i*3+2]);
    normals[i*3]=f(f(cosine*nx)-f(sign*nz));normals[i*3+1]=batch.normals[i*3+1];normals[i*3+2]=f(f(sign*nx)+f(cosine*nz));
    uv2[i*2]=f(z/speed);
  }
  return {...batch,vertices,normals,uv2};
}

/** Build once per native path/mesh family. Basic retains its original initial
 * spline and80-repeat pool; holding/release/regrab never replaces that mesh.
 * The caller supplies _FadeEndTime in relative spline time, not song time.
 */
export function buildSwitchBasicGeometry(manifest,path,sampleAtTime,options={}){
  if(!path||!sampleAtTime)return [];
  const note=options.note??path.note,repeats=manifest.nativeRules.basicSections??80;
  let paths=cache.get(manifest);if(!paths){paths=new WeakMap();cache.set(manifest,paths);}
  let variants=paths.get(path);if(!variants){variants=new Map();paths.set(path,variants);}
  const key=[!!options.checkpoint,!!options.deluxe,!!options.haze,!!options.overlaps,repeats,options.startBufferDuration??note.startBufferDuration,options.intermediateEndTime??note.intermediateEndTime].join('|');
  if(variants.has(key))return variants.get(key);
  const initial={...options,note,time:-100,holding:false,touchTime:note.time,consumedTime:note.time,repeatSections:repeats};
  const batches=buildSwitchGPUGeometry(manifest,path,sampleAtTime,initial).map(batch=>{
    const result=deformSwitchBasicBatch(batch,path.worldSpeed);
    result.material=switchMaterialForRole(batch.role,{basic:true,overlaps:options.overlaps}).material;
    return result;
  });
  variants.set(key,batches);return batches;
}
