import {execFileSync} from 'node:child_process';
import {mkdtemp,rm} from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const root=path.resolve(fileURLToPath(new URL('..',import.meta.url)));
const temporary=await mkdtemp(path.join(os.tmpdir(),'tunetown-native-scene-'));
const sources=['PortraitRhythmNativeState.swift','PortraitRhythmMetalTypes.swift','PortraitRhythmTrackProjection.swift','PortraitRhythmNativeGeometry.swift'].map(file=>path.join(root,'TuneTown/Native',file));
sources.push(path.join(root,'tests/rhythm/native-scene.swift'));
const binary=path.join(temporary,'native-scene'),assets=path.join(root,'TuneTown/Resources/RhythmNative');
const options={encoding:'utf8',windowsHide:true,stdio:['ignore','pipe','pipe']};
try{
  if(process.platform==='win32'){
    const distro=process.env.RHYTHM_WSL_DISTRO||'Ubuntu';
    const wsl=args=>execFileSync('wsl.exe',['--distribution',distro,'--exec',...args],options);
    const unix=file=>wsl(['wslpath','-a','-u',file]).trim();
    const compiler=process.env.RHYTHM_SWIFTC||wsl(['bash','-lc','command -v swiftc']).trim();
    if(!compiler)throw new Error('Swift compiler not found in WSL; set RHYTHM_SWIFTC.');
    wsl([compiler,'-swift-version','5',...sources.map(unix),'-o',unix(binary)]);
    process.stdout.write(wsl([unix(binary),unix(assets)]));
  }else{
    execFileSync(process.env.RHYTHM_SWIFTC||'swiftc',['-swift-version','5',...sources,'-o',binary],options);
    process.stdout.write(execFileSync(binary,[assets],options));
  }
}catch(error){
  if(error.stderr)process.stderr.write(error.stderr);
  if(error.stdout)process.stderr.write(error.stdout);
  throw error;
}finally{
  if(path.dirname(temporary)!==path.resolve(os.tmpdir())||!path.basename(temporary).startsWith('tunetown-native-scene-'))throw new Error('Unsafe temporary cleanup path');
  await rm(temporary,{recursive:true,force:true});
}
