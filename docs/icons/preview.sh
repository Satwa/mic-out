#!/bin/zsh
# Draws the pictures of this folder again, after a change to an icon.
set -e
cd ${0:a:h}/../..
work=$(mktemp -d)
trap 'rm -rf $work' EXIT
# Icon Composer's own renderer: it shows the depth and the rounded square that macOS adds.
renderer="$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool"
for size in 512 128 32 16; do
  "$renderer" Support/AppIcon.icon --export-image --output-file $work/app-icon-$size.png \
    --platform macOS --rendition Default --width $size --height $size --scale 1 >/dev/null
done
ICON_PREVIEWS=$work swift test -j 4 --filter Previews
mv $work/menu-bar.png $work/app-icon.png docs/icons/
