#!/bin/zsh
set -euo pipefail

root=${0:A:h:h}
output="$root/dist/一刻.app"
cache="$root/.build/module-cache"
staging=$(mktemp -d "${TMPDIR:-/tmp}/moment-build.XXXXXXXX")
trap 'rm -rf "$staging"' EXIT
bundle="$staging/一刻.app"
contents="$bundle/Contents"
mkdir -p "$cache" "$root/dist" "$contents/Resources" "$contents/MacOS"

cp -X "$root/Packaging/Info.plist" "$contents/Info.plist"
for asset in AppIcon.icns GinsanPet.png GinsanSip.png; do
    cp -X "$root/Resources/$asset" "$contents/Resources/$asset"
done

sdk=$(xcrun --sdk macosx --show-sdk-path)
for arch in arm64 x86_64; do
    xcrun --sdk macosx swiftc -parse-as-library -swift-version 5 -O -whole-module-optimization \
        -module-name MomentBlock -module-cache-path "$cache" \
        -target "${arch}-apple-macosx13.0" -sdk "$sdk" \
        "$root"/Sources/*.swift -o "$staging/MomentBlock-$arch"
done
xcrun lipo -create "$staging/MomentBlock-arm64" "$staging/MomentBlock-x86_64" \
    -output "$contents/MacOS/MomentBlock"
plutil -lint "$contents/Info.plist"
codesign --force --sign - --timestamp=none "$bundle"
codesign --verify --strict "$bundle"

if [[ -L "$output" ]]; then
    print -u2 "输出位置是符号链接，请检查 $output"
    exit 1
fi
if [[ -e "$output" ]]; then
    identifier=$(plutil -extract CFBundleIdentifier raw -o - "$output/Contents/Info.plist")
    if [[ "$identifier" != "local.yike.MomentBlock" ]]; then
        print -u2 "输出位置已有其他应用，请检查 $output"
        exit 1
    fi
    mv "$output" "$staging/previous.app"
fi
if ! mv "$bundle" "$output"; then
    if [[ -d "$staging/previous.app" ]]; then mv "$staging/previous.app" "$output"; fi
    exit 1
fi
codesign --verify --deep --strict "$output"
print -r -- "$output"
