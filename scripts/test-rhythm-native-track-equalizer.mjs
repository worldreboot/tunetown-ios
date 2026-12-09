import {execFileSync} from 'node:child_process';
import {mkdtemp,readFile,writeFile,rm} from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {NativeTrack} from '../TuneTown/Resources/RhythmReference/native-track.mjs';
import {buildTrackEQMesh,trackEQLocalFade,trackEQIntensity} from '../TuneTown/Resources/RhythmReference/native-track-equalizer.mjs';
import {visualizerEQ} from '../TuneTown/Resources/RhythmReference/original-visualizer.mjs';

const root=path.resolve(fileURLToPath(new URL('..',import.meta.url)));
const json=async key=>JSON.parse(await readFile(path.join(root,'TuneTown/Resources/RhythmReference/assets/visuals',key),'utf8'));
const [rules,scene,manifest,visualizer]=await Promise.all(['rules.json','effects/scene.json','track-equalizer/manifest.json','visualizer/scene.json'].map(json));
const cases=[];
for(const [width,height] of [[390,844],[430,932],[768,1024]])for(const mode of [0,1,2]){
  const track=new NativeTrack(rules.track,scene.camera,width,height,4);
  const samples=Array.from({length:32},(_,i)=>mode===0?0:mode===1?.4:(i%5)/4);
  const startColor=[.1,.2,.3,1],endColor=[.7,.4,.9,1],fraction=[0,.75,1][mode];
  const mesh=buildTrackEQMesh(track,manifest,samples,startColor,endColor),fade=trackEQLocalFade(track,fraction,manifest.constants);
  const vertices=mesh.indices.map(i=>{
    const [x,y,z]=mesh.vertices[i],w=z+10,c=[...mesh.colors[i]];
    c[3]*=1-Math.min(1,Math.max(0,Math.max((y-fade[0])/fade[2],(z-fade[1])/fade[3])));
    return [track.vp[0]*x,track.vp[5]*y,(track.vp[10]*z+track.vp[14]+w)/2,w,...mesh.uv[i],...c];
  });
  cases.push({width,height,samples,startColor,endColor,fraction,vertices});
}
const events=[{time:1,index:0},{time:1.2,index:1},{time:2.5,index:2},{time:2.7,index:-1}];
const transitions=[.5,1,1.1,1.2,1.45,1.7,2.5,2.6,2.7,2.85,3.3].map(time=>({time,...trackEQIntensity(time,{difficultyId:5},rules,events,manifest.definition)}));
const meters=[Array(8).fill(0),Array(8).fill(-1),[-.5,0,.2,.3,.6,.8,1,1.2]].map(input=>({input,expected:visualizerEQ(visualizer,{meters8:input}).samples32}));
const temporary=await mkdtemp(path.join(os.tmpdir(),'tunetown-track-equalizer-'));
try{
  const fixture=path.join(temporary,'source.json'),binary=path.join(temporary,'native-track-equalizer'),native=path.join(root,'TuneTown/Resources/RhythmNative');
  await writeFile(fixture,JSON.stringify({config:rules.track,camera:scene.camera,cases,transitions,meters}));
  const sources=['PortraitRhythmMetalTypes.swift','PortraitRhythmTrackProjection.swift','PortraitRhythmMetalTrackEqualizer.swift'].map(file=>path.join(root,'TuneTown/Native',file));
  sources.push(path.join(root,'tests/rhythm/native-track-equalizer.swift'));
  const options={encoding:'utf8',windowsHide:true,stdio:['ignore','pipe','pipe']};
  if(process.platform==='win32'){
    const wsl=args=>execFileSync('wsl.exe',['--distribution',process.env.RHYTHM_WSL_DISTRO||'Ubuntu','--exec',...args],options);
    const unix=file=>wsl(['wslpath','-a','-u',file]).trim();
    const compiler=process.env.RHYTHM_SWIFTC||wsl(['bash','-lc','command -v swiftc']).trim();
    wsl([compiler,'-swift-version','5',...sources.map(unix),'-o',unix(binary)]);
    process.stdout.write(wsl([unix(binary),unix(fixture),unix(native)]));
  }else{
    execFileSync(process.env.RHYTHM_SWIFTC||'swiftc',['-swift-version','5',...sources,'-o',binary],options);
    process.stdout.write(execFileSync(binary,[fixture,native],options));
  }
}catch(error){process.stderr.write(String(error.stderr||error.message).split('\n\n')[0]+'\n');process.exitCode=1;}
finally{
  if(path.dirname(temporary)!==path.resolve(os.tmpdir())||!path.basename(temporary).startsWith('tunetown-track-equalizer-'))throw new Error('Unsafe temporary cleanup path');
  await rm(temporary,{recursive:true,force:true});
}
