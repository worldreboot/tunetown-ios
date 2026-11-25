import {ParticleEmitter} from './native-particles.mjs';
import {compose,multiply} from './original-effects.mjs';
import {isHold,hasTailSwipe,isSwitchHold,stepValue} from './native-engine.mjs';
import {streakPaletteAt} from './native-colors.mjs';
import {checkpointSpriteCommands,CheckpointFrameQueue} from './checkpoint-flow.mjs';
import {identityMatrix,loadProgram,loadTextures,uniformLocations,uploadAttributes,assetURL} from './webgl-assets.mjs';

const norm=v=>{const n=Math.hypot(...v)||1;return v.map(x=>x/n);};
const cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]];
const hex=color=>{if(Array.isArray(color))return color.length===3?[...color,1]:[...color];const v=(color||'#FFFFFF').replace('#','').match(/../g).map(x=>parseInt(x,16)/255);return v.length===3?[...v,1]:v;};
const clamp=v=>Math.min(1,Math.max(0,v));
function walk(node,fn){fn(node);for(const child of node.children)walk(child,fn);}
function euler([x,y,z]){const a=x/2,b=y/2,c=z/2;return [Math.sin(a)*Math.cos(b)*Math.cos(c)+Math.cos(a)*Math.sin(b)*Math.sin(c),Math.cos(a)*Math.sin(b)*Math.cos(c)-Math.sin(a)*Math.cos(b)*Math.sin(c),Math.cos(a)*Math.cos(b)*Math.sin(c)-Math.sin(a)*Math.sin(b)*Math.cos(c),Math.cos(a)*Math.cos(b)*Math.cos(c)+Math.sin(a)*Math.sin(b)*Math.sin(c)];}

