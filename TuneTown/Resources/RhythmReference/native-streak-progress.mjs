// StreakMilestoneView.UpdateStreakProgress and serialized view106061.
// A milestone advances the old ring to its end before wrapping to the new fill.
export class NativeStreakProgress{
  constructor(){this.reset();}
  reset(){this.current=0;this.tier=-1;this.state=0;this.last=null;}
  update(target,tier,full,time,animated=true){
    const dt=this.last===null?0:Math.max(0,time-this.last);this.last=time;
    if(tier!==this.tier){this.state=tier>this.tier?1:2;this.tier=tier;}
    if(full)this.current=1;
    if(!animated){this.current=target;this.state=0;return this.current;}
    const goal=this.state===1?1:this.state===2?0:full?1:target;
    const speed=this.state===1?1:this.state===2?2:.5,sign=goal>=this.current?1:-1;
    // Preserve the configured float value 0.019999999552965164.
    if(Math.abs(this.current-target)>.019999999552965164){const next=this.current+sign*speed*dt;if((goal-next>=0?1:-1)!==sign){this.current=this.state===1?0:goal;this.state=0;}else this.current=next;}
    return Math.max(0,Math.min(1,this.current));
  }
}
