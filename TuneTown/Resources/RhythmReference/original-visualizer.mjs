import {compose,multiply} from './original-effects.mjs';
import {clamp,curveValue} from './native-track.mjs';
import {streakPaletteAt} from './native-colors.mjs';
import {backgroundBlend} from './native-background.mjs';

const rgba=v=>Array.isArray(v)?v:[...(v||'#FFFFFF').replace('#','').match(/../g).map(x=>parseInt(x,16)/255),1].slice(0,4);
const mix=(a,b,p)=>a.map((v,i)=>v+(b[i]-v)*p);
const identity=()=>compose([0,0,0],[0,0,0,1],[1,1,1]);
const transform=(m,p)=>[0,1,2].map(r=>m[r]*p[0]+m[4+r]*p[1]+m[8+r]*p[2]+m[12+r]);
const component=(n,name)=>n.components.find(c=>c.class===name)?.data;

// MusicEQController.Thread_UpdateEqValues. No native clamp here.
export const normalizeEQGain=db=>(db+48)/48;

/** Original LinearBarCenters interpolation.
 * Input values are normalized Wwise meters, NOT already-remapped bar heights.
 * Eight Wwise RTPC filter bands cannot be inferred from the RTPC IDs alone.
 */
export function resampleEQ(meters,entries,count,gainCurve) {
  if(!meters?.length||!entries?.length)return Array(count).fill(0);
  const rows=[...entries].sort((a,b)=>a.order-b.order),sum=rows.reduce((a,r)=>a+r.amountOfEQ,0);
  if(!sum)return Array(count).fill(0);
  let position=0;
  const centers=rows.map(r=>{const start=position;position+=r.amountOfEQ/sum;return {position:(start+position)/2,value:meters[entries.indexOf(r)]??0};});
  centers.unshift({position:0,value:centers[0].value});centers.push({position:1,value:centers.at(-1).value});
  return Array.from({length:count},(_,i)=>{
    const x=(i+.5)/count,j=centers.findIndex(r=>r.position>=x),a=centers[Math.max(0,j-1)],b=centers[j<0?centers.length-1:j];
    const value=a.value+(b.value-a.value)*(a===b?0:(x-a.position)/(b.position-a.position));
    return gainCurve?.keys?.length?curveValue(gainCurve.keys,value):value;
  });
}

export function visualizerEQ(scene,eq={}) {
  const meters=eq.meters8||eq.gainsDB?.map(normalizeEQGain);
  return {samples32:eq.samples32||resampleEQ(meters,scene.eqEntries,32,scene.gainToEQMap),
    // LateInjectStart registers eight bars; MusicEQChanged uses [0].
    value:eq.rawValues?.[0]??resampleEQ(meters,scene.eqEntries,8,scene.gainToEQMap)[0]};
}

// VisualizerFrequencyScaler.UpdateFrequencyValue.
export function frequencyScale(value,min=.8999999761581421,max=1.2000000476837158) {
  return clamp(min+(max-min)*value,min,max);
}
// VisualizerFrequencyRotator.Update: audio changes the extra angle,
// not angular velocity. animationTime is the Unity Update clock since creation.
export const frequencyRotation=(animationTime,value,baseSpeed=15,extraAngle=30)=>(animationTime*baseSpeed)%360+extraAngle*value;

// PlasmaVortexVfx.VisualIntensityChanged. Renderer enable changes
// immediately; enabled native tween runs _Tint.a from ONE to ZERO, Linear .75s.
// This is the shader's tint alpha, not a multiplier for the completed image.
export function plasmaState(time,chart,rules,events=[],duration=.75) {
  let enabled=false,start=-Infinity;
  const rows=rules?.background?.streakVisuals?.[chart?.difficultyId]||[];
  let previousIntensity=0;
  for(const event of events){
    if(event.time>time)break;
    const intensity=rows[event.index]?.intensity??0;
    if(intensity===previousIntensity)continue;
    enabled=intensity>=3;start=event.time;previousIntensity=intensity;
  }
  return {enabled,tintAlpha:enabled?1-clamp((time-start)/duration):1};
}

/** Exact 32-bar sliced mesh layout from StraightEqualizer.EqualizerDataUpdate
 * Height uses sample^(test+1); alpha replaces input color alpha.
 * UVs address the exported full sprite canvas (Unity bottom-left origin).
 */
