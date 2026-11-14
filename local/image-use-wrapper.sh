#!/bin/sh
# Enveloppe locale d'image-use (branche local-fix ; copie versionnée : local/image-use-wrapper.sh).
# Installée en prod : ~/.local/bin/image-use -> /files/image/MCP/prod/image-use/local/image-use-wrapper.sh.
# chrome-use figé : <dossier du dépôt>/../bin (prod/bin), en tête du PATH, sans mise à jour automatique ; absent -> chrome-use du PATH.
# Route web par défaut : Google Chrome, profil « image », relié par l'extension chrome-use (--profile relay).
# Repli manuel : image-use --backend codex … (quota Codex, sans navigateur).
# Appelant : IMAGE_USE_APPELANT (ex. mcp:<dépôt>, posé par image-mcp), sinon codex/claude/manuel.
# Journal d'usage (ni prompt ni chemin) : ~/.local/state/image-use/usage.log, une ligne start puis end par image.
# Limite : IMAGE_USE_LIMITE images (défaut 8) par IMAGE_USE_FENETRE secondes (défaut 600), tous backends et
# appelants confondus ; au-delà, refus immédiat (code 75) avec le délai à attendre. Passe-droit : IMAGE_USE_SANS_LIMITE=1.
# Voie urgente d'image-mcp : IMAGE_USE_URGENT=1 avec --backend codex -> hors limite (le serveur plafonne : 10 / h par dépôt),
# ligne start marquée « urgent » (5e champ), ignorée par le comptage ici et dans image-mcp. Sans --backend codex : ignoré.
# Les générations simultanées sont déjà mises en file par la lib (web : 1 à la fois, codex : 4).
case "$1" in
  upgrade|update|doctor) echo "image-use $1 : désactivé sur cette machine (correctif local, voir le dépôt image-use, branche local-fix)." >&2; exit 2 ;;
esac
export IMAGE_USE_BACKEND="${IMAGE_USE_BACKEND:-web}" IMAGE_USE_NO_UPDATE_CHECK=1 USE_NO_UPDATE_CHECK=1
D=$(dirname "$(dirname "$(readlink -f "$0")")")
BIN="$D/image-use"
[ -d "$D/../bin" ] && PATH="$(cd "$D/../bin" && pwd):$PATH" && export PATH CHROME_USE_AUTO_UPGRADE=0
case "$1" in
  style|styles|upload|-h|--help|-V|--version) exec python3 "$BIN" "$@" ;;
esac
DIR="$HOME/.local/state/image-use"; LOG="$DIR/usage.log"
log() { mkdir -p "$DIR" 2>/dev/null; printf '%s\t%s\n' "$(date -Is)" "$*" >>"$LOG" 2>/dev/null || :; }
be=$IMAGE_USE_BACKEND
prev=
for a in "$@"; do
  case "$a" in --backend=*) be=${a#--backend=} ;; esac
  [ "$prev" = --backend ] && be=$a
  prev=$a
done
if [ -n "$IMAGE_USE_APPELANT" ]; then who=$(printf %s "$IMAGE_USE_APPELANT" | tr -c 'A-Za-z0-9:._-' _ | cut -c1-40)
elif [ -n "$CODEX_THREAD_ID" ]; then who=codex; elif [ -n "$CLAUDECODE" ]; then who=claude; else who=manuel; fi
urgent=
[ "$IMAGE_USE_URGENT" = 1 ] && [ "$be" = codex ] && urgent=1
relay="--profile relay"
case " $* " in *" --profile "*|*" --profile="*) relay= ;; esac

# Vérification de la limite et ligne start sous verrou (deux appels simultanés ne passent pas tous les deux).
mkdir -p "$DIR" 2>/dev/null
exec 9>>"$DIR/limite.lock" && flock -w 30 9 2>/dev/null
if [ "$IMAGE_USE_SANS_LIMITE" != 1 ] && [ -z "$urgent" ]; then
  max=${IMAGE_USE_LIMITE:-8}; win=${IMAGE_USE_FENETRE:-600}; marge=30
  now=$(date +%s); seuil=$(date -Is -d "@$((now - win))")
  # starts de la fenêtre, du plus ancien au plus récent (dates ISO comparées comme du texte)
  recents=$(tail -n 500 "$LOG" 2>/dev/null | awk -F'\t' -v s="$seuil" '$2=="start" && $1>s && $5!="urgent" {print $1}')
  n=$(printf '%s\n' "$recents" | grep -c .)
  if [ "$n" -ge "$max" ]; then
    # il faut que le (n-max+1)e plus ancien sorte de la fenêtre
    cle=$(printf '%s\n' "$recents" | sed -n "$((n - max + 1))p")
    attente=$(( $(date -d "$cle" +%s) + win - now + marge ))
    vers=$(date -d "@$((now + attente))" +%H:%M:%S)
    log "refus	$be	$who	$n/$max en $((win / 60)) min"
    echo "image-use : limite atteinte ($n images lancées dans les $((win / 60)) dernières minutes, maximum $max)." >&2
    echo "Rien n'a été généré. Réessayer dans $((attente / 60)) min $((attente % 60)) s, soit à partir de $vers (marge de ${marge} s comprise)." >&2
    echo "Passe-droit ponctuel, sur accord de l'utilisatrice uniquement : IMAGE_USE_SANS_LIMITE=1 image-use …" >&2
    exit 75
  fi
fi
log "start	$be	$who${urgent:+	urgent}"; t0=$(date +%s)
flock -u 9 2>/dev/null; exec 9>&-
# shellcheck disable=SC2086
python3 "$BIN" "$@" $relay; rc=$?
log "end	$be	$who	rc=$rc	$(( $(date +%s) - t0 ))s"
exit $rc
