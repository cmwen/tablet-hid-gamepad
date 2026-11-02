# Adaptive fingers: first prototype

[ADR-001](adr/001-adaptive-ten-finger-touch-gamepad.md) is preserved exactly as supplied, with status **Proposed**. Its Project field says Codex Micro Tablet. Implementation belongs here because this repository already supplies generic gamepad HID for PC games. The workspace's Codex Micro Tablet app instead uses a vendor Micro dashboard protocol for Mac. No transport or HID descriptor changes are needed for this prototype.

## Try it

Connect using the existing Bluetooth or USB setup. In the controller header, tap the hand icon (**Adaptive fingers (experimental)**). The gamepad icon returns to the existing fixed layouts. The adaptive mode is opt-in and is not saved as the startup layout.

1. Put the tablet flat, tap **Calibrate / reset**, then choose a logical finger.
2. Rest that finger inside the dark surface for 0.5 seconds without moving more than 8 logical pixels. A labeled activation circle appears. Lift and retry after movement or overlap warnings.
3. Choose another finger and repeat. You may leave earlier fingers resting or lift them. Calibrate only the fingers the hardware and posture support; ten contacts are not required. The peak contact counter measures what Flutter delivered, not the hardware's guaranteed maximum.
4. Tap **Play / resume**. Any contacts still resting remain neutral. Lift them before their first active touchdown. A new touch within its circle activates its mapping. Buttons remain down until lift or cancellation. Left thumb drag moves the left stick with a floating origin, radial clamp, 12% deadzone and 65 logical pixel travel.
5. **Pause**, **Mappings**, changing layout/settings, opening connection setup, connection changes and backgrounding terminate active actions. Resume explicitly. Contacts that remained down during a pause must lift and return before they can activate. Surface resizing invalidates geometry and requires calibration again.

**Mappings** can enable/disable each finger, assign Tap/Hold to HID buttons 1–16, or assign a joystick to either stick. One finger owns each stick; conflicting assignments are rejected. This reduced first profile assigns right thumb to A, left/right index to digital LT/RT, left/right middle to LB/RB, and the remaining fingers to X/Y/View/Menu. This differs from the ADR's experimental ring drag and directional face-button defaults, which remain future interchangeable patterns. Any finger can use either implemented pattern. Profile changes pause play, preserve enabled anchors and remove disabled anchors. Mappings and calibration remain separate, session-local data; they remain in memory while this controller screen exists, and app restart discards them. Parameter values are currently configured in the validated Dart binding schema, rather than a threshold editor.

## Architecture and reliability

`adaptive_input.dart` separates pointer lifetimes/timestamps, named stable anchors, region matching, pattern instances, semantic Button/Stick actions and source-aware output aggregation. `adaptive_surface.dart` adapts Flutter pointer down/move/up/cancel events; raw pointer IDs are never anatomical identities. Guided labeling deliberately replaces geometric guesses for this milestone. Calibration captures a stable point; no automatic anchor movement occurs. Overlapping calibration circles, ambiguous matches, occupied anchors and unmatched contacts are rejected conservatively. An active pointer keeps its owner until release even when moving outside the circle. Matches are exclusive across all current owners. Button output is source aggregated; joystick ownership is explicit in profile validation. Patterns do not access HID.

`main.dart` connects the mapper to existing `GamepadState`, whose serialized native report path remains shared by USB and Bluetooth. Its report queue preserves discrete button and hat edges during asynchronous native sends, coalesces analog-only motion with the same button/hat state, and has a 256 pending-report bound. Overflow clears stale work, pauses adaptive input and sends neutral. Local resets clear queued prior reports before sending one neutral snapshot. A native report already in flight cannot be recalled; host receipt still depends on the transport. Native send failure clears the backlog and logical state; reconnect starts neutral. Native transport, identity, descriptor, triggers, root policy and USB recovery remain unchanged.

## Diagnostics and remaining work

The surface shows anchors, current contacts, per-finger neutral/armed/active state, phase, peak contacts and accepted/rejected/ambiguous touchdown counts. These are local session counters, not measured wrong-button rate, hardware latency or ergonomic accuracy. No diagnostic export, identifiable collection or network telemetry is added.

**Hardware feasibility is pending.** Before treating this as an eyes-free controller, check actual simultaneous touch capacity, edge recognition, repeated lift/recontact IDs, neutral initial rest, simultaneous stick + buttons, background/reconnect neutral and PC `joy.cpl` receipt. Then run the ADR's blind/repeated tapping and comfort experiments with requested actions and timestamps; report accuracy and host latency separately. The app has not established ten-finger reliability or UX success through automated tests.

Later milestones: directional drag/selection and modifiers, right-thumb ABXY alternatives, landing distributions and confidence scores, movement history, bounded drift diagnostics, saved/versioned profiles and geometry, editable physical thresholds, anonymized diagnostic export and measured eyes-free experiments. The default still does not solve right-stick access, all face-button combinations or every game mapping. Tests verify software behavior only.

## Validation

Engine tests run on the Dart VM through `flutter test`; the touch and mapping implementation is Dart, so JVM tests would not exercise it. Tests cover neutral initial rest, pointer-ID reuse, concurrent joystick/button input, cancellation/recalibration/profile releases, source aggregation, overlap/ambiguity/occupied rejection, disabled fingers, binding validation and radial joystick behavior. Widget tests exercise stable reduced-finger capture, the reachable opt-in surface, rapid press/release behind a blocked native write and lifecycle backlog clearing. Run the repository's full formatting, analyzer, test and debug APK checks from `AGENTS.md`.
