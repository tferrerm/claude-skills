#!/usr/bin/env bash
# video2notes.sh — From a video, generate:
#   - transcript.srt / transcript.txt   (whisper.cpp)
#   - frames/*.jpg                      (representative screenshots)
#   - frames.tsv                        (index: file, seconds, timestamp, source)
#
# Screenshot selection:
#   1. Scene-change detection on keyframes (fast: only keyframes are decoded).
#   2. Keep the strongest changes, at least MIN_GAP seconds apart, up to MAX_FRAMES.
#   3. Fill any stretch longer than MAX_GAP seconds without a capture with evenly spaced ones.
#
# Requirements: ffmpeg, ffprobe, whisper-cli (brew install ffmpeg whisper-cpp)
# example usage: ./video2notes.sh -m ./ggml-small.bin -l es "quimica.mp4"
# where "ggml-small.bin" is the model that can be found here:
# https://huggingface.co/ggerganov/whisper.cpp/blob/main/ggml-small.bin

set -euo pipefail

# Force "." as decimal separator: ffprobe/ffmpeg always use it, but awk/sort/printf
# follow the user's locale (e.g. es_AR uses ","), which breaks timestamps.
export LC_ALL=C

usage() {
  cat <<EOF
Usage: $(basename "$0") [options] video.mp4

Options:
  -m MODEL   whisper.cpp model (.bin). Default: \$WHISPER_MODEL
  -l LANG    Audio language: en, es, ... or auto (default: auto)
  -o DIR     Output directory (default: <video name>_notes)
  -t VALUE   Scene-change threshold 0-1, lower = more sensitive (default: 0.3)
  -g SECS    Minimum gap between scene captures (default: 45)
  -G SECS    Maximum gap without any capture (default: 300)
  -n NUM     Maximum number of scene-based captures (default: 60)
  -T         Skip transcription (screenshots only)
  -k         Keep the extracted .wav file
  -h         Show this help
EOF
  exit "${1:-0}"
}

MODEL="${WHISPER_MODEL:-}"
SPEECH_LANG="auto"
OUT_DIR=""
SCENE_THRESHOLD=0.3
MIN_GAP=45
MAX_GAP=300
MAX_FRAMES=60
TRANSCRIBE=1
KEEP_WAV=0
WHISPER_BIN="${WHISPER_BIN:-whisper-cli}"

while getopts "m:l:o:t:g:G:n:Tkh" opt; do
  case "$opt" in
    m) MODEL="$OPTARG" ;;
    l) SPEECH_LANG="$OPTARG" ;;
    o) OUT_DIR="$OPTARG" ;;
    t) SCENE_THRESHOLD="$OPTARG" ;;
    g) MIN_GAP="$OPTARG" ;;
    G) MAX_GAP="$OPTARG" ;;
    n) MAX_FRAMES="$OPTARG" ;;
    T) TRANSCRIBE=0 ;;
    k) KEEP_WAV=1 ;;
    h) usage 0 ;;
    *) usage 1 ;;
  esac
