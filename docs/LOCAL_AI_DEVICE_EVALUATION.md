# Isolated on-device command evaluation

The harness is a test-only Flutter integration target. It runs the canonical
30-command fixture through the production rule and Needle adapters plus the
same preview validator. It never confirms a proposal, writes a setting, sends a
HID report, or adds a production command endpoint. Each case invokes its
interpreter exactly once; a recording wrapper captures calls and confidence.

## Measured native run — 2026-10-26

After the user reattached the tablet, Linux ADB successfully transferred the
ARM64 harness (approximately 52 MB in 3.21 seconds), installed it in the separate
`.localai` package and launched it. Both the 30-case rule and Needle datasets
completed without an infrastructure error; the synthetic Whistle request also
completed. The [comparison](LOCAL_AI_EVALUATION.md) reports both raw model
accuracy and guarded preview acceptance. The
[sanitized original report](evidence/local_ai_lenovo_2026-10-26.json) preserves
all case results and the original emitted summaries.

Rules accepted 14/14 supported requests. Needle accepted 0/14 supported requests
at the unchanged 0.9 confidence threshold; its exact named tools and arguments
were correct on only 8/14, so this is not only a confidence-calibration issue.
Both pipelines accepted 0/16 unsupported requests. Median/P95 request latencies
were 1.447/29.000 ms for rules and 9,575.904/10,618.936 ms for Needle using the
explicit estimators in the comparison. The one synthetic speech clip was
transcribed incorrectly. No settings writes occurred in the harness.

Models reload on every request and OS file caches may be warm. No retained-model
warm latency, app-process startup, peak RSS or battery series was measured.
Connectivity settings were unchanged; no network-disconnected test is claimed.
Live microphone and UI preview/confirmation/undo validation remain pending.
Restoration of the main UI after the harness has not yet been verified; the
separate main-UI ARM64 artifact is available for the designated device owner.

## Reproduction procedure

To preserve an existing application signed with a different certificate, opt in
to `ORG_GRADLE_PROJECT_localAiEvaluation=true`. Only this debug build receives
application ID `com.cmwen.tablet_hid_gamepad.localai` and label **Gamepad AI
Evaluation**. Normal debug and release IDs/labels remain unchanged. Do not
uninstall or clear the original application to run evaluation.

The designated device owner performs all device operations. From the isolated
worktree, with Flutter 3.38.7, Java17 and an authorized ARM64 Android device:

```sh
export JAVA_HOME=/home/linuxbrew/.linuxbrew/opt/openjdk@17/libexec
export PATH=/home/cmwen/sdk/flutter/bin:$JAVA_HOME/bin:$PATH
export ORG_GRADLE_PROJECT_localAiEvaluation=true
python3 integration_test/make_eval_config.py /tmp/gamepad-ai/device-eval-config.json
flutter build apk --debug
```

Install this separate evaluation APK. Provision the pinned, hash-verified
`needle3.cact` into the evaluation package's private `files/local_ai_models`
directory using its download UI or the device owner's `run-as` workflow. Do not
copy or alter another application's data. The harness deliberately does not
silently download missing models.

```sh
flutter test integration_test/local_ai_eval_test.dart \
  -d "$GAMEPAD_DEVICE" \
  --dart-define-from-file=/tmp/gamepad-ai/device-eval-config.json \
  --timeout 15m
adb -s "$GAMEPAD_DEVICE" exec-out run-as \
  com.cmwen.tablet_hid_gamepad.localai cat files/local_ai_eval.json \
  > /tmp/gamepad-ai/device-evaluation.json
```

`GAMEPAD_DEVICE` is supplied locally; never commit a serial. Flutter's integration
runner rebuilds and replaces the evaluation package while retaining its data.
The report is flushed after each case so a native crash leaves a checkpoint.
It also appears as integration-test `reportData`; the console prints a bounded
aggregate summary. It records exact tool selection, operations/arguments,
acceptance agreement, rejected-request false positives and median/P95 latency.

Rules run first, then the first valid model case is a smoke test. Availability,
native runtime errors or timeouts stop model evaluation immediately and are
reported as infrastructure failures, outside accuracy denominators. A valid
runtime response with an incorrect prediction is a model result and does not
stop the dataset. At most30 cases run per interpreter. A20s runtime timeout
bounds each model request (21s outer validator timeout, now also used by the
app settings UI after the measured P95 exceeded its previous 10s limit); the entire test is
bounded to15minutes. Each request currently loads, hashes and unloads the model,
so these are cold application-request timings, not warm token throughput.

