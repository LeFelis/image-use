#!/bin/sh
# Enveloppe locale d'image-use (~/opt/image-use, branche local-fix ; copie versionnée : local/image-use-wrapper.sh).
# Route web par défaut : Google Chrome, profil « image », relié par l'extension chrome-use (--profile relay).
# Repli manuel : image-use --backend codex … (quota Codex, sans navigateur).
# Journal d'usage (ni prompt ni chemin) : ~/.local/state/image-use/usage.log, une ligne start puis end par image.
case "$1" in
  upgrade|update|doctor) echo "image-use $1 : désactivé sur cette machine (correctif local, voir ~/opt/image-use branche local-fix)." >&2; exit 2 ;;
esac
export IMAGE_USE_BACKEND="${IMAGE_USE_BACKEND:-web}" IMAGE_USE_NO_UPDATE_CHECK=1 USE_NO_UPDATE_CHECK=1
BIN="$HOME/opt/image-use/image-use"
case "$1" in
  style|styles|upload|-h|--help|-V|--version) exec python3 "$BIN" "$@" ;;
esac
LOG="$HOME/.local/state/image-use/usage.log"
log() { mkdir -p "${LOG%/*}" 2>/dev/null; printf '%s\t%s\n' "$(date -Is)" "$*" >>"$LOG" 2>/dev/null || :; }
be=$IMAGE_USE_BACKEND
prev=
for a in "$@"; do
  case "$a" in --backend=*) be=${a#--backend=} ;; esac
  [ "$prev" = --backend ] && be=$a
  prev=$a
done
if [ -n "$CODEX_THREAD_ID" ]; then who=codex; elif [ -n "$CLAUDECODE" ]; then who=claude; else who=manuel; fi
relay="--profile relay"
case " $* " in *" --profile "*|*" --profile="*) relay= ;; esac
log "start	$be	$who"; t0=$(date +%s)
# shellcheck disable=SC2086
python3 "$BIN" "$@" $relay; rc=$?
log "end	$be	$who	rc=$rc	$(( $(date +%s) - t0 ))s"
exit $rc
