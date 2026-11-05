// RhythmGameSplineVisualElement.UpdateBuildSplineMesh,
// ResetRenderProperties and SwitchHoldInteraction.Reset.
const f=Math.fround;

/** Source property-block values shared by GPU and Basic switch materials.
 * consumedTime is the retained last-contact SONG time, including after release.
 * An explicit touchSplineTime can supply the native relative-time value.
 * previousFadeEndTime models the property block when not holding; otherwise
 * retained consumedTime reconstructs its last write without extra state.
 * intermediateBeatsEndTime is relative (RhythmGameSpline ctor).
 */
export function nativeSwitchVisualUniforms({note,startBufferDuration,consumedTime,holding=false,mainAlpha=1,touchSplineTime,previousFadeEndTime,intermediateBeatsEndTime=note.end-note.time}){
  const touch=touchSplineTime??(consumedTime===undefined?-100:f(consumedTime-note.time));
  // Preserve the original mixed-time-domain clamp literally: EndExecuteTime
  // is absolute here, while touchSplineTime is relative.
  const lastFade=f(Math.min(touch,note.end-startBufferDuration));
  const fadeEndTime=holding?lastFade:previousFadeEndTime??(consumedTime===undefined?-100:lastFade);
  const from=intermediateBeatsEndTime-(startBufferDuration+startBufferDuration),to=intermediateBeatsEndTime-startBufferDuration;
  const tailAlpha=f(touch<from?1:touch>to?0:1-(touch-from)/(to-from));
  // set_Alpha / RefreshAlpha affects ONLY base and rim. Inner and haze receive
  // the tail tween directly; multiplying it by mainAlpha would change native
  // post-hit/release behavior.
  const bodyAlpha=f(mainAlpha);
  return {fadeEndTime,bodyAlpha,rimAlpha:bodyAlpha,innerAlpha:tailAlpha,hazeAlpha:tailAlpha,writesFadeEndTime:holding};
}
