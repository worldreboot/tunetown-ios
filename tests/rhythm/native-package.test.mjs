import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import path from 'node:path';
import {createHash} from 'node:crypto';
import {buildNative,filesIn,nativeRoot,sourceRoot,projectRoot} from '../../scripts/build-rhythm-native.mjs';
import {NativeTrack} from '../../TuneTown/Resources/RhythmReference/native-track.mjs';

const readJSON=async(root,key)=>JSON.parse(await readFile(path.join(root,key),'utf8'));
const manifest=await readJSON(nativeRoot,'native-manifest.json');
const strings=value=>typeof value==='string'?[value]:Array.isArray(value)?value.flatMap(strings):value&&typeof value==='object'?Object.values(value).flatMap(strings):[];

test('native resource inventory is current and contains no browser or web shader payload',async()=>{
  const verified=await buildNative({check:true});
  assert.equal(verified.version,1);
  const files=await filesIn(nativeRoot);
  assert.ok(files.length>100);
  const extensions=new Set(files.map(file=>path.extname(file)));
  assert.deepEqual(extensions,new Set(['.png','.rgba','.json','.wav','.ttf']));
  assert.equal(Object.keys(manifest.files).filter(file=>file.endsWith('.wav')).length,12);
});

test('converted source textures keep their verified dimensions and RGBA pixel fingerprints',async()=>{
  const converted=Object.entries(manifest.files).filter(([key,entry])=>key.endsWith('.png')&&entry.convertedFromWebP);
  assert.equal(converted.length,73);
  for(const [key,entry] of converted){
    assert.match(entry.rgbaSHA256,/^[a-f0-9]{64}$/);
    assert.ok(manifest.sources[key.replace(/\.png$/,'.webp')]);
    const png=await readFile(path.join(nativeRoot,key));
    assert.equal(png.subarray(0,8).toString('hex'),'89504e470d0a1a0a');
    assert.equal(png.readUInt32BE(16),entry.width,key);
    assert.equal(png.readUInt32BE(20),entry.height,key);
    assert.equal(png[24],8,'8-bit texture channel depth');
    assert.equal(png[25],6,'RGBA: retain source transparency rather than a flattened backdrop');
  }
});

test('Metal texture bytes preserve straight alpha and source bottom-left origin without runtime decoding',async()=>{
  const table=await readJSON(nativeRoot,'texture-bytes.json');
  assert.equal(table.format,'rgba8Unorm');assert.equal(table.alpha,'straight');assert.equal(table.origin,'bottomLeft');
  assert.equal(Object.keys(table.textures).length,103);
  let straightAlphaPixels=0;
  for(const [png,texture] of Object.entries(table.textures)){
    const raw=await readFile(path.join(nativeRoot,texture.path));
    assert.equal(texture.bytesPerRow,texture.width*4,png);
    assert.equal(raw.length,texture.bytesPerRow*texture.height,png);
    assert.equal(createHash('sha256').update(raw).digest('hex'),texture.sha256,png);
    const topDown=Buffer.alloc(raw.length);
    for(let row=0;row<texture.height;row++)raw.copy(topDown,(texture.height-row-1)*texture.bytesPerRow,row*texture.bytesPerRow,(row+1)*texture.bytesPerRow);
    assert.equal(createHash('sha256').update(topDown).digest('hex'),manifest.files[png].rgbaSHA256,`${png} source orientation/pixels`);
    for(let p=0;p<raw.length;p+=4)if(raw[p+3]>0&&raw[p+3]<255&&Math.max(raw[p],raw[p+1],raw[p+2])>raw[p+3])straightAlphaPixels++;
  }
  assert.ok(straightAlphaPixels>1000,'faint effect color must not be reduced by premultiplication');
});

test('native JSON texture, glyph and sound references resolve inside its own bundle',async()=>{
  const known=new Set(Object.keys(manifest.files));
  let references=0;
  for(const key of known){
    if(!key.endsWith('.json'))continue;
    for(const value of strings(await readJSON(nativeRoot,key))){
      if(!/^assets\/.+\.(png|rgba|json|wav|ttf)$/i.test(value))continue;
      assert.ok(known.has(value),`${key} refers to missing ${value}`);references++;
    }
    assert.ok(!strings(await readJSON(nativeRoot,key)).some(value=>/^assets\/.+\.(webp|vert|frag|ogg|js|mjs|html)$/i.test(value)),key);
  }
  assert.equal(references,221);
});

test('native conversion preserves source mesh topology and authored blend/order state',async()=>{
  const original=await readJSON(sourceRoot,'assets/visuals/manifest.json');
  const native=await readJSON(nativeRoot,'assets/visuals/manifest.json');
  assert.deepEqual(native.meshes,original.meshes);
  for(const name of ['effects','visualizer','device-vfx']){
    const source=await readJSON(sourceRoot,`assets/visuals/${name}/scene.json`);
    const output=await readJSON(nativeRoot,`assets/visuals/${name}/scene.json`);
    for(const [key,material] of Object.entries(source.materials)){
      for(const field of ['shader','renderQueue','shaderTags','blendState','renderState'])assert.deepEqual(output.materials[key][field],material[field],`${name}/${key}/${field}`);
    }
  }
  const text=await readJSON(nativeRoot,'assets/visuals/perfect-text.json');
  assert.ok(Object.keys(text.glyphs).length>20);
  assert.ok(Object.hasOwn(manifest.files,text.atlas));
});

test('native touch width follows source projection at phone and tablet aspect ratios',async()=>{
  const rules=await readJSON(nativeRoot,'assets/visuals/rules.json');
  const scene=await readJSON(nativeRoot,'assets/visuals/effects/scene.json');
  const layout=await readJSON(nativeRoot,'native-layout.json');
  for(const [width,height] of [[390,844],[430,932],[768,1024]]){
    const track=new NativeTrack(rules.track,scene.camera,width,height,4);
    assert.ok(Math.abs(track.screen(track.perfectProgress).width/width-layout.perfectWidthFraction)<1e-12);
  }
});

test('both native build systems copy only RhythmNative and do not link WebKit explicitly',async()=>{
  const [project,swift,xtool]=await Promise.all(['project.yml','Package.swift','xtool.yml'].map(file=>readFile(path.join(projectRoot,file),'utf8')));
  assert.match(project,/- path: TuneTown\/Resources\/RhythmNative\s+type: folder\s+buildPhase: resources/);
  assert.doesNotMatch(project,/- path: TuneTown\/Resources\/RhythmReference/);
  assert.match(project,/"Resources\/RhythmReference\/\*\*"/);
  assert.match(swift,/"Resources\/RhythmReference"/);
  assert.match(swift,/"Resources\/RhythmNative"/);
  assert.doesNotMatch(swift,/linkedFramework\("WebKit"\)/);
  assert.doesNotMatch(project,/- WebKit/);
  assert.match(xtool,/- TuneTown\/Resources\/RhythmNative/);
  assert.doesNotMatch(xtool,/- TuneTown\/Resources\/RhythmReference/);
});
