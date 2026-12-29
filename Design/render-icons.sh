#!/bin/sh
# Run with librsvg installed. Generated PNGs are checked in for both builds.
set -eu
cd "$(dirname "$0")/.."
ios=Tabfold/Assets.xcassets
android=android/app/src/main
res=$android/res/drawable-nodpi
svg=Design/garden.svg

rsvg-convert -w 1024 "$svg" -o "$ios/AppIcon.appiconset/Tabfold.png"

# The in-app mark fills a 96pt square, with a small transparent margin.
render_mark() {
    sed -e '/id="background"/d' -e "s/viewBox=\"0 0 1024 1024\"/viewBox=\"$1\"/" "$svg" |
        rsvg-convert -w "$2" -o "$3"
}
render_mark '124 124 776 776' 288 "$ios/Mark.imageset/Mark.png"
cp "$ios/Mark.imageset/Mark.png" "$android/assets/Mark.png"

# Android masks the center 72dp of a 108dp adaptive icon.
render_mark '-256 -256 1536 1536' 432 "$res/garden_foreground.png"
sed '/<g id="garden"/,/<\/g>/d' "$svg" | rsvg-convert -w 432 -o "$res/garden_background.png"
