export class OriginalAudioEffects {
  constructor(){this.buffers=new Map();this.sources=new Set();}
  async load(context,destination){
    if(this.loading)return this.loading;
    this.context=context;this.destination=destination;
    this.loading=(async()=>{
      this.manifest=await(await fetch('assets/visuals/sfx/manifest.json')).json();
      await Promise.all(Object.values(this.manifest).flatMap(e=>e.clips).map(async url=>{const bytes=await(await fetch(url)).arrayBuffer();this.buffers.set(url,await context.decodeAudioData(bytes));}));
    })();return this.loading;
  }
  play(name,index=0){
    const entry=this.manifest?.[name],url=entry?.clips[Math.min(index,entry.clips.length-1)],buffer=this.buffers.get(url);if(!buffer)return;
    const source=this.context.createBufferSource();source.buffer=buffer;source.connect(this.destination);this.sources.add(source);source.onended=()=>{source.disconnect();this.sources.delete(source);};source.start();return source;
  }
  stop(){for(const s of this.sources){try{s.stop();}catch{}}this.sources.clear();}
}
