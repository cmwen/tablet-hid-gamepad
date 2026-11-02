# HID and transport design

Dart owns multitouch input state and coalesces asynchronous reports through one sender. Native Android owns transports. No root operations run on Flutter's UI thread. Status is refreshed every 250 ms; input reports are event-driven.

Report ID 1 has a 11-byte body (12 bytes on USB including ID):

| Body offset | Field |
| --- | --- |
| 0–1 | 16 button bits, little endian; LT/RT are bits 11/12 (buttons 12/13) |
| 2 | Hat 0–7 clockwise from north, null 8; upper nibble padding |
| 3–10 | X, Y, Z, Rz unsigned 16-bit little endian, 0…65535; center 32768 |

Bluetooth passes ID separately to `sendReport`; USB prepends the ID. Neutral has buttons 0, hat 8, all four sticks 32768. The native FunctionFS GET_REPORT cache starts neutral before binding. Input-only descriptor: no output or feature reports and no rumble promises.

USB uses a pipe-owned root `app_process` helper and app-specific FunctionFS library, function, recovery directory and owner marker. The helper snapshots descriptors, links, temporary properties and UDC, preserves ADB, and restores on EOF. It refuses Graphics Pad/Micro recovery markers and other functions. Setup failures attempt rollback. Recovery is serialized and marked before spawning root. Invalid report sizes, queue exhaustion and write failures fail closed. The original physical VID/PID remains unchanged.

HID globals explicitly reset the hat angular unit to none and give sticks their own physical/logical range. All four axes represent sticks; digital triggers only advertise button usages, avoiding always-minimum axes in legacy games.

Bluetooth registration is confirmed only by the HID callback; bounded queues and generation checks discard stale work and neutralize peer changes. Bonded hosts may request neutral input on the HID control channel before Android reports the active interrupt connection. This does not promote that host to connected state. A connection request with no connected callback after 15 seconds gives explicit re-pair guidance. Existing asymmetric bonds cannot be repaired by changing the descriptor.

Android may unregister foreground HID when the app leaves the foreground. Native onPause and Dart lifecycle observers both neutralize input. The app keeps the screen on while visible and does not run a background service.

Report count means root-confirmed sends for USB and accepted transport sends for Bluetooth, not application-level acknowledgments from a Windows game.

The touchscreen offers Full, Switch-style and Simple RPG presets. Android preferences store one global layout key; unknown or unavailable values fall back to Full. A selection resets Dart input state, waits for the serialized neutral report, persists the preference and then renders the new surface. Layouts only change labels, positions and which controls are shown: the generic HID identity, button usages, report descriptor, body bytes and transport paths remain the same.

Reference: [Android HID Device API](https://developer.android.com/reference/android/bluetooth/BluetoothHidDevice),
[Windows joystick capabilities](https://learn.microsoft.com/en-us/windows/win32/api/joystickapi/ns-joystickapi-joycaps),
and [USB HID specifications and usage tables](https://www.usb.org/hid).

Local language commands run outside the touch/report path. The pure Dart
`local_ai_commands` core accepts injected tool definitions, interpreter, snapshot
getter and validated transaction writer. Its MVP value schema supports enum
choices and bounded integer percentages; it is not a general arbitrary-Dart-type
registry. App definitions and the conservative rule grammar live in
`natural_language_settings.dart`. Those read/write callbacks bind the registry
to existing application getters and validated handlers. Manual and language
settings share one atomic native preference edit. Layout and the newly
configurable left/right stick deadzones reset inputs before applying changes;
original 8% defaults and HID encoding remain unchanged.

Needle/Whistle adapters are optional. Downloaded models are pinned and verified,
private to the app, and inference uses the official native engine on supported
ARM64 devices. Audio is foreground-only and bounded to 30 seconds. Interpreter
results can only propose allowlisted settings; they cannot invoke transports,
root, or HID reports. Every proposal is preflighted, previewed, and confirmed.
See `LOCAL_AI_DESIGN.md` and `CACTUS_COMPATIBILITY.md` for implementation details
and device verification still required.

The opt-in adaptive surface adds independent pointer tracking, explicitly labeled
calibration anchors, replaceable tap/hold and joystick patterns, typed profiles,
semantic actions and source-aware button mapping before `GamepadState`. It does
not change HID encoding or transport. The shared sender now retains button/hat
edges while coalescing analog-only snapshots, bounded to 256 pending reports;
mode/lifecycle/connection resets discard stale queued input. See
[adaptive input](ADAPTIVE_INPUT.md) for the milestone boundary and ADR deviations.
