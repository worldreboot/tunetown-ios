import {animationCurve as curveValue} from './native-animation.mjs';

export function multiply(a,b) {
  const m=new Float64Array(16);
  for(let c=0;c<4;c++)for(let r=0;r<4;r++)for(let k=0;k<4;k++)m[c*4+r]+=a[k*4+r]*b[c*4+k];
  return m;
}
export function compose(p,q,s) {
  const [x,y,z,w]=q,n=Math.hypot(...q)||1,xx=x/n,yy=y/n,zz=z/n,ww=w/n;
  return [ (1-2*(yy*yy+zz*zz))*s[0],2*(xx*yy+ww*zz)*s[0],2*(xx*zz-ww*yy)*s[0],0,
    2*(xx*yy-ww*zz)*s[1],(1-2*(xx*xx+zz*zz))*s[1],2*(yy*zz+ww*xx)*s[1],0,
    2*(xx*zz+ww*yy)*s[2],2*(yy*zz-ww*xx)*s[2],(1-2*(xx*xx+yy*yy))*s[2],0,...p,1];
}
const identity=()=>compose([0,0,0],[0,0,0,1],[1,1,1]);
const transform=(m,x,y,z=0)=>[m[0]*x+m[4]*y+m[8]*z+m[12],m[1]*x+m[5]*y+m[9]*z+m[13],m[2]*x+m[6]*y+m[10]*z+m[14]];
function flatten(root) {
  const nodes=[];
  function visit(n,path,parent){const id=nodes.length;nodes.push({...n,path,parent});for(const child of n.children)visit(child,path?path+'/'+child.name:child.name,id);}
  visit(root,'',-1);return nodes;
}
/** SpriteRendererColorLink.LateUpdate color blending.
 * The source skips writes when squared RGBA change is below 9.99999944e-11.
 * This seekable sampler copies each frame, so it can differ from that native
 * write cache by about 1e-5 per channel between updates.
 * A disabled source renderer still controls its visible quarter-sprite targets.
 */
export function applySpriteColorLinks(nodes) {
  const renderers=new Map(nodes.filter(n=>n.spriteRenderer).map(n=>[n.spriteRenderer,n]));
  for(const n of nodes){
    if(!n.visible)continue;
    for(const c of n.components||[]){
      if(c.class!=='SpriteRendererColorLink'||!c.data.m_Enabled)continue;
      const file=c.key.slice(0,c.key.lastIndexOf(':'));
      const source=renderers.get(file+':'+c.data.src.m_PathID);
      if(!source)continue;
      for(const ref of [...c.data.targets].reverse()){
        const target=renderers.get(file+':'+ref.m_PathID);
        if(!target)continue;
        target.enabled=source.color[3]>0;
        if(target.enabled)target.color=[...source.color];
      }
    }
  }
}
/** Unity SpriteRenderer flips reflect local geometry around its pivot. All
 * original sliced impact sprites have zero borders, so their native Size is
 * a stretched quad instead of the sprite's natural pixel bounds.
 */
export function impactSpriteGeometry(sprite,node) {
  const [w,h]=node.drawMode===1?node.spriteSize:sprite.size,[px,py]=sprite.pivot;
  const sx=node.flipX?-1:1,sy=node.flipY?-1:1;
  return {vertices:[[-w*px,-h*py,0],[w*(1-px),-h*py,0],[-w*px,h*(1-py),0],[w*(1-px),h*(1-py),0]].map(([x,y,z])=>[x*sx,y*sy,z]),
    uv:[[0,0],[1,0],[0,1],[1,1]],indices:[0,1,2,2,1,3]};
}
export class OriginalEffects {
  constructor(scene){if(scene)this.initialize(scene);}
  async load() {
    return this.initialize(await(await fetch('assets/visuals/effects/scene.json')).json());
  }
  initialize(scene){
    this.scene=scene;
    for(const impact of Object.values(this.scene.impacts)) {
      impact.nodes=flatten(impact.root);impact.clipData=this.scene.clips[impact.clip];
      impact.curves=[];impact.duration=0;
      for(const [name,property] of [['m_PositionCurves','position'],['m_ScaleCurves','scale'],['m_RotationCurves','rotation'],['m_EulerCurves','euler'],['m_FloatCurves','float']])
        for(const c of impact.clipData[name]||[]){const index=impact.nodes.findIndex(n=>n.path===c.path);if(index<0)continue;const keys=c.curve.m_Curve;if(!keys.length)continue;impact.duration=Math.max(impact.duration,keys.at(-1).time);impact.curves.push({...c,index,property,keys});}
      let parent=identity();
      for(const a of [...impact.ancestors].reverse()){
        if(['Logo','PortraitRhythmVisualizer'].includes(a.name))continue;
        parent=multiply(parent,compose(a.position,a.rotation,a.scale));
      }
      impact.parentMatrix=parent;
    }
    this.ready=true;return this;
  }
  commands(time,chart,rules,engine) {
    if(!this.ready)return [];
    const live=[];
    for(const event of chart.visualImpacts||[]) {
      if(event.time>time)break;
      for(const id of event.ids){const impact=this.scene.impacts[id];if(impact&&time-event.time<=impact.duration)live.push({impact,age:time-event.time});}
    }
    const draws=[];
    for(const {impact,age} of live) {
      const nodes=impact.nodes.map(n=>({...n,position:[...n.position],scale:[...n.scale],rotation:[...n.rotation],color:n.color?[...n.color]:[1,1,1,1]}));
      for(const c of impact.curves){const n=nodes[c.index];
        if(c.property==='float'){
          const value=curveValue(c.keys,age),attr=c.attribute;
          if(attr.startsWith('m_Color.'))n.color['rgba'.indexOf(attr.at(-1))]=value;
          else if(attr==='m_IsActive')n.active=value>=.5;
          else if(attr==='m_Enabled')n.enabled=value>=.5;
        }else{
          const v=(c.property==='rotation'?['x','y','z','w']:['x','y','z']).map(k=>curveValue(c.keys,age,k));
          if(c.property==='euler') {const [x,y,z]=v.map(a=>a*Math.PI/360);n.rotation=[Math.sin(x)*Math.cos(y)*Math.cos(z)+Math.cos(x)*Math.sin(y)*Math.sin(z),Math.cos(x)*Math.sin(y)*Math.cos(z)-Math.sin(x)*Math.cos(y)*Math.sin(z),Math.cos(x)*Math.cos(y)*Math.sin(z)-Math.sin(x)*Math.sin(y)*Math.cos(z),Math.cos(x)*Math.cos(y)*Math.cos(z)+Math.sin(x)*Math.sin(y)*Math.sin(z)];}
          else n[c.property]=v;
        }
      }
      for(const n of nodes){
        const parent=n.parent<0?impact.parentMatrix:nodes[n.parent].matrix;n.matrix=multiply(parent,compose(n.position,n.rotation,n.scale));n.visible=(n.parent<0||nodes[n.parent].visible)&&(n.parent<0||n.active);
      }
      applySpriteColorLinks(nodes);
      for(const n of nodes)if(n.sprite&&n.visible&&n.enabled&&n.color[3]>0)draws.push(n);
    }
    return draws.sort((a,b)=>a.order-b.order).map(n=>{
      const sprite=this.scene.sprites[n.sprite],geometry=impactSpriteGeometry(sprite,n);
      return {name:n.name,url:sprite.url,...geometry,vertices:geometry.vertices.map(v=>transform(n.matrix,...v)),colors:Array.from({length:4},()=>n.color),material:this.scene.materials[n.materials[0]],blend:'additive',order:n.order};
    });
  }
}
