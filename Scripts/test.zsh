#!/bin/zsh
set -euo pipefail

root=${0:A:h:h}
out="$root/.build/tests"
cache="$root/.build/module-cache"
mkdir -p "$out" "$cache"
sdk=$(xcrun --sdk macosx --show-sdk-path)
target="$(uname -m)-apple-macosx13.0"
sources=()
for source in "$root"/Sources/*.swift; do
    if [[ "${source:t}" != MomentApp.swift ]]; then sources+=("$source"); fi
done
for suite in "$root"/Tests/*.swift; do
    name=${suite:t:r}
    print -r -- "$name"
    xcrun --sdk macosx swiftc -parse-as-library -swift-version 5 -Onone \
        -module-cache-path "$cache" -target "$target" -sdk "$sdk" \
        "${sources[@]}" "$suite" -o "$out/$name"
    "$out/$name"
done
