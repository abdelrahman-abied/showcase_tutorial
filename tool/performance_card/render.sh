#!/bin/bash
# Re-renders preview/performance.gif from card.html.
# Needs: Node with playwright-core (npm i playwright-core), Google Chrome,
# ffmpeg and gifsicle.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="$here/../../preview/performance.gif"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir "$work/frames"

node "$here/render_frames.js" "$here/card.html" "$work/frames" 15 6

ffmpeg -v error -y -framerate 15 -i "$work/frames/f_%04d.png" \
  -vf "scale=1000:-2:flags=lanczos,palettegen=max_colors=128:stats_mode=diff" \
  "$work/pal.png"
ffmpeg -v error -y -framerate 15 -i "$work/frames/f_%04d.png" -i "$work/pal.png" \
  -filter_complex "[0:v]scale=1000:-2:flags=lanczos[x];[x][1:v]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle" \
  "$work/raw.gif"
gifsicle -O3 --lossy=20 "$work/raw.gif" -o "$out"
ls -la "$out"
