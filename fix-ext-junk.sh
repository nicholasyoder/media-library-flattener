#!/usr/bin/env bash
#
# fix-ext-junk.sh - Strip extra characters that appear after a known media
# file extension (e.g. "movie.mp4.part", "show.mkv~", "clip.mp4?dl=1").
# Renames files in-place under the given directory tree.
#
# Usage: fix-ext-junk.sh [-n] [-v] <dir>
#   -n  dry run - print what would happen without touching the filesystem
#   -v  verbose - log every file that gets renamed or skipped
#   -h  show this help

set -euo pipefail

EXTENSIONS=(
  mkv mp4 avi m4v mov wmv flv webm ts mpg mpeg
  mp3 flac aac m4a ogg wav
  srt sub idx ass vtt
)

DRY_RUN=0
VERBOSE=0

usage() {
  grep '^#' "$0" | sed 's/^# \{0,1\}//' | sed '1d'
  exit "${1:-0}"
}

while getopts ":nvh" opt; do
  case "$opt" in
    n) DRY_RUN=1 ;;
    v) VERBOSE=1 ;;
    h) usage 0 ;;
    \?) echo "Unknown option: -$OPTARG" >&2; usage 1 ;;
  esac
done
shift $((OPTIND - 1))

if [ "$#" -ne 1 ]; then
  usage 1
fi

TARGET_DIR=$1

if [ ! -d "$TARGET_DIR" ]; then
  echo "Error: '$TARGET_DIR' does not exist or is not a directory" >&2
  exit 1
fi

TARGET_DIR=$(realpath -- "$TARGET_DIR")

renamed_count=0
skipped_count=0

for ext in "${EXTENSIONS[@]}"; do
  # Match files that have the extension followed by at least one extra character.
  while IFS= read -r -d '' file; do
    # Strip everything after the extension (case-insensitive matched literally).
    dir=$(dirname -- "$file")
    base=$(basename -- "$file")
    clean=$(printf '%s' "$base" | sed -E "s/(\\.${ext}).+$/\1/I")
    newfile="$dir/$clean"

    if [ "$file" = "$newfile" ]; then
      # sed produced no change (shouldn't happen given the glob, but be safe)
      continue
    fi

    if [ -e "$newfile" ]; then
      echo "warning: target already exists, skipping: $file -> $newfile" >&2
      skipped_count=$((skipped_count + 1))
      continue
    fi

    if [ "$DRY_RUN" -eq 1 ]; then
      echo "would rename: $file -> $newfile"
    else
      mv -- "$file" "$newfile"
      [ "$VERBOSE" -eq 1 ] && echo "renamed: $file -> $newfile"
    fi
    renamed_count=$((renamed_count + 1))
  done < <(find "$TARGET_DIR" -type f -iname "*.${ext}?*" -print0)
done

action="renamed"
[ "$DRY_RUN" -eq 1 ] && action="would rename"

echo "Done. $action: $renamed_count, skipped (target exists): $skipped_count"
