// Browser adapter only: Wwise's authored eight RTPC filter responses are not in
// the configured meter settings. The downstream gain normalization/curve are native.
export class VisualizerAudio{
  constructor(context){this.context=context;this.node=context.createAnalyser();this.node.fftSize=2048;this.node.smoothingTimeConstant=0;this.data=new Float32Array(this.node.frequencyBinCount);}
  sample(){
    this.node.getFloatFrequencyData(this.data);
    const bin=this.context.sampleRate/this.node.fftSize,low=40,high=Math.min(16000,this.context.sampleRate/2);
    const gainsDB=Array.from({length:8},(_,i)=>{
      const a=Math.max(1,Math.floor(low*(high/low)**(i/8)/bin)),b=Math.min(this.data.length,Math.ceil(low*(high/low)**((i+1)/8)/bin));
      let power=0;for(let j=a;j<b;j++)power+=10**(this.data[j]/10);
      return Math.max(-96,10*Math.log10(power/Math.max(1,b-a)||1e-10));
    });return {gainsDB};
  }
}