export function equalizerMesh(samples,settings,sprite,colorA,colorB,fadeStart=.30000001192092896,count=32) {
  const vertices=[],uv=[],indices=[],colors=[];
  const width=settings.widthPerBar,base=width*settings.minHeightRatio;
  const naturalHeight=width*sprite.rect[1]/sprite.rect[0],bottom=sprite.border[1]/sprite.rect[1]*naturalHeight,top=sprite.border[3]/sprite.rect[1]*naturalHeight;
  for(let i=0;i<count;i++){
    const sample=samples?.length?samples[i%samples.length]:0,height=base+(settings.maxHeight-base)*sample**(Math.max(0,settings.test)+1),x=i*(width+settings.barSpacing);
    let bh=bottom,th=top;
    if(height<bottom+top){bh=height*(sprite.border[1]/sprite.border[3]);th=height*(sprite.border[3]/sprite.border[1]);}
    const ys=[-height/2,-height/2+bh,height/2-th,height/2],vs=[0,sprite.border[1]/sprite.rect[1],1-sprite.border[3]/sprite.rect[1],1];
    const p=i/(count-1),rgb=mix(colorA,colorB,p),color=[...rgb.slice(0,3),1-clamp((p-fadeStart)/(1-fadeStart))];
    for(let slice=0;slice<3;slice++){
      const o=vertices.length;
      vertices.push([x,ys[slice],0],[x,ys[slice+1],0],[x+width,ys[slice+1],0],[x+width,ys[slice],0]);
      uv.push([0,vs[slice]],[0,vs[slice+1]],[1,vs[slice+1]],[1,vs[slice]]);
      indices.push(o,o+1,o+2,o,o+2,o+3);colors.push(...Array.from({length:4},()=>[...color]));
    }
  }
  return {vertices,uv,indices,colors};
}

