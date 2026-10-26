# Local Needle and Whistle integration

The settings panel offers a deterministic rule interpreter, optional Needle text
interpretation, and foreground Whistle push-to-talk. All produce proposals for
preview and explicit confirmation. The reusable command core alone validates and
applies settings. The model never owns HID or transport code.

## Install and use

Use a physical Android ARM64 device. Open Natural language settings and explicitly
choose Download Needle (~35 MB) or Download Whistle (~17 MB). These buttons fetch
the pinned official weights over HTTPS, bound the response size, verify SHA256,
and atomically install into app-private `filesDir/local_ai_models`. Models survive
cache eviction, but uninstalling or clearing app data removes them. Installation
requires Internet; inference is offline. There is no automatic download. On other
ABIs the UI reports unsupported. Missing native libraries and missing weights have
separate status messages.

Select Needle for text interpretation. For speech, download Whistle, press Record,
approve microphone permission, speak, then stop and transcribe. Edit the transcript
as needed before previewing the settings proposal. Recording is foreground only,
16 kHz mono, and limited to 30 seconds. Permission is requested after an explicit
Record press. The permission method itself does not record; the initiating
Record action can continue into recording after permission is granted.

## Pinned artifacts

| Component | Revision / identity | Size / SHA256 |
| --- | --- | --- |
| Needle engine 3.3.3 ARM64 static archive | Cactus-Compute/needle3 `d6c7d6a2e9655505e0f8e23339356dd1705900eb` | 2,177,676 bytes; `7aa6de6132a22bf45f5e903425feb66f159ad46f47fa558921bc4fd02c3a2fa0` |
| Needle 3 weights | same revision, `needle3.cact` | 35,335,380 bytes; `c9d915eca282ed42d1a09b143b592adb4cc6744ffe2d294adf5cfc5548170c38` |
| Whistle weights | Cactus-Compute/whistle `741118687e1f008f06d1351a402a731274789790`, `whistle.cact` | 16,919,407 bytes; `b6e02f048568ac5d01a2042556c658061e699acbc0aa2a1439f52f3d461dffeb` |

The native archive, matching header and Apache2 license are vendored under
`android/app/src/main/cpp/needle`. Re-fetch with `scripts/fetch_cactus_native.sh`.
The script verifies the archive digest. Weights stay outside Git and the APK.
The pinned hash in `runtime.dart` identifies the accepted installed model version;
every inference verifies it before loading, so a corrupt/wrong model fails closed.

## Runtime and resource contract

`LocalAiRuntime` serializes all instances through one queue because upstream state
is process-global and not thread-safe. FFI runs in a background isolate, loads model
bytes lazily, retains their backing storage, and destroys the upstream shared
library with `dlclose` after each operation. This releases loaded model globals and
buffers even on errors. The helper library remains mapped. Model inference is
synchronous upstream. App preview validation allows 21 seconds around the native
adapter's 20-second limit; the measured device harness uses the same limits.
Cancellation or timeout discards delivery, while the
worker finishes and releases resources before the next operation. Hard native
interruption is not available; no claim of immediate CPU cancellation is made.
Loading and checksum costs are included in `app_latency_ms`.

Needle receives tool schemas generated from the caller-provided registry. Absolute
numeric values require an explicit matching numeric literal in the input; written
numbers need clarification. Relative calls accept no model-provided amount: the
app owns the small step. Unknown tools, malformed JSON, invalid argument shapes,
out-of-range values and missing confidence fail closed. Actual model confidence is
forwarded to the core; low confidence is never replaced by an invented score.

Whistle accepts normalized float PCM and returns a transcript. Its upstream speech
languages are English, German, French, Spanish, Italian, Dutch and Polish. An empty
transcript remains empty. The app does not execute speech directly.

## Compatibility evidence and limitations

The official Android static archive links successfully into `libgamepad_needle.so`
with NDK 28.2.13676358 at Android API28; helper `libgamepad_ai.so` owns its dynamic
loading. ABI symbols are checked before calls. Both targets request a 16 KB maximum
ELF page size. A later Android 10 ARM64 tablet check confirmed app startup,
defaults and verified model provisioning; see
[device acceptance and measured run](LOCAL_AI_DEVICE_EVALUATION.md). Native model
loading, the complete text dataset and one synthetic speech request subsequently
ran on that device; see [measured results](LOCAL_AI_EVALUATION.md). All supported
Needle requests were safely rejected and the single synthetic transcript was
incorrect, so native execution is not product-quality acceptance. Live microphone
capture and physical 16 KB-page device behavior remain unverified. Upstream does not document a minimum SDK.
Only arm64-v8a has bundled AI libraries; other app ABIs retain the rule/manual UI.

The old `cactus-flutter` package is archived and its `libcactus.so` does not expose
this Needle3/Whistle API. It also has a different custom license. This integration
uses current official native artifacts directly, with Apache2 attribution.

Sources checked 2026-10-26:
- https://github.com/cactus-compute/needle
- https://huggingface.co/Cactus-Compute/needle3
- https://huggingface.co/Cactus-Compute/needle3/blob/main/android-arm64/needle.h
- https://huggingface.co/Cactus-Compute/whistle
- https://cactuscompute.com/blog/needle-supported-devices
- https://github.com/cactus-compute/cactus-flutter