Report actual device model/API/ABI/RAM separately, without serial identifiers.
Do not infer Whistle accuracy, live microphone quality, peak memory, battery,
input responsiveness or Windows HID acceptance from this text-only harness.
Whistle/live UI validation is a separate device-owner task. The measured run
above covers the dataset and synthetic speech engine, not those UI behaviors.

An optional separate Whistle engine smoke case accepts test-only Dart defines
`WHISTLE_PCM16_BASE64` (base64 of signed little-endian16-bit mono PCM,16kHz,
at most30seconds) and `WHISTLE_EXPECTED_TEXT`. Prepare them in an ephemeral JSON
file, then add `--speech-defines /tmp/gamepad-ai/fixtures/whistle-defines.json`
to `make_eval_config.py`. The fixture used for this work is Windows System.Speech
synthetic English, expected “switch to full layout”; it is explicitly labelled
synthetic in the report and is not evidence of microphone or noisy-room quality.
The harness converts PCM16 to the production adapter's float samples and invokes
Whistle once before the Needle dataset. It records actual/expected transcript,
normalized exact match and cold request latency. No audio asset enters the normal
application. A transcription mismatch is a measured result, while runtime
availability/errors are infrastructure failures. Dataset accuracy likewise is
reported without a hidden pass threshold: test completion proves execution and
report collection, not acceptable model accuracy.

## Initial partial acceptance and connection history — 2026-10-26

Device inventory: Lenovo TB8505F, Android 10 / API 29, ARM64. Reported total
RAM was 1,893,388 kB, with 881,852 kB available at the observation snapshot;
app data storage had approximately 18 GiB free. These are inventory snapshots,
not inference memory measurements.

The previously installed gamepad used a different signing certificate from the
development APK. Its installation and data were preserved. The separate
`.localai` main-app APK installed and launched. Its controller surface rendered
Tablet / Gamepad and Full layout, with Bluetooth HID stopped and reports at 0.
Settings semantic XML confirmed Rule interpreter, layout `full`, left deadzone
8%, right deadzone 8%, and the Record command (max 30s) control. No transport
was started as part of this check.

Both pinned models were provisioned only into the evaluation application's
private files directory, and their SHA-256 hashes were verified on the device:

- Needle3: `c9d915eca282ed42d1a09b143b592adb4cc6744ffe2d294adf5cfc5548170c38`.
- Whistle: `b6e02f048568ac5d01a2042556c658061e699acbc0aa2a1439f52f3d461dffeb`.

At this initial stage, model availability labels or Needle selection were not
observed; those startup checks alone established no inference or UI acceptance.
The later native run above subsequently measured model inference and the
synthetic transcript. Live microphone and preview/confirm/undo remain pending.
Existing earlier Windows HID acceptance remains separate.

Before the later successful user reattachment, harness deployment was blocked. The initial Linux USB/IP
connection repeatedly disconnected during APK transfer (`vhci` connection
closed, error -104); a bounded 4 MiB chunk transfer also failed. The ARM64-only
harness APK was built and verified locally (approximately 50 MiB), and no
on-device harness report had been collected at that stage. Native Windows ADB listed no interface
while the tablet's Windows device was **USBIP Shared Device**, service `VBoxUSB`,
with pre-existing **Shared (forced)** binding. The installed `usbipd` help states
that forced binding prevents host use of the device. This establishes a host
binding/transport limitation; it does not establish a faulty physical cable or
absence of a suitable Windows driver. No unbind or driver changes were made
for that check. The later user reattachment restored transfer for the measured
run without an agent changing the host driver or binding.

For future repetitions, the designated device owner can run the command above
when the host/device connection is available. If using an already configured native Windows ADB server
on port 5038 instead of a Linux device connection, the Flutter command may be
pointed to that server with the corresponding local ADB server environment
configuration; do not assume the server or driver is present. Keep device IDs
local. Keep engine smoke and full dataset results separate from live UI/microphone
acceptance, and collect the private JSON before replacing the harness.

For an already configured and reachable Windows ADB server on port 5038, the
optional environment override is:

```sh
export ADB_SERVER_SOCKET="tcp:${WINDOWS_ADB_HOST}:5038"
flutter test integration_test/local_ai_eval_test.dart \
  -d "$GAMEPAD_DEVICE" \
  --dart-define-from-file=/tmp/gamepad-ai/device-eval-config.json \
  --timeout 15m
```

`WINDOWS_ADB_HOST` must be the local, reachable server address chosen by the
device owner. This does not start or expose a server, restore a host driver, or
resolve forced USB/IP binding. Retain the evaluation Gradle property and Java /
Flutter environment from the earlier commands. Never run independent ADB
connection strategies concurrently against this tablet.
