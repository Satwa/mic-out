#!/bin/zsh
# Everything a pull request must pass. It runs on this Mac: GitHub bills macOS runners at ten times the normal rate.
set -e
cd ${0:a:h}/..
swift format lint --strict --recursive Sources Tests Package.swift &
checks=($!)
# After a failure, the others would go on alone and slow the next build down.
trap 'kill $checks 2>/dev/null || true' EXIT
swift build --build-tests
# Screens are drawn one at a time on the main thread, so they get processes of their own. The last one takes every other
# test, so that a new suite can't be left out. Nothing is built any more: they don't need SwiftPM's lock.
swift test --skip-build --ignore-lock --filter 'ScreensTests\.ScreenshotTests' &
checks+=($!)
swift test --skip-build --ignore-lock --filter 'ScreensTests\.PanelViewTests' &
checks+=($!)
swift test --skip-build --ignore-lock --skip 'ScreensTests\.(ScreenshotTests|PanelViewTests)' &
checks+=($!)
for check in $checks; do wait $check; done
