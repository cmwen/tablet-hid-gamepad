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

Initial validation used the host only. A later Lenovo tablet check confirmed
startup/defaults and model provisioning; see
[partial device acceptance](LOCAL_AI_DEVICE_EVALUATION.md). Needle3 tool accuracy, Whistle
transcription accuracy, real tablet median/P95 latency, cold-start latency,
RSS, battery drain and HID behavior during inference remain **unmeasured**.
Do not substitute upstream benchmark numbers for this application's results.

For device evaluation, use the same dataset and report per-interpreter exact
tool/argument accuracy and false positives; separately test speech in quiet and
noisy rooms, permission denial, 30s capture limit, model absent, corrupt model,
timeout/cancel/background, no inference during HID touch handling, stale
preview after manual changes, and neutral reports when settings are applied.
Record device/OS/ABI/model revisions and cold/warm latency distributions, peak
memory and any impact on input responsiveness. Verify USB/Bluetooth separately
on the Windows host; registration alone is not a host acceptance result.
