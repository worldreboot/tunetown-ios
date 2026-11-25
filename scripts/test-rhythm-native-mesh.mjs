import {execFileSync} from 'node:child_process';
import {mkdtemp,readFile,writeFile,rm} from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {NativeTrack,buildNoteLayout} from '../TuneTown/Resources/RhythmReference/native-track.mjs';
import {OriginalNoteRenderer} from '../TuneTown/Resources/RhythmReference/original-renderer.mjs';
import {sampleNoteHit,configNoteEaseToNative} from '../TuneTown/Resources/RhythmReference/original-note-vfx.mjs';

// Invoke the existing renderer's actual CPU deformation routine. The GL calls
// are inert; no browser, draw approximation or replacement mesh is involved.
const root=path.resolve(fileURLToPath(new URL('..',import.meta.url)));
const source=path.join(root,'TuneTown/Resources/RhythmReference');
const native=path.join(root,'TuneTown/Resources/RhythmNative');
const json=async key=>JSON.parse(await readFile(path.join(source,key),'utf8'));
const [rules,scene,manifest,visuals]=await Promise.all(['rules.json','effects/scene.json','manifest.json','visual-settings.json'].map(key=>json('assets/visuals/'+key)));
const renderer=Object.create(OriginalNoteRenderer.prototype);
renderer.gl=new Proxy({TEXTURE0:0},{get:(object,key)=>object[key]??(()=>{})});
renderer.program={};renderer.u={};renderer.a={};renderer.textures=new Map();renderer.visuals=visuals;
renderer.meshes=new Map(Object.entries(manifest.meshes).map(([name,raw])=>[name,{raw,count:raw.indices.length,
  minX:Math.min(...raw.vertices.map(v=>v[0])),rangeX:Math.max(...raw.vertices.map(v=>v[0]))-Math.min(...raw.vertices.map(v=>v[0])),
  positions:new Float32Array(raw.vertices.length*3),normals:new Float32Array(raw.normals.length*3)}]));
const notes=[...Array.from({length:4},(_,id)=>({id,lane:id,time:1,end:1,kind:'tap'})),
  {id:4,lane:0,time:2,end:4,kind:'hold'}, {id:5,lane:1,time:2.5,end:2.5,kind:'tap'}].map(n=>({...n,beat:n.time*2,copySize:0}));
const pending=()=>notes.map(n=>({id:n.id,state:'pending'}));
const cases=[];
for(const [width,height] of [[390,844],[430,932],[768,1024]]){
  const track=new NativeTrack(rules.track,scene.camera,width,height,4),layouts=buildNoteLayout(notes,track,2,rules.interactionSpacingLaneWidthFraction,()=>1);
  const chord=pending().map(s=>s.id<4?{...s,state:'hit',hitTime:1,completedAt:1,result:'perfect'}:s);
  const hold=chord.map(s=>s.id===4?{...s,state:'holding',hitTime:2.01,result:'great'}:s.id===5?{...s,state:'hit',hitTime:2.52,completedAt:2.52,result:'good'}:s);
  const tail=hold.map(s=>s.id===4?{...s,state:'hit',completedAt:4.01,result:'great'}:s);
  for(const [time,states] of [[.5,pending()],[1.08,chord],[2.61,hold],[4.09,tail]]){
    const expected=[];
    for(const note of notes){
      const state=states.find(s=>s.id===note.id),finished=state.state==='hit',holding=state.state==='holding',isHold=note.kind==='hold';
      if(finished&&(time-state.completedAt<0||time-state.completedAt>=rules.hitFeedback.fadeOutTime))continue;
      const feedback=sampleNoteHit({time,hitTime:isHold?state.hitTime:state.completedAt,stopTime:finished?state.completedAt:undefined,
        kind:note.kind,holding,fadeOutTime:rules.hitFeedback.fadeOutTime,fadeOutEase:configNoteEaseToNative(rules.hitFeedback.fadeOutEase)});
      const head=finished?(['perfect','great'].includes(state.result)?track.perfectProgress:track.progress(state.completedAt,note.time)):track.progress(time,note.time);
      const tailProgress=track.progress(time,note.end);if(head<-.2||tailProgress>1.4)continue;
      const layout=layouts.get(note.id),front=(isHold&&(holding||finished)?track.perfectProgress:head)+(note.time-layout.start)*layout.rate;
      const back=isHold?track.progress(finished?state.completedAt:time,layout.end):head-(layout.end-note.time)*layout.rate;
      const name=isHold?'Tap_Note_Hold':'Tap_Note_Standard';
      renderer.drawSplineMesh(name,track,note.lane,back,front,layout.defaultHeight,[],0,.9,feedback.bodyColor??undefined,feedback.alpha);
      const mesh=renderer.meshes.get(name),vertices=mesh.raw.indices.map(index=>{
        const [x,y,z]=mesh.positions.slice(index*3,index*3+3),w=z+10;
        return {clip:[track.vp[0]*x,track.vp[5]*y,(track.vp[10]*z+track.vp[14]+w)/2,w],
          uv:mesh.raw.uv[index],normal:Array.from(mesh.normals.slice(index*3,index*3+3))};
      });
      expected.push({id:note.id,alpha:feedback.alpha,solid:feedback.solidColorOverride,vertices});
    }
    cases.push({width,height,time,states,expected});
  }
}
const temporary=await mkdtemp(path.join(os.tmpdir(),'tunetown-native-mesh-'));
try{
  const fixture=path.join(temporary,'source-mesh.json'),binary=path.join(temporary,'native-mesh');
  await writeFile(fixture,JSON.stringify({notes,cases}));
  const sources=['PortraitRhythmNativeState.swift','PortraitRhythmMetalTypes.swift','PortraitRhythmTrackProjection.swift','PortraitRhythmNativeGeometry.swift'].map(file=>path.join(root,'TuneTown/Native',file));
  sources.push(path.join(root,'tests/rhythm/native-mesh.swift'));
  const options={encoding:'utf8',windowsHide:true,stdio:['ignore','pipe','pipe']};
  if(process.platform==='win32'){
    const distro=process.env.RHYTHM_WSL_DISTRO||'Ubuntu';
    const wsl=args=>execFileSync('wsl.exe',['--distribution',distro,'--exec',...args],options);
    const unix=file=>wsl(['wslpath','-a','-u',file]).trim();
    const compiler=process.env.RHYTHM_SWIFTC||wsl(['bash','-lc','command -v swiftc']).trim();
    wsl([compiler,'-swift-version','5',...sources.map(unix),'-o',unix(binary)]);
    process.stdout.write(wsl([unix(binary),unix(fixture),unix(native)]));
  }else{
    execFileSync(process.env.RHYTHM_SWIFTC||'swiftc',['-swift-version','5',...sources,'-o',binary],options);
    process.stdout.write(execFileSync(binary,[fixture,native],options));
  }
}catch(error){
  process.stderr.write(String(error.stderr||error.message).split('\n\n')[0]+'\n');
  process.exitCode=1;
}
finally{
  if(path.dirname(temporary)!==path.resolve(os.tmpdir())||!path.basename(temporary).startsWith('tunetown-native-mesh-'))throw new Error('Unsafe temporary cleanup path');
  await rm(temporary,{recursive:true,force:true});
}
