import http from 'node:http';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {readFile,stat} from 'node:fs/promises';
const root=path.resolve(fileURLToPath(new URL('..',import.meta.url)));
const runtime=path.join(root,'TuneTown','Resources','RhythmReference');
const types={'.html':'text/html','.js':'text/javascript','.mjs':'text/javascript','.json':'application/json','.png':'image/png','.webp':'image/webp','.css':'text/css'};
http.createServer(async(req,res)=>{
  try{
    const pathname=decodeURIComponent(new URL(req.url,'http://localhost').pathname);
    const inRepository=pathname.startsWith('/tests/')||pathname.startsWith('/TuneTown/Resources/RhythmReference/');
    const target=inRepository?path.resolve(root,'.'+pathname):path.resolve(runtime,'.'+(pathname==='/'?'/index.html':pathname));
    if(!target.startsWith(root+path.sep)||!(await stat(target)).isFile())throw new Error('Not found');
    const data=await readFile(target);res.writeHead(200,{'Content-Type':types[path.extname(target)]||'application/octet-stream','Cache-Control':'no-store'});res.end(data);
  }catch{res.writeHead(404);res.end('Not found');}
}).listen(4174,'127.0.0.1',()=>console.log('Local: http://127.0.0.1:4174/'));
