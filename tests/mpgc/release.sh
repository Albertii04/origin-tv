#!/bin/bash
# Smoke checks for a locally signed personal tvOS package. Never read or log its signing profile.
set -euo pipefail
app="${1:?Pass the path to the signed tvOS .app}"
test -d "$app"
test "$(plutil -extract CFBundleDisplayName raw "$app/Info.plist")" = MPGC.TV
test "$(plutil -extract CFBundleSupportedPlatforms.0 raw "$app/Info.plist")" = AppleTVOS
test -s "$app/Assets.car"
test -s "$app/Intro.mp4"
test -s "$app/Intro.png"
shelf="$app/PlugIns/MPGCShelf.appex"
test -s "$shelf/MPGCShelf"
test "$(plutil -extract NSExtension.NSExtensionPointIdentifier raw "$shelf/Info.plist")" = com.apple.tv-top-shelf
codesign --verify --strict "$shelf"
test -s "$app/Providers/atp.jpg"
test -s "$app/Providers/hbm.jpg"
for provider in nfx dnp hbm atp amp; do
  test -s "$app/Providers/$provider.png"
done
if [[ -n "${2:-}" ]]; then
  for image in "$app"/Providers/*.{png,jpg} "$app"/Intro.{mp4,png}; do
    cmp "$image" "$2/${image#"$app/"}"
  done
  echo 'iPhone and Apple TV dock and launch assets match'
fi
test -s "$app/Frameworks/libmpv.dylib"
test -s "$app/libsbengine.dylib"
test ! -e "$app/qa.mp4"
for asset in MPGC-spa.mkv MPGC-eng.mkv eng.meta spa.meta; do test ! -e "$app/$asset"; done
test ! -e "$app/english.mkv"
test ! -e "$app/cast.mkv"
bin="$app/$(plutil -extract CFBundleExecutable raw "$app/Info.plist")"
build=$(plutil -extract CFBundleVersion raw "$app/Info.plist")
test "$(plutil -extract CFBundleShortVersionString raw "$app/Info.plist")" = "$build"
test "$(plutil -extract version raw "$app/appinfo.json")" = "$build"
if strings "$bin" | grep -E 'betterstremio.github.io/updates/|api.github.com/repos/betterstremio/origin/releases|Version, updates, logs and support|Check for updates automatically' >/dev/null; then
  echo 'Unexpected upstream updater in tvOS package' >&2
  exit 1
fi
codesign --verify --deep --strict "$app"
xcrun vtool -show-build "$bin" | grep 'platform TVOS'
otool -L "$bin" | grep AVKit.framework
nm -gU "$app/libsbengine.dylib" | grep _sbe_get
strings "$bin" | grep -Fx MPFocusButton
strings "$bin" | grep -Fx MPStage
strings "$bin" | grep -Fx MPOptionController
otool -L "$bin" | grep SwiftUI.framework
for symbol in MPMediaBlock MPPreferencesController MPNavigationController MPResultGridController MPSheetController MPTimelineController videotoolbox-copy; do
  strings "$bin" | grep -Fx "$symbol"
done
for source in mpBalandro mpAlfa; do strings "$bin" | grep -Fx "$source"; done
if strings "$bin" | grep -E 'MP_QA|QA42|QAResponder|qaWinner|qaSaver|qaPrimed|qaPayload|qaPeerStart|MPGC-test|https://test\.invalid/' >/dev/null; then
  echo 'Unexpected device test harness in release' >&2
  exit 1
fi
strings "$bin" | grep -Fx MPResults
if [ -f "$app/Outpace-LICENSE" ]; then
  test -s "$app/Outpace.md"
  grep -q 'AFFERO GENERAL PUBLIC LICENSE' "$app/Outpace-LICENSE"
  strings "$bin" | grep -Fx 'mpgc-live'
fi
echo 'MPGC.TV release checks passed'
