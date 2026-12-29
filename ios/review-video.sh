#!/bin/bash
# Prepares a screen recording for App Review: covers what you point at, removes the date and
# location data, and shrinks it to under 10 MB. The recording itself is never changed.
#
#   ios/review-video.sh recording.mov frame 68.5
#       saves the picture at 68.5 seconds, full size, to measure what to cover
#   ios/review-video.sh recording.mov 67.2-69.8:90,955,600,75 67.2-69.8:430,2060,535,70
#       covers each area. FROM-TO is in seconds. LEFT,TOP,WIDTH,HEIGHT is in the recording's pixels.
#   ios/review-video.sh recording.mov nothing
#       covers nothing, for a recording without GitHub's approval page
set -euo pipefail
fail() { echo "error: $*" >&2; exit 1; }
command -v ffmpeg >/dev/null || fail "install ffmpeg first: brew install ffmpeg"
[[ $# -ge 2 ]] || { sed -n '2,/^set/s/^# \{0,1\}//p' "$0"; exit 1; }
[[ -f $1 ]] || fail "no such file: $1"
video="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
shift
cd "$(dirname "$0")"
out=build/review
mkdir -p "$out"

if [[ $1 == frame ]]; then
  [[ ${2:-} =~ ^[0-9]+(\.[0-9]+)?$ ]] || fail "give the time in seconds, like: frame 68.5"
  ffmpeg -v error -y -ss "$2" -i "$video" -frames:v 1 "$out/frame.png"
  echo "Saved ios/$out/frame.png"
  exit
fi

n='[0-9]+(\.[0-9]+)?'
filter=""
spans=()
if [[ $* != nothing ]]; then
  for area in "$@"; do
    [[ $area =~ ^($n)-($n):([0-9]+),([0-9]+),([0-9]+),([0-9]+)$ ]] || fail "can't read \"$area\". Use FROM-TO:LEFT,TOP,WIDTH,HEIGHT"
    from=${BASH_REMATCH[1]} to=${BASH_REMATCH[3]}
    awk "BEGIN { exit !($from < $to) }" || fail "\"$area\" ends before it starts"
    filter+="drawbox=x=${BASH_REMATCH[5]}:y=${BASH_REMATCH[6]}:w=${BASH_REMATCH[7]}:h=${BASH_REMATCH[8]}"
    filter+=":color=0x4a4a4a:t=fill:enable='between(t,$from,$to)',"
    # Areas covered at the same time share one sheet of pictures.
    [[ " ${spans[*]-} " == *" $from $to "* ]] || spans+=("$from $to")
  done
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
seconds=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$video")
# 8.5 MB in all, less 64 kbit/s for sound. The encoder can overshoot a little. A short video doesn't need more than 4 Mbit/s.
rate=$(awk "BEGIN { r = 8500 * 8 / $seconds - 64; print int(r > 4000 ? 4000 : r) }")
((rate >= 200)) || fail "at $seconds seconds, the recording is too long to fit in 10 MB"

echo "Covering and shrinking"
# The Mac's video hardware does the work, so this is quick and leaves the processor free.
ffmpeg -v error -y -hwaccel videotoolbox -i "$video" -map 0:v:0 -map '0:a:0?' \
  -vf "${filter}fps=30,scale=720:-2" -c:v hevc_videotoolbox -tag:v hvc1 -b:v "${rate}k" -pix_fmt yuv420p \
  -c:a aac -b:a 64k -map_metadata -1 -movflags +faststart "$work/review.mp4"

tags=$(ffprobe -v error -show_entries format_tags:stream_tags "$work/review.mp4")
! grep -qiE 'location|creation|author' <<<"$tags" || fail "the result still has date or location data"
(($(stat -f %z "$work/review.mp4") < 10000000)) || fail "the result is over 10 MB"
rm -f "$out"/check-*.jpg
mv "$work/review.mp4" "$out/review.mp4"
echo "Saved ios/$out/review.mp4, $(($(stat -f %z "$out/review.mp4") / 1000)) KB"

# Ten pictures a second, from half a second before each area is covered to half a second after.
i=0
for span in ${spans[@]+"${spans[@]}"}; do
  i=$((i + 1))
  read -r from to <<<"$span"
  start=$(awk "BEGIN { s = $from - 0.5; print (s < 0 ? 0 : s) }")
  length=$(awk "BEGIN { print $to + 0.5 - $start }")
  rows=$(awk "BEGIN { print int($length * 10 / 8) + 1 }")
  ffmpeg -v error -y -ss "$start" -t "$length" -i "$out/review.mp4" \
    -vf "fps=10,scale=240:-2,tile=8x$rows:padding=4" -frames:v 1 -q:v 3 "$out/check-$i.jpg"
done
if ((i)); then
  echo "Look at every picture in ios/$out/check-*.jpg, then watch the video before you send it"
else
  echo "Nothing is covered. Watch the video before you send it"
fi
