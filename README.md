# Tablet HID Gamepad

<img src="assets/app-icon.png" width="128" alt="Tablet HID Gamepad icon">

A landscape, multitouch Android controller for Windows and Steam. Two sticks, a D-pad, ABXY, shoulders, independent trigger buttons, stick clicks, Select, Start and Home send standard HID gamepad reports over Classic Bluetooth or rooted USB.

**Version 0.2.0 — experimental; Android 9+; USB requires root and compatible firmware.** The production-signed APK passed Windows USB input tests on one rooted Lenovo Android 10 tablet, including neutral before touch and all advertised legacy axes centered at idle. Fresh Bluetooth pairing and live Windows input also passed, including all four sticks, trigger buttons, D-pad and neutral after release. Bluetooth stop/start and reconnect also passed; Ori reached its “Press any key” title prompt, but the tested controller input did not advance it; affected-game gameplay remains unverified. See [hardware acceptance](docs/HARDWARE_ACCEPTANCE.md). This app presents a generic HID/DirectInput controller. It does not emulate native Xbox/XInput hardware. Steam Input can map it for compatible games. No rumble, motion sensing, battery reporting or console support is implemented.

## Install and connect

Install the [signed 0.2.0 APK](https://github.com/cmwen/tablet-hid-gamepad/releases/download/0.2.0/tablet-hid-gamepad-0.2.0.apk) from [Releases](https://github.com/cmwen/tablet-hid-gamepad/releases/tag/0.2.0), or build it below. The published APK is ready to install and requires no signing setup. Developers building their own release need a private keystore; debug builds use a development key. Android will request Bluetooth permissions on Android 12+ and your root manager will request superuser access only when USB is started.

### Bluetooth (root not required)

1. Turn on Android Bluetooth. Open **Connect → Start Bluetooth**. Allow requested permissions, then tap Start again.
2. Wait until HID is ready, tap **Make visible (120s)** and add a Bluetooth device from Windows Settings. Windows discovers the tablet by its current Android Bluetooth name, which may differ from **Tablet HID Gamepad**. You can rename it in Android Bluetooth settings. Bluetooth HID Device profile must be supported by your Android firmware.
3. Choose the paired computer in the app if Windows does not connect automatically. Pairing and an active HID connection are separate states: **HID ready** only means Android registered the app; **connected** means Android reports a host link. Confirm actual inputs in `joy.cpl`. Remain in the foreground while playing.
4. If paired but absent from `joy.cpl`, remove the tablet from Windows Bluetooth devices and forget the computer in Android Bluetooth settings. Start Bluetooth in this app again, wait for HID ready, make visible, and add the tablet from Windows. Accept matching pairing prompts. Pair while this app is visible so Windows discovers its gamepad service. Existing bonds from a different tablet HID app or a one-sided remembered pairing can prevent connection. There is no need to remove your keyboard or other unrelated devices.

Only one app can own Android's Bluetooth HID Device registration. Stop other tablet HID apps before starting this one. A successful registration is not proof that a Windows host has paired or received inputs.

### USB (root required)

1. Enable USB debugging and authorize your computer. Start from charging/ADB-only mode. Stop and restore USB in any other tablet HID app first.
2. Use a data-capable cable. Open **Connect → Enable rooted USB**, read the confirmation, and grant root in your root manager.
3. USB briefly reconnects as **Tablet HID Gamepad** plus ADB. The existing physical device VID/PID is retained; the app does not impersonate an Xbox or another vendor. Windows may reuse a prior driver association for that VID/PID.
4. Use **Stop** to release controls and restore the original USB setup. **Connect → Restore USB** retries recovery after an interruption. Relaunch also attempts recovery if a session was interrupted. If root is denied, grant it and retry Restore USB. Rebooting restores Android's normal boot-time USB configuration if the app cannot recover.

The USB backend uses FunctionFS because some tablet kernels expose `f_hid` but ignore its configurable report descriptor. It requires `/config/usb_gadget/g1`, `configs/b.1`, FunctionFS, and an already bound ADB function. Unsupported layouts, missing ADB, foreign recovery markers, and conflicting USB functions are refused. No boot script, persistent USB property, kernel patch, network listener or background service is installed. Recovery snapshots are private root-owned temporary files. ADB may drop briefly during rebinding; preserve another recovery route before experimenting. Root availability alone does not establish firmware compatibility.

## Windows and Steam

1. Press Win+R, run `joy.cpl`, select the controller and open Properties. Check button presses, stick travel, POV/D-pad and both triggers, including simultaneous touches.
2. In the tested setup, Steam Settings → Controller detected the tablet as “Min Tablet HID Gamepad”. Check whether it appears on your system. For a newly detected controller, choose **Start Setup** and **Define Layout**, then follow the prompts for ABXY, D-pad, stick directions and clicks, LB/RB, LT/RT, Select, Start and Home. Share is optional. Save the layout. Repeat only if USB appears as a separate controller identity; USB Steam mapping has not been verified here.
3. For a specific game, open **Properties → Controller**, enable Steam Input, select an appropriate **Gamepad** layout, and restart the game. This setting is separate from the controller’s Define Layout step. Ori gameplay has not been validated; see [hardware acceptance](docs/HARDWARE_ACCEPTANCE.md). Games that require XInput outside Steam may need a separate mapper; this project supplies no Windows driver or mapper.

LT/RT send independent digital buttons 12/13; no trigger axes or pressure are advertised. The D-pad uses an eight-way HID hat. Pointer cancellation, connection transitions, app backgrounding and Stop release controls. USB helper EOF also sends neutral and restores the original gadget. After an abrupt power loss or root failure, recovery may require relaunch or reboot.

## Touchscreen layouts

Choose **Full**, **Switch-style** or **Simple RPG** from the layout menu in the controller header. The choice is saved on this tablet and defaults to Full if no valid preference is available. Changing layouts releases all held controls and sends a neutral report before the new controls are used.

Full keeps every existing control. Switch-style places Nintendo face labels in their familiar positions: **A** right, **B** bottom, **X** top and **Y** left; shoulder labels are L/R and ZL/ZR. These labels describe the touchscreen controls. Reports still contain generic HID button numbers: A is button 1, B button 2, X button 3 and Y button 4. Hosts and games assign meaning to those usages, so this is not Nintendo Switch protocol or console compatibility. Simple RPG provides a larger D-pad, Confirm (button 1), Cancel (button 2) and Menu (button 8/Start). All presets use the same USB and Bluetooth HID transports and report format.

## If a game moves while untouched

Stop the controller, release all fingers, reconnect, and inspect the matching controller in `joy.cpl` before opening the game. Sticks should stay at center, POV should be released, and every button should be up. Version 0.2.0 uses conventional unsigned 16-bit stick centers (32768), sends neutral on connection, and retains an 8% touch deadzone. A centered raw HID report does not prove that an individual game mapped the axes correctly.

In Steam's controller layout/calibration, map **X/Y → left stick**, **Z/Rz → right stick**, **buttons 12/13 → left/right trigger**, and the hat to D-pad. All four axes now center halfway through their range. Version 0.1.0 advertised extra trigger axes resting at minimum; legacy games could treat them as sticks held fully left/down. Version 0.2.0 removes those axes and uses trigger buttons instead. Clear old bindings and redefine both sticks and triggers after updating. Enable Steam Input for that game and test its layout preview. Avoid simultaneous mappings from Steam Input and a second mapper. Games using only native XInput require a compatible mapping layer; this app remains generic HID.

After updating the report descriptor, stop and reconnect USB. For Bluetooth, remove the old pairing on both ends and pair again with HID ready to refresh the cached service/report information. If Windows retained old calibration, reset the matching controller's calibration in `joy.cpl`, then calibrate only if the live axes need it. Record the game, transport, Windows input API, and whether `joy.cpl` itself moves at idle when reporting a problem.

## Updating from 0.1.0 debug preview

The production release uses a dedicated private signing identity. Android cannot install it over an APK signed by a different debug key. First stop/restore USB and stop Bluetooth. If Android reports a signing conflict, uninstall the old preview manually, then install the release APK; uninstalling removes app settings and root permissions may need granting again. Do not uninstall while rooted USB is active. Future releases retain this production identity and can update normally. See [signing](SIGNING.md).

## Build and validate

Use Flutter 3.38.7 / Dart 3.10.7, Java 17, Android SDK and NDK/CMake 3.22.1. Package: `com.cmwen.tablet_hid_gamepad`.

```sh
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build apk --debug
```

APK: `build/app/outputs/flutter-apk/app-debug.apk`. Release builds require a private signing configuration; see [SIGNING.md](SIGNING.md). GitHub workflows validate debug builds and create signed releases only when repository secrets are configured. No signing credentials are included.

See [observed hardware acceptance](docs/HARDWARE_ACCEPTANCE.md), [protocol and safety design](docs/ARCHITECTURE.md), [testing](TESTING.md) and [third-party notices](THIRD_PARTY_NOTICES.md). Licensed under [MIT](LICENSE). Built from [min-android-app-template](https://github.com/cmwen/min-android-app-template).

## Local language settings (experimental)

Open **Controller settings** (tune icon) for manual layout and independent left/
right stick deadzones. Defaults retain the existing 8% touch deadzone. Layout
was the only previously configurable setting; deadzones expose existing input
behavior as two new persisted settings. Both manual and language controls use
the same validated storage and neutralize held inputs before applying changes.

The default offline rule interpreter accepts phrases such as `set layout to
simple-rpg and increase left deadzone a little` or `set right deadzone to 12%`.
“A little” means one percentage point; the allowed range is 0–30%. Review the
current/proposed values, then Confirm or Cancel. Undo restores the last applied
transaction while settings remain unchanged. Unsupported clauses reject the
whole request; language commands cannot start transports, execute root commands,
or send controller inputs.

On supported Android ARM64 builds, optionally download Needle3 (~35 MB) for
local interpretation and Whistle (~17 MB) for push-to-talk transcription. The
UI reports unavailable runtime/model/platform states and keeps text/manual
settings available. Downloads are explicit and hash verified; inference is local
after provisioning. Microphone permission is requested only when starting voice
capture. Review/edit the transcript and tap Preview before applying settings.
See [design](docs/LOCAL_AI_DESIGN.md), [native compatibility](docs/CACTUS_COMPATIBILITY.md), [host evaluation and remaining device
checks](docs/LOCAL_AI_EVALUATION.md), and [device acceptance](docs/LOCAL_AI_DEVICE_EVALUATION.md). On the tested Lenovo,
Needle rejected all 14 supported requests at the unchanged confidence threshold
and produced exact tools/arguments on only 8/14; retain Rule as the default. One
synthetic Whistle clip was transcribed incorrectly. Live microphone and UI
apply/undo acceptance remain pending; no connectivity-disabled or new Windows
HID acceptance result is claimed.

## Adaptive fingers prototype

The header hand icon opens an opt-in, guided finger-calibration surface. Tap/hold buttons and thumb-drag sticks feed the existing HID connection; fixed layouts remain available. Calibrate one or more fingers, then Play and lift resting contacts before their first action. See [prototype instructions and limitations](docs/ADAPTIVE_INPUT.md) and the exact, still-Proposed [ADR-001](docs/adr/001-adaptive-ten-finger-touch-gamepad.md). Hardware ten-point feasibility and eyes-free usability remain unverified.
