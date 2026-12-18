#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
mkdir -p build
xcrun clang -w -fblocks -fobjc-arc -c src/platform/tvos/MPGCData.m -o build/phone-data.o
xcrun swiftc -parse-as-library -import-objc-header src/platform/tvos/MPGCData.h src/platform/iphone/Library.swift src/platform/tvos/Source*.swift tests/mpgc/phone.swift build/phone-data.o -lz -o build/mpgc-phone
build/mpgc-phone "$@"
