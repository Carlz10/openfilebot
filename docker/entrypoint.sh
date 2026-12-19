#!/bin/sh
# Headless OpenFileBot: poll $INPUT_DIR and organise settled files into $OUTPUT_DIR.
#
# Polling (instead of inotify / Java WatchService) is deliberate: file events are
# not delivered for Docker Desktop bind mounts from Windows or most network shares.
#
# Any arguments are passed straight to OpenFileBot instead, e.g.
#   docker run --rm -v ...:/input openfilebot -script /opt/openfilebot/scripts/mi.groovy /input
set -eu

INPUT_DIR="${INPUT_DIR:-/input}"
OUTPUT_DIR="${OUTPUT_DIR:-/output}"
DATA_DIR="${DATA_DIR:-/data}"

# --- drop privileges to PUID:PGID ------------------------------------------
if [ "$(id -u)" = "0" ]; then
	mkdir -p "$DATA_DIR"
	chown "${PUID:-1000}:${PGID:-1000}" "$DATA_DIR"
	export HOME="$DATA_DIR"
	exec gosu "${PUID:-1000}:${PGID:-1000}" "$0" "$@"
fi

# --- pass-through mode --------------------------------------------------------
if [ "$#" -gt 0 ]; then
	exec openfilebot "$@"
fi

# --- settings -----------------------------------------------------------------
MODE="${MODE:-amc}"                      # amc | rename
ACTION="${ACTION:-move}"                 # move, copy, keeplink, symlink, hardlink, test
CONFLICT="${CONFLICT:-auto}"             # skip, override, auto, index, fail
POLL_INTERVAL="${POLL_INTERVAL:-60}"     # seconds between scans
SETTLE_SECONDS="${SETTLE_SECONDS:-120}"  # input must be unchanged this long before a run
RUN_ONCE="${RUN_ONCE:-false}"
METADATA_LANG="${METADATA_LANG:-en}"
LOG_LEVEL="${LOG_LEVEL:-info}"

# amc options (see scripts/amc.groovy); empty = amc default
SERIES_FORMAT="${SERIES_FORMAT:-}"
ANIME_FORMAT="${ANIME_FORMAT:-}"
ANIME_DB="${ANIME_DB:-}"                 # AniDB (default) or TheTVDB
MOVIE_FORMAT="${MOVIE_FORMAT:-}"
MUSIC_FORMAT="${MUSIC_FORMAT:-}"
UNSORTED="${UNSORTED:-false}"
CLEAN="${CLEAN:-true}"
MUSIC="${MUSIC:-false}"
SUBTITLES="${SUBTITLES:-}"               # e.g. "en" or "en,de"
ARTWORK="${ARTWORK:-false}"
EXTRAS="${EXTRAS:-false}"
EMBED_ARTWORK="${EMBED_ARTWORK:-false}"   # embed cover art + tags into each file (episode still, else poster from ARTWORK=true)
export EMBED_COVER="${EMBED_COVER:-thumb}" # thumb (episode still, poster fallback) or poster
EXEC="${EXEC:-}"                         # custom amc exec command per file (overrides EMBED_ARTWORK)
AMC_EXTRA_DEFS="${AMC_EXTRA_DEFS:-}"     # extra space-separated name=value pairs, e.g. "plex=host:token minFileSize=0"

# plain rename mode
FORMAT="${FORMAT:-}"
DB="${DB:-}"

STATE="$DATA_DIR/.watch-state"
mkdir -p "$DATA_DIR" "$OUTPUT_DIR"

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"; }

stop=false
trap 'stop=true; log "stop requested, exiting after the current pass"' TERM INT

# fingerprint of the input tree (path, size, mtime) so unchanged leftovers do not re-trigger runs
fingerprint() {
	find "$INPUT_DIR" -type f -printf '%P %s %T@\n' 2>/dev/null | sort | md5sum | cut -d' ' -f1
}

has_files() {
	[ -n "$(find "$INPUT_DIR" -type f -print -quit 2>/dev/null)" ]
}

# true when nothing under INPUT_DIR changed within the last SETTLE_SECONDS
settled() {
	cutoff="$(date -d "@$(( $(date +%s) - SETTLE_SECONDS ))" '+%Y-%m-%d %H:%M:%S')"
	[ -z "$(find "$INPUT_DIR" -newermt "$cutoff" -print -quit 2>/dev/null)" ]
}

