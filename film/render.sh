#!/usr/bin/env bash
# Draws the film and packs it as turn.mp4 and turn.gif. Needs Blood and FFmpeg.
set -e -o pipefail
cd "$(dirname "$0")"
top=$(mktemp -d)
trap 'rm -rf "$top"' EXIT
blood build film.main --release -o "$top/film"
jobs=()
for part in 0 1 2; do # 1650 frames
    "$top/film" $((part * 550)) $((part * 550 + 550)) |
        ffmpeg -v error -y -f rawvideo -pix_fmt rgba -s 1280x720 -r 50 -i - -c:v libx264rgb -preset ultrafast -qp 0 "$top/$part.mkv" &
    jobs+=($!)
    echo "file $part.mkv" >>"$top/list"
done
for job in "${jobs[@]}"; do wait "$job"; done
ffmpeg -v error -y -f concat -i "$top/list" -c copy "$top/all.mkv"
ffmpeg -v error -y -i "$top/all.mkv" -map_metadata -1 -c:v libx264 -preset slow -crf 20 -pix_fmt yuv420p -movflags +faststart turn.mp4 &
ffmpeg -v error -y -i "$top/all.mkv" -vf "fps=20,scale=860:-1:flags=area,split[a][b];[a]palettegen=max_colors=64:stats_mode=diff[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" turn.gif
wait $!
