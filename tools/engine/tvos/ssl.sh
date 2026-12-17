set -eu
dest="$PWD/ssl"
cd openssl-3.5.9
CC="$(xcrun -f clang) -target arm64-apple-tvos15.0 -isysroot $(xcrun --sdk appletvos --show-sdk-path)" ./Configure darwin64-arm64-cc no-shared no-tests no-docs no-apps no-dso no-engine --prefix="$dest" --libdir=lib
make -j6 build_libs
make install_dev
