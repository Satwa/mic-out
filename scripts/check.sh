#!/bin/zsh
# Everything a pull request must pass. It runs on this Mac: GitHub bills macOS runners at ten times the normal rate.
set -e
cd ${0:a:h}/..
swift format lint --strict --recursive Sources Tests Package.swift &
lint=$!
swift build --build-tests
swift test --skip-build --parallel
wait $lint
