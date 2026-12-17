set -eu
fetch(){ curl -LfsS --retry 2 --max-time 150 "$1" -o "$2"; }
(fetch https://archives.boost.io/release/1.86.0/source/boost_1_86_0.tar.bz2 boost.tar.bz2 && echo "1bed88e40401b2cb7a1f76d4bab499e352fa4d0c5f31c0dbae64e24d34d7513b  boost.tar.bz2"|shasum -a 256 -c - && tar -xjf boost.tar.bz2 boost_1_86_0/boost)
(fetch https://codeload.github.com/NuvioMedia/nuvio-engine/tar.gz/99a18601fa12858cc8c62576dc72b87edbd81b9a eng.tgz && mkdir -p src && tar -xzf eng.tgz -C src --strip-components=1 && cd src && git apply --whitespace=nowarn "$MPGC_ROOT/tools/engine/engine.patch" && echo PATCHED)
(fetch https://codeload.github.com/arvidn/libtorrent/tar.gz/740a0b9aeabe00e762cc0efe4a0f27593db2550b lt.tgz && mkdir -p lt && tar -xzf lt.tgz -C lt --strip-components=1 && cat lt/.gitmodules)
fetch https://codeload.github.com/arvidn/try_signal/tar.gz/105cce59972f925a33aa6b1c3109e4cd3caf583d sig.tgz
tar -xzf sig.tgz --strip-components=1 -C lt/deps/try_signal
fetch https://github.com/openssl/openssl/releases/download/openssl-3.5.9/openssl-3.5.9.tar.gz openssl.tgz
echo '603f5602e2eef00d77fbd429d34dcd5822bb301757a1bc9cdb24c670f1eb859a  openssl.tgz' | shasum -a 256 -c -
tar -xzf openssl.tgz
(cd src && git apply ../tvos.patch)
