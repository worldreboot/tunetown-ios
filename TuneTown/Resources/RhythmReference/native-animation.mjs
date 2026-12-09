import {particleCurve} from './native-particles.mjs';

// Unity AnimationCurve weighted tangents use the same normalized Bezier handles
// for legacy AnimationClip curves and ParticleSystem MinMaxCurves.
export function animationCurve(keys,time,component){
  if(!component)return particleCurve(keys,time);
  return particleCurve(keys.map(k=>({...k,value:k.value?.[component],inSlope:k.inSlope?.[component],outSlope:k.outSlope?.[component],inWeight:typeof k.inWeight==='object'?k.inWeight[component]:k.inWeight,outWeight:typeof k.outWeight==='object'?k.outWeight[component]:k.outWeight})),time);
}
