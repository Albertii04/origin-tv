set -eu
origin="$MPGC_ROOT"
cxx="$(xcrun -f clang++)"
flags=(-target arm64-apple-tvos17.0 -isysroot "$(xcrun --sdk appletvos --show-sdk-path)" -std=c++20 -Os -fvisibility=hidden -fvisibility-inlines-hidden -ffile-prefix-map="$PWD=/engine")
"$cxx" "${flags[@]}" -c -Isrc/include -I"$origin/src" "$origin/tools/engine/sbengine.cpp" -o sbengine.o
if [ "$#" -gt 0 ]; then exit; fi
"$cxx" "${flags[@]}" -dynamiclib sbengine.o build/libnuvio_engine.a build/_deps/nuvio_libtorrent-build/libtorrent-rasterbar.a ssl/lib/libssl.a ssl/lib/libcrypto.a -framework Security -framework CoreFoundation -framework SystemConfiguration -Wl,-dead_strip -Wl,-exported_symbol,_sbe_get -Wl,-install_name,@rpath/libsbengine.dylib -Wl,-x -o libsbengine.dylib
xcrun vtool -show-build libsbengine.dylib
nm -gU libsbengine.dylib
otool -L libsbengine.dylib
