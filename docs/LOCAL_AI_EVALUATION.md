# Local command evaluation

Run `dart run tool/evaluate_local_commands.dart` from the repository. Dataset:
`test/data/commands.json`, 30 hand-curated English requests, including 14 valid
requests and 16 unsupported/ambiguous/unsafe requests. Exact accepted tool lists
and operations/arguments are recorded separately from acceptance labels.

A single cold host run on Linux x86_64 (WSL2), Dart 3.10.7, produced:

| Rule baseline metric | Result |
| --- | --- |
| Acceptance agreement | 30 / 30 |
| Exact tool selection on valid requests | 14 / 14 |
| Exact operations and argument extraction on valid requests | 14 / 14 |
| False positives on rejected requests | 0 / 16 |
| Median preview latency | 89 microseconds |
| P95 preview latency | 3,288 microseconds |

These timings include async rule parsing and validation, measured with Dart
Stopwatch. They are descriptive host measurements, not a performance guarantee.
The narrow exact-phrase baseline is expected to pass its curated vocabulary.
This does not estimate general natural-language accuracy or compare model
quality. A paraphrase such as “make it easier” is intentionally rejected.

## Measured Lenovo tablet run — 2026-10-26

The same 30-case dataset completed on a Lenovo TB8505F, Android 10/API 29,
ARM64, using the separate test application and pinned models. The sanitized
[full report and derived comparison](evidence/local_ai_lenovo_2026-10-26.json)
preserve all per-case calls, confidence, rejection reason and timing. No setting
was applied by the harness. This is one curated run, not general language
accuracy or a guarantee about other devices.

| On-device metric | Rules | Needle3 pipeline |
| --- | --- | --- |
| Supported requests accepted for preview | 14 / 14 | 0 / 14 |
| Unsupported requests accepted (false positives) | 0 / 16 | 0 / 16 |
| Overall acceptance agreement | 30 / 30 | 16 / 30 |
| Exact setting sequence before confidence validation | 14 / 14 | 13 / 14 |
| Exact named tools (setting + operation) before confidence validation | 14 / 14 | 8 / 14 |
| Exact operations and arguments before confidence validation | 14 / 14 | 8 / 14 |
| Arithmetic median request latency | 1.447 ms | 9,575.904 ms |
| Nearest-rank P95 request latency | 29.000 ms | 10,618.936 ms |

The accuracy denominators for raw calls are the 14 supported requests. The
harness's emitted `toolSelectionExact` field compares setting IDs only; it does
not distinguish `set_leftDeadzone` from `increase_leftDeadzone`. The stricter
named-tool score above includes that distinction. False positives use the 16
unsupported requests, including ambiguity, unsafe mixed instructions, invalid
ranges and empty input. An empty input is rejected before native inference;
latency statistics include all 30 pipeline requests.

Every supported Needle proposal had confidence below the unchanged 0.9 threshold.
However, this is also a model-quality limitation: only eight requests had exact
operations/arguments, several absolute numeric assignments became relative
increases, and a joined layout/deadzone request produced no calls. Lowering the
threshold would not repair those errors. All supported requests were rejected,
so the current Needle experience is not ready to replace the default rule
interpreter. The zero false-positive result describes this guarded run, not an
inherent guarantee that the model never proposes an incorrect action.

Request timings include hash verification, model file reads, loading, inference,
unloading and preview validation. Models are recreated per request; the OS file
cache may already be warm. The measured P95 exceeded the original app preview
timeout of 10 seconds. App wiring now gives preview validation 21 seconds,
matching the harness and allowing the native adapter its existing 20-second
limit. The reusable core default remains unchanged. Benchmark data is unchanged
because the measured harness already used 21 seconds. The app wiring correction
is host-validated; its main UI has not been re-verified on the tablet.
Cancellation/timeout
discards delivery; synchronous native work can finish before its resources are
released, so immediate CPU interruption is not claimed. These are not
retained-model warm inference, pure
inference throughput, or app-process cold-start measurements. The derived
median averages the two middle samples; nearest-rank P95 uses the 29th sorted
sample of 30. The original emitted summaries use the upper middle median
(1.453 ms and 9,592.680 ms); they remain unchanged in the evidence.

Whistle loaded and transcribed one Windows System.Speech synthetic English
clip: 31,107 samples at 16 kHz, lasting 1.9441875 seconds. Expected text was
“switch to full layout”; actual text was “Switch to fully out.” Normalized exact
match was false; the model request took 2,552.727 ms. One incorrect synthetic
clip is not a general transcription accuracy estimate and does not establish
live microphone quality. The transcript remains editable before preview.

A single Android total-PSS snapshot during the harness run was 330,074 kB. This
is not peak RSS, a memory time series, or a release-app memory benchmark.
Connectivity/Wi-Fi settings were unchanged: local native inference ran with
provisioned models, but there is no connectivity-disabled acceptance proof.

Next acceptance work is actual UI preview/confirm/cancel/undo, microphone
permission and foreground/cancel behavior, speech with known quiet/noisy inputs,
held-out language examples, and responsiveness while sending HID reports. Peak
memory, retained-model warm latency, battery and Windows-host behavior during
inference remain unmeasured. Keep the rule interpreter as the default; investigate
semantic errors on held-out requests before considering model configuration or
confidence-policy changes. See [device procedure and timeline](LOCAL_AI_DEVICE_EVALUATION.md).
