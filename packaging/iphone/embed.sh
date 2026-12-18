#!/bin/bash
set -euo pipefail
cd "$SRCROOT"
app="$TARGET_BUILD_DIR/$WRAPPER_NAME"
mkdir -p "$app/Frameworks"
cp build/apple/phone/mpv/*.dylib build/apple/phone/libsbengine.dylib "$app/Frameworks/"
for lib in "$app"/Frameworks/*.dylib; do
  codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" --timestamp=none "$lib"
done
mkdir -p "$app/Providers"
cp packaging/tvos/Providers/*.{png,jpg} "$app/Providers/"
cp build/apple/tv/{Outpace-LICENSE,MatchSources.plist} "$app/"
cp LICENSE "$app/MPGC-GPL.txt"
cp -R third_party/licenses "$app/"
cp packaging/iphone/AppIcon60x60*.png "$app/"
cp packaging/apple/Intro.{mp4,png} "$app/"
