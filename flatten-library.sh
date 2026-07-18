#!/usr/bin/env bash
#
# flatten-library.sh - Recursively hard-link media files from a nested
# source directory into a single flat output directory, for pointing
# Jellyfin at a flattened library view. Safe to re-run: only adds links
# for files it hasn't linked yet, never overwrites or deletes.
#
# Usage: flatten-library.sh [-n] [-v] <source_dir> <output_dir>
#   -n  dry run - print what would happen without touching the filesystem
#   -v  verbose - log every file that gets linked or skipped
#   -h  show this help

set -euo pipefail

# Extensions to link, edit as needed.
EXTENSIONS=(
  mkv mp4 avi m4v mov wmv flv webm ts mpg mpeg
  mp3 flac aac m4a ogg wav
  srt sub idx ass vtt
)

SEPARATOR=" - "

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

if [ "$#" -ne 2 ]; then
  usage 1
fi

SOURCE_DIR=$1
OUTPUT_DIR=$2

if [ ! -d "$SOURCE_DIR" ]; then
  echo "Error: source dir '$SOURCE_DIR' does not exist or is not a directory" >&2
  exit 1
fi

SOURCE_DIR=$(realpath -- "$SOURCE_DIR")

mkdir -p -- "$OUTPUT_DIR"
OUTPUT_DIR=$(realpath -- "$OUTPUT_DIR")

if [ "$OUTPUT_DIR" = "$SOURCE_DIR" ]; then
  echo "Error: output dir must not be the same as source dir" >&2
  exit 1
fi

case "$OUTPUT_DIR/" in
  "$SOURCE_DIR"/*)
    echo "Error: output dir '$OUTPUT_DIR' is inside source dir '$SOURCE_DIR'" >&2
    exit 1
    ;;
esac

SOURCE_DEV=$(stat -c %d -- "$SOURCE_DIR")
OUTPUT_DEV=$(stat -c %d -- "$OUTPUT_DIR")
if [ "$SOURCE_DEV" != "$OUTPUT_DEV" ]; then
  echo "Error: source and output dirs are on different filesystems; hard links require the same filesystem" >&2
  exit 1
fi

# Build the `find` match expression: ( -iname "*.ext1" -o -iname "*.ext2" ... )
find_expr=()
for ext in "${EXTENSIONS[@]}"; do
  if [ "${#find_expr[@]}" -gt 0 ]; then
    find_expr+=(-o)
  fi
  find_expr+=(-iname "*.${ext}")
done

linked_count=0
skipped_count=0
collision_count=0

while IFS= read -r -d '' file; do
  rel_path=${file#"$SOURCE_DIR"/}
  flat_name=${rel_path//\//$SEPARATOR}
  target="$OUTPUT_DIR/$flat_name"

  if [ -e "$target" ]; then
    if [ "$file" -ef "$target" ]; then
      skipped_count=$((skipped_count + 1))
      [ "$VERBOSE" -eq 1 ] && echo "skip (already linked): $flat_name"
    else
      collision_count=$((collision_count + 1))
      echo "warning: name collision, leaving existing target untouched: $flat_name" >&2
    fi
    continue
  fi

  if [ "$DRY_RUN" -eq 1 ]; then
    echo "would link: $rel_path -> $flat_name"
  else
    ln -- "$file" "$target"
    [ "$VERBOSE" -eq 1 ] && echo "linked: $flat_name"
  fi
  linked_count=$((linked_count + 1))
done < <(find "$SOURCE_DIR" -type f \( "${find_expr[@]}" \) -print0)

action="linked"
[ "$DRY_RUN" -eq 1 ] && action="would link"

echo "Done. $action: $linked_count, already up to date: $skipped_count, collisions (skipped): $collision_count"
if [ "$collision_count" -gt 0 ]; then
  echo "Review the collision warnings above; those source files were not linked." >&2
fi
