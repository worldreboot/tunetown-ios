import test from 'node:test';
import assert from 'node:assert/strict';
import {installPortraitRhythmAssets} from '../../scripts/rhythm-assets.mjs';

function environment(baseURI='file:///app/RhythmReference/index.html'){
  return {document:{baseURI},Response,atob};
}
const entries={
  'assets/rules.json':{type:'application/json',encoding:'text',data:'{"lanes":4}'},
  'assets/note.png':{type:'image/png',encoding:'base64',data:'AAECAw=='},
};
test('bundled JSON and GPU textures load without a file-origin network request',async()=>{
  const host=environment();installPortraitRhythmAssets(entries,host);
  const response=await host.fetch('assets/rules.json');
  assert.deepEqual(await response.json(),{lanes:4});
  assert.equal(response.headers.get('Content-Type'),'application/json');
  assert.equal(host.TuneTownAssets.resolve('assets/note.png'),'data:image/png;base64,AAECAw==');
  assert.deepEqual([...new Uint8Array(await(await host.fetch('assets/note.png')).arrayBuffer())],[0,1,2,3]);
});
test('offline asset access is confined to the bundle and rejects writes',async()=>{
  const host=environment();installPortraitRhythmAssets(entries,host);
  for(const url of ['https://example.com/assets/rules.json','../assets/rules.json','file:///app/PortraitRhythmRuntime2/assets/rules.json','assets/missing.json'])await assert.rejects(host.fetch(url),/Unbundled/);
  await assert.rejects(host.fetch('assets/rules.json',{method:'POST'}),/read-only/);
  assert.throws(()=>host.TuneTownAssets.resolve('assets/rules.json'),/binary/);
});
test('the same asset resolver supports local browser QA with an HTTP base',async()=>{
  const host=environment('http://127.0.0.1:4174/index.html');installPortraitRhythmAssets(entries,host);
  assert.deepEqual(await(await host.fetch('http://127.0.0.1:4174/assets/rules.json')).json(),{lanes:4});
});
