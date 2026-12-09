import {execFileSync} from 'node:child_process';
import {mkdtemp,readFile,writeFile,rm} from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {NativeTrack} from '../TuneTown/Resources/RhythmReference/native-track.mjs';

const root=path.resolve(fileURLToPath(new URL('..',import.meta.url)));
const readJSON=async key=>JSON.parse(await readFile(path.join(root,'TuneTown/Resources/RhythmReference',key),'utf8'));
const {track:config}=await readJSON('assets/visuals/rules.json');
const {camera}=await readJSON('assets/visuals/effects/scene.json');
const cases=[];
for(const [width,height,laneCount] of [[390,844,4],[430,932,4],[768,1024,4],[390,844,3]]){
  const track=new NativeTrack(config,camera,width,height,laneCount);
  const progressValues=[-.1,0,.05,.125,.25,.5,track.perfectProgress,.9,1,1.1];
  const samples=progressValues.map(progress=>({progress,sample:track.sample(progress)}));
  const points=[];
  for(const progress of progressValues)for(const lane of [null,-.5,0,(laneCount-1)/2,laneCount-1,laneCount-.5])for(const up of [0,.15]){
    const across=up===0?0:track.laneWidth*.1;
    const world=track.point(progress,lane??track.centerLane,across,up),screen=track.project(world);
    const matrix=track.vp,clip=[matrix[0]*world.x,matrix[5]*world.y,matrix[10]*world.z+matrix[14],world.z+10];
    // OpenGL source depth [-w,w] -> Metal [0,w], preserving authored camera.
    clip[2]=(clip[2]+clip[3])/2;
    const [startY,startZ,deltaY,deltaZ]=track.fadeUniform();
    const fade=1-Math.max(0,Math.min(1,Math.max((world.y-startY)/deltaY,(world.z-startZ)/deltaZ)));
    points.push({progress,lane,across,up,world:[world.x,world.y,world.z],clip,screen:[screen.x,screen.y],fade});
  }
  cases.push({width,height,laneCount,scalars:{fullWidth:track.fullWidth,laneWidth:track.laneWidth,length:track.length,
    perfectProgress:track.perfectProgress,centerLane:track.centerLane,timeToPerfect:config.timeToPerfect},samples,points,
    timings:[[-3,1],[0,0],[5,4],[100,99.5]].map(([songTime,noteTime])=>({songTime,noteTime,progress:track.progress(songTime,noteTime)}))});
}

const temporary=await mkdtemp(path.join(os.tmpdir(),'tunetown-native-geometry-'));
try{
  const fixture=path.join(temporary,'source-fixture.json'),binary=path.join(temporary,'native-geometry');
  await writeFile(fixture,JSON.stringify({config,camera,cases}));
  const sources=['TuneTown/Native/PortraitRhythmMetalTypes.swift','TuneTown/Native/PortraitRhythmTrackProjection.swift','tests/rhythm/native-geometry.swift'].map(key=>path.join(root,key));
  const options={encoding:'utf8',windowsHide:true,stdio:['ignore','pipe','pipe']};
  if(process.platform==='win32'){
    const distro=process.env.RHYTHM_WSL_DISTRO||'Ubuntu';
    const wsl=(args,extra={})=>execFileSync('wsl.exe',['--distribution',distro,'--exec',...args],{...options,...extra});
    const unix=file=>wsl(['wslpath','-a','-u',file]).trim();
    const compiler=process.env.RHYTHM_SWIFTC||wsl(['bash','-lc','command -v swiftc']).trim();
    if(!compiler)throw new Error('Swift compiler not found in WSL; set RHYTHM_SWIFTC.');
    wsl([compiler,'-swift-version','5',...sources.map(unix),'-o',unix(binary)]);
    process.stdout.write(wsl([unix(binary),unix(fixture)]));
  }else{
    execFileSync(process.env.RHYTHM_SWIFTC||'swiftc',['-swift-version','5',...sources,'-o',binary],options);
    process.stdout.write(execFileSync(binary,[fixture],options));
  }
}catch(error){
  if(error.stderr)process.stderr.write(error.stderr);
  if(error.stdout)process.stderr.write(error.stdout);
  throw error;
}finally{
  if(path.dirname(temporary)!==path.resolve(os.tmpdir())||!path.basename(temporary).startsWith('tunetown-native-geometry-'))throw new Error('Unsafe temporary cleanup path');
  await rm(temporary,{recursive:true,force:true});
}