export function buildParticleGroups(manifest){
  const groups=new Map();
  for(const [name,prefab] of Object.entries(manifest.prefabs)){
    const components=new Map();walk(prefab,n=>{for(const c of n.components)components.set(c.key,c);});
    const controller=prefab.components.find(c=>c.class.endsWith('InteractionVisual3DBendy'))?.data;
    if(!controller?.visualIntensityVFX?.m_PathID)continue;
    const vfx=components.get('scene:'+controller.visualIntensityVFX.m_PathID)?.data;if(!vfx)continue;
    const definition=components.get('scene:'+vfx.vfxDefinition.m_PathID)?.data;
    const colorDefinition=components.get('scene:'+vfx.colorDefinition.m_PathID)?.data;
    const ptr=controller.standardTapMesh||controller.standardHoldMesh||controller.standardHoldFlickMesh||controller.interactionBodyMesh;
    const mesh=components.get('scene:'+ptr?.m_PathID)||[...components.values()].find(c=>c.data.cacheName==='HoldNoteTap');
    groups.set(name,{systems:vfx.particleSystems.map(p=>'scene:'+p.m_PathID),minimum:definition?.IntensityLevelForPlay??3,
      colorSource:vfx.defaultColorSource,alternateColorSource:vfx.alternateColorSource,colorDefinition,definition,
      mesh:mesh?.mesh,widthScale:mesh?.data.widthScale??.9,heightScale:controller.vfxHeightScale??null});
  }
  return groups;
}
export function particleGroupDimensions(group,laneWidth){
  // RhythmGameMeshElementCacheData.meshOriginalSize supplies XYZ dimensions:
  // GetScaleForWidth divides original Z; GetHeightForWidth uses original Y.
  const scale=laneWidth*group.widthScale/(group.mesh?.size[2]||1);
  return {scale,rootHeight:group.heightScale===null?null:scale*(group.mesh?.size[1]||0)*group.heightScale};
}
export function additionalParticleSize(definition,intensity){
  const start=definition?.LevelForSizeMultiplierStart??0,end=definition?.LevelForSizeMultiplierEnd??0;
  if(intensity>=end)return definition?.SizeMultiplierEnd??0;
  if(intensity<start)return 0;
  return (definition?.SizeMultiplierStart??0)+clamp((intensity-start)/(end-start))*((definition?.SizeMultiplierEnd??0)-(definition?.SizeMultiplierStart??0));
}
export function particleSystemMatrix(system,root,{rootHeight=null,transformScale=1,scaledSystems=[]}={}){
  let matrix=root;const selected=new Set(scaledSystems);
  for(const t of system.transformChain.slice(1)){
    const position=t.name==='PerfectLineEffectsRoot'&&rootHeight!==null?[t.position[0],rootHeight,t.position[2]]:t.position;
    const scale=selected.has(t.particle)?t.scale.map(v=>v*transformScale):t.scale;
    matrix=multiply(matrix,compose(position,t.rotation,scale));
  }
  return matrix;
}
export function sourceParticleColor(source,chart,songColors,palette){
  const original=songColors?.[chart.source?.songId]||{};
  if(source>=1&&source<=4&&chart.trackSkinVfxColor)return hex(chart.trackSkinVfxColor);
  switch(source){
    case 1:return hex(original.base||chart.color);
    case 2:return hex(original.dark||chart.darkColor);
    case 3:return hex(original.vfx||chart.vfxColor);
    case 4:return hex(original.vfxAlternative||chart.vfxAlternativeColor);
    case 5:return palette?.vfx||[1,1,1,1];
    case 6:return palette?.glow||[1,1,1,1];
    case 7:return palette?.whizzbang||[1,1,1,1];
    case 8:return palette?.speaker||[1,1,1,1];
    case 9:return palette?.score||[1,1,1,1];
    case 10:return palette?.stage||[1,1,1,1];
    default:return [1,1,1,1];
  }
}
export class ParticleColorState {
  constructor(definition){this.definition=definition||{DefaultColorIntensity:0,IntensityLevelForChange:3,ColorIntensityAtLevelForChange:1};this.initial=true;}
  update(time,intensity,defaultColor,alternateColor,override=null){
    const d=this.definition,target=intensity>=d.IntensityLevelForChange?d.ColorIntensityAtLevelForChange:d.DefaultColorIntensity;
    const at=t=>this.from+(this.to-this.from)*clamp((t-this.start)/.5)**2;
    if(this.initial){this.initial=false;this.from=this.to=target;this.start=time;}
    if(target!==this.to){this.from=at(time);this.to=target;this.start=time;}
    const p=at(time);return override?hex(override):defaultColor.map((v,i)=>v+(alternateColor[i]-v)*p);
  }
}
export function noteParticlePose(note,time,track,chart,speed,rules){
  const modifier=stepValue(chart.travelModifiers,note.beat),switching=isSwitchHold(note);
  let progress;
  if(switching)progress=track.progress(Math.min(time,note.end),note.time,modifier,speed);
  else if(note.state==='holding'||note.state==='hit'){
    const grade=isHold(note)?note.startResult:note.lastResult,type=({'PERFECT+':6,PERFECT:2,GREAT:3,BAD:4})[grade];
    const hit=isHold(note)?note.time+(note.startDelta||0):note.completedAt;
    progress=rules.snapScoreTypes.includes(type)?track.perfectProgress:track.progress(hit,note.time,modifier,speed);
  }else progress=track.progress(time,note.time,modifier,speed);
  const collectable=note.collectableType??(note.checkpoint!==undefined?1:0);
  const hasVfx=hasTailSwipe(note)&&!switching?true:note.kind==='tap'?collectable===0:collectable!==1;
  const beforeHit=(note.state==='hit'&&time<note.completedAt)||(note.state==='holding'&&time<note.time+(note.startDelta||0));
  const visible=hasVfx&&!beforeHit&&note.state!=='missed'&&progress>=0&&progress<=1.35&&time<(note.completedAt??Infinity)+rules.hitFeedback.fadeOutTime;
  return {progress,lane:note.lane,visible};
}
export function particleBillboardAxes(p,matrix,camera=[0,0,-10]){
  let right,up,forward;
  if(p.alignment===2){right=norm(matrix.slice(0,3));up=norm(matrix.slice(4,7));forward=norm(matrix.slice(8,11));}
  else if(p.alignment===3){forward=norm(camera.map((v,i)=>v-p.position[i]));right=cross(forward,[0,1,0]);if(Math.hypot(...right)<1e-8)right=cross(forward,[1,0,0]);right=norm(right);up=norm(cross(right,forward));}
  else {right=[1,0,0];up=[0,1,0];forward=[0,0,-1];}
  const rotation=compose([0,0,0],euler(p.rotation),[1,1,1]);
  const axis=column=>right.map((v,i)=>v*rotation[column]+up[i]*rotation[column+1]+forward[i]*rotation[column+2]);
  return {right:axis(0),up:axis(4),forward:axis(8)};
}
export function particleQuad(p,matrix,camera){
  const {right:r,up:v,forward:f}=particleBillboardAxes(p,matrix,camera),[u0,v0,u1,v1]=p.uv,pivot=p.pivot||[0,0,0];
  const center=p.position.map((c,i)=>c-r[i]*pivot[0]*p.size[0]-v[i]*pivot[1]*p.size[1]-f[i]*pivot[2]*p.size[2]),positions=[],uvs=[];
  for(const [x,y,tu,tv] of [[-.5,-.5,u0,v0],[.5,-.5,u1,v0],[-.5,.5,u0,v1],[-.5,.5,u0,v1],[.5,-.5,u1,v0],[.5,.5,u1,v1]]){
    positions.push(...center.map((c,i)=>c+r[i]*x*p.size[0]+v[i]*y*p.size[1]));uvs.push(tu,tv);
  }
  return {positions,uvs};
}

