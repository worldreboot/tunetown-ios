// Executes the production Swift samplers against the JavaScript reference.
// Linux's test-only SIMD compatibility layer implements ordinary matrix math;
// this does not replace the independent iOS SDK typecheck or exercise a GPU.
import fs from 'node:fs';
import {mkdtemp,rm,readFile,writeFile,copyFile} from 'node:fs/promises';
import {execFileSync} from 'node:child_process';
import os from 'node:os';
import path from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
const root=path.resolve(fileURLToPath(new URL('..',import.meta.url)));
const temporary=await mkdtemp(path.join(os.tmpdir(),'tunetown-native-effects-'));
const assets=path.join(root,'TuneTown/Resources/RhythmNative'),binary=path.join(temporary,'effects');
const sources=['PortraitRhythmNativeState.swift','PortraitRhythmMetalTypes.swift','PortraitRhythmTrackProjection.swift','PortraitRhythmEffectData.swift','PortraitRhythmMetalEffects.swift','PortraitRhythmMetalHUD.swift','PortraitRhythmMetalParticles.swift','PortraitRhythmMetalTrackParticles.swift'];
const options={encoding:'utf8',windowsHide:true,stdio:['ignore','pipe','pipe']};
try{
 for(const file of sources){const text=(await readFile(path.join(root,'TuneTown/Native',file),'utf8')).replace(/^import (simd|CoreGraphics)\r?$/gm,'');await writeFile(path.join(temporary,file),text);}
 await copyFile(path.join(root,'tests/rhythm/native-effects.swift'),path.join(temporary,'main.swift'));
 await copyFile(path.join(root,'tests/rhythm/native-effects-simd.swift'),path.join(temporary,'SIMDCompatibility.swift'));
 const inputs=[...sources,'SIMDCompatibility.swift','main.swift'].map(f=>path.join(temporary,f));
 if(process.platform==='win32'){
  const distro=process.env.RHYTHM_WSL_DISTRO||'Ubuntu',wsl=args=>execFileSync('wsl.exe',['--distribution',distro,'--exec',...args],options);
  const unix=file=>wsl(['wslpath','-a','-u',file]).trim(),compiler=process.env.RHYTHM_SWIFTC||wsl(['bash','-lc','command -v swiftc']).trim();
  if(!compiler)throw Error('Swift compiler not found in WSL; set RHYTHM_SWIFTC.');
  wsl([compiler,'-swift-version','5',...inputs.map(unix),'-o',unix(binary)]);
  wsl([unix(binary),unix(assets),unix(temporary)]);
 }else{
  execFileSync(process.env.RHYTHM_SWIFTC||'swiftc',['-swift-version','5',...inputs,'-o',binary],options);
  execFileSync(binary,[assets,temporary],options);
 }
const base=pathToFileURL(path.join(root,'TuneTown/Resources/RhythmReference/')).href;
const {NativeHUDState}=await import(base+'native-hud-state.mjs');
const {sampleBestAnimation,sampleFeedbackShading}=await import(base+'original-hud-vfx.mjs');
const {hudSpriteGeometry}=await import(base+'original-hud-renderer.mjs');
const {layoutFeedbackText}=await import(base+'original-accuracy-text.mjs');
const {UnityParticleRandom}=await import(base+'native-particles.mjs');
const {resampleEQ}=await import(base+'original-visualizer.mjs');
const src=path.join(assets,'assets/visuals/');
const hud=JSON.parse(fs.readFileSync(src+'hud-vfx/manifest.json')),scene=JSON.parse(fs.readFileSync(src+'visualizer/scene.json')),rules=JSON.parse(fs.readFileSync(src+'rules.json'));
const native=JSON.parse(fs.readFileSync(path.join(temporary,'hud-swift.json')));
const state=new NativeHUDState(hud),width=390,height=844,rh=height/width*720,yFraction=rules.accuracyFeedbackYFraction;
let tests=0,maxDelta=0;
function check(a,b,label,tolerance=0.000002){tests++;const d=Math.abs(a-b);if(!Number.isFinite(d)||d>tolerance)throw Error(`${label}: ${a} != ${b}, diff ${d}`);maxDelta=Math.max(maxDelta,d);}
const normalizeTexture=u=>u.replace('.webp','.png');
for(let index=0;index<native.length;index++){
 const row=native[index];if(!index)state.queue({result:'PERFECT+',text:'PERFECT',translationKey:'scoreTypeNames-APLUS-EarlyName',characterSpacing:-2,combo:10,showStreak:true,streakAction:'update',streakColor:[183/255,14/255,1,1]});
 const sample=state.update(row.time),expected=[];
 function images(frame,tint=[1,1,1,1]){if(!frame.visible)return;for(const image of frame.images){const g=hudSpriteGeometry(image,{width,height,yFraction}),vertices=[];for(let i=0;i<g.positions.length/3;i++){const c=g.colors.slice(i*4,i*4+4).map((v,j)=>v*tint[j]*(j===3?frame.alpha:1));vertices.push([g.positions[i*3]/360,g.positions[i*3+1]*2/rh,0,1,...g.uvs.slice(i*2,i*2+2),...c]);}expected.push({texture:normalizeTexture(hud.sprites[image.sprite].url),shader:'textured',vertices});}}
 images(sampleFeedbackShading(hud,sample));
 for(const g of layoutFeedbackText(hud,{...sample,y:rh*(yFraction-.5)})){
  const vertices=[];for(let i=0;i<g.positions.length/3;i++)vertices.push([g.positions[i*3]/360,g.positions[i*3+1]*2/rh,0,1,...g.uvs.slice(i*4,i*4+2),...g.colors.slice(i*4,i*4+4)]);
  expected.push({texture:normalizeTexture(hud.fontAtlas),shader:'sdf',vertices});
 }
 images(sampleBestAnimation(hud,sample.bestAge),sample.graphicsColor);
 // Source HUD and native draw order must agree; all values use original textures.
 const unmatched=[...row.draws];check(unmatched.length,expected.length,`drawcount@${row.time}`,0);
 for(const d of expected){let ni=0;if(unmatched[0]?.texture!==d.texture||unmatched[0]?.shader!==d.shader||unmatched[0]?.vertices.length!==d.vertices.length)ni=-1;if(ni<0)throw Error('missing '+JSON.stringify({time:row.time,t:d.texture,n:d.vertices.length,p:d.vertices[0],candidates:unmatched.map(n=>({t:n.texture,n:n.vertices.length,p:n.vertices[0]}))}));const n=unmatched.splice(ni,1)[0];for(let i=0;i<d.vertices.length;i++)for(let j=0;j<10;j++)check(n.vertices[i][j],d.vertices[i][j],`HUD@${row.time}/${d.texture}/${i}/${j}`);}
}
console.log(`PASS ${tests} original JS/native Swift HUD vertex/color/UV comparisons, max error ${maxDelta}`);
const meta=JSON.parse(fs.readFileSync(path.join(temporary,'meta-swift.json'))),rng=new UnityParticleRandom(12345);
for(let i=0;i<8;i++)check(meta.rng[i],rng.value(),'native xorshift'+i,0);
resampleEQ([-1,-.3,0,.25,.5,.75,1,1.3],scene.eqEntries,32,scene.gainToEQMap).forEach((v,i)=>check(meta.eq[i],v,'native EQ'+i,1e-12));
const {ParticleEmitter}=await import(base+'native-particles.mjs');
const {compose}=await import(base+'original-effects.mjs');
function euler([x,y,z]){x/=2;y/=2;z/=2;return [Math.sin(x)*Math.cos(y)*Math.cos(z)+Math.cos(x)*Math.sin(y)*Math.sin(z),Math.cos(x)*Math.sin(y)*Math.cos(z)-Math.sin(x)*Math.cos(y)*Math.sin(z),Math.cos(x)*Math.cos(y)*Math.sin(z)-Math.sin(x)*Math.sin(y)*Math.cos(z),Math.cos(x)*Math.cos(y)*Math.cos(z)+Math.sin(x)*Math.sin(y)*Math.sin(z)];}
const nativeParticles=JSON.parse(fs.readFileSync(path.join(temporary,'particles-swift.json')));
const emitters=new Map();let particleChecks=0;
for(const row of nativeParticles){
 const manifest=JSON.parse(fs.readFileSync(src+row.file)),system=manifest.systems[row.key];let emitter=emitters.get(row.key);if(!emitter){emitter=new ParticleEmitter(system,12345);emitter.reset(0);emitters.set(row.key,emitter);}
 const time=row.time,q=euler([.3,.1,.7]),rotation=compose([0,0,0],q,[1,1,1]),matrix=compose([time*3,time*.3,0],q,system.data.scalingMode===2?[1.5,0,2]:[1.2,.9,1.1]);
 emitter.advance(time,matrix,{localScale:[1.2,.9,1.1],emitting:time<2,startColor:[.4,.7,1,1],rotationMatrix:rotation});
 const expected=emitter.particles(time,matrix).map(p=>[...p.position,...p.size,...p.rotation,...p.color,...p.uv,p.alignment,...p.pivot]);
 check(row.particles.length,expected.length,`particle count ${row.key}@${time}`,0);
 for(let i=0;i<expected.length;i++)for(let j=0;j<expected[i].length;j++){particleChecks++;check(row.particles[i][j],expected[i][j],`${row.key}@${time} particle${i} component${j}`,2e-6);}
}
console.log(`PASS ${particleChecks} source/native particle physics/curve/UV comparisons`);
const {OriginalEffects}=await import(base+'original-effects.mjs'),{OriginalVisualizer}=await import(base+'original-visualizer.mjs');
const effects=new OriginalEffects(JSON.parse(fs.readFileSync(src+'effects/scene.json'))),visualizer=new OriginalVisualizer(scene);
const nativeBackground=JSON.parse(fs.readFileSync(path.join(temporary,'background-swift.json')));
const chart={color:'#766BFF',difficultyId:5,source:{},streakColors:Array.from({length:4},(_,i)=>({glow:'#766BFF',vfx:i>1?'#766BFF':'#FFFFFF',speaker:'#0E0D1F'})),visualImpacts:[{time:0,ids:[4]}]};
function unique(points){const result=[];for(const p of points)if(!result.some(q=>p.every((v,i)=>Math.abs(v-q[i])<1e-7)))result.push(p);return result.sort((a,b)=>{for(const i of [0,1,4,5])if(Math.abs(a[i]-b[i])>1e-7)return a[i]-b[i];return 0;});}
let backgroundChecks=0;
for(const row of nativeBackground){
 const cmds=[...visualizer.commands(row.time,{chart,rules,streakEvents:[{time:0,index:2}],eq:{meters8:[-1,-.3,0,.25,.5,.75,1,1.3]},animationTime:row.time}),...effects.commands(row.time,chart,rules,{})];
 const expected=cmds.map(cmd=>{const material=cmd.sourceMaterial||cmd.material,bind=material?.textures?Object.values(material.textures)[0]:null,texture=scene.textures[bind?.texture]?.url||cmd.url;const s=height*rules.hudCircleHeightFraction/effects.scene.speakerSize[1];const vertices=(cmd.indices||cmd.vertices.map((_,i)=>i)).map(i=>{const v=cmd.vertices[i],color=cmd.customShader?cmd.uniforms._Tint:cmd.colors[i];return [v[0]*2*s/width,v[1]*2*s/height+2*rules.hudCircleCenterYFraction-1,(v[2]+10-.1)/(2000-.1),1,...cmd.uv[i],...color];});return {texture:normalizeTexture(texture),shader:cmd.customShader?'plasma':'textured',vertices:unique(vertices)};});
 const actual=row.draws.filter(d=>!d.texture.includes('/track-vfx/')).map(d=>({...d,vertices:unique(d.vertices.map(v=>v.slice(0,10)))}));
 check(actual.length,expected.length,`background count @${row.time}`,0);
 for(const d of expected){let ni=actual.findIndex(n=>n.texture===d.texture&&n.shader===d.shader&&n.vertices.length===d.vertices.length&&Math.abs(n.vertices[0][0]-d.vertices[0][0])<1e-4);if(ni<0)throw Error('missingBG '+JSON.stringify({time:row.time,t:d.texture,n:d.vertices.length,p:d.vertices[0],candidates:actual.map(n=>({t:n.texture,n:n.vertices.length,p:n.vertices[0]}))}));const n=actual.splice(ni,1)[0];for(let i=0;i<d.vertices.length;i++)for(let j=0;j<10;j++){backgroundChecks++;check(n.vertices[i][j],d.vertices[i][j],`BG@${row.time}/${d.texture}/${i}/${j}`,2e-6);}}
}
console.log(`PASS ${backgroundChecks} source/native impact/EQ/plasma geometry/color comparisons`);
const {OriginalTrackVFX,buildTrackVfxGroups}=await import(base+'native-track-vfx.mjs');
const {NativeTrack}=await import(base+'native-track.mjs');
const {particleQuad}=await import(base+'original-particles.mjs');
const trackManifest=JSON.parse(fs.readFileSync(src+'track-vfx/manifest.json'));
const track=new NativeTrack(rules.track,effects.scene.camera,width,height,4),sourceTrack=new OriginalTrackVFX({colorMask(){},depthMask(){},enable(){},blendFunc(){}});
sourceTrack.manifest=trackManifest;sourceTrack.groups=buildTrackVfxGroups(trackManifest);
const originalReset=sourceTrack.reset.bind(sourceTrack);sourceTrack.reset=time=>{originalReset(time);sourceTrack.seed=2654435761;};
let rendered=[];sourceTrack.renderer.renderBatch=batch=>rendered.push(batch);
const trackChart={...chart,visualImpacts:[]},engine={streakEvents:[],tierIndex:-1};
let trackChecks=0,lastTier=-1;
for(const row of JSON.parse(fs.readFileSync(path.join(temporary,'track-swift.json')))){
 if(row.tier!==lastTier){engine.streakEvents.push({time:row.time,index:row.tier});lastTier=row.tier;}engine.tierIndex=row.tier;
 for(const pass of ['background','track']){
  rendered=[];sourceTrack.draw(row.time,track,trackChart,2,rules,engine,{pass});
  const actual=row[pass==='track'?'foreground':'background'];check(actual.length,rendered.length,`TrackVFX ${pass} count@${row.time}`,0);
  for(let drawIndex=0;drawIndex<rendered.length;drawIndex++){
   const batch=rendered[drawIndex],vertices=[],bendy=batch.material.shader==='scene:699',factor=bendy?batch.material.colors._TintColor.map(v=>v*batch.material.floats._AdditiveScale):[1,1,1,1];
   for(const {particle:p,matrix} of batch.particles){const q=particleQuad(p,matrix,[0,0,-10]);for(let i=0;i<q.positions.length/3;i++){
    const xyz=q.positions.slice(i*3,i*3+3),vp=batch.projection,w=xyz[2]*vp[11]+vp[15];
    const position=[xyz[0]*vp[0]+vp[12],xyz[1]*vp[5]+vp[13],((xyz[2]*vp[10]+vp[14])+w)/2,w];
    const color=p.color.map((v,i)=>v*factor[i]);if(bendy&&batch.layer===16){const fade=track.fadeUniform();color[3]*=1-Math.min(1,Math.max(0,Math.max((xyz[1]-fade[0])/fade[2],(xyz[2]-fade[1])/fade[3])));}color[3]=Math.min(1,Math.max(0,color[3]));
    vertices.push([...position,...q.uvs.slice(i*2,i*2+2),...color]);
   }}
   check(actual[drawIndex].vertices.length,vertices.length,`TrackVFX vertices@${row.time}`,0);
   for(let i=0;i<vertices.length;i++)for(let j=0;j<10;j++){trackChecks++;check(actual[drawIndex].vertices[i][j],vertices[i][j],`TrackVFX ${pass}@${row.time}/${i}/${j}`,4e-5);}
  }
 }
}
console.log(`PASS ${trackChecks} source/native TrackVFX threshold, transform, layer and rendering values; paused HUD remains frozen`);

console.log('All '+tests+' native/source numeric assertions passed. GPU pixels require an Apple-device run.');
}catch(error){
 if(error.stderr)process.stderr.write(error.stderr);
 if(error.stdout)process.stderr.write(error.stdout);
 throw error;
}finally{
 if(path.dirname(temporary)!==path.resolve(os.tmpdir())||!path.basename(temporary).startsWith('tunetown-native-effects-'))throw Error('Unsafe temporary cleanup path');
 await rm(temporary,{recursive:true,force:true});
}
