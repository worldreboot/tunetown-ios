import {readFile,writeFile,readdir,mkdir,copyFile,unlink} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import {spawn} from 'node:child_process';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {NativeTrack} from '../TuneTown/Resources/RhythmReference/native-track.mjs';

export const projectRoot=path.resolve(fileURLToPath(new URL('..',import.meta.url)));
export const sourceRoot=path.join(projectRoot,'TuneTown','Resources','RhythmReference');
export const nativeRoot=path.join(projectRoot,'TuneTown','Resources','RhythmNative');
const generatorFiles=['scripts/build-rhythm-native.mjs','scripts/convert-rhythm-textures.py'];
const nativeExtensions=new Set(['.png','.rgba','.json','.wav','.ttf']);
const sourceExtensions=new Set(['.png','.json','.wav','.ttf','.webp']);
const hash=bytes=>createHash('sha256').update(bytes).digest('hex');
const slash=value=>value.replaceAll('\\','/');

export async function filesIn(directory){
  const result=[];
  for(const entry of (await readdir(directory,{withFileTypes:true})).sort((a,b)=>a.name.localeCompare(b.name,'en'))){
    const file=path.join(directory,entry.name);
    if(entry.isDirectory())result.push(...await filesIn(file));
    else if(entry.isFile())result.push(file);
    else throw new Error(`Unexpected non-file resource: ${file}`);
  }
  return result;
}

/** The native renderer selects Metal programs by original shader identity.
 * Keep material state/IDs; remove browser program file references. */
export function nativeJSON(value){
  if(typeof value==='string'){
    if(/\.(vert|frag|ogg)$/i.test(value))return undefined;
    return value.replace(/\.webp$/i,'.png');
  }
  if(Array.isArray(value))return value.map(nativeJSON).filter(v=>v!==undefined);
  if(value&&typeof value==='object')return Object.fromEntries(Object.entries(value)
    .filter(([key])=>key!=='webglPatch').map(([key,v])=>[key,nativeJSON(v)]).filter(([,v])=>v!==undefined));
  return value;
}

function nativeJSONString(value){
  // JSON.stringify otherwise changes -0 to 0 in original mesh normals.
  const negativeZero='__RHYTHM_NATIVE_NEGATIVE_ZERO__';
  const text=JSON.stringify(value,(key,v)=>Object.is(v,-0)?negativeZero:v);
  return text.replaceAll(JSON.stringify(negativeZero),'-0')+'\n';
}

function safeOutput(key){
  const result=path.resolve(nativeRoot,key);
  if(!result.startsWith(nativeRoot+path.sep))throw new Error('Native resource escaped output directory: '+key);
  return result;
}

async function fingerprints(){
  const sources={},files=[];
  for(const file of await filesIn(path.join(sourceRoot,'assets'))){
    if(!sourceExtensions.has(path.extname(file)))continue;
    const key=slash(path.relative(sourceRoot,file)),bytes=await readFile(file);
    sources[key]=hash(bytes);files.push({file,key,bytes,output:key.replace(/\.webp$/i,'.png')});
  }
  // Touch geometry comes from the same configured spline/camera as the Metal
  // track, independently checked against the four-lane reference below.
  const rules=JSON.parse(await readFile(path.join(sourceRoot,'assets/visuals/rules.json')));
  const scene=JSON.parse(await readFile(path.join(sourceRoot,'assets/visuals/effects/scene.json')));
  const reference=new NativeTrack(rules.track,scene.camera,390,844,4);
  const layout={perfectWidthFraction:reference.screen(reference.perfectProgress).width/390};
  if(!(layout.perfectWidthFraction>.5&&layout.perfectWidthFraction<=1))throw new Error('Invalid projected Perfect width');
  const generators=Object.fromEntries(await Promise.all(generatorFiles.map(async file=>[file,hash(await readFile(path.join(projectRoot,file)))])));
  return {sources,files,layout,generators};
}

async function convertTextures(pairs){
  if(!pairs.length)return {pillowVersion:null,textures:{}};
  const python=process.env.RHYTHM_PYTHON||(process.platform==='win32'?'python':'python3');
  return await new Promise((resolve,reject)=>{
    const child=spawn(python,[path.join(projectRoot,'scripts/convert-rhythm-textures.py')],{stdio:['pipe','pipe','pipe'],windowsHide:true});
    let output='',errors='';child.stdout.on('data',chunk=>output+=chunk);child.stderr.on('data',chunk=>errors+=chunk);
    child.on('error',error=>reject(new Error(`Native texture conversion needs Python 3 and Pillow (RHYTHM_PYTHON can select it): ${error.message}`)));
    child.on('close',code=>{if(code!==0)reject(new Error(errors||`Texture converter exited ${code}`));else{try{resolve(JSON.parse(output));}catch(error){reject(error);}}});
    child.stdin.end(JSON.stringify(pairs));
  });
}

