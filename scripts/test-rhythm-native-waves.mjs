import {execFileSync} from 'node:child_process';
import {mkdtemp,readFile,writeFile,rm} from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import assert from 'node:assert/strict';
import {fileURLToPath} from 'node:url';
import {NativeDeviceVFX} from '../TuneTown/Resources/RhythmReference/native-device-vfx.mjs';
import {multiply} from '../TuneTown/Resources/RhythmReference/original-effects.mjs';

const root=path.resolve(fileURLToPath(new URL('..',import.meta.url)));
const source=path.join(root,'TuneTown/Resources/RhythmReference');
const native=path.join(root,'TuneTown/Resources/RhythmNative');
const readJSON=async key=>JSON.parse(await readFile(path.join(source,key),'utf8'));
const [scene,rules]=await Promise.all(['assets/visuals/device-vfx/scene.json','assets/visuals/rules.json'].map(readJSON));
const device=new NativeDeviceVFX(scene),cases=[];
for(const [width,height,time] of [[390,844,0],[430,932,1.5],[768,1024,17.25]]){
  const command=device.commands(time,{width,height,chart:{id:'native-waves',difficultyId:5,backgroundGradient:rules.background.defaultGradient},rules,engine:{streakEvents:[]}}).find(c=>c.node===439);
  assert.ok(command,'The source default device profile must render PolygonOcean.');
  const matrix=multiply(command.vp,command.objectToWorld),material=command.material;
  const vertices=command.indices.map(i=>{
    const p=[...command.vertices[i],1];
    const clip=Array.from({length:4},(_,r)=>p.reduce((sum,v,c)=>sum+matrix[c*4+r]*v,0));
    clip[2]=(clip[2]+clip[3])/2;
    return {clip,original:p,uv:command.uv[i],neighbors:[...command.uv1[i],...command.uv2[i]]};
  });
  cases.push({width,height,time,vertices,uniforms:{objectToWorld:Array.from(command.objectToWorld),worldToObject:Array.from(command.worldToObject),
    material:[time,material.floats._Frequency,material.floats._Amplitude,material.floats._FresnelPower],scroll:material.colors._ScrollSpeed,
    fresnel:material.colors._FresnelColor,albedo:material.colors._Albedo,camera:[...command.cameraPos,1]}});
}

// A literal source-equation comparison guards the runtime MSL transcription.
// It is deliberately separate from Apple GPU compilation/visual validation.
const glsl=await readFile(path.join(source,'assets/visuals/device-vfx/shader-a518e8697b5c.vert'),'utf8');
const swift=await readFile(path.join(root,'TuneTown/Native/PortraitRhythmMetalWaves.swift'),'utf8');
const start='u_xlat0.x = float(0.0);';
let expected=glsl.slice(glsl.indexOf(start),glsl.lastIndexOf('return;')+'return;'.length)
  .replaceAll('vs_TEXCOORD0.xyz','result.normal.xyz').replaceAll('vs_TEXCOORD1.xyz','result.color.xyz').replaceAll('return;','return result;');
for(const [a,b] of [['vec2','float2'],['vec3','float3'],['vec4','float4'],['inversesqrt','rsqrt']])expected=expected.replaceAll(a,b);
const actual=swift.slice(swift.indexOf(start),swift.indexOf('return result;',swift.indexOf(start))+'return result;'.length);
assert.equal(actual.replaceAll(/\s/g,''),expected.replaceAll(/\s/g,''),'All three original simplex-noise equations must survive the MSL translation.');

const temporary=await mkdtemp(path.join(os.tmpdir(),'tunetown-native-waves-'));
try{
  const fixture=path.join(temporary,'waves.json'),binary=path.join(temporary,'native-waves');
  await writeFile(fixture,JSON.stringify({cases}));
  const sources=['TuneTown/Native/PortraitRhythmMetalTypes.swift','TuneTown/Native/PortraitRhythmMetalWaves.swift','tests/rhythm/native-waves.swift'].map(key=>path.join(root,key));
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
  console.log('Original shader22 simplex-noise statement parity passed; Apple GPU execution remains a device check.');
}catch(error){if(error.stderr)process.stderr.write(error.stderr);throw error;}
finally{
  if(path.dirname(temporary)!==path.resolve(os.tmpdir())||!path.basename(temporary).startsWith('tunetown-native-waves-'))throw new Error('Unsafe cleanup path');
  await rm(temporary,{recursive:true,force:true});
}
