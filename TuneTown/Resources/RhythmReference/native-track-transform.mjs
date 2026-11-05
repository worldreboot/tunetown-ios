// Track spline transforms shared by the reference renderers.
// TrackGenerationTrackCreator supplies an already curved, arc-length spline.
// Its TrackSplineData constructor/population leave both bend progresses at 0;
// TrackViewBendy still uploads the shader vectors. Do not flatten that spline
// or invent a second bend to compensate for a different mesh projection.
const NORMAL_EPSILON = Math.fround(1e-5);
export const NATIVE_TRACK_SHADER_EPSILON = Math.fround(1e-4);
const saturate = x => Math.max(0, Math.min(1, x));
const vector = p => [p.x ?? 0, p.y, p.z];
const subtract = (a, b) => a.map((v, i) => v - b[i]);
const dot = (a, b) => a.reduce((sum, v, i) => sum + v * b[i], 0);
const cross = (a, b) => [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]];
const normalize = a => { const length = Math.hypot(...a); return length > NORMAL_EPSILON ? a.map(v => v / length) : [0, 0, 0]; };

// TrackSpline.AddPoints / UpdateDirections / GetPointAtProgress
// Position is linearly interpolated;
// direction/normal belong to the preceding point, with the outgoing segment
// used at an exact knot. Out-of-range positions extrapolate the end segment.
export function nativeTrackPoint(track, progress) {
  const points = track.points, distance = progress * track.length;
  if (!points || points.length < 2) throw new Error('A native track needs at least two points');
  let index = 0;
  while (index < points.length - 1 && points[index + 1].distance <= distance) index++;
  const segment = Math.min(index, points.length - 2), a = points[segment], b = points[segment + 1];
  const fraction = (distance - a.distance) / (b.distance - a.distance);
  const av = vector(a), bv = vector(b), direction = normalize(subtract(bv, av));
  // NormalFromTangent: normalize(cross(tangent, Vector3.left)) * .5.
  // The .5 multiplies all three components.
  const normal = normalize(cross(direction, [-1, 0, 0])).map(v => v * .5);
  return {position: av.map((v, i) => v + (bv[i] - v) * fraction), direction, normal, progress, index};
}

// TrackSplineData.PositionAndOrientTransformOnSpline: position
// plus world-X sideOffset and source normal*upOffset, then LookRotation(-dir,normal).
// Matrices are column-major, suitable for Unity's vec4 matrix-column uniforms.
export function nativeTrackTransform(track, progress, sideOffset = 0, upOffset = 0) {
  const point = nativeTrackPoint(track, progress);
  const position = point.position.map((v, i) => v + point.normal[i] * upOffset + (i === 0 ? sideOffset : 0));
  const forward = point.direction.map(v => -v), right = normalize(cross(point.normal, forward));
  const up = cross(forward, right);
  const objectToWorld = new Float32Array([
    ...right, 0, ...up, 0, ...forward, 0, ...position, 1,
  ]);
  const worldToObject = new Float32Array([
    right[0], up[0], forward[0], 0,
    right[1], up[1], forward[1], 0,
    right[2], up[2], forward[2], 0,
    -dot(right, position), -dot(up, position), -dot(forward, position), 1,
  ]);
  return {...point, position, objectToWorld, worldToObject};
}

// SwitchHoldInteractionVisual3DBendy.GetInteractionPerfectLineSplineProgress
// arithmetic remains double until the final float cast; end time
// clamps the moving root while the tail is being consumed.
export function nativeSwitchProgress(track, {startTime, endTime, normalizedSpeed}, songTime) {
  return Math.fround((Math.min(songTime, endTime) - startTime) * Math.fround(normalizedSpeed) + Math.fround(track.perfectProgress));
}

export function nativeSwitchTransform(track, interaction, songTime) {
  return nativeTrackTransform(track, nativeSwitchProgress(track, interaction, songTime), (interaction.lane - (track.centerLane??1)) * track.laneWidth);
}

// InteractionUtils.GetInteractionVisualDefaultSizeInformation:
// generated tracks have visibleStart=0. Both speed fields are float32, and
// the world speed is calculated from the already rounded normalized speed.
export function nativeTrackSpeeds(track, travelModifier = 1, speed = track.config.timeToPerfect) {
  const travelTime = Math.fround(Math.fround(speed) * Math.fround(travelModifier));
  const normalizedSpeed = Math.fround(Math.fround(track.perfectProgress) / travelTime);
  return {normalizedSpeed, worldSpeed: Math.fround(normalizedSpeed * Math.fround(track.length))};
}

// SwitchHoldSpline.CalculateSplineTimeFromSongTime / ConvertTimeToDistance
// Speed is the native interaction's world-units/sec,
// not its normalized spline progress/sec.
export const nativeSwitchSplineTime = (songTime, startTime) => Math.fround(songTime - startTime);
export const nativeSwitchTimeToDistance = (time, worldSpeed) => Math.fround(Math.fround(worldSpeed) * time);

// TrackViewBendy.Populate supplies the _TrackBendDirection, _TrackBendData
// and _TrackFadeData shader uniforms.
// The denominator clamp is positive max(delta, .0001), not abs(delta).
export function nativeTrackShaderUniforms(track, {
  fadeStartProgress = track.config.fadeStartProgress,
  fadeEndProgress = track.config.fadeEndProgress,
  bendStartProgress = 0,
  bendEndProgress = 0,
} = {}) {
  const start = nativeTrackPoint(track, 0).position, end = nativeTrackPoint(track, 1).position;
  const dy = start[1] - end[1], dz = start[2] - end[2], length = Math.hypot(dy, dz);
  const bendDirection = length > NORMAL_EPSILON ? [-dz / length, dy / length] : [0, 0];
  const data = (from, to) => {
    const a = nativeTrackPoint(track, from).position, b = nativeTrackPoint(track, to).position;
    return new Float32Array([a[1], a[2], Math.max(Math.fround(b[1] - a[1]), NATIVE_TRACK_SHADER_EPSILON), Math.max(Math.fround(b[2] - a[2]), NATIVE_TRACK_SHADER_EPSILON)]);
  };
  return {bendDirection: new Float32Array(bendDirection), bendData: data(bendStartProgress, bendEndProgress), fadeData: data(fadeStartProgress, fadeEndProgress)};
}

// CPU reference of source shader704's world-coordinate fade and quadratic
// bend, for deterministic fixtures. The GPU calculates fade BEFORE bending.
export function nativeTrackShaderPoint(worldPosition, {fadeData, bendData, bendDirection}, interactionAlpha = 1) {
  const fraction = data => saturate(Math.max((worldPosition[1] - data[0]) / data[2], (worldPosition[2] - data[1]) / data[3]));
  const alpha = (1 - fraction(fadeData)) * interactionAlpha;
  const bend = fraction(bendData) ** 2;
  return {position: [worldPosition[0], worldPosition[1] + bend * bendDirection[0], worldPosition[2] + bend * bendDirection[1]], alpha, bend};
}
