#!/usr/bin/env bash
set -euo pipefail
repo_root="$(cd "$(dirname "$0")/.." && pwd)"
revision=d6c7d6a2e9655505e0f8e23339356dd1705900eb
output="$repo_root/android/app/src/main/cpp/needle"
mkdir -p "$output/arm64-v8a"
curl -fL --retry 2 "https://huggingface.co/Cactus-Compute/needle3/resolve/$revision/android-arm64/libneedle.a" -o "$output/arm64-v8a/libneedle.a.download"
printf '%s  %s\n' 7aa6de6132a22bf45f5e903425feb66f159ad46f47fa558921bc4fd02c3a2fa0 "$output/arm64-v8a/libneedle.a.download" | sha256sum -c -
mv "$output/arm64-v8a/libneedle.a.download" "$output/arm64-v8a/libneedle.a"
curl -fL --retry 2 "https://huggingface.co/Cactus-Compute/needle3/resolve/$revision/android-arm64/needle.h" -o "$output/needle.h"
