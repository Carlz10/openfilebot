# Headless OpenFileBot (Docker)

Runs OpenFileBot without a UI. It watches an input folder and organises new media into an output folder using an `amc` (automated media center) script that you supply, or a plain `-rename`.

## Quick start

```sh
cp docker/docker-compose.example.yml docker-compose.yml   # edit volumes + formats
docker compose up -d --build
docker compose logs -f
```

Drop files into the input folder. When the folder has been unchanged for `SETTLE_SECONDS`, OpenFileBot processes it:

- `MODE=amc` (default): sorts movies, TV series, anime and, optionally, music, using your `amc.groovy` (see [Scripts](#scripts)).
- `MODE=rename`: runs `openfilebot -rename -r /input --output /output` with your `FORMAT` / `DB`.

Files amc can't identify stay in the input folder. They aren't retried until something in the input folder changes or the container restarts. Processed files are also listed in `/data/amc-exclude.txt`, so amc skips them if they show up again (with `ACTION=copy`, for example).

## Why polling?

Java's file watcher (and inotify) gets no events for bind mounts from a Windows host under Docker Desktop, or for most network shares. The container scans every `POLL_INTERVAL` seconds instead. It runs only when files have been unchanged for `SETTLE_SECONDS`, so half-copied downloads are left alone.

## Environment

| Variable | Default | Meaning |
| --- | --- | --- |
| `MODE` | `amc` | `amc` or `rename` |
| `ACTION` | `move` | `move`, `copy`, `hardlink`, `symlink`, `keeplink`, `test` (dry run) |
| `CONFLICT` | `auto` | `skip`, `override`, `auto`, `index`, `fail` |
| `POLL_INTERVAL` | `60` | seconds between scans |
| `SETTLE_SECONDS` | `120` | how long input must be unchanged before a run |
| `RUN_ONCE` | `false` | process once and exit (for cron or manual runs) |
| `METADATA_LANG` | `en` | metadata language (2-letter code) |
| `SERIES_FORMAT`, `ANIME_FORMAT`, `MOVIE_FORMAT`, `MUSIC_FORMAT` | `{plex}` | amc naming formats |
| `ANIME_DB` | `AniDB` | passed to amc as `animeDb`: `AniDB` or `TheTVDB` (needs an amc script that supports it) |
| `AMC_SCRIPT` | `/opt/openfilebot/scripts/amc.groovy` | path of the amc script inside the container |
| `CLEAN`, `UNSORTED`, `MUSIC`, `ARTWORK`, `EXTRAS` | see compose | amc switches |
| `SUBTITLES` | | subtitle languages to fetch, e.g. `en,de` |
| `EMBED_ARTWORK` | `false` | embed a cover and TV tags into each renamed file: AtomicParsley for `.mp4`/`.m4v`, mkvpropedit for `.mkv` |
| `EMBED_KEEP_EXISTING` | `true` | keep artwork already in the file (a cover carried over by HandBrake, or a release's `cover.png` in an `.mkv`); the still or poster is only used when there is none. `false` replaces it |
| `EMBED_COVER` | `thumb` | `thumb`: TheTVDB episode still (also saved as `<file>-thumb.jpg`), falling back to the poster. `poster`: always the series or season poster (needs `ARTWORK=true`) |
| `EXEC` | | custom amc `exec` command run per file (replaces `EMBED_ARTWORK`) |
| `AMC_EXTRA_DEFS` | | extra amc `--def` pairs, e.g. `plex=host:token minFileSize=0` |
| `FORMAT`, `DB` | | `MODE=rename` only |
| `OPENFILEBOT_APIKEY_<NAME>` | | your own API key for a data source, e.g. `THEMOVIEDB`, `OMDB`, `FANART_TV` |
| `PUID`, `PGID` | `1000` | user and group that own the created files |
| `JAVA_OPTS` | | extra JVM options |

## One-off commands

Any arguments are passed straight to OpenFileBot:

```sh
docker compose run --rm openfilebot -version
docker compose run --rm openfilebot -rename /input -r --action test --output /output
docker compose run --rm openfilebot -script /opt/openfilebot/scripts/amc.groovy /input --output /output --action test -non-strict
```

## Scripts

The FileBot scripts (`amc`, `cleaner`, `suball`, `lib/htpc`, ...) are **not part of this repository or the image**. Put your own copies in a `scripts/` folder at the repo root. It's listed in `.gitignore`, so they are never committed. The example compose file mounts it read-only at `/opt/openfilebot/scripts`. Without it, use `MODE=rename`.

Scripts written for FileBot 4.x use `net.filebot.*` packages; rename those references to `org.openfilebot.*`. amc includes its helpers relative to its own location (`include('lib/htpc')`), so keep the folder structure.

On Windows you can run them with the desktop build too:

```bat
java -jar OpenFileBot.jar -script C:\path\to\openfilebot\scripts\amc.groovy D:\Downloads --output D:\Media --action test -non-strict
```
