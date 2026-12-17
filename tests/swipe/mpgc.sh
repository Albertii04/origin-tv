#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
bash tests/swipe/run.sh
for test in tests/swipe/fluid.c tests/swipe/motion.c; do
  cc -std=c11 -O1 -Wall -Wextra -Isrc "$test" src/core/swipe.c -lm -o build/mpgc-motion
  build/mpgc-motion
done