export class OriginalVisualizer {
  constructor(scene){if(scene)this.initialize(scene);}
  initialize(scene){this.scene=scene;this.ready=true;return this;}
  async load(){return this.initialize(await(await fetch('assets/visuals/visualizer/scene.json')).json());}
  get supported(){return {speaker:true,deluxeRim:true,straightEQ:true,frequencyScale:true,frequencyRotation:true,plasmaShader:true,
    originalWwiseMeters:false,syntheticBeatPulses:false,bassThresholdPool:false,dormantBassScene:true};}
  /** All vertices are Logo-local Unity units; runtime HUD root position/scale
   * is deliberately left to the shared background renderer. Material metadata
   * is retained in sourceMaterial. Only Plasma requires customShader.
   */
  commands(time,options={}) {
    if(!this.ready)return [];
    const {chart,rules,streakEvents=[],eq={},deluxe=false,equalizersActive=true,eqProcessingEnabled=true,animateFascinator=true,animationTime=time}=options;
    const scene=this.scene,audio=visualizerEQ(scene,eq),events=streakEvents;
    const stageBlend=chart&&rules?backgroundBlend(time,chart,rules,events):0;
    const song=scene.songColors?.[chart?.source?.songId??chart?.id]||{},base=rgba(options.songBaseColor||song.base||chart?.color),dark=rgba(options.songDarkColor||song.dark||'#000000');
    // RhythmGameDataChanged: default renderer colors -> song colors;
    // default intensity=1 and intensity3=0 for fascinator and straight EQ.
    const intensity=1-stageBlend,colorA=mix([1,1,1,1],base,intensity),colorB=mix([1,1,1,1],dark,intensity);
    const speaker=options.speakerColor||(chart&&rules?streakPaletteAt(time,chart,rules,events).speaker:undefined);
    const nodes=scene.nodes.map(n=>({...n,position:[...n.position],rotation:[...n.rotation],scale:[...n.scale],color:[...(n.color||[1,1,1,1])]}));
    const draws=[];
    for(const n of nodes){
      if(n.parent<0){n.matrix=identity();n.visible=true;continue;}
      const scaler=component(n,'VisualizerFrequencyScaler'),rotator=component(n,'VisualizerFrequencyRotator');
      if(scaler&&eqProcessingEnabled&&animateFascinator){const s=frequencyScale(audio.value,scaler.minScale,scaler.maxScale);n.scale[0]*=s;n.scale[1]*=s;}
      if(rotator){const angle=frequencyRotation(animationTime,eqProcessingEnabled&&animateFascinator?audio.value:0,rotator.baseRotationSpeed,rotator.visualiserExtraAngle)*Math.PI/360;n.rotation=[0,0,Math.sin(angle),Math.cos(angle)];}
      n.matrix=multiply(nodes[n.parent].matrix,compose(n.position,n.rotation,n.scale));n.visible=nodes[n.parent].visible&&n.active;
      if(!n.visible||!n.enabled||(n.id===534&&!deluxe))continue;
      const sourceMaterial=scene.materials[n.materials?.[0]],order=sourceMaterial?.renderQueue??3000;
      const common={name:n.path,node:n.id,sourceMaterial,order,depth:n.matrix[14],blend:sourceMaterial?.shader.includes('Additive')?'additive':'alpha'};
      if(n.mesh&&component(n,'PlasmaVortexVfx')){
        const plasma=plasmaState(time,chart,rules,events,scene.plasmaFadeSeconds),alpha=options.plasmaAlpha??plasma.tintAlpha;
        if(options.plasmaActive===false||(options.plasmaAlpha===undefined&&!plasma.enabled))continue;
        // Setup: last streak config Glow; fallback SongDarkColor.
        const mesh=scene.meshes[n.mesh],tint=rgba(options.plasmaTint||chart?.streakColors?.at(-1)?.glow||song.dark||'#FFFFFF');
        draws.push({...common,vertices:mesh.vertices.map(v=>transform(n.matrix,v)),uv:mesh.uv,indices:mesh.indices,
          colors:mesh.vertices.map(()=>[1,1,1,1]),material:sourceMaterial,customShader:sourceMaterial.shaderSource,blend:'additive',premultiplied:true,
          uniforms:{_Time:[animationTime/20,animationTime,animationTime*2,animationTime*3],_Tint:[...tint.slice(0,3),alpha]}});
        continue;
      }
      const equalizer=component(n,'StraightEqualizer');
      if(equalizer){
        if(!equalizersActive)continue;
        const sprite=scene.sprites[n.equalizerSprite],mesh=equalizerMesh(eqProcessingEnabled?audio.samples32:null,equalizer,sprite,colorA,colorB,scene.eqBarFadeStart,scene.eqBarCount);
        draws.push({...common,...mesh,texture:n.equalizerSprite,url:sprite.url,vertices:mesh.vertices.map(v=>transform(n.matrix,v))});continue;
      }
      if(!n.sprite)continue;
      const sprite=scene.sprites[n.sprite],[w,h]=sprite.size,[px,py]=sprite.pivot,uv=[[0,0],[0,1],[1,1],[1,0]];
      if(n.id===scene.speakerNode&&speaker)n.color=rgba(speaker);
      let colors=uv.map(()=>[...n.color]);
      if(sourceMaterial?.shader==='Flamingo/GradientUnlit'){
        // Original shader gradients use atlas V, so preserve original atlas
        // coordinate even though the exported sprite uses a full canvas.
        const rect=sprite.sourceUVRect||[0,0,1,1];
        // Native Setup alternateA=SongDark, alternateB=SongBase.
        // Callback A sets Top, B sets Bottom.
        colors=uv.map(p=>mix(colorA,colorB,rect[1]+p[1]*rect[3]).map((v,i)=>v*n.color[i]));
      }
      if(!colors.some(c=>c[3]>.001))continue;
      const vertices=[[-w*px,-h*py,0],[-w*px,h*(1-py),0],[w*(1-px),h*(1-py),0],[w*(1-px),-h*py,0]].map(p=>transform(n.matrix,p));
      draws.push({...common,vertices,uv,indices:[0,1,2,0,2,3],colors,texture:n.sprite,url:sprite.url,
        ...(sourceMaterial?.shader==='Flamingo/GradientUnlit'?{
          // Preserve original fragment premultiplication. The original vertex
          // gradient is already evaluated using atlas V above; white uniforms
          // avoid evaluating it again with the cropped sprite's normalized V.
          material:sourceMaterial,uniforms:{_TopColor:[1,1,1,1],_BottomColor:[1,1,1,1]},premultiplied:true
        }:{premultiplied:false})});
    }
    return draws.sort((a,b)=>a.order-b.order||b.depth-a.depth);
  }
}
