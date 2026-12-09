import {clamp} from './native-track.mjs';
import {visualizerEQ} from './original-visualizer.mjs';
import {loadProgram,loadTextures,uniformLocations,uploadAttributes,identityMatrix} from './webgl-assets.mjs';

const rgba=v=>Array.isArray(v)?v:[...(v||'#FFFFFF').replace('#','').match(/../g).map(x=>parseInt(x,16)/255),1].slice(0,4);
const color=v=>Array.isArray(v)?v:['r','g','b','a'].map(k=>v[k]);
const mix=(a,b,p)=>a.map((v,i)=>v+(b[i]-v)*p);
const add=(a,b)=>a.map((v,i)=>v+b[i]);
const scale=(v,s)=>v.map(x=>x*s);
const cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]];
const rotate=(v,axis,degrees)=>{const r=degrees*Math.PI/180,c=Math.cos(r),s=Math.sin(r),d=axis.reduce((a,x,i)=>a+x*v[i],0);return v.map((x,i)=>x*c+cross(axis,v)[i]*s+axis[i]*d*(1-c));};

export function trackEQSampleIndex(index,count=32) {
  const group=Math.trunc(index/count),value=index%count;return group%2?count-1-value:value;
}

/** TrackEqualizer.VisualIntensityChanged uses a 0.5 second Linear
 * length tween. SongColorSetter also uses Linear 0.5, with its
 * definition's percent1 before intensity3 and0 at/above3.
 */
export function trackEQIntensity(time,chart,rules,events,definition,duration=.5) {
  let fraction=0,fractionFrom=0,fractionTo=0,fractionStart=-Infinity;
  let percent=definition.DefaultColorIntensity,percentFrom=percent,percentTo=percent,percentStart=-Infinity,intensity=0;
  const at=(t,from,to,start)=>from+(to-from)*clamp((t-start)/duration);
  for(const event of events||[]){
    if(event.time>time)break;
    const next=rules.background.streakVisuals[chart.difficultyId]?.[event.index]?.intensity??0;
    if(next===intensity)continue;
    fraction=at(event.time,fractionFrom,fractionTo,fractionStart);
    let target=fraction;for(const row of definition.equalizerLengthsForVisualIntensity)if(row.VisualIntensity<=next)target=row.TrackEqualizerLength;
    if(target!==fraction){fractionFrom=fraction;fractionTo=target;fractionStart=event.time;}
    const p=next>=definition.IntensityLevelForChange?definition.ColorIntensityAtLevelForChange:definition.DefaultColorIntensity;
    if(p!==percentTo){percentFrom=at(event.time,percentFrom,percentTo,percentStart);percentTo=p;percentStart=event.time;}
    intensity=next;
  }
  return {fraction:at(time,fractionFrom,fractionTo,fractionStart),colorPercent:at(time,percentFrom,percentTo,percentStart),intensity};
}

export function trackEQLocalFade(track,fraction,constants) {
  const end=1-fraction,start=Math.max(end+constants.fadeSpanProgress,0),a=track.sample(start),b=track.sample(end);
  return [a.y,a.z,Math.max(b.y-a.y,constants.fadeMinimum),Math.max(b.z-a.z,constants.fadeMinimum)];
}

/** Source BuildEqualizerBarData and RefreshVerticesData.
 * Four families per station: right inner/outboard, left inner/outboard. Shared
 * cap seams retain eight vertices and eighteen indices per family.
 */
export function buildTrackEQMesh(track,manifest,samples,trackStartColor,trackEndColor) {
  const settings=manifest.settings,c=manifest.constants,sp=manifest.sprite,vertices=[],uv=[],colors=[],indices=[],bars=[];
  const referenceA=track.sample(1),referenceB=track.sample(c.capReferenceProgress),baseWidth=Math.hypot(referenceB.x-referenceA.x,referenceB.y-referenceA.y,referenceB.z-referenceA.z);
  const naturalHeight=baseWidth*sp.rect[1]/sp.rect[0],bottomCap=naturalHeight*sp.border[1]/sp.rect[1],topCap=naturalHeight*sp.border[3]/sp.rect[1],zeroHeight=bottomCap+topCap;
  const half=track.fullWidth*.5,gap=track.laneWidth*settings.edgeGapInLaneWidths;
  const innerHeight=Math.max(zeroHeight,track.laneWidth*settings.maxInnerBarHeightInLaneWidths),outerHeight=Math.max(zeroHeight,track.laneWidth*settings.maxOuterBarHeightInLaneWidths);
  const outer=sp.outerUV,inner=sp.innerUV,sourceUV=[[outer[0],outer[3]],[outer[0],inner[3]],[outer[0],inner[1]],[outer[0],outer[1]],[outer[2],outer[1]],[outer[2],inner[1]],[outer[2],inner[3]],[outer[2],outer[3]]];
  const triangle=[0,1,7,1,6,7,1,2,6,2,5,6,2,3,5,3,4,5];
  function point(progress){const p=track.sample(progress),axis=[0,p.dy,p.dz];return {p:[p.x,p.y,p.z],side:[1,0,0],axis};}
  function endpoints(p,family){
    const right=family<2,innerFamily=family%2===0,side=p.side;
    if(innerFamily)return {begin:add(p.p,scale(side,right?half-gap:-half+gap)),direction:scale(side,right?-1:1),height:innerHeight};
    const d=rotate(side,p.axis,right?-settings.offTrackAngle:settings.offTrackAngle),direction=scale(d,right?1:-1);
    return {begin:add(add(p.p,scale(side,right?half:-half)),scale(direction,gap)),direction,height:outerHeight};
  }
  for(let station=0;station<c.barsPerTrack;station++){
    const start=station*c.barProgressStep+1,end=start+c.barProgressStep,padding=(start-end)*c.barGapFraction*.5,aProgress=start-padding,bProgress=end+padding;
    const a=point(aProgress),b=point(bProgress),sampleIndex=trackEQSampleIndex(station,settings.numRealSamples),sample=samples?.[sampleIndex]??0;
    const ca=mix(trackStartColor,trackEndColor,1-aProgress),cb=mix(trackStartColor,trackEndColor,1-bProgress);
    for(let family=0;family<4;family++){
      const ea=endpoints(a,family),eb=endpoints(b,family),extent=bottomCap+(ea.height-zeroHeight)*sample,o=vertices.length;
      const va=[0,bottomCap,extent,extent+topCap].map(d=>add(ea.begin,scale(ea.direction,d)));
      const vb=[extent+topCap,extent,bottomCap,0].map(d=>add(eb.begin,scale(eb.direction,d)));
      vertices.push(...va,...vb);uv.push(...sourceUV.map(v=>[...v]));
      // Native right-outboard and left-inner triangles reverse each triple.
      for(let j=0;j<triangle.length;j+=3){const t=triangle.slice(j,j+3);if(family===1||family===2)[t[1],t[2]]=[t[2],t[1]];indices.push(...t.map(i=>o+i));}
      const innerColor=color(settings.innerColor);colors.push(...Array.from({length:4},()=>family%2===0?[...innerColor]:[...ca]),...Array.from({length:4},()=>family%2===0?[...innerColor]:[...cb]));
    }
    bars.push({station,sampleIndex,startProgress:aProgress,endProgress:bProgress});
  }
  return {vertices,uv,colors,indices,bars,baseWidth,bottomCap,topCap,innerHeight,outerHeight};
}

