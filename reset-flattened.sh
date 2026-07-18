#!/usr/bin/env bash
#
# reset-flattened.sh - Empty a flattened output directory (as created by
# flatten-library.sh) in preparation for a rebuild, without ever losing
# data. A file is only deleted if it still has another hard link
# elsewhere (i.e. its source file still exists) - deleting a directory
# entry to a multiply-linked file does not touch the underlying data.
# Any file whose only remaining hard link is the one in the flattened
# dir is left in place and reported, since deleting it would be the
# last copy of that data.
#
# Usage: reset-flattened.sh [-n] [-v] <output_dir>
#   -n  dry run - print what would happen without touching the filesystem
#   -v  verbose - log every file that gets removed or kept
#   -h  show this help

set -euo pipefail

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

OUTPUT_DIR=$1

if [ ! -d "$OUTPUT_DIR" ]; then
  echo "Error: output dir '$OUTPUT_DIR' does not exist or is not a directory" >&2
  exit 1
fi

OUTPUT_DIR=$(realpath -- "$OUTPUT_DIR")

removed_count=0
kept_count=0
sole_link_files=()

# -maxdepth 1: the flattened dir is expected to be flat. Anything that
# isn't a regular file (e.g. a stray subdirectory) is left alone and
# reported rather than acted on.
other_count=0
while IFS= read -r -d '' entry; do
  other_count=$((other_count + 1))
  echo "note: not a regular file, leaving as-is: ${entry#"$OUTPUT_DIR"/}" >&2
done < <(find "$OUTPUT_DIR" -mindepth 1 -maxdepth 1 ! -type f -print0)

while IFS= read -r -d '' file; do
  name=${file#"$OUTPUT_DIR"/}
  link_count=$(stat -c %h -- "$file")

  if [ "$link_count" -gt 1 ]; then
    if [ "$DRY_RUN" -eq 1 ]; then
      echo "would remove: $name"
    else
      rm -- "$file"
      [ "$VERBOSE" -eq 1 ] && echo "removed: $name"
    fi
    removed_count=$((removed_count + 1))
  else
    kept_count=$((kept_count + 1))
    sole_link_files+=("$name")
    [ "$VERBOSE" -eq 1 ] && echo "keeping (sole remaining copy): $name"
  fi
done < <(find "$OUTPUT_DIR" -maxdepth 1 -type f -print0)

action="Removed"
[ "$DRY_RUN" -eq 1 ] && action="Would remove"

echo "Done. $action: $removed_count, kept (sole remaining copy): $kept_count"

if [ "$kept_count" -gt 0 ]; then
  echo
  echo "The following files in '$OUTPUT_DIR' are the ONLY remaining copy of their data"
  echo "(their source file is gone) and were NOT deleted:"
  for f in "${sole_link_files[@]}"; do
    echo "  $f"
  done
  echo
  echo "Move these somewhere safe (or back into the source tree) before re-running"
  echo "flatten-library.sh, or delete them manually if the loss is intentional."
fi
