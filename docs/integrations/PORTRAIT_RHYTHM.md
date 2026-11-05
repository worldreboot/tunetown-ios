# Native portrait rhythm renderer

TuneTown's song screen now renders through `MTKView` and native Metal shaders. Swift supplies typed presentation snapshots directly to the renderer. Gameplay does not create a WebView, evaluate JavaScript, load HTML, or fetch rendering assets from a server.

The native rhythm integration includes the run-token and daily-cap fixes. The Expo app and deployed website are separate from this integration.

## Native rendering path

`PortraitRhythmGameView` hosts the Metal view and a native multitouch surface. Mesh/texture preparation and shader compilation run on a background queue. Countdown begins only after a native frame is submitted. Replay generations prevent an old readiness callback from starting a new run. Rendering failures stop gameplay and expose the existing retry flow.

The renderer receives presentation state from the native gameplay session. Frame and judgment IDs prevent repeated feedback, and pausing freezes visual updates.

The session retains native AVAudioEngine playback, UITouch host timestamps, calibration, judgment windows, score/replay, run tokens and rewards. Four TuneTown lanes remain independent. Native AVAudioPlayer handles short sound effects.

## Bundled resources

`TuneTown/Resources/RhythmNative` is the only PortraitRhythm resource folder packaged by XcodeGen and xtool. It contains native JSON, PNG, raw RGBA8 textures, glyph data and WAV sounds. The older `RhythmReference` source remains in the repository as the numerical reference and resource-generation input, excluded from the app bundle.

The texture generator verifies pixel-identical WebP-to-PNG conversion. It also writes straight-alpha RGBA8 bytes in the original bottom-left texture orientation. Metal uploads those bytes directly, avoiding implicit image decoding, gamma conversion and premultiply/unpremultiply rounding at faint particle edges. `native-manifest.json` records source/output hashes; `texture-bytes.json` records the native texture layouts. `native-layout.json` comes from the same source projection as the native touch mapping.

## Build and verification

Generated native resources are checked in. Ordinary Xcode or xtool builds need neither Node, Python nor a web server. After changing bundled assets or the generator:

```sh
npm ci --ignore-scripts
npm run build:rhythm
npm run check:rhythm
npm run test:rhythm
npm run test:rhythm:native
```

Asset generation needs Python 3 with Pillow (`RHYTHM_PYTHON` selects the interpreter). Freshness verification only needs Node. The numerical native tests compile and execute the actual Foundation-only Swift rendering code. On Windows they use WSL Ubuntu; `RHYTHM_WSL_DISTRO` and `RHYTHM_SWIFTC` override those defaults.

The native test command covers rendering calculations and presentation behavior. Each suite is also available under its individual `test:rhythm:native-*` script. These execute Swift code; they do not render Metal frames.

Use the existing Xcode setup script/project generation, or `xtool dev build` with this repository's existing unsigned Linux setup. Shader source is native MSL embedded in Swift and compiled by the device's Metal driver; an unsigned Swift build does not execute that compiler or validate an Apple GPU frame.

Verified on 2026-11-04: the complete unsigned arm64 iOS build passed. The resource package contains 246 files and 103 native textures; `RhythmReference` is excluded from the app. All 22 Node tests and the native Swift comparison suites passed. These checks cover resource integrity and CPU calculations, not device rendering or pixel comparisons.

`npm run preview:rhythm` still exposes the old web reference fixture, not the native game. It is useful as a reference only and is not evidence that the native renderer ran on an iPhone.

## Current limitations

TuneTown supplies its music, track tint and four-lane tap/hold charts. Per-song visual-impact tracks and device-specific audio middleware behavior are outside the current integration.

The rewarded native/server schema still needs extension before directional notes or switch-holds can be enabled.

Remaining device verification includes Metal shader compilation and visual output on an Apple GPU, sustained frame pacing, multi-touch/hold latency, interruption recovery, audio/effect alignment and a signed score/reward round trip. Numerical reference comparisons and successful unsigned compilation are reported separately from device testing.
