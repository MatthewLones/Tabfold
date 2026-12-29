#!/bin/sh
# The opaque 1024px iOS icon is the source painting. Run with librsvg
# and macOS sips to package it for both clients.
set -eu
cd "$(dirname "$0")/.."
ios=Tabfold/Assets.xcassets
android=android/app/src/main
res=$android/res/drawable-nodpi
painting=$ios/AppIcon.appiconset/Tabfold.png
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Supply the painting only to the Android launcher.
sips -z 384 384 "$painting" --out "$tmp/art.png" >/dev/null
art=$(base64 < "$tmp/art.png" | tr -d '\n')

# Mirror the margins outside the launcher's 72dp viewport so adaptive
# icon motion can reveal more foliage without cropping the sun at rest.
cat > "$tmp/launcher.svg" <<EOF_ICON
<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="432" height="432" viewBox="-72 -72 432 432">
  <defs>
    <image id="scene" width="288" height="288" xlink:href="data:image/png;base64,$art"/>
    <g id="row">
      <use xlink:href="#scene" transform="scale(-1 1)"/>
      <use xlink:href="#scene"/>
      <use xlink:href="#scene" transform="translate(576 0) scale(-1 1)"/>
    </g>
  </defs>
  <use xlink:href="#row" transform="scale(1 -1)"/>
  <use xlink:href="#row"/>
  <use xlink:href="#row" transform="translate(0 576) scale(1 -1)"/>
</svg>
EOF_ICON
rsvg-convert "$tmp/launcher.svg" -o "$res/garden_foreground.png"

# Themed Android launcher icon.
sed 's/viewBox="0 0 100 100"/viewBox="-40 -40 180 180"/' Design/garden.svg |
    rsvg-convert -w 432 -o "$res/garden_monochrome.png"