done
shift $((OPTIND - 1))
[[ $# -eq 1 ]] || usage 1

INPUT="$1"
[[ -f "$INPUT" ]] || { echo "Error: '$INPUT' not found" >&2; exit 1; }

# --- Dependency checks (fail early) -------------------------------------------
for bin in ffmpeg ffprobe; do
  command -v "$bin" >/dev/null || { echo "Error: $bin not installed" >&2; exit 1; }
done
if (( TRANSCRIBE )); then
  command -v "$WHISPER_BIN" >/dev/null || { echo "Error: $WHISPER_BIN not installed" >&2; exit 1; }
  [[ -n "$MODEL" && -f "$MODEL" ]] || {
    echo "Error: whisper model not found. Use -m /path/model.bin or export WHISPER_MODEL" >&2; exit 1; }
fi

BASENAME="$(basename "${INPUT%.*}")"
OUT_DIR="${OUT_DIR:-${BASENAME}_notes}"
FRAMES_DIR="$OUT_DIR/frames"
mkdir -p "$FRAMES_DIR"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

to_hms() {  # seconds (may be decimal) -> HH:MM:SS
  local s=${1%.*}
  printf "%02d:%02d:%02d" $(( s / 3600 )) $(( s % 3600 / 60 )) $(( s % 60 ))
}

DURATION=$(ffprobe -v error -show_entries format=duration \
           -of default=noprint_wrappers=1:nokey=1 "$INPUT")
echo "==> $INPUT ($(to_hms "$DURATION"))"

# --- 1. Scene-change detection --------------------------------------------------
echo "==> Detecting scene changes..."
ffmpeg -nostdin -hide_banner -loglevel error -skip_frame nokey -i "$INPUT" -an \
  -vf "scale=320:-2,select='gt(scene,${SCENE_THRESHOLD})',metadata=print:file=${TMP_DIR}/scenes.txt" \
  -f null - || true
touch "$TMP_DIR/scenes.txt"

# Candidates "time score". Capture 1s after the change to avoid transition blur.
# Always include a frame near the start (title slide), with top priority.
{
  awk -v dur="$DURATION" '
    /pts_time:/ { split($0, a, "pts_time:"); t = a[2] + 1; if (t > dur - 1) t = dur - 1 }
    /scene_score=/ { split($0, b, "="); printf "%.2f %s\n", t, b[2] }
  ' "$TMP_DIR/scenes.txt"
  awk -v dur="$DURATION" 'BEGIN { t = (dur > 10) ? 5 : 0; printf "%.2f 2\n", t }'
} > "$TMP_DIR/candidates.txt"

# --- 2. Greedy selection: strongest changes first, respecting MIN_GAP ----------
sort -k2,2gr "$TMP_DIR/candidates.txt" | awk -v gap="$MIN_GAP" -v max="$MAX_FRAMES" '
  {
    t = $1; ok = 1
    for (i = 1; i <= n; i++) { d = t - sel[i]; if (d < 0) d = -d; if (d < gap) { ok = 0; break } }
    if (ok) { sel[++n] = t; print t, "scene" }
    if (n >= max) exit
  }' | sort -g > "$TMP_DIR/selected.txt"

# --- 3. Fill long stretches without captures ------------------------------------
awk -v maxgap="$MAX_GAP" -v dur="$DURATION" '
  { t[++n] = $1; src[n] = $2 }
  END {
    prev = 0
    for (i = 1; i <= n + 1; i++) {
      cur = (i <= n) ? t[i] : dur
      g = cur - prev
      if (g > maxgap) {
        k = int(g / maxgap); step = g / (k + 1)
        for (j = 1; j <= k; j++) printf "%.2f interval\n", prev + j * step
      }
      if (i <= n) printf "%.2f %s\n", cur, src[i]
      prev = cur
    }
  }' "$TMP_DIR/selected.txt" > "$TMP_DIR/final.txt"

# --- 4. Extract the frames ------------------------------------------------------
TOTAL=$(wc -l < "$TMP_DIR/final.txt" | tr -d ' ')
echo "==> Extracting $TOTAL screenshots..."
printf "file\tseconds\ttimestamp\tsource\n" > "$OUT_DIR/frames.tsv"
idx=0
while read -r t src; do
  idx=$((idx + 1))
  hms="$(to_hms "$t")"
  file="frame_$(printf %03d "$idx")_${hms//:/-}.jpg"
  ffmpeg -nostdin -hide_banner -loglevel error -y -ss "$t" -i "$INPUT" \
    -frames:v 1 -vf "scale='min(1280,iw)':-2" -q:v 3 "$FRAMES_DIR/$file"
  printf "%s\t%s\t%s\t%s\n" "$file" "$t" "$hms" "$src" >> "$OUT_DIR/frames.tsv"
done < "$TMP_DIR/final.txt"

# --- 5. Transcription -----------------------------------------------------------
if (( TRANSCRIBE )); then
  WAV="$OUT_DIR/audio.wav"
  echo "==> Extracting audio..."
  ffmpeg -nostdin -hide_banner -loglevel error -y -i "$INPUT" -vn \
    -ar 16000 -ac 1 -c:a pcm_s16le "$WAV"
  echo "==> Transcribing with whisper (this takes a while)..."
  "$WHISPER_BIN" -m "$MODEL" -l "$SPEECH_LANG" -otxt -osrt \
    -of "$OUT_DIR/transcript" -f "$WAV"
  (( KEEP_WAV )) || rm -f "$WAV"
fi

echo "==> Done: $OUT_DIR"
ls -1 "$OUT_DIR"
