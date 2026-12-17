set -eu
export PATH=/opt/homebrew/bin:$PATH
bash configure.sh >conf.log 2>&1 || { tail -20 conf.log;exit 1; }
ninja -C build -j6 -k 6 nuvio_engine >make.log 2>&1 || { grep 'error:' make.log|head -18;exit 1; }
tail -2 make.log
