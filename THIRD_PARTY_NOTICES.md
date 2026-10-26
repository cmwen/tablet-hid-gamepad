# Third-party notices

This project derives from `cmwen/min-android-app-template` under the MIT license. The original copyright (c) 2024 cmwen is retained in LICENSE.

The Android USB FunctionFS implementation and transport lifecycle code are adapted from [cmwen/lenovo-graphics-pad](https://github.com/cmwen/lenovo-graphics-pad), commit `2d80e27ecbb462fd2a19b857cf76d4321a52ed86`, under the MIT license (copyright cmwen). Adaptations replace identity, JNI/library names, ownership and HID descriptors with gamepad-specific equivalents. The repository LICENSE contains the MIT permission and warranty notice and applies to these adaptations.

Flutter and Android dependencies retain their own licenses, available through their package distributions.

The vendored Needle 3 Android static engine and C header are Copyright Cactus
Compute, Inc., distributed under Apache License 2.0. Source/model distribution:
https://huggingface.co/Cactus-Compute/needle3 at revision
`d6c7d6a2e9655505e0f8e23339356dd1705900eb`. The full license accompanies the
archive at `android/app/src/main/cpp/needle/LICENSE`. Optional downloaded Needle
and Whistle model weights are also identified as Apache-2.0 by their official
model cards. Exact revisions and checksums are in `docs/CACTUS_COMPATIBILITY.md`.
This app's loader and FFI wrappers are original integration code; the upstream
engine/archive has not been modified. No archived cactus-flutter code is included.
