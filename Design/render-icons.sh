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

# Share the rounded full-colour artwork between the header and privacy cover.
sips -z 384 384 "$painting" --out "$tmp/art.png" >/dev/null
art=$(base64 < "$tmp/art.png" | tr -d '\n')
cat > "$tmp/mark.svg" <<EOF_MARK
<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="384" height="384">
  <clipPath id="mask"><rect width="384" height="384" rx="86"/></clipPath>
  <image width="384" height="384" clip-path="url(#mask)" xlink:href="data:image/png;base64,$art"/>
</svg>
EOF_MARK
rsvg-convert "$tmp/mark.svg" -o "$ios/Mark.imageset/Mark.png"
cp "$ios/Mark.imageset/Mark.png" "$android/assets/Mark.png"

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

# Keep the small tab and themed Android icons legible in one colour.
rsvg-convert -w 96 Design/garden.svg -o "$ios/Palm.imageset/Palm.png"
cp "$ios/Palm.imageset/Palm.png" "$android/assets/Palm.png"
sed 's/viewBox="0 0 100 100"/viewBox="-40 -40 180 180"/' Design/garden.svg |
    rsvg-convert -w 432 -o "$res/garden_monochrome.png"