AMC_SCRIPT="${AMC_SCRIPT:-/opt/openfilebot/scripts/amc.groovy}"

run_amc() {
	if [ ! -f "$AMC_SCRIPT" ]; then
		log "amc script not found: $AMC_SCRIPT (mount your scripts folder at /opt/openfilebot/scripts, or use MODE=rename)"
		return 2
	fi
	set -- -script "$AMC_SCRIPT" "$INPUT_DIR" \
		--output "$OUTPUT_DIR" --action "$ACTION" --conflict "$CONFLICT" --lang "$METADATA_LANG" \
		-non-strict --log "$LOG_LEVEL" --log-file "$DATA_DIR/amc.log" \
		--def excludeList="$DATA_DIR/amc-exclude.txt" \
		unsorted="$UNSORTED" clean="$CLEAN" music="$MUSIC" artwork="$ARTWORK" extras="$EXTRAS"
	[ -n "$SERIES_FORMAT" ] && set -- "$@" seriesFormat="$SERIES_FORMAT"
	[ -n "$ANIME_FORMAT" ]  && set -- "$@" animeFormat="$ANIME_FORMAT"
	[ -n "$ANIME_DB" ]      && set -- "$@" animeDb="$ANIME_DB"
	[ -n "$MOVIE_FORMAT" ]  && set -- "$@" movieFormat="$MOVIE_FORMAT"
	[ -n "$MUSIC_FORMAT" ]  && set -- "$@" musicFormat="$MUSIC_FORMAT"
	[ -n "$SUBTITLES" ]     && set -- "$@" subtitles="$SUBTITLES"
	if [ -n "$EXEC" ]; then
		set -- "$@" exec="$EXEC"
	elif [ "$EMBED_ARTWORK" = "true" ]; then
		set -- "$@" exec="embed-artwork {quote(file)} {quote(any{n}{''})} {any{s}{0}} {any{e}{0}} {quote(any{t}{''})} {quote(any{thumb}{''})}"
	fi
	# shellcheck disable=SC2086 # intentional word splitting of name=value pairs
	[ -n "$AMC_EXTRA_DEFS" ] && set -- "$@" $AMC_EXTRA_DEFS
	openfilebot "$@"
}

run_rename() {
	set -- -rename -r "$INPUT_DIR" --output "$OUTPUT_DIR" --action "$ACTION" --conflict "$CONFLICT" \
		--lang "$METADATA_LANG" -non-strict --log "$LOG_LEVEL" --log-file "$DATA_DIR/rename.log"
	[ -n "$FORMAT" ] && set -- "$@" --format "$FORMAT"
	[ -n "$DB" ]     && set -- "$@" --db "$DB"
	openfilebot "$@"
}

run_pass() {
	log "processing $INPUT_DIR ($MODE, action=$ACTION)"
	# snapshot BEFORE the run: files arriving while it runs must trigger another pass
	before="$(fingerprint)"
	status=0
	case "$MODE" in
		amc)    run_amc    || status=$? ;;
		rename) run_rename || status=$? ;;
		*)      log "unknown MODE '$MODE' (use amc or rename)"; exit 2 ;;
	esac
	[ "$status" -eq 0 ] || log "$MODE finished with exit code $status (unmatched files stay in $INPUT_DIR)"
	# remember the input state so leftovers do not trigger a new pass every poll;
	# the state is reset on container start, so restarting retries everything
	echo "$before" > "$STATE"
	last_status=$status
}

rm -f "$STATE"
last_status=0

log "OpenFileBot headless: input=$INPUT_DIR output=$OUTPUT_DIR data=$DATA_DIR poll=${POLL_INTERVAL}s settle=${SETTLE_SECONDS}s"

while :; do
	if has_files; then
		if [ "$RUN_ONCE" = "true" ]; then
			run_pass
		elif [ "$(fingerprint)" = "$(cat "$STATE" 2>/dev/null || true)" ]; then
			: # nothing new since the last pass (only unmatched leftovers)
		elif settled; then
			run_pass
		else
			log "input still changing, waiting for it to settle"
		fi
	fi

	if [ "$RUN_ONCE" = "true" ] || [ "$stop" = "true" ]; then
		break
	fi

	sleep "$POLL_INTERVAL" &
	wait $! || true
	[ "$stop" = "true" ] && break
done

log "exiting"
if [ "$RUN_ONCE" = "true" ]; then
	exit "$last_status"
fi