export class OriginalParticles {
  constructor(gl){this.gl=gl;this.buffers=[];this.instances=new Map();this.bursts=[];this.seenStars=new Set();this.programs=new Map();this.groups=new Map();}
  async load(manifestURL='assets/visuals/particles/manifest.json'){
    const gl=this.gl;this.manifest=await(await fetch(manifestURL)).json();
    for(const [id,s] of Object.entries(this.manifest.shaders)){const program=await loadProgram(gl,s.vertex,s.fragment);this.programs.set(id,{program,u:uniformLocations(gl,program)});}
    this.textures=await loadTextures(gl,this.manifest.textures);
    this.checkpointImages=new Map(await Promise.all((this.manifest.checkpoint?.sprites||[]).map(async sprite=>{
      const image=new Image();image.src=assetURL(sprite.url);await image.decode();return [sprite.url,image];
    })));
    this.groups=buildParticleGroups(this.manifest);
  }
  reset(notes){this.notes=notes;this.instances.clear();this.bursts=[];this.seenStars.clear();this.checkpointSprites=[];this.checkpointQueue=new CheckpointFrameQueue(this.manifest.checkpoint?.uiFrameDelay??4);this.lastTime=-Infinity;this.seed=(Math.random()*4294967296)>>>0;}
  systemMatrix(system,root,settings){return particleSystemMatrix(system,root,settings);}
  draw(time,notes,track,chart,speed,rules,engine){
    if(this.notes!==notes)this.reset(notes);
    if(time<this.lastTime-1e-5)this.instances.clear();
    this.lastTime=time;
    const tier=engine.streakEvents.findLast(e=>e.time<=time)?.index??-1,intensity=rules.background.streakVisuals[chart.difficultyId]?.[tier]?.intensity??0;
    const batches=new Map(),add=(particle,matrix,hud=false)=>{
      const material=this.manifest.materials[particle.material];if(!material||particle.color[3]<.0001)return;
      const key=particle.material+(hud?':hud':':track');if(!batches.has(key))batches.set(key,{material,particles:[],hud});batches.get(key).particles.push({particle,matrix});
    };
    const alive=new Set();
    const palette=streakPaletteAt(time,chart,rules,engine.streakEvents);
    for(const note of notes){
      if(engine.deviceFeatures?.gameTileVfx===false)continue;
      const name=isSwitchHold(note)?hasTailSwipe(note)?'switch-hold-flick':'switch-hold':isHold(note)?hasTailSwipe(note)?'hold-flick':'hold':note.kind==='swipe'?'flick':'tap',group=this.groups.get(name);if(!group)continue;
      const pose=noteParticlePose(note,time,track,chart,speed,rules);if(!pose.visible)continue;
      // RefreshVFXEnabled disables the switch emitter
      // root while its finger is attached; ordinary holds keep their group.
      if(isSwitchHold(note)&&note.state==='holding'&&(engine.autoplay||note.touching))continue;
      const p=track.point(pose.progress,pose.lane),dimensions=particleGroupDimensions(group,track.laneWidth);
      // Native PositionAndOrientTransformOnSpline uses LookRotation(-direction,normal).
      const root=[1,0,0,0,0,p.ny,p.nz,0,0,-p.dy,-p.dz,0,p.x,p.y,p.z,1];
      let instances=this.instances.get(note.id);
      if(!instances){instances={systems:group.systems.map((key,i)=>{const system=this.manifest.systems[key],emitter=new ParticleEmitter(system,this.seed^((note.id+1)*1013+i*7919));emitter.reset(time);return {system,emitter};}),colorState:new ParticleColorState(group.colorDefinition)};this.instances.set(note.id,instances);}
      alive.add(note.id);
      const emitting=intensity>=group.minimum;
      const defaultColor=sourceParticleColor(group.colorSource,chart,this.manifest.songColors,palette),alternateColor=sourceParticleColor(group.alternateColorSource,chart,this.manifest.songColors,palette);
      const color=instances.colorState.update(time,intensity,defaultColor,alternateColor,note.vfxColorOverride);
      const addition=additionalParticleSize(group.definition,intensity);
      for(const {system,emitter} of instances.systems){
        const matrix=this.systemMatrix(system,root,{rootHeight:dimensions.rootHeight,transformScale:dimensions.scale,scaledSystems:group.systems});
        const localScale=system.transformChain.at(-1).scale.map(v=>v*dimensions.scale),baseMultiplier=system.data.InitialModule.startSize.scalar||1;
        emitter.advance(time,matrix,{emitting,startColor:color,localScale,sizeMultiplier:(baseMultiplier+addition)/baseMultiplier});
        for(const particle of emitter.particles(time,matrix))add(particle,matrix);
      }
    }
    for(const key of this.instances.keys())if(!alive.has(key))this.instances.delete(key);
    const viewportHeight=768*track.height/track.width,checkpoint=this.manifest.checkpoint;
    const burstSystem=this.manifest.systems['scene:41310'];
    for(const event of this.checkpointQueue.advance()){
      const root=compose([(event.origin.x-track.width/2)*768/track.width,(track.height/2-event.origin.y)*768/track.width,0],[0,0,0,1],[1,1,1]);
      this.bursts.push({...event,matrix:this.systemMatrix(burstSystem,root),start:time,emitter:null});
    }
    for(const index of engine.starHits)if(!this.seenStars.has(index)){
      this.seenStars.add(index);
      const note=notes.find(n=>n.checkpoint===index);if(!note)continue;
      const pose=noteParticlePose(note,time,track,chart,speed,rules),origin=track.screen(pose.progress,pose.lane);
      this.checkpointQueue.add({index,origin});
    }
    this.bursts=this.bursts.filter(b=>time-b.start<2&&time>=b.start);
    this.checkpointSprites=[];
    for(const burst of this.bursts){
      const age=time-burst.start,particleStart=burst.start+(checkpoint?.particleStep.Delay??0);
      this.checkpointSprites.push(...checkpointSpriteCommands(checkpoint,age,burst.origin,track.width/768));
      if(time<particleStart)continue;
      if(!burst.emitter){burst.emitter=new ParticleEmitter(burstSystem,8171+burst.index*97);burst.emitter.reset(particleStart);burst.emitter.advance(particleStart,burst.matrix);}
      burst.emitter.advance(time,burst.matrix,{emitting:false});for(const particle of burst.emitter.particles(time,burst.matrix))add(particle,burst.matrix,true);
    }
    for(const batch of [...batches.values()].sort((a,b)=>(a.material.renderQueue??3000)-(b.material.renderQueue??3000)))this.renderBatch(batch,track,viewportHeight);
    const gl=this.gl;gl.colorMask(true,true,true,true);gl.depthMask(true);gl.enable(gl.DEPTH_TEST);gl.blendFunc(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA);
  }
  renderBatch({material,particles,hud,projection:customProjection,view:customView,cameraPos},track,viewportHeight){
    const gl=this.gl,{program,u}=this.programs.get(material.shader),shader=this.manifest.shaders[material.shader];gl.useProgram(program);
    gl.uniform4fv(u('hlslcc_mtx4x4unity_ObjectToWorld[0]'),identityMatrix());
    const projection=customProjection||(hud?new Float32Array([2/768,0,0,0,0,2/viewportHeight,0,0,0,0,-.0001,0,0,0,0,1]):track.vp);
    gl.uniform4fv(u('hlslcc_mtx4x4unity_MatrixVP[0]'),projection);gl.uniform4fv(u('hlslcc_mtx4x4unity_MatrixV[0]'),customView||track.view);
    gl.uniform4f(u('_TrackBendData'),1e8,1e8,1e8,1e8);gl.uniform2f(u('_TrackBendDirection'),0,0);gl.uniform4fv(u('_TrackFadeData'),new Float32Array(track.fadeUniform()));
    for(const [name,value] of Object.entries(material.floats))gl.uniform1f(u(name),value);
    for(const [name,value] of Object.entries(material.colors))gl.uniform4fv(u(name),new Float32Array(value));
    const tex=material.textures._MainTex;gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,this.textures.get(tex.texture));gl.uniform1i(u('_MainTex'),0);gl.uniform4f(u('_MainTex_ST'),...tex.scale,...tex.offset);
    const positions=[],colors=[],uvs=[];
    for(const {particle:p,matrix} of particles){
      const quad=particleQuad(p,matrix,cameraPos||(hud?[0,0,-1000]:[0,0,-10]));positions.push(...quad.positions);uvs.push(...quad.uvs);
      for(let i=0;i<6;i++)colors.push(...p.color);
    }
    uploadAttributes(gl,program,this.buffers,[['in_POSITION0',3,positions],['in_COLOR0',4,colors],['in_TEXCOORD0',2,uvs]]);
    if(shader.renderState.zTest===0)gl.disable(gl.DEPTH_TEST);else {gl.enable(gl.DEPTH_TEST);gl.depthFunc(gl.LEQUAL);}
    gl.depthMask(!!shader.renderState.zWrite);gl.blendFunc(gl.SRC_ALPHA,gl.ONE);
    const mask=shader.renderState.blend.colMask;gl.colorMask(!!(mask&8),!!(mask&4),!!(mask&2),!!(mask&1));gl.drawArrays(gl.TRIANGLES,0,positions.length/3);
  }
}
