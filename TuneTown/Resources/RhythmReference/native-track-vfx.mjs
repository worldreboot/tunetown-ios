import {ParticleEmitter} from './native-particles.mjs';
import {OriginalParticles,ParticleColorState,sourceParticleColor,additionalParticleSize} from './original-particles.mjs';
import {compose,multiply} from './original-effects.mjs';
import {streakPaletteAt} from './native-colors.mjs';
const identity=()=>[1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1];
const xyz=v=>[v.x,v.y,v.z],norm=v=>{const n=Math.hypot(...v)||1;return v.map(x=>x/n);};
export function buildTrackVfxGroups(manifest){
 const groups=[];
 for(const [key,c] of Object.entries(manifest.definitions)){
  if(c.class!=='VisualIntensityVFX')continue;
  const d=c.data,definition=manifest.definitions['scene:'+d.vfxDefinition.m_PathID].data,colorDefinition=manifest.definitions['scene:'+d.colorDefinition.m_PathID].data;
  const controlled=d.particleSystems.map(p=>'scene:'+p.m_PathID),controlledSet=new Set(controlled);
  const systems=Object.keys(manifest.systems).filter(k=>controlledSet.has(k)||manifest.systems[k].transformChain.some(t=>controlledSet.has(t.particle)));
  groups.push({key,systems,controlled,definition,colorDefinition,colorSource:d.defaultColorSource,alternateColorSource:d.alternateColorSource,minimum:definition.IntensityLevelForPlay});
 }
 return groups;
}
export function trackVfxTransforms(manifest,track,rules){
 const matrices=new Map(),sourceToGo=id=>'scene:'+manifest.positionTransforms[id].m_GameObject.m_PathID;matrices.rotations=new Map();
 for(const d of manifest.settings.positioners){
  const point=track.sample(d.positionValue),a=track.sample(d.rotationStartValue),b=track.sample(d.rotationEndValue),f=norm([a.x-b.x,a.y-b.y,a.z-b.z]);
  // Quaternion.LookRotation(forward) uses world-up; this spline has X=0.
  const r=norm([f[2],0,-f[0]]),u=[f[1]*r[2]-f[2]*r[1],f[2]*r[0]-f[0]*r[2],f[0]*r[1]-f[1]*r[0]];
  const c=track.sample(d.scalingStartValue),e=track.sample(d.scalingEndValue),distance=Math.hypot(c.x-e.x,c.y-e.y,c.z-e.z),scaler=manifest.positionScalers[d.scaling.m_PathID],system=manifest.systems['scene:'+scaler.particle.m_PathID];
  const shape=xyz(system.data.ShapeModule.m_Scale),multiplier=xyz(scaler.shapeMultiplier),ratio=distance/shape.reduce((n,v,i)=>n+v*multiplier[i],0),scale=xyz(scaler.outputScaleMultiplier).map(v=>v*ratio);
  // These are authored three-lane scene anchor coordinates, not chart lanes.
  // Preserve their fraction of full track width when TuneTown has four lanes.
  const p=[(d.laneIndex-1)*(track.fullWidth/3)*d.laneWidthMultiplier,point.y,point.z];
  matrices.set(sourceToGo(d.toPosition.m_PathID),[r[0]*scale[0],r[1]*scale[0],r[2]*scale[0],0,u[0]*scale[1],u[1]*scale[1],u[2]*scale[1],0,f[0]*scale[2],f[1]*scale[2],f[2]*scale[2],0,...p,1]);
  matrices.rotations.set(sourceToGo(d.toPosition.m_PathID),[...r,0,...u,0,...f,0,0,0,0,1]);
 }
 const camera=manifest.gameCamera.camera,half=camera['orthographic size'],center=(rules.hudCircleCenterYFraction-.5)*half*2;
 for(const ptr of manifest.settings.moveToCircleCenter){const source=sourceToGo(ptr.m_PathID),m=identity();m[13]=center;matrices.set(source,m);matrices.rotations.set(source,identity());}
 return matrices;
}
export function trackVfxSystemMatrix(system,transforms){
 let matrix=identity();
 for(const t of system.transformChain){matrix=transforms.get(t.key)||multiply(matrix,compose(t.position,t.rotation,t.scale));}
 return matrix;
}
export function trackVfxSystemRotation(system,transforms){
 let matrix=identity();for(const t of system.transformChain)matrix=transforms.rotations.get(t.key)||multiply(matrix,compose([0,0,0],t.rotation,[1,1,1]));return matrix;
}
export function trackVfxOrthographicTrack(manifest,track){
 const camera=manifest.gameCamera.camera,half=camera['orthographic size'],aspect=track.width/track.height,n=camera['near clip plane'],f=camera['far clip plane'];
 // Same Unity +Z view convention as NativeTrack, with the original orthographic camera.
 const vp=new Float32Array([1/(half*aspect),0,0,0,0,1/half,0,0,0,0,2/(f-n),0,0,0,(20-f-n)/(f-n),1]);
 return {vp,view:track.view,fadeUniform:()=>[1e8,1e8,1e8,1e8]};
}
export class OriginalTrackVFX {
 constructor(gl){this.gl=gl;this.renderer=new OriginalParticles(gl);this.instances=new Map();}
 async load(){await this.renderer.load('assets/visuals/track-vfx/manifest.json');this.manifest=this.renderer.manifest;this.groups=buildTrackVfxGroups(this.manifest);return this;}
 reset(time=0){this.instances.clear();this.lastTime=time;this.sampleTime=undefined;this.sampleBatches=[];this.seed=(Math.random()*4294967296)>>>0;}
 draw(time,track,chart,speed,rules,engine,{pass='track',features=engine.deviceFeatures}={}){
  if(!this.manifest)return;
  if(this.chart!==chart||time<this.lastTime-1e-5){this.chart=chart;this.reset(time);}this.lastTime=time;
  if(features?.gameTrackVfx===false){this.instances.clear();return;}
  if(this.sampleTime===time&&this.sampleTrack===track){this.renderBatches(this.sampleBatches,track,pass);return;}
  const intensity=rules.background.streakVisuals[chart.difficultyId]?.[engine.tierIndex]?.intensity??0,palette=streakPaletteAt(time,chart,rules,engine.streakEvents),transforms=trackVfxTransforms(this.manifest,track,rules),batches=new Map();
  for(const group of this.groups){
   let state=this.instances.get(group.key);
   if(!state){state={color:new ParticleColorState(group.colorDefinition),emitters:group.systems.map((key,i)=>({key,emitter:new ParticleEmitter(this.manifest.systems[key],this.seed^(i*7919+group.minimum*1013))}))};for(const e of state.emitters)e.emitter.reset(time);this.instances.set(group.key,state);}
   const color=state.color.update(time,intensity,sourceParticleColor(group.colorSource,chart,this.manifest.songColors,palette),sourceParticleColor(group.alternateColorSource,chart,this.manifest.songColors,palette)),addition=additionalParticleSize(group.definition,intensity);
   for(const {key,emitter} of state.emitters){
    const system=this.manifest.systems[key],matrix=trackVfxSystemMatrix(system,transforms),rotationMatrix=trackVfxSystemRotation(system,transforms),controlled=group.controlled.includes(key),base=system.data.InitialModule.startSize.scalar||1;
    emitter.advance(time,matrix,{emitting:intensity>=group.minimum,startColor:controlled?color:null,localScale:system.transformChain.at(-1).scale,rotationMatrix,sizeMultiplier:controlled?(base+addition)/base:1});
    for(const particle of emitter.particles(time,matrix)){
     const id=system.layer+':'+particle.material;
     if(!batches.has(id))batches.set(id,{material:this.manifest.materials[particle.material],particles:[],layer:system.layer});
     batches.get(id).particles.push({particle,matrix:rotationMatrix});
    }
   }
  }
  this.sampleTime=time;this.sampleTrack=track;this.sampleBatches=[...batches.values()];this.renderBatches(this.sampleBatches,track,pass);
 }
 renderBatches(batches,track,pass){
  const viewportHeight=768*track.height/track.width,ortho=trackVfxOrthographicTrack(this.manifest,track);
  for(const batch of batches){
   if((pass==='background')!==(batch.layer!==16))continue;
   this.renderer.renderBatch({...batch,projection:batch.layer===16?track.vp:ortho.vp,view:track.view,cameraPos:[0,0,-10]},track,viewportHeight);
  }
  this.gl.colorMask(true,true,true,true);this.gl.depthMask(true);this.gl.enable(this.gl.DEPTH_TEST);this.gl.blendFunc(this.gl.SRC_ALPHA,this.gl.ONE_MINUS_SRC_ALPHA);
 }
}
