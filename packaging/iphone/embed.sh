#!/bin/bash
set -euo pipefail
cd "$SRCROOT"
app="$TARGET_BUILD_DIR/$WRAPPER_NAME"
mkdir -p "$app/Frameworks"
cp build/apple/phone/mpv/*.dylib build/apple/phone/libsbengine.dylib "$app/Frameworks/"
for lib in "$app"/Frameworks/*.dylib; do
  codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" --timestamp=none "$lib"
done
cp packaging/tvos/Providers/*.png "$app/"
cp build/apple/tv/{Outpace-LICENSE,MatchSources.plist} "$app/"
cp LICENSE "$app/MPGC-GPL.txt"
cp -R third_party/licenses "$app/"
for scale in 2 3; do
  size=$((60*scale))
  sips -c 768 768 -z "$size" "$size" packaging/tvos/MPGC-Large.png --out "$app/AppIcon60x60@${scale}x.png" >/dev/null
done
