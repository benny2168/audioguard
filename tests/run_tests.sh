#!/usr/bin/env bash
set -euo pipefail

mkdir -p build
swiftc -O src/AudioGuardLogic.swift tests/AudioGuardTests.swift \
    -o build/AudioGuardTests \
    -framework CoreAudio

./build/AudioGuardTests
