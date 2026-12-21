#!/bin/bash
# Run from the repository root on macOS with Cairo, FFmpeg (with libx265), Node and clang++.
set -euo pipefail
src="${SRC:-$PWD/docs/design/intro}"
app="${APP:-$PWD/mobile/Sanchara/Resources}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
curl -fsSL https://assets.science.nasa.gov/content/dam/science/cds/svs/a000000/a003600/a003615/flat_earth03.jpg -o earth.jpg
curl -fsSL https://assets.science.nasa.gov/content/dam/science/cds/svs/a000000/a004700/a004720/lroc_color_2k.jpg -o moon.jpg
for name in earth moon; do
  ffmpeg -loglevel error -i "$name.jpg" -pix_fmt rgb24 -f rawvideo "$name.rgb"
done
node "$src/score.cjs"
ffmpeg -loglevel error -f f32le -ar 48000 -ac 2 -i score-raw.f32 -af loudnorm=I=-22:TP=-2:LRA=7 -ar 48000 -c:a pcm_s24le score.wav
# Cairo's flags as installed (Homebrew puts an Intel build under /usr/local).
arch=$(file "$(pkg-config --variable=libdir cairo)/libcairo.dylib" | grep -q arm64 && echo arm64 || echo x86_64)
clang++ -arch "$arch" -std=c++17 -O3 $(pkg-config --cflags --libs cairo) "$src/film.cpp" -o film
# BT.709 for the RGB to YUV step, and tagged as such, so the app's lime
# decodes as the app's lime.
./film | ffmpeg -y -loglevel error -f rawvideo -pix_fmt bgra -s 1080x1920 -r 24 -i - -i score.wav \
  -vf scale=out_color_matrix=bt709:out_range=tv,format=yuv420p10le \
  -c:v libx265 -tag:v hvc1 -preset slow -crf 22 -x265-params log-level=error:keyint=48:aq-mode=3:colorprim=bt709:transfer=bt709:colormatrix=bt709:range=limited \
  -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv \
  -c:a aac -b:a 128k -movflags +faststart "$app/AstryaIntro.mp4"