export class NativeTrackEqualizer {
  constructor(gl,manifest){this.gl=gl;this.buffers=[];if(manifest)this.manifest=manifest;}
  async load(){
    this.manifest??=await(await fetch('assets/visuals/track-equalizer/manifest.json')).json();
    this.eqScene=await(await fetch('assets/visuals/visualizer/scene.json')).json();
    if(this.gl){const m=this.manifest.materials[this.manifest.material],s=m.shaderSource;
      this.program=await loadProgram(this.gl,s.vertex,s.fragment);this.u=uniformLocations(this.gl,this.program);this.textures=await loadTextures(this.gl,this.manifest.textures);}
    this.ready=true;return this;
  }
  mesh(time,track,chart,rules,engine={},options={}) {
    const m=this.manifest;if(!m)return null;
    const features=options.features||engine.deviceFeatures||{};
    if(features.gameTrackEqualizers===false||options.visualsEnabled===false)return null;
    const state=trackEQIntensity(time,chart,rules,engine.streakEvents,m.definition,m.constants.fractionTweenSeconds),fraction=options.fraction??state.fraction;
    const song=this.eqScene?.songColors?.[chart.source?.songId??chart.id]||{},defaultColor=color(m.settings.offTrackColor),base=rgba(options.baseColor||song.base||chart.color),dark=rgba(options.darkColor||song.dark||'#000000');
    const start=mix(defaultColor,dark,state.colorPercent),end=mix(defaultColor,base,state.colorPercent);
    const eq=options.samples??(this.eqScene?visualizerEQ(this.eqScene,engine.visualizerEQ).samples32:Array(m.settings.numRealSamples).fill(0));
    if(this.lastChart!==chart){this.lastChart=chart;this.lastSamples=Array(m.settings.numRealSamples).fill(1);}
    if(options.processingEnabled!==false)this.lastSamples=[...eq];
    const mesh=buildTrackEQMesh(track,m,this.lastSamples,start,end);
    return {...mesh,state,fraction,material:m.materials[m.material],uniforms:{_LocalFadeData:trackEQLocalFade(track,fraction,m.constants),_TrackBendData:options.bendData||[1e8,1e8,1e8,1e8],_TrackBendDirection:options.bendDirection||[0,0]},vp:track.vp};
  }
  draw(time,track,chart,rules,engine,options={}) {
    if(!this.ready||!this.gl)return;
    const mesh=this.mesh(time,track,chart,rules,engine,options);if(!mesh)return;
    const gl=this.gl,u=this.u;gl.useProgram(this.program);gl.uniform4fv(u('hlslcc_mtx4x4unity_ObjectToWorld[0]'),identityMatrix());gl.uniform4fv(u('hlslcc_mtx4x4unity_MatrixVP[0]'),mesh.vp);
    for(const [name,value] of Object.entries(mesh.uniforms))gl[value.length===2?'uniform2fv':'uniform4fv'](u(name),value);
    const binding=mesh.material.textures._MainTex;gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,this.textures.get(binding.texture));gl.uniform1i(u('_MainTex'),0);gl.uniform4fv(u('_MainTex_ST'),[...binding.scale,...binding.offset]);
    const expand=data=>mesh.indices.flatMap(i=>data[i]);uploadAttributes(gl,this.program,this.buffers,[['in_POSITION0',3,expand(mesh.vertices)],['in_TEXCOORD0',2,expand(mesh.uv)],['in_COLOR0',4,expand(mesh.colors)]]);
    gl.enable(gl.DEPTH_TEST);gl.depthFunc(gl.LEQUAL);gl.depthMask(false);gl.enable(gl.BLEND);gl.blendFunc(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA);gl.enable(gl.CULL_FACE);gl.frontFace(gl.CW);gl.cullFace(gl.BACK);gl.colorMask(true,true,true,true);
    gl.drawArrays(gl.TRIANGLES,0,mesh.indices.length);gl.disable(gl.CULL_FACE);gl.depthMask(true);
  }
}
export {NativeTrackEqualizer as OriginalTrackEqualizer};
