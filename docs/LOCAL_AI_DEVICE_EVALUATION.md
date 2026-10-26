# Isolated on-device command evaluation

The harness is a test-only Flutter integration target. It runs the canonical
30-command fixture through the production rule and Needle adapters plus the
same preview validator. It never confirms a proposal, writes a setting, sends a
HID report, or adds a production command endpoint. Each case invokes its
interpreter exactly once; a recording wrapper captures calls and confidence.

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
bounds each model request (21s outer validator timeout); the entire test is
bounded to15minutes. Each request currently loads, hashes and unloads the model,
so these are cold application-request timings, not warm token throughput.

Report actual device model/API/ABI/RAM separately, without serial identifiers.
Do not infer Whistle accuracy, live microphone quality, peak memory, battery,
input responsiveness or Windows HID acceptance from this text-only harness.
Whistle/live UI validation is a separate device-owner task. No on-device
results are claimed until the report has been collected and inspected.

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

## Observed partial acceptance — 2026-10-26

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

Model availability labels or Needle selection were not observed. No on-device
preview/confirm/undo, model loading/inference, microphone recording, transcript,
dataset accuracy or model latency result is established by those checks.
The synthetic fixture was generated on the host but has not been transcribed
on the tablet. Existing earlier Windows HID acceptance remains separate.

Harness deployment was blocked before inference. The initial Linux USB/IP
connection repeatedly disconnected during APK transfer (`vhci` connection
closed, error -104); a bounded 4 MiB chunk transfer also failed. The ARM64-only
harness APK was built and verified locally (approximately 50 MiB), but no
on-device harness report was collected. Native Windows ADB listed no interface
while the tablet's Windows device was **USBIP Shared Device**, service `VBoxUSB`,
with pre-existing **Shared (forced)** binding. The installed `usbipd` help states
that forced binding prevents host use of the device. This establishes a host
binding/transport limitation; it does not establish a faulty physical cable or
absence of a suitable Windows driver. No unbind or driver changes were made
for this check; the scoped host binding action awaits the user's approval.

After the host/device connection is restored, the designated device owner can
run the command above. If using an already configured native Windows ADB server
on port 5038 instead of a Linux device connection, the Flutter command may be
pointed to that server with the corresponding local ADB server environment
configuration; do not assume the server or driver is present. Keep device IDs
local. First complete the single engine smoke cases, then collect the entire
bounded dataset report and record actual results here.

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
