# media-library-flattener

Small bash scripts for hard-linking a nested media library into a single
flat directory, so Jellyfin (or anything else) can be pointed at one folder
instead of a deep tree. Because they use hard links, no extra disk space is
used and the flat copies stay in sync with the source files' contents.

## flatten-library.sh

Recursively walks a source directory and hard-links every matching media
file into a flat output directory. Safe to re-run: it only adds links for
files it hasn't linked yet, and never overwrites or deletes anything.

```
./flatten-library.sh [-n] [-v] <source_dir> <output_dir>
```

- `-n` dry run - print what would happen without touching the filesystem
- `-v` verbose - log every file that gets linked or skipped

Filenames are built from the file's path relative to `source_dir`, with `/`
replaced by ` - ` (e.g. `ShowA/Season 01/Episode 1.mkv` becomes
`ShowA - Season 01 - Episode 1.mkv`), so files with the same basename in
different folders don't collide. If a genuine collision does occur (two
different source files mapping to the same flattened name), the existing
target is left untouched and a warning is printed.

Only files with extensions in the `EXTENSIONS` array at the top of the
script are linked (common video/audio/subtitle formats); edit that list to
suit your library.

`source_dir` and `output_dir` must be on the same filesystem, since hard
links can't cross filesystem boundaries.

## reset-flattened.sh

Empties a flattened output directory in preparation for a rebuild (e.g.
after renaming or reorganizing files in the source tree), without ever
losing data. A file is only deleted if it still has another hard link
elsewhere (i.e. its source file still exists) - removing that directory
entry doesn't touch the underlying data. Any file whose only remaining hard
link is the one in the flattened directory (its source was deleted or
moved outside the tree) is left in place and listed in the output instead
of being deleted.

```
./reset-flattened.sh [-n] [-v] <output_dir>
```

- `-n` dry run - print what would happen without touching the filesystem
- `-v` verbose - log every file that gets removed or kept

## fix-ext-junk.sh

Strips extra characters that appear after a known media file extension
(e.g. `movie.mp4?dl=1`, `show.mkv~`, `clip.mp4.part`). Renames files
in-place; if a clean target already exists, the file is skipped and a
warning is printed.

```
./fix-ext-junk.sh [-n] [-v] <dir>
```

- `-n` dry run - print what would happen without touching the filesystem
- `-v` verbose - log every file that gets renamed or skipped

## Typical workflow

```
./flatten-library.sh /mnt/media/library /mnt/media/flattened
```

Re-run periodically (e.g. via cron) to pick up newly added files.

After a bulk rename/move in the source tree:

```
./reset-flattened.sh /mnt/media/flattened
./flatten-library.sh /mnt/media/library /mnt/media/flattened
```
