# Local settings commands — design and scope

## Phase 0 findings

The app is a small Flutter Android application. `main.dart` owns touch UI and
serialized report sends, `gamepad.dart` owns HID state, Android owns Bluetooth
and rooted USB. Only layout is currently a persisted setting (activity private
preferences, `controller_layout`). Stick deadzones are existing hardcoded 8%
behavior; there are not three existing configurable settings. This increment
exposes independent left/right deadzones alongside layout, rather than inventing
profiles or claiming three pre-existing settings. Defaults preserve 8% behavior.
There is no audio capture, microphone permission, model dependency, or ABI filter.
Tests use Flutter's host test runner and mocked method channels.

## Boundary

`local_ai_commands` is pure Dart: typed allowlist, interpreter interface, strict
rule baseline, preview validation, transaction handler and undo. No generated
code, shell, transport commands, root controls, or HID events are accepted.
`local_ai_needle` and `local_ai_whistle` are optional capability boundaries; no
native API is guessed. Text entry works without either. Voice/model integration
requires verified upstream support and explicit model provisioning.

Layout plus two deadzones use one settings handler and the same native activity
preferences as manual controls. Layout changes and deadzone changes neutralize
held controls before updating. Inference never runs in the input/report path.
All proposals are whole-list validated before any write. An unknown clause,
invalid value, low confidence, missing call, oversized request, timeout, canceled
request, or stale snapshot fails closed. Qualitative changes are app-owned 1
percentage-point steps, not model-selected values. Confirmation is required;
undo is available only while the applied snapshot is still current. Storage
commits all settings together before Dart state changes. Rules are deliberately
limited to complete documented phrases, not general language understanding.

## Implemented increments and reuse

The reusable pure Dart core takes an injected registry, interpreter, snapshot
getter and transaction writer. App registry/rule grammar live separately in
`natural_language_settings.dart`. A second-registry playback-speed test checks
that schemas, numeric bounds, relative steps and undo policy are app-owned.
Each definition carries description, value kind, constraints, confirmation
policy and undo support. This application always requires confirmation even
for capabilities where a future app might permit immediate execution.

Optional Needle3 and Whistle adapters now use the official native engine via
an ARM64 bridge, with explicit model downloads and pinned hashes. Availability
errors distinguish platform, runtime and model absence. Downloads require the
network; after successful provisioning, inference runs locally. See the native
integration documentation for upstream revisions and limitations. Both model
operations share a serialized queue outside Flutter's UI isolate; model lifetime
ends after each request. The UI provides microphone record/stop/transcribe;
transcription populates editable text and never applies settings automatically.
Leaving the foreground cancels microphone capture and pending proposals.

The host baseline, measured Lenovo model run and remaining device limitations
are documented in `LOCAL_AI_EVALUATION.md`. Native execution was observed, but
Needle rejected all supported requests and the synthetic Whistle transcript was
incorrect. UI/microphone and Windows host-game acceptance remain separate. Preference writes validate all fields, commit
one native edit, and restore prior in-memory values if disk commit fails; an
underlying persistent storage failure cannot guarantee durable rollback.
