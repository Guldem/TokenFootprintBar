#!/bin/sh
# Renders the README images and assembles docs/images/demo.gif.
# Needs ffmpeg. Run from the repository root.
set -e
flutter test tool/demo_shots_test.dart
cd docs/images

# Seconds per frame: stills linger, cursor moves are short.
durations="1.6 0.5 1.6 0.5 1.6 0.9 0.9 0.9 0.9 0.5 1.8 0.5 1.8 0.5 2.8"
list=frames.txt
: > "$list"
i=0
for d in $durations; do
  f=$(printf 'frame-%02d.png' "$i")
  printf "file '%s'\nduration %s\n" "$f" "$d" >> "$list"
  i=$((i + 1))
done
# The concat demuxer needs the last file repeated to honour its duration.
printf "file '%s'\n" "$f" >> "$list"

ffmpeg -loglevel error -y -f concat -i "$list" \
  -vf "scale=660:-1:flags=lanczos,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=5" \
  -loop 0 demo.gif
rm -f frame-*.png "$list"
echo "Created docs/images/demo.gif"
