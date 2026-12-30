#!/usr/bin/env bash

# Android Icon Generator Script
# Generates notification icons and monochrome launcher icons from SVG source
# Usage: ./generate_android_icons.sh

set -e

# Configuration
SVG_SOURCE="assets/scrunchee.svg"
ANDROID_RES="android/app/src/main/res"
TEMP_DIR="/tmp/android_icons_$$"

# Check if source SVG exists
if [ ! -f "$SVG_SOURCE" ]; then
    echo "Error: $SVG_SOURCE not found"
    exit 1
fi

# Check for required tools. Either rsvg-convert or resvg can rasterize the
# source SVG - prefer rsvg-convert if both are present since the padding
# branch below was written against its --keep-aspect-ratio behavior.
if command -v rsvg-convert &> /dev/null; then
    SVG_RASTERIZER="rsvg-convert"
elif command -v resvg &> /dev/null; then
    SVG_RASTERIZER="resvg"
else
    echo "Error: no SVG rasterizer found. Install rsvg-convert (brew install librsvg) or resvg (https://github.com/linebender/resvg/releases)."
    exit 1
fi

# Either ImageMagick or Python3+Pillow can do the padding/silhouette work
# below - prefer ImageMagick if present since that's what this script was
# originally written against.
if command -v magick &> /dev/null; then
    IMAGE_TOOL="magick"
elif command -v convert &> /dev/null; then
    IMAGE_TOOL="convert"
elif command -v python3 &> /dev/null && python3 -c "import PIL" &> /dev/null; then
    IMAGE_TOOL="pillow"
else
    echo "Error: no image tool found. Install ImageMagick (brew install imagemagick) or Python3 + Pillow (pip install --user Pillow)."
    exit 1
fi

# Render an SVG to a transparent-background PNG using whichever rasterizer
# was detected above. Pass no width/height to render at the SVG's natural
# intrinsic size (both tools default to a transparent background and
# preserve aspect ratio when only one dimension - or neither - is given).
render_svg() {
    local svg=$1
    local out=$2
    local w=$3
    local h=$4

    if [ "$SVG_RASTERIZER" = "rsvg-convert" ]; then
        if [ -n "$w" ]; then
            rsvg-convert -w "$w" -h "$h" --background-color=transparent "$svg" -o "$out"
        else
            rsvg-convert --keep-aspect-ratio --background-color=transparent "$svg" -o "$out"
        fi
    else
        if [ -n "$w" ]; then
            resvg -w "$w" -h "$h" "$svg" "$out"
        else
            resvg "$svg" "$out"
        fi
    fi
}

PILLOW_HELPER="scripts/android_icon_helpers.py"

# Shrink `input` to fit within size x size (preserving aspect ratio) and
# center it on a transparent size x size canvas.
pad_to_square() {
    local input=$1
    local output=$2
    local size=$3

    if [ "$IMAGE_TOOL" = "pillow" ]; then
        python3 "$PILLOW_HELPER" pad "$input" "$output" "$size"
    else
        "$IMAGE_TOOL" "$input" \
            -resize "${size}x${size}" \
            -gravity center \
            -background transparent \
            -extent "${size}x${size}" \
            "$output"
    fi
}

# Recolor `input`'s alpha shape as a solid-white RGBA silhouette, same size
# as the input.
to_white_silhouette() {
    local input=$1
    local output=$2
    local size=$3

    if [ "$IMAGE_TOOL" = "pillow" ]; then
        python3 "$PILLOW_HELPER" silhouette "$input" "$output"
    else
        "$IMAGE_TOOL" "$input" \
            -alpha extract \
            "$TEMP_DIR/alpha_mask.png"

        "$IMAGE_TOOL" -size "${size}x${size}" xc:white \
            "$TEMP_DIR/alpha_mask.png" \
            -alpha off \
            -compose copy-opacity \
            -composite \
            -define png:color-type=6 \
            "$output"
    fi
}

# Create temp directory
mkdir -p "$TEMP_DIR"

echo "🎨 Generating Android icons from $SVG_SOURCE..."

# Function to generate white silhouette icon
generate_white_icon() {
    local size=$1
    local output=$2

    # Get SVG dimensions to detect if it's non-square
    local svg_viewbox=$(grep -o 'viewBox="[^"]*"' "$SVG_SOURCE" | sed 's/viewBox="//;s/"//')
    local svg_width=$(echo "$svg_viewbox" | awk '{print $3}')
    local svg_height=$(echo "$svg_viewbox" | awk '{print $4}')

    # Convert SVG to PNG, preserving aspect ratio
    if [ "$(awk -v a="$svg_width" -v b="$svg_height" 'BEGIN { print (a != b) }')" = "1" ]; then
        # Non-square SVG: render at size and add padding to center it
        render_svg "$SVG_SOURCE" "$TEMP_DIR/temp_unpadded.png"

        # Center the image in a square canvas with transparent padding
        pad_to_square "$TEMP_DIR/temp_unpadded.png" "$TEMP_DIR/temp.png" "$size"
    else
        # Square SVG: convert directly
        render_svg "$SVG_SOURCE" "$TEMP_DIR/temp.png" "$size" "$size"
    fi

    # Convert to white silhouette: extract alpha, fill with white, apply alpha
    to_white_silhouette "$TEMP_DIR/temp.png" "$output" "$size"

    echo "  ✓ Generated $(basename $output) (${size}x${size}px)"
}

# Generate Notification Icons (24dp base)
echo ""
echo "📱 Generating notification icons (ic_stat_notification.png)..."

# Notification icon densities: 24dp base
# mdpi=1x, hdpi=1.5x, xhdpi=2x, xxhdpi=3x, xxxhdpi=4x
declare -A NOTIF_SIZES=(
    ["mdpi"]=24
    ["hdpi"]=36
    ["xhdpi"]=48
    ["xxhdpi"]=72
    ["xxxhdpi"]=96
)

for density in "${!NOTIF_SIZES[@]}"; do
    size=${NOTIF_SIZES[$density]}
    output_dir="$ANDROID_RES/drawable-$density"
    mkdir -p "$output_dir"
    generate_white_icon "$size" "$output_dir/ic_stat_notification.png"
done

# Generate Monochrome Launcher Icons (108dp base)
echo ""
echo "🚀 Generating monochrome launcher icons (ic_launcher_monochrome.png)..."

# Monochrome launcher icon densities: 108dp base
# mdpi=1x, hdpi=1.5x, xhdpi=2x, xxhdpi=3x, xxxhdpi=4x
declare -A MONO_SIZES=(
    ["mdpi"]=108
    ["hdpi"]=162
    ["xhdpi"]=216
    ["xxhdpi"]=324
    ["xxxhdpi"]=432
)

for density in "${!MONO_SIZES[@]}"; do
    size=${MONO_SIZES[$density]}
    output_dir="$ANDROID_RES/mipmap-$density"
    mkdir -p "$output_dir"
    generate_white_icon "$size" "$output_dir/ic_launcher_monochrome.png"
done

# Clean up
rm -rf "$TEMP_DIR"

echo ""
echo "✅ All icons generated successfully!"
echo ""
echo "Icon locations:"
echo "  • Notification icons: $ANDROID_RES/drawable-*/ic_stat_notification.png"
echo "  • Monochrome icons: $ANDROID_RES/mipmap-*/ic_launcher_monochrome.png"
echo ""
echo "To apply changes, rebuild the app: flutter clean && flutter build apk"