export async function buildNative({check=false}={}){
  const input=await fingerprints(),manifestPath=path.join(nativeRoot,'native-manifest.json');
  if(check){
    const manifest=JSON.parse(await readFile(manifestPath,'utf8'));
    if(JSON.stringify(manifest.sources)!==JSON.stringify(input.sources)||JSON.stringify(manifest.generators)!==JSON.stringify(input.generators))
      throw new Error('Native assets are stale; run npm run build:rhythm:native.');
    const actual=(await filesIn(nativeRoot)).map(file=>slash(path.relative(nativeRoot,file))).sort();
    const expected=[...Object.keys(manifest.files),'native-manifest.json'].sort();
    if(JSON.stringify(actual)!==JSON.stringify(expected))throw new Error('Unexpected or missing native resource files.');
    for(const [key,entry] of Object.entries(manifest.files)){
      if(!nativeExtensions.has(path.extname(key)))throw new Error('Non-native resource in package: '+key);
      const bytes=await readFile(safeOutput(key));
      if(hash(bytes)!==entry.sha256||bytes.length!==entry.bytes)throw new Error('Native resource changed: '+key);
    }
    if(JSON.stringify(JSON.parse(await readFile(safeOutput('native-layout.json'))))!==JSON.stringify(input.layout))throw new Error('Native touch geometry is stale.');
    return manifest;
  }
  const textureKeys=input.files.filter(item=>/\.(webp|png)$/i.test(item.key)).map(item=>item.output);
  const outputKeys=[...input.files.map(item=>item.output),...textureKeys.map(key=>key.replace(/\.png$/i,'.rgba')),'native-layout.json','texture-bytes.json'];
  if(new Set(outputKeys.map(key=>key.toLowerCase())).size!==outputKeys.length)throw new Error('Converted native resource filename collision.');
  await mkdir(nativeRoot,{recursive:true});
  const conversions=[];
  for(const item of input.files){
    const destination=safeOutput(item.output);await mkdir(path.dirname(destination),{recursive:true});
    if(item.key.endsWith('.json')){
      if(item.bytes.includes('__RHYTHM_NATIVE_NEGATIVE_ZERO__'))throw new Error('Reserved native conversion token in source JSON.');
      await writeFile(destination,nativeJSONString(nativeJSON(JSON.parse(item.bytes))));
    }
    else if(!item.key.endsWith('.webp'))await copyFile(item.file,destination);
    if(/\.(webp|png)$/i.test(item.key))conversions.push({key:item.output,source:item.file,destination,
      rawDestination:safeOutput(item.output.replace(/\.png$/i,'.rgba')),convert:item.key.endsWith('.webp')});
  }
  const conversion=await convertTextures(conversions);
  await writeFile(safeOutput('native-layout.json'),JSON.stringify(input.layout,null,2)+'\n');
  const textures=Object.fromEntries(textureKeys.sort().map(key=>{
    const texture=conversion.textures[key];
    return [key,{path:key.replace(/\.png$/i,'.rgba'),width:texture.width,height:texture.height,
      bytesPerRow:texture.width*4,sha256:texture.rawSHA256}];
  }));
  await writeFile(safeOutput('texture-bytes.json'),JSON.stringify({version:1,format:'rgba8Unorm',alpha:'straight',origin:'bottomLeft',textures},null,2)+'\n');
  const files={};
  for(const key of outputKeys.sort()){
    const bytes=await readFile(safeOutput(key));
    files[key]={sha256:hash(bytes),bytes:bytes.length,...(conversion.textures[key]||{}),
      ...(key.endsWith('.png')&&input.sources[key.replace(/\.png$/i,'.webp')] ? {convertedFromWebP:true}:{})};
  }
  const manifest={version:1,description:'Native Metal runtime resources; original decoded texture pixels preserved without premultiplication or color conversion.',
    conversion:{format:'PNG inspection copies + straight RGBA8 bottom-left runtime bytes',pillowVersion:conversion.pillowVersion},generators:input.generators,sources:input.sources,files};
  await writeFile(manifestPath,JSON.stringify(manifest,null,2)+'\n');
  // This directory is generated. Remove only stale individual files after
  // verifying their absolute paths remain within the named native output.
  const expected=new Set([...outputKeys,'native-manifest.json']);
  for(const file of await filesIn(nativeRoot)){
    const key=slash(path.relative(nativeRoot,file));if(!expected.has(key))await unlink(safeOutput(key));
  }
  return manifest;
}

if(process.argv[1]&&path.resolve(process.argv[1])===fileURLToPath(import.meta.url)){
  const check=process.argv.includes('--check'),manifest=await buildNative({check});
  const total=Object.values(manifest.files).reduce((n,f)=>n+f.bytes,0);
  console.log(`${check?'Verified':'Built'} native Metal resources: ${Object.keys(manifest.files).length} files, ${(total/1024/1024).toFixed(1)} MiB. No browser payload.`);
}
